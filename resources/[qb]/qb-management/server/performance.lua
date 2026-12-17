QBCore.Functions.CreateCallback('qb-management:server:getEmployeeProfile', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb(nil) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb(nil) end
    local canManage = HasPermission(data.orgType, data.orgName, grade, isBoss, 'edit_employees')
    if not canManage and data.citizenid ~= Player.PlayerData.citizenid then return cb(nil) end

    local citizenid = data.citizenid

    local charRow = MySQL.single.await('SELECT citizenid, charinfo, job, gang FROM players WHERE citizenid = ?', { citizenid })
    if not charRow then return cb(nil) end
    local ok, charinfo = pcall(json.decode, charRow.charinfo)
    local orgColumn = data.orgType == 'job' and charRow.job or charRow.gang
    local ok2, orgData = pcall(json.decode, orgColumn)
    -- SECURITY: only members of the caller's org (shared accounts have no job/gang column, so skip them)
    if data.orgType == 'shared' and not (SharedMembers[data.orgName] and SharedMembers[data.orgName][citizenid]) then return cb(nil) end
    if data.orgType ~= 'shared' and (not ok2 or type(orgData) ~= 'table' or orgData.name ~= data.orgName) then return cb(nil) end

    local reviews = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(created_at) * 1000 as created_ms FROM mgmt_reviews WHERE org_type = ? AND org_name = ? AND citizenid = ? ORDER BY created_at DESC',
        { data.orgType, data.orgName, citizenid })
    local notes = canManage and MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(created_at) * 1000 as created_ms FROM mgmt_notes WHERE org_type = ? AND org_name = ? AND citizenid = ? ORDER BY created_at DESC',
        { data.orgType, data.orgName, citizenid }) or {}
    local warnings = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(created_at) * 1000 as created_ms FROM mgmt_warnings WHERE org_type = ? AND org_name = ? AND citizenid = ? ORDER BY created_at DESC',
        { data.orgType, data.orgName, citizenid })
    local achievements = MySQL.query.await(
        'SELECT * FROM mgmt_achievements WHERE org_type = ? AND org_name = ? AND citizenid = ?',
        { data.orgType, data.orgName, citizenid })
    local payrollHistory = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(date) * 1000 as date_ms FROM mgmt_payroll_log WHERE org_type = ? AND org_name = ? AND citizenid = ? ORDER BY date DESC LIMIT 20',
        { data.orgType, data.orgName, citizenid })
    local leave = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(starts_at) * 1000 as starts_ms, UNIX_TIMESTAMP(ends_at) * 1000 as ends_ms FROM mgmt_leave_requests WHERE org_type = ? AND org_name = ? AND citizenid = ? ORDER BY created_at DESC LIMIT 10',
        { data.orgType, data.orgName, citizenid })

    local avgScore = 0
    if #reviews > 0 then
        local sum = 0
        for _, r in ipairs(reviews) do
            sum = sum + ((r.attendance + r.professionalism + r.activity + r.teamwork) / 4)
        end
        avgScore = sum / #reviews
    end

    cb({
        citizenid = citizenid,
        name = ok and (charinfo.firstname .. ' ' .. charinfo.lastname) or citizenid,
        grade = ok2 and orgData.grade.level or nil,
        gradeName = ok2 and orgData.grade.name or nil,
        reviews = reviews,
        averageScore = math.floor(avgScore * 10) / 10,
        notes = notes,
        warnings = warnings,
        achievements = achievements,
        payrollHistory = payrollHistory,
        leaveHistory = leave,
    })
end)

QBCore.Functions.CreateCallback('qb-management:server:addReview', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'edit_employees') then return cb({ success = false, message = Lang:t('error.access') }) end

    local function clampScore(v) return math.max(1, math.min(5, tonumber(v) or 5)) end

    MySQL.insert.await(
        'INSERT INTO mgmt_reviews (org_type, org_name, citizenid, reviewed_by, attendance, professionalism, activity, teamwork) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { data.orgType, data.orgName, data.citizenid, Player.PlayerData.citizenid,
            clampScore(data.attendance), clampScore(data.professionalism), clampScore(data.activity), clampScore(data.teamwork) })

    TriggerEvent('mgmt:reviewAdded', data.orgType, data.orgName)
    cb({ success = true, message = Lang:t('success.reviewAdded') })
end)

QBCore.Functions.CreateCallback('qb-management:server:addNote', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'edit_employees') then return cb({ success = false, message = Lang:t('error.access') }) end
    if not data.note or data.note == '' then return cb({ success = false, message = Lang:t('error.error') }) end

    MySQL.insert.await('INSERT INTO mgmt_notes (org_type, org_name, citizenid, author, note) VALUES (?, ?, ?, ?, ?)',
        { data.orgType, data.orgName, data.citizenid, Player.PlayerData.citizenid, data.note })
    cb({ success = true, message = Lang:t('success.noteAdded') })
end)

QBCore.Functions.CreateCallback('qb-management:server:addWarning', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'edit_employees') then return cb({ success = false, message = Lang:t('error.access') }) end
    if not data.reason or data.reason == '' then return cb({ success = false, message = Lang:t('error.error') }) end

    MySQL.insert.await('INSERT INTO mgmt_warnings (org_type, org_name, citizenid, issued_by, reason) VALUES (?, ?, ?, ?, ?)',
        { data.orgType, data.orgName, data.citizenid, Player.PlayerData.citizenid, data.reason })

    local Target = QBCore.Functions.GetPlayerByCitizenId(data.citizenid)
    if Target then
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('error.warningReceived', { reason = data.reason }), 'error')
    end

    SendDiscordLog(data.orgType, data.orgName, 'Warning Issued', string.format('%s warned %s: %s', GetPlayerName(src), data.citizenid, data.reason), 15105570)
    cb({ success = true, message = Lang:t('success.warningAdded') })
end)

function AwardAchievement(orgType, orgName, citizenid, achievementKey)
    if not Config.Achievements[achievementKey] then return false end
    local inserted = MySQL.insert.await(
        'INSERT IGNORE INTO mgmt_achievements (org_type, org_name, citizenid, achievement) VALUES (?, ?, ?, ?)',
        { orgType, orgName, citizenid, achievementKey })
    if inserted and inserted > 0 then
        local Target = QBCore.Functions.GetPlayerByCitizenId(citizenid)
        if Target then
            TriggerClientEvent('QBCore:Notify', Target.PlayerData.source,
                Lang:t('success.achievementUnlocked', { name = Config.Achievements[achievementKey] }), 'success')
        end
        return true
    end
    return false
end
exports('AwardAchievement', AwardAchievement)

QBCore.Functions.CreateCallback('qb-management:server:awardAchievement', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'edit_employees') then return cb({ success = false, message = Lang:t('error.access') }) end

    local awarded = AwardAchievement(data.orgType, data.orgName, data.citizenid, data.achievement)
    cb({ success = awarded, message = Lang:t(awarded and 'success.achievementAwarded' or 'error.achievementExists') })
end)

-- Auto-award the 100-hours achievement when a payroll run pushes someone over the threshold.
AddEventHandler('mgmt:payrollProcessed', function(orgType, orgName, citizenid)
    local totalSeconds = MySQL.scalar.await(
        'SELECT COALESCE(SUM(seconds_worked), 0) FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND citizenid = ?',
        { orgType, orgName, citizenid })
    if (totalSeconds or 0) >= 100 * 3600 then
        AwardAchievement(orgType, orgName, citizenid, 'hours_100')
    end
end)
