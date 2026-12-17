-- vbrp-progression client: opens/closes the /progress NUI. No gameplay logic lives here.
local QBCore = exports['qb-core']:GetCoreObject()
local isOpen = false

local function closeUi()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'close' })
end

RegisterNetEvent('vbrp-prog:client:open', function(tab, state)
    if type(state) ~= 'table' then return end
    isOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ type = 'open', tab = tab or 'overview', state = state })
end)

RegisterNUICallback('close', function(_, done) closeUi(); done('ok') end)

local function ask(name, ...)
    local p = promise.new()
    QBCore.Functions.TriggerCallback(name, function(res) p:resolve(res) end, ...)
    return Citizen.Await(p)
end

RegisterNUICallback('refresh', function(_, done) done(ask('vbrp-prog:cb:state')) end)
RegisterNUICallback('claimLevel', function(d, done)
    if type(d.track) ~= 'string' or type(d.level) ~= 'number' then return done({ ok = false, error = 'Invalid request.' }) end
    done(ask('vbrp-prog:cb:claimLevel', d.track, d.level))
end)
RegisterNUICallback('claimAll', function(_, done) done(ask('vbrp-prog:cb:claimAll')) end)
RegisterNUICallback('setTitle', function(d, done)
    done(ask('vbrp-prog:cb:setTitle', type(d.title) == 'string' and d.title or nil))
end)
RegisterNUICallback('claimPerk', function(d, done)
    if type(d.id) ~= 'number' then return done({ ok = false, error = 'Invalid request.' }) end
    done(ask('vbrp-prog:cb:claimPerk', d.id))
end)
RegisterNUICallback('redeem', function(d, done)
    if type(d.code) ~= 'string' then return done({ ok = false, error = 'Invalid code.' }) end
    done(ask('vbrp-prog:cb:redeem', d.code))
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end
end)

-- never leave the player stuck with a cursor if they die / get dropped to the character screen
RegisterNetEvent('QBCore:Client:OnPlayerUnload', closeUi)