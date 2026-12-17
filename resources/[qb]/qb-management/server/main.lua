-- Dashboard

QBCore.Functions.CreateCallback('qb-management:server:openManagement', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb(nil) end

    -- Read-only dashboard load: a player's job/gang can legitimately change while the NUI is still
    -- open (fired by someone else, promoted, disconnect/reconnect), so this is not ban-worthy --
    -- just decline to serve data for an org they no longer belong to. Any employee of the org may
    -- open the menu (to clock in/out, see their schedule, etc.); `view_reports` only gates the
    -- finance/analytics tabs client-side, it should not block basic access for regular staff.
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb(nil) end

    EnsureBusinessRow(data.orgType, data.orgName)
    local business = GetBusiness(data.orgType, data.orgName)
    local employees = GetEmployees(data.orgType, data.orgName)

    local onlineCount = 0
    for _, e in ipairs(employees) do
        if e.online then onlineCount = onlineCount + 1 end
    end

    local checking = GetLedgerBalance(data.orgType, data.orgName, 'checking')
    local todayRevenue = MySQL.scalar.await(
        "SELECT COALESCE(SUM(amount), 0) FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND type IN ('deposit', 'invoice') AND DATE(date) = CURDATE()",
        { data.orgType, data.orgName })
    local todayExpenses = MySQL.scalar.await(
        "SELECT COALESCE(SUM(ABS(amount)), 0) FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND type IN ('withdraw', 'payroll', 'purchase') AND DATE(date) = CURDATE()",
        { data.orgType, data.orgName })
    local pendingApplications = MySQL.scalar.await(
        "SELECT COUNT(*) FROM mgmt_applications WHERE org_type = ? AND org_name = ? AND status = 'pending'", { data.orgType, data.orgName })
    local pendingPayroll = MySQL.scalar.await(
        'SELECT COALESCE(SUM(seconds_worked), 0) FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND clock_out IS NOT NULL AND paid = 0',
        { data.orgType, data.orgName })
    local recentActivity = MySQL.query.await(
        'SELECT message, UNIX_TIMESTAMP(created_at) * 1000 as created_ms FROM mgmt_activity_log WHERE org_type = ? AND org_name = ? ORDER BY created_at DESC LIMIT 10',
        { data.orgType, data.orgName })

    cb({
        business = SanitizeBusinessForNui(business),
        grade = grade,
        isBoss = isBoss,
        permissions = (function()
            local perms = {}
            for _, p in ipairs(Config.Permissions) do
                perms[p] = HasPermission(data.orgType, data.orgName, grade, isBoss, p)
            end
            return perms
        end)(),
        stats = {
            balance = checking,
            todayRevenue = todayRevenue,
            todayExpenses = todayExpenses,
            netProfit = todayRevenue - todayExpenses,
            employeesOnline = onlineCount,
            employeesTotal = #employees,
            pendingApplications = pendingApplications,
            pendingPayrollHours = math.floor(((pendingPayroll or 0) / 3600) * 100) / 100,
        },
        recentActivity = recentActivity,
        employees = employees,
    })
end)

-- Employee management (hire / fire / promote), rewritten from the old qb-bossmenu/gangmenu events
-- as permission-gated callbacks instead of trusting isboss alone.

