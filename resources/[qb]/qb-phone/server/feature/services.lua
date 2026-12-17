local lastServiceMsg = {}
AddEventHandler('playerDropped', function() lastServiceMsg[source] = nil end)

lib.callback.register('z-phone:server:GetServices', function(source)
    local Player = xCore.GetPlayerBySource(source)
    if Player == nil then return false end

    local job = Player.job
    local citizenid = Player.citizenid
    local query = [[
        SELECT 
            zpu.phone_number,
            zpsm.id,
            zpsm.citizenid,
            zpsm.message,
            DATE_FORMAT(zpsm.created_at, '%d/%m/%Y %H:%i') as created_at
        FROM zp_service_messages zpsm 
        JOIN zp_users zpu ON zpu.citizenid = zpsm.citizenid
        WHERE zpsm.service = ? AND zpsm.solved_by_citizenid IS NULL
        ORDER BY id DESC LIMIT 100
    ]]
    local result = MySQL.query.await(query, { job.name })

    if not result then
        return {}
    end

    return result
end)


lib.callback.register('z-phone:server:SendMessageService', function(source, body)
    local Player = xCore.GetPlayerBySource(source)
    if Player == nil then return false end
    -- SECURITY: validate payload + cooldown (was unbounded DB inserts)
    if type(body) ~= 'table' or type(body.message) ~= 'string' or type(body.job) ~= 'string' then return false end
    if #body.message > 500 or #body.job > 40 then return false end
    local now = GetGameTimer()
    if lastServiceMsg[source] and now - lastServiceMsg[source] < 5000 then return false end
    lastServiceMsg[source] = now

    local citizenid = Player.citizenid
    local query = "INSERT INTO zp_service_messages (citizenid, message, service) VALUES (?, ?, ?)"

    local id = MySQL.insert.await(query, {
        citizenid,
        body.message,
        body.job,
    })

    if not id then
        return false
    end
    
    TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
        type = "Notification",
        from = "Services",
        message = "Message sended!"
    })
    return true
end)

lib.callback.register('z-phone:server:SolvedMessageService', function(source, body)
    local Player = xCore.GetPlayerBySource(source)
    if Player == nil then return false end

    if type(body) ~= 'table' then return false end
    local citizenid = Player.citizenid
    -- SECURITY: a player can only resolve messages addressed to THEIR job's service
    MySQL.update.await('UPDATE zp_service_messages SET solved_by_citizenid = ?, solved_reason = ? WHERE id = ? AND service = ?', {
        citizenid,
        tostring(body.reason or ''):sub(1, 200),
        body.id,
        Player.job.name,
    })
    
    TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
        type = "Notification",
        from = "Services",
        message = "Message service solved!"
    })

    return true
end)