local QBCore = exports['qb-core']:GetCoreObject()
local pending = nil -- { id, x, y, expires }

local function isOnDutyLeo()
    local d = QBCore.Functions.GetPlayerData()
    return d and d.job and d.job.type == 'leo' and d.job.onduty == true
end

RegisterNetEvent('vbrp-panicvoice:client:alert', function(p)
    if type(p) ~= 'table' or type(p.x) ~= 'number' or type(p.y) ~= 'number' then return end
    local seconds = tonumber(p.seconds) or Config.RespondSeconds
    pending = { id = tonumber(p.id), x = p.x, y = p.y, expires = GetGameTimer() + seconds * 1000 }
    SendNUIMessage({
        action = 'alert',
        audio = type(p.audio) == 'string' and p.audio or nil,
        text = tostring(p.text or ''):sub(1, 200),
        who = tostring(p.who or ''):sub(1, 40),
        street = tostring(p.street or ''):sub(1, 60),
        seconds = seconds,
        key = Config.RespondKey,
        volume = Config.Volume,
        tone = Config.AlertTone,
    })
end)

RegisterCommand('vbrp_panic_respond', function()
    if not pending then return end
    if GetGameTimer() > pending.expires or not isOnDutyLeo() then
        pending = nil
        SendNUIMessage({ action = 'clear' })
        return
    end
    local p = pending
    pending = nil
    SetNewWaypoint(p.x, p.y)
    -- the same thing ps-dispatch does when you answer a call: attach your unit to it
    if p.id and GetResourceState('ps-dispatch') == 'started' then
        TriggerServerEvent('ps-dispatch:server:attach', p.id, QBCore.Functions.GetPlayerData())
    end
    if p.id then TriggerServerEvent('vbrp-panicvoice:server:responding', p.id) end
    SendNUIMessage({ action = 'responded' })
    QBCore.Functions.Notify('Waypoint set to the officer in distress. You are attached to the call.', 'success')
end, false)
RegisterKeyMapping('vbrp_panic_respond', 'Respond to an officer panic alert', 'keyboard', Config.RespondKey)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    pending = nil
    SendNUIMessage({ action = 'clear' })
end)
