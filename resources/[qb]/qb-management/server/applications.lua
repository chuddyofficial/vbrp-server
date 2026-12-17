if not Config.Applications.enabled then return end

-- Reviewer notes: added to mgmt_applications on start if the table does not have them yet (no manual SQL needed).
CreateThread(function()
    local ok, err = pcall(function()
        local have = MySQL.scalar.await(
            "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'mgmt_applications' AND column_name = 'review_notes'")
        if have == 0 then
            MySQL.query.await("ALTER TABLE `mgmt_applications` ADD COLUMN `review_notes` text DEFAULT NULL, ADD COLUMN `reviewed_by` varchar(100) DEFAULT NULL, ADD COLUMN `reviewed_at` timestamp NULL DEFAULT NULL")
            print('^2[qb-management] added reviewer note columns to mgmt_applications^0')
        end
    end)
    if not ok then print(('^1[qb-management] could not check mgmt_applications for reviewer notes: %s^0'):format(tostring(err))) end
end)

local function cleanNotes(value)
    if type(value) ~= 'string' then return nil end
    value = value:gsub('%c', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if value == '' then return nil end
    return value:sub(1, 500)
end

QBCore.Functions.CreateCallback('qb-management:server:submitApplication', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end

    if not data.orgName or not data.orgType then return cb({ success = false, message = Lang:t('error.error') }) end
    -- Shared accounts are invite-only (see shared_accounts.lua); "applying" to join one isn't a thing.
    if data.orgType == 'shared' then return cb({ success = false, message = Lang:t('error.error') }) end
    local business = GetBusiness(data.orgType, data.orgName)
    if not business then return cb({ success = false, message = Lang:t('error.error') }) end

    local existing = MySQL.scalar.await(
        "SELECT id FROM mgmt_applications WHERE org_type = ? AND org_name = ? AND citizenid = ? AND status = 'pending'",
        { data.orgType, data.orgName, Player.PlayerData.citizenid })
    if existing then return cb({ success = false, message = Lang:t('error.applicationExists') }) end

    local name = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname
    MySQL.insert.await(
        'INSERT INTO mgmt_applications (org_type, org_name, citizenid, applicant_name, age, experience, availability, answers) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { data.orgType, data.orgName, Player.PlayerData.citizenid, name, tonumber(data.age), data.experience, data.availability, json.encode(data.answers or {}) })

    LogActivity(data.orgType, data.orgName, string.format('%s applied', name))
    SendDiscordLog(data.orgType, data.orgName, 'New Application', string.format('%s submitted an application', name), 3447003)
    cb({ success = true, message = Lang:t('success.applicationSubmitted') })
end)

QBCore.Functions.CreateCallback('qb-management:server:getApplications', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'applications') then return cb({}) end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(created_at) * 1000 as created_ms FROM mgmt_applications WHERE org_type = ? AND org_name = ? ORDER BY created_at DESC LIMIT 100',
        { data.orgType, data.orgName })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:resolveApplication', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    if data.orgType == 'shared' then return cb({ success = false, message = Lang:t('error.access') }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'applications') then return cb({ success = false, message = Lang:t('error.access') }) end

    local status = data.status -- 'interview', 'accepted', 'denied'
    if not (status == 'interview' or status == 'accepted' or status == 'denied') then
        return cb({ success = false, message = Lang:t('error.error') })
    end

    local application = MySQL.single.await('SELECT * FROM mgmt_applications WHERE id = ? AND org_type = ? AND org_name = ?',
        { tonumber(data.applicationId), data.orgType, data.orgName })
    if not application then return cb({ success = false, message = Lang:t('error.error') }) end
    -- a decided application stays decided (resolving it again would hire or notify the applicant twice)
    if application.status == 'accepted' or application.status == 'denied' then
        return cb({ success = false, message = Lang:t('error.error') })
    end

    local notes = cleanNotes(data.notes)
    local reviewer = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname
    if notes then
        MySQL.update.await('UPDATE mgmt_applications SET status = ?, resolved_at = NOW(), review_notes = ?, reviewed_by = ?, reviewed_at = NOW() WHERE id = ?',
            { status, notes, reviewer, application.id })
    else
        MySQL.update.await('UPDATE mgmt_applications SET status = ?, resolved_at = NOW(), reviewed_by = ?, reviewed_at = NOW() WHERE id = ?',
            { status, reviewer, application.id })
    end

    local Target = QBCore.Functions.GetPlayerByCitizenId(application.citizenid)
    local noteSuffix = notes and (' Note: ' .. notes:sub(1, 150)) or ''

    if status == 'accepted' then
        if Target then
            if data.orgType == 'job' then
                Target.Functions.SetJob(data.orgName, 0)
            else
                Target.Functions.SetGang(data.orgName, 0)
            end
            TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('success.applicationAccepted') .. noteSuffix, 'success')
        end
        LogActivity(data.orgType, data.orgName, string.format('%s hired via application', application.applicant_name))
    elseif status == 'denied' and Target then
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('error.applicationDenied') .. noteSuffix, 'error')
    end

    cb({ success = true, message = Lang:t('success.applicationResolved') })
end)

-- Add or change the reviewer note without deciding the application (managers with the applications permission).
QBCore.Functions.CreateCallback('qb-management:server:setApplicationNotes', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player or type(data) ~= 'table' then return cb({ success = false }) end
    if data.orgType == 'shared' then return cb({ success = false, message = Lang:t('error.access') }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'applications') then
        return cb({ success = false, message = Lang:t('error.access') })
    end
    local notes = cleanNotes(data.notes)
    local reviewer = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname
    local changed = MySQL.update.await('UPDATE mgmt_applications SET review_notes = ?, reviewed_by = ?, reviewed_at = NOW() WHERE id = ? AND org_type = ? AND org_name = ?',
        { notes, reviewer, tonumber(data.applicationId), data.orgType, data.orgName })
    if not changed or changed < 1 then return cb({ success = false, message = Lang:t('error.error') }) end
    cb({ success = true, message = 'Note saved.' })
end)