QBCore.Functions.CreateCallback('qb-management:server:hireEmployee', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    -- Hire/fire/promote only make sense for QBCore job/gang membership; shared accounts use their
    -- own invite/remove flow in shared_accounts.lua and must never reach SetJob/SetGang below.
    if data.orgType == 'shared' then return cb({ success = false, message = Lang:t('error.access') }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({ success = false, message = Lang:t('error.access') }) end
    if not HasPermission(data.orgType, data.orgName, grade, isBoss, 'hire') then return cb({ success = false, message = Lang:t('error.access') }) end

    local Target = exports['qb-core']:GetPlayer(tonumber(data.targetId))
    if not Target then return cb({ success = false, message = Lang:t('error.noUser') }) end
    -- SECURITY: recruit must be physically near the caller
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(Target.PlayerData.source))) > 15.0 then
        return cb({ success = false, message = Lang:t('error.noUser') })
    end

    local business = GetBusiness(data.orgType, data.orgName)
    local label = business and business.label or data.orgName
    local ok
    if data.orgType == 'job' then
        ok = Target.Functions.SetJob(data.orgName, 0)
    else
        ok = Target.Functions.SetGang(data.orgName, 0)
    end
    if not ok then return cb({ success = false, message = Lang:t('error.error') }) end

    TriggerClientEvent('QBCore:Notify', src, Lang:t('success.hired', { name = Target.PlayerData.charinfo.firstname }), 'success')
    TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('success.wereHired', { label = label }), 'success')
    LogActivity(data.orgType, data.orgName, string.format('%s hired', Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname))
    SendDiscordLog(data.orgType, data.orgName, 'Employee Hired', string.format('%s hired %s', GetPlayerName(src), GetPlayerName(Target.PlayerData.source)), 3066993)
    cb({ success = true, message = Lang:t('success.hireComplete') })
end)

QBCore.Functions.CreateCallback('qb-management:server:fireEmployee', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    if data.orgType == 'shared' then return cb({ success = false, message = Lang:t('error.access') }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({ success = false, message = Lang:t('error.access') }) end
    if not HasPermission(data.orgType, data.orgName, grade, isBoss, 'fire') then return cb({ success = false, message = Lang:t('error.access') }) end

    if data.citizenid == Player.PlayerData.citizenid then return cb({ success = false, message = Lang:t('error.cannotFireSelf') }) end

    local Target = QBCore.Functions.GetPlayerByCitizenId(data.citizenid)
    local targetGrade
    if Target then
        -- SECURITY: target must currently belong to the caller's org
        local currentOrg = data.orgType == 'job' and Target.PlayerData.job.name or Target.PlayerData.gang.name
        if currentOrg ~= data.orgName then return cb({ success = false, message = Lang:t('error.access') }) end
        targetGrade = data.orgType == 'job' and Target.PlayerData.job.grade.level or Target.PlayerData.gang.grade.level
    else
        local column = data.orgType == 'job' and 'job' or 'gang'
        local row = MySQL.single.await('SELECT ' .. column .. ' FROM players WHERE citizenid = ?', { data.citizenid })
        if not row then return cb({ success = false, message = Lang:t('error.noUser') }) end
        local ok, orgData = pcall(json.decode, row[column])
        if not ok or not orgData or not orgData.grade then return cb({ success = false, message = Lang:t('error.error') }) end
        if orgData.name ~= data.orgName then return cb({ success = false, message = Lang:t('error.access') }) end
        targetGrade = orgData.grade.level
    end
    -- Fail closed: an unresolved target grade must never be treated as "safe to fire".
    if targetGrade == nil or targetGrade > grade then return cb({ success = false, message = Lang:t('error.cannotFireHigherRank') }) end

    if Target then
        if data.orgType == 'job' then
            Target.Functions.SetJob('unemployed', 0)
        else
            Target.Functions.SetGang('none', 0)
        end
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('error.wereFired'), 'error')
    else
        local column = data.orgType == 'job' and 'job' or 'gang'
        local newValue = data.orgType == 'job'
            and json.encode({ name = 'unemployed', label = 'Civilian', grade = { name = 'Freelancer', level = 0 }, payment = 10, onduty = true, isboss = false, type = 'none' })
            or json.encode({ name = 'none', label = 'No Gang', grade = { name = 'none', level = 0 }, isboss = false })
        MySQL.update.await('UPDATE players SET ' .. column .. ' = ? WHERE citizenid = ?', { newValue, data.citizenid })
    end

    LogActivity(data.orgType, data.orgName, string.format('%s fired', data.citizenid))
    SendDiscordLog(data.orgType, data.orgName, 'Employee Fired', string.format('%s fired %s', GetPlayerName(src), data.citizenid), 15158332)
    cb({ success = true, message = Lang:t('success.fireComplete') })
end)

