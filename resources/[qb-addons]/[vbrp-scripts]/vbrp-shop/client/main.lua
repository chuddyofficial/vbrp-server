-- vbrp-shop client: opens the NUI and relays intent to the server. No prices, no grants, nothing authoritative here.
local QBCore = exports['qb-core']:GetCoreObject()
local isOpen = false
local lastCall = 0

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

local function openShop()
    if isOpen then return end
    local ped = PlayerPedId()
    if IsPauseMenuActive() or IsEntityDead(ped) then return end
    local catalog = trigger('vbrp-shop:cb:catalog')
    if not catalog then return end
    if not catalog.enabled then
        local msg = catalog.error == 'disabled' and 'The shop is currently closed.' or 'The shop is not available right now. Try again shortly.'
        TriggerEvent('vbrp:client:toast', 'info', 'VBRP Shop', msg, 4000)
        return
    end
    setOpen(true)
    SendNUIMessage({ type = 'open', data = catalog })
end

RegisterCommand(Config.Command, openShop, false)
if Config.Keybind then
    RegisterCommand('vbrp_shop_open', openShop, false)
    RegisterKeyMapping('vbrp_shop_open', 'Open the VBRP Shop', 'keyboard', Config.Keybind)
end

-- light client-side throttle (the server rate limits for real)
local function throttle(ms)
    local now = GetGameTimer()
    if now - lastCall < ms then return false end
    lastCall = now
    return true
end

RegisterNUICallback('close', function(_, cb)
    setOpen(false)
    cb({})
end)

RegisterNUICallback('catalog', function(_, cb)
    if not isOpen or not throttle(400) then return cb({}) end
    cb(trigger('vbrp-shop:cb:catalog') or {})
end)

RegisterNUICallback('history', function(_, cb)
    if not isOpen then return cb({}) end
    cb(trigger('vbrp-shop:cb:history') or {})
end)

RegisterNUICallback('redeem', function(data, cb)
    if not isOpen then return cb({ ok = false }) end
    cb(trigger('vbrp-shop:cb:redeem', type(data) == 'table' and data.code or nil) or { ok = false, message = 'No response.' })
end)

-- Only intent leaves the client: product id, quantity, currency. Whatever else the page sent is dropped.
RegisterNUICallback('buy', function(data, cb)
    if not isOpen or type(data) ~= 'table' then return cb({ ok = false, error = 'bad_request', message = 'Invalid request.' }) end
    cb(trigger('vbrp-shop:cb:buy', { id = data.id, qty = data.qty, currency = data.currency, usePerk = data.usePerk }) or { ok = false, message = 'No response from the server.' })
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end
end)

-- never leave the player stuck with a cursor if they die / get cuffed
CreateThread(function()
    while true do
        Wait(isOpen and 500 or 2000)
        if isOpen and IsEntityDead(PlayerPedId()) then setOpen(false) end
    end
end)
