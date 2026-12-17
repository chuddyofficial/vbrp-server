-- vbrp-gangadmin client: opens the NUI and relays intent. The server re-checks access on every call.
local QBCore = exports['qb-core']:GetCoreObject()
local isOpen = false

local function trigger(name, ...)
    local p = promise.new()
    QBCore.Functions.TriggerCallback(name, function(res) p:resolve(res) end, ...)
    return Citizen.Await(p)
end

local function setOpen(state)
    isOpen = state
    SetNuiFocus(state, state)
    if not state then SendNUIMessage({ type = 'close' }) end
end

RegisterCommand(Config.Command, function()
    if isOpen then return end
    local res = trigger('vbrp-gangadmin:cb:open')
    if type(res) ~= 'table' or not res.ok then
        TriggerEvent('vbrp:client:toast', 'error', 'Gang admin', 'You do not have access.', 4000)
        return
    end
    setOpen(true)
    SendNUIMessage({ type = 'open', data = res })
end, false)

RegisterNUICallback('close', function(_, cb)
    setOpen(false)
    cb({})
end)

RegisterNUICallback('call', function(data, cb)
    if not isOpen or type(data) ~= 'table' or type(data.action) ~= 'string' then return cb({ ok = false, error = 'bad_request' }) end
    cb(trigger('vbrp-gangadmin:cb:call', data.action, type(data.payload) == 'table' and data.payload or {}) or { ok = false, error = 'no_response' })
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end
end)

CreateThread(function()
    while true do
        Wait(isOpen and 500 or 3000)
        if isOpen and IsEntityDead(PlayerPedId()) then setOpen(false) end
    end
end)
