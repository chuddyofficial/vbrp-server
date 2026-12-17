if not Config.TimeClock.enabled then return end

local function getOpenShift(orgType, orgName, citizenid)
    return MySQL.single.await(
        'SELECT * FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND citizenid = ? AND clock_out IS NULL',
        { orgType, orgName, citizenid })
end

QBCore.Functions.CreateCallback('qb-management:server:clockIn', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local citizenid = Player.PlayerData.citizenid

    local grade = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({ success = false, message = Lang:t('error.access') }) end

    if getOpenShift(data.orgType, data.orgName, citizenid) then
        return cb({ success = false, message = Lang:t('error.alreadyClockedIn') })
    end

    MySQL.insert.await('INSERT INTO mgmt_timeclock (org_type, org_name, citizenid) VALUES (?, ?, ?)', { data.orgType, data.orgName, citizenid })
    cb({ success = true, message = Lang:t('success.clockedIn') })
end)

QBCore.Functions.CreateCallback('qb-management:server:clockOut', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local citizenid = Player.PlayerData.citizenid

    local shift = getOpenShift(data.orgType, data.orgName, citizenid)
    if not shift then return cb({ success = false, message = Lang:t('error.notClockedIn') }) end

    local secondsWorked = os.time() - MySQL.scalar.await('SELECT UNIX_TIMESTAMP(clock_in) FROM mgmt_timeclock WHERE id = ?', { shift.id })
    MySQL.update.await('UPDATE mgmt_timeclock SET clock_out = NOW(), seconds_worked = ? WHERE id = ?', { secondsWorked, shift.id })

    cb({ success = true, message = Lang:t('success.clockedOut'), secondsWorked = secondsWorked })
end)

QBCore.Functions.CreateCallback('qb-management:server:getTimeclockStatus', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb(nil) end
    local shift = getOpenShift(data.orgType, data.orgName, Player.PlayerData.citizenid)
    cb(shift)
end)

QBCore.Functions.CreateCallback('qb-management:server:getEmployeeHours', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb(nil) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb(nil) end
    -- An omitted citizenid means "my own hours" (what the UI sends); only other people's hours need view_reports.
    local requestedCid = data.citizenid or Player.PlayerData.citizenid
    if not HasPermission(data.orgType, data.orgName, grade, isBoss, 'view_reports') and requestedCid ~= Player.PlayerData.citizenid then
        return cb(nil)
    end

    local citizenid = data.citizenid or Player.PlayerData.citizenid
    local today = MySQL.scalar.await(
        'SELECT COALESCE(SUM(seconds_worked), 0) FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND citizenid = ? AND DATE(clock_in) = CURDATE()',
        { data.orgType, data.orgName, citizenid })
    local total = MySQL.scalar.await(
        'SELECT COALESCE(SUM(seconds_worked), 0) FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND citizenid = ?',
        { data.orgType, data.orgName, citizenid })
    local lastShift = MySQL.single.await(
        'SELECT clock_in, clock_out FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND citizenid = ? ORDER BY clock_in DESC LIMIT 1',
        { data.orgType, data.orgName, citizenid })

    cb({ secondsToday = today, secondsTotal = total, lastShift = lastShift })
end)

QBCore.Functions.CreateCallback('qb-management:server:getAttendanceReport', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'view_reports') then return cb({}) end

    local forgotToClockOut = MySQL.query.await(
        'SELECT citizenid, clock_in FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND clock_out IS NULL AND clock_in < DATE_SUB(NOW(), INTERVAL ? HOUR)',
        { data.orgType, data.orgName, Config.TimeClock.autoClockOutHours })

    local longestShift = MySQL.single.await(
        'SELECT citizenid, seconds_worked FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? ORDER BY seconds_worked DESC LIMIT 1',
        { data.orgType, data.orgName })

    cb({ forgotToClockOut = forgotToClockOut, longestShift = longestShift })
end)

-- Safety net: force clock-out anyone who left a shift open too long (crash, disconnect without cleanup).
CreateThread(function()
    while true do
        Wait(15 * 60 * 1000)
        local stale = MySQL.query.await(
            'SELECT id, UNIX_TIMESTAMP(clock_in) as clock_in_ts FROM mgmt_timeclock WHERE clock_out IS NULL AND clock_in < DATE_SUB(NOW(), INTERVAL ? HOUR)',
            { Config.TimeClock.autoClockOutHours })
        for _, shift in ipairs(stale) do
            local secondsWorked = os.time() - shift.clock_in_ts
            MySQL.update('UPDATE mgmt_timeclock SET clock_out = NOW(), seconds_worked = ? WHERE id = ?', { secondsWorked, shift.id })
        end
    end
end)

-- Auto clock-out on disconnect so hours don't run forever if a player just quits.
AddEventHandler('playerDropped', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    local citizenid = Player.PlayerData.citizenid

    local openShifts = MySQL.query.await('SELECT id, UNIX_TIMESTAMP(clock_in) as clock_in_ts FROM mgmt_timeclock WHERE citizenid = ? AND clock_out IS NULL', { citizenid })
    for _, shift in ipairs(openShifts) do
        local secondsWorked = os.time() - shift.clock_in_ts
        MySQL.update('UPDATE mgmt_timeclock SET clock_out = NOW(), seconds_worked = ? WHERE id = ?', { secondsWorked, shift.id })
    end
end)