QBCore.Functions.CreateCallback('qb-management:server:promoteEmployee', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    if data.orgType == 'shared' then return cb({ success = false, message = Lang:t('error.access') }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({ success = false, message = Lang:t('error.access') }) end
    if not HasPermission(data.orgType, data.orgName, grade, isBoss, 'promote') then return cb({ success = false, message = Lang:t('error.access') }) end

    local newGrade = tonumber(data.grade)
    if not newGrade or newGrade > grade then return cb({ success = false, message = Lang:t('error.cannotPromoteAboveSelf') }) end

    local Target = QBCore.Functions.GetPlayerByCitizenId(data.citizenid)
    if not Target then return cb({ success = false, message = Lang:t('error.noUser') }) end

    -- SECURITY: target must currently belong to the caller's org
    local currentOrg = data.orgType == 'job' and Target.PlayerData.job.name or Target.PlayerData.gang.name
    if currentOrg ~= data.orgName then return cb({ success = false, message = Lang:t('error.access') }) end
    local targetCurrentGrade = data.orgType == 'job' and Target.PlayerData.job.grade.level or Target.PlayerData.gang.grade.level
    if targetCurrentGrade > grade then return cb({ success = false, message = Lang:t('error.cannotPromoteAboveSelf') }) end

    local ok = data.orgType == 'job' and Target.Functions.SetJob(data.orgName, newGrade) or Target.Functions.SetGang(data.orgName, newGrade)
    if not ok then return cb({ success = false, message = Lang:t('error.error') }) end

    TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('success.werePromoted'), 'success')
    LogActivity(data.orgType, data.orgName, string.format('%s promoted to grade %s', data.citizenid, newGrade))
    cb({ success = true, message = Lang:t('success.promoteComplete') })
end)

QBCore.Functions.CreateCallback('qb-management:server:getNearbyPlayers', function(source, cb)
    local src = source
    local players = {}
    local srcPed = GetPlayerPed(src)
    local srcCoords = GetEntityCoords(srcPed)

    for _, playerId in pairs(QBCore.Functions.GetPlayers()) do
        local targetPed = GetPlayerPed(playerId)
        if targetPed ~= srcPed then
            local dist = #(srcCoords - GetEntityCoords(targetPed))
            if dist < 10 then
                local Target = exports['qb-core']:GetPlayer(playerId)
                players[#players + 1] = {
                    id = playerId,
                    name = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname,
                    citizenid = Target.PlayerData.citizenid,
                }
            end
        end
    end

    table.sort(players, function(a, b) return a.name < b.name end)
    cb(players)
end)

-- Stash access (unchanged behavior from the old qb-management: proximity-gated, boss-only).

RegisterNetEvent('qb-management:server:openStash', function(orgType, orgName)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    local grade, isBoss = GetPlayerOrgContext(Player, orgType, orgName)
    if not grade or not HasPermission(orgType, orgName, grade, isBoss, 'inventory') then return end

    local playerCoords = GetEntityCoords(GetPlayerPed(src))
    local zoneList = orgType == 'job' and Config.Locations[orgName] or Config.GangLocations[orgName]
    if not zoneList then return end

    for i = 1, #zoneList do
        if #(playerCoords - zoneList[i]) < 2.5 then
            exports['qb-inventory']:OpenInventory(src, 'boss_' .. orgName, { maxweight = 4000000, slots = 25 })
            return
        end
    end
end)

-- Business rating: simple rolling average nudged by review scores; recalculated after each review.
AddEventHandler('mgmt:reviewAdded', function(orgType, orgName)
    local avg = MySQL.scalar.await(
        'SELECT AVG((attendance + professionalism + activity + teamwork) / 4.0) FROM mgmt_reviews WHERE org_type = ? AND org_name = ?',
        { orgType, orgName })
    if avg then
        MySQL.update('UPDATE mgmt_businesses SET rating = ? WHERE org_type = ? AND org_name = ?', { avg, orgType, orgName })
        if Businesses[orgType] and Businesses[orgType][orgName] then
            Businesses[orgType][orgName].rating = avg
        end
    end
end)
