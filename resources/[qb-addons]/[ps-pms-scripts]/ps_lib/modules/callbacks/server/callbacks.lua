local callbacks = {}
local pendingCallbacks = {}

function ps.registerCallback(name, cb)
    callbacks[name] = cb
end

function ps.callback(name, source, ...)
    local cb = nil
    local args = {...}

    if type(args[1]) == 'function' then
        cb = args[1]
        table.remove(args, 1)
    end

    local key = tostring(source) .. ':' .. tostring(name) -- keyed per player so one client cannot resolve another's callback
    pendingCallbacks[key] = {
        callback = cb,
        promise = promise.new()
    }

    TriggerClientEvent('ps_lib:client:triggerClientCallback', source, name, table.unpack(args))

    if cb == nil then
        local result = Citizen.Await(pendingCallbacks[key].promise)
        return result
    end
end

RegisterNetEvent('ps_lib:Server:triggerClientCallback', function(name, ...)
    local key = tostring(source) .. ':' .. tostring(name)
    local pending = pendingCallbacks[key]
    if not pending then
        ps.error('No pending callback found for: ' .. tostring(name))
        return
    end
    pendingCallbacks[key] = nil
    pending.promise:resolve(...)
    if pending.callback then
        pending.callback(...)
    end
end)


RegisterNetEvent('ps_lib:server:triggerCallback', function(name, ...)
    local src = source
    if type(name) ~= 'string' then return end
    if not callbacks[name] then
        ps.error('Server Callback with name ' .. name .. ' does not exist.')
        TriggerClientEvent('ps_lib:client:noCallback', source, name)
        return
    end

    local result = callbacks[name](src, ...)
    TriggerClientEvent('ps_lib:client:triggerCallback', src, name, result)
    
end)

RegisterNetEvent('ps_lib:server:noCallback', function(name)
    local key = tostring(source) .. ':' .. tostring(name)
    ps.error('no Client callback registered for: ' .. tostring(name))
    if not pendingCallbacks[key] then return end
    pendingCallbacks[key].promise:resolve(nil)
    pendingCallbacks[key] = nil
end)

ps.registerCallback('getName', function(source)
    local src = source
    local name = ps.getPlayerName(src)
    return name
end)

-- TODO: Add Timeout function so it won't wait forever

