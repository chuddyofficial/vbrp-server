QBCore.Functions.CreateCallback('qb-management:server:getSchedule', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({}) end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(starts_at) * 1000 as starts_ms, UNIX_TIMESTAMP(ends_at) * 1000 as ends_ms FROM mgmt_shifts WHERE org_type = ? AND org_name = ? AND ends_at >= DATE_SUB(NOW(), INTERVAL 1 DAY) ORDER BY starts_at ASC',
        { data.orgType, data.orgName })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:createShift', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'scheduling') then return cb({ success = false, message = Lang:t('error.access') }) end

    local startsAt = tonumber(data.startsAt)
    local endsAt = tonumber(data.endsAt)
    if not data.citizenid or not startsAt or not endsAt or endsAt <= startsAt then
        return cb({ success = false, message = Lang:t('error.amount') })
    end

    MySQL.insert.await(
        'INSERT INTO mgmt_shifts (org_type, org_name, citizenid, starts_at, ends_at) VALUES (?, ?, ?, FROM_UNIXTIME(?), FROM_UNIXTIME(?))',
        { data.orgType, data.orgName, data.citizenid, math.floor(startsAt / 1000), math.floor(endsAt / 1000) })

    local Target = QBCore.Functions.GetPlayerByCitizenId(data.citizenid)
    if Target then
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('success.shiftAssigned'), 'primary')
    end

    cb({ success = true, message = Lang:t('success.shiftCreated') })
end)

QBCore.Functions.CreateCallback('qb-management:server:getMyShifts', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({}) end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(starts_at) * 1000 as starts_ms, UNIX_TIMESTAMP(ends_at) * 1000 as ends_ms FROM mgmt_shifts WHERE org_type = ? AND org_name = ? AND citizenid = ? AND ends_at >= NOW() ORDER BY starts_at ASC',
        { data.orgType, data.orgName, Player.PlayerData.citizenid })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:acceptShift', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end

    local result = MySQL.update.await("UPDATE mgmt_shifts SET status = 'accepted' WHERE id = ? AND citizenid = ? AND status = 'scheduled'",
        { tonumber(data.shiftId), Player.PlayerData.citizenid })
    if not result or result == 0 then return cb({ success = false, message = Lang:t('error.error') }) end
    cb({ success = true, message = Lang:t('success.shiftAccepted') })
end)

QBCore.Functions.CreateCallback('qb-management:server:requestShiftSwap', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end

    local shift = MySQL.single.await('SELECT * FROM mgmt_shifts WHERE id = ? AND citizenid = ?', { tonumber(data.shiftId), Player.PlayerData.citizenid })
    if not shift then return cb({ success = false, message = Lang:t('error.error') }) end

    MySQL.update.await("UPDATE mgmt_shifts SET status = 'swap_requested', swap_with = ? WHERE id = ?", { data.swapWithCitizenId, shift.id })

    local Target = QBCore.Functions.GetPlayerByCitizenId(data.swapWithCitizenId)
    if Target then
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('success.shiftSwapRequested'), 'primary')
    end

    cb({ success = true, message = Lang:t('success.shiftSwapSent') })
end)

QBCore.Functions.CreateCallback('qb-management:server:acceptShiftSwap', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end

    local shift = MySQL.single.await("SELECT * FROM mgmt_shifts WHERE id = ? AND swap_with = ? AND status = 'swap_requested'",
        { tonumber(data.shiftId), Player.PlayerData.citizenid })
    if not shift then return cb({ success = false, message = Lang:t('error.error') }) end

    MySQL.update.await("UPDATE mgmt_shifts SET citizenid = ?, status = 'accepted', swap_with = NULL WHERE id = ?", { Player.PlayerData.citizenid, shift.id })
    cb({ success = true, message = Lang:t('success.shiftSwapAccepted') })
end)

-- Leave requests

QBCore.Functions.CreateCallback('qb-management:server:requestLeave', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({ success = false, message = Lang:t('error.access') }) end

    local startsAt = tonumber(data.startsAt)
    local endsAt = tonumber(data.endsAt)
    if not startsAt or not endsAt or endsAt <= startsAt then return cb({ success = false, message = Lang:t('error.amount') }) end

    MySQL.insert.await(
        'INSERT INTO mgmt_leave_requests (org_type, org_name, citizenid, starts_at, ends_at, reason) VALUES (?, ?, ?, FROM_UNIXTIME(?), FROM_UNIXTIME(?), ?)',
        { data.orgType, data.orgName, Player.PlayerData.citizenid, math.floor(startsAt / 1000), math.floor(endsAt / 1000), data.reason })

    cb({ success = true, message = Lang:t('success.leaveRequested') })
end)

QBCore.Functions.CreateCallback('qb-management:server:getLeaveRequests', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({}) end

    if HasPermission(data.orgType, data.orgName, grade, isBoss, 'scheduling') then
        local rows = MySQL.query.await(
            'SELECT *, UNIX_TIMESTAMP(starts_at) * 1000 as starts_ms, UNIX_TIMESTAMP(ends_at) * 1000 as ends_ms FROM mgmt_leave_requests WHERE org_type = ? AND org_name = ? ORDER BY created_at DESC LIMIT 50',
            { data.orgType, data.orgName })
        return cb(rows)
    end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(starts_at) * 1000 as starts_ms, UNIX_TIMESTAMP(ends_at) * 1000 as ends_ms FROM mgmt_leave_requests WHERE org_type = ? AND org_name = ? AND citizenid = ? ORDER BY created_at DESC LIMIT 50',
        { data.orgType, data.orgName, Player.PlayerData.citizenid })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:resolveLeaveRequest', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'scheduling') then return cb({ success = false, message = Lang:t('error.access') }) end

    local status = data.approve and 'approved' or 'denied'
    MySQL.update.await('UPDATE mgmt_leave_requests SET status = ? WHERE id = ? AND org_type = ? AND org_name = ?',
        { status, tonumber(data.requestId), data.orgType, data.orgName })
    cb({ success = true, message = Lang:t('success.leaveResolved') })
end)
