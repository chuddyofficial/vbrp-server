while GetResourceState('qb-core') ~= 'started' do Wait(0) end
QBCore = exports['qb-core']:GetCoreObject()
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject() end

local calls = {}
local callCount = 0

-- Functions
exports('GetDispatchCalls', function()
    return calls
end)

---Delivers a dispatch alert either to every client (default/legacy behaviour, or when the
---alert's codeName is radio-range exempt) or only to on-duty leo/ems players within
---Config.RadioRange of the incident coords (when Config.UseRadioRange is enabled).
---@param data table -- The dispatch call payload (already stamped with id/time/units/responses)
local function deliverAlert(data)
    if not Config.UseRadioRange or Config.RadioRangeExemptCodeNames[data.codeName] or not data.coords then
        TriggerClientEvent('ps-dispatch:client:notify', -1, data)
        return
    end

    local incidentCoords = vector3(data.coords.x, data.coords.y, data.coords.z)
    local players = QBCore.Functions.GetQBPlayers()

    for _, player in pairs(players) do
        local src = player.PlayerData.source
        local jobType = player.PlayerData.job.type
        if src and (jobType == 'leo' or jobType == 'ems') and player.PlayerData.job.onduty then
            local ped = GetPlayerPed(src)
            if ped and ped ~= 0 then
                local playerCoords = GetEntityCoords(ped)
                if #(playerCoords - incidentCoords) <= Config.RadioRange then
                    TriggerClientEvent('ps-dispatch:client:notify', src, data)
                end
            end
        end
    end
end

-- Events
local notifyWindow = {} -- [src] = { windowStart, count }
AddEventHandler('playerDropped', function() notifyWindow[source] = nil end)

-- SECURITY: payload/caller check for events a client can fire (source is empty/nil when triggered server-side)
local function isClientSrc(src)
    return src ~= nil and src ~= '' and tonumber(src) ~= nil and tonumber(src) > 0
end

local function validUnit(src, player)
    if type(player) ~= 'table' or type(player.citizenid) ~= 'string' then return false end
    if isClientSrc(src) then
        local P = QBCore.Functions.GetPlayer(tonumber(src))
        if not P or P.PlayerData.citizenid ~= player.citizenid then return false end
    end
    return true
end

RegisterServerEvent('ps-dispatch:server:notify', function(data)
    if type(data) ~= 'table' then return end
    local src = source
    if isClientSrc(src) then
        local now = GetGameTimer()
        local w = notifyWindow[src]
        if not w or now - w[1] > 10000 then w = { now, 0 } notifyWindow[src] = w end
        w[2] = w[2] + 1
        if w[2] > 15 then return end
    end
    callCount = callCount + 1
    data.id = callCount
    data.time = os.time() * 1000
    data.units = {}
    data.responses = {}
    data.resolved = false

    if #calls > 0 then
        if calls[#calls] == data then
            return
        end
    end

    if #calls >= Config.MaxCallList then
        table.remove(calls, 1)
    end

    calls[#calls + 1] = data

    deliverAlert(data)
end)

RegisterServerEvent('ps-dispatch:server:resolve', function(id)
    for i = 1, #calls do
        if calls[i]['id'] == id then
            calls[i]['resolved'] = true
            TriggerClientEvent('ps-dispatch:client:removeCallBlip', -1, id)
            TriggerClientEvent('ps-dispatch:client:callResolved', -1, id)
            return
        end
    end
end)

-- ps-mdt integration: ps-mdt's "Send Call Response" action does a same-server
-- TriggerEvent('dispatch:sendCallResponse', src, callid, message, time, callback) expecting a
-- boolean success callback. This was previously unhandled here, so responses were silently
-- dropped, the callback never fired, and ps-mdt's getCallResponses callback always returned
-- empty (calls[callid]['responses'] never got written to).
AddEventHandler('dispatch:sendCallResponse', function(src, callid, message, time, cb)
    local player = QBCore.Functions.GetPlayer(src)
    if not player then
        if cb then cb(false) end
        return
    end

    for i = 1, #calls do
        if calls[i]['id'] == callid then
            calls[i]['responses'][#calls[i]['responses'] + 1] = {
                citizenid = player.PlayerData.citizenid,
                name = player.PlayerData.charinfo.firstname .. ' ' .. player.PlayerData.charinfo.lastname,
                callsign = player.PlayerData.metadata['callsign'],
                message = message,
                time = time or (os.time() * 1000),
            }
            if cb then cb(true) end
            return
        end
    end

    if cb then cb(false) end
end)

RegisterServerEvent('ps-dispatch:server:attach', function(id, player)
    if not validUnit(source, player) then return end
    for i=1, #calls do
        if calls[i]['id'] == id then
            for j = 1, #calls[i]['units'] do
                if calls[i]['units'][j]['citizenid'] == player.citizenid then
                    return
                end
            end
            calls[i]['units'][#calls[i]['units'] + 1] = player
            return
        end
    end
end)

RegisterServerEvent('ps-dispatch:server:detach', function(id, player)
    if not validUnit(source, player) then return end
    for i = #calls, 1, -1 do
        if calls[i]['id'] == id then
            if calls[i]['units'] and (#calls[i]['units'] or 0) > 0 then
                for j = #calls[i]['units'], 1, -1 do
                    if calls[i]['units'][j]['citizenid'] == player.citizenid then
                        table.remove(calls[i]['units'], j)
                    end
                end
            end
            return
        end
    end
end)

-- Callbacks
lib.callback.register('ps-dispatch:callback:getLatestDispatch', function(source)
    return calls[#calls]
end)

lib.callback.register('ps-dispatch:callback:getCalls', function(source)
    return calls
end)

-- Commands
lib.addCommand('dispatch', {
    help = locale('open_dispatch')
}, function(source, raw)
    TriggerClientEvent("ps-dispatch:client:openMenu", source, calls)
end)

lib.addCommand('911', {
    help = 'Send a message to 911',
    params = { { name = 'message', type = 'string', help = '911 Message' }},
}, function(source, args, raw)
    local fullMessage = raw:sub(5)
    TriggerClientEvent('ps-dispatch:client:sendEmergencyMsg', source, fullMessage, "911", false)
end)
lib.addCommand('911a', {
    help = 'Send an anonymous message to 911',
    params = { { name = 'message', type = 'string', help = '911 Message' }},
}, function(source, args, raw)
    local fullMessage = raw:sub(5)
    TriggerClientEvent('ps-dispatch:client:sendEmergencyMsg', source, fullMessage, "911", true)
end)

lib.addCommand('311', {
    help = 'Send a message to 311',
    params = { { name = 'message', type = 'string', help = '311 Message' }},
}, function(source, args, raw)
    local fullMessage = raw:sub(5)
    TriggerClientEvent('ps-dispatch:client:sendEmergencyMsg', source, fullMessage, "311", false)
end)

lib.addCommand('311a', {
    help = 'Send an anonymous message to 311',
    params = { { name = 'message', type = 'string', help = '311 Message' }},
}, function(source, args, raw)
    local fullMessage = raw:sub(5)
    TriggerClientEvent('ps-dispatch:client:sendEmergencyMsg', source, fullMessage, "311", true)
end)

