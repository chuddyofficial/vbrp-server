local QBCore = exports['qb-core']:GetCoreObject()

local zones = {}     -- [stationId] = target zone name
local uiOpen = false
local blip

------------------------------------------------------------
-- Station zones
------------------------------------------------------------

local function removeZones()
    for _, name in pairs(zones) do
        pcall(function() exports['ox_target']:RemoveZone(name) end)
    end
    zones = {}
end

local function createZone(station)
    local def = Config.StationTypes[station.type]
    if not def then return end

    local name = 'vbrp_casino_' .. station.id
    local c = station.coords

    exports['ox_target']:AddBoxZone(name, vector3(c.x, c.y, c.z), 1.4, 1.4, {
        name = name,
        heading = c.w,
        debugPoly = false,
        minZ = c.z - 1.0,
        maxZ = c.z + 1.5,
    }, {
        options = {
            {
                icon = def.icon,
                label = def.target,
                action = function()
                    if not uiOpen then TriggerServerEvent('vbrp-casino:server:open', station.id) end
                end,
            },
        },
        distance = 2.0,
    })

    zones[station.id] = name
end

local function applyStations(list)
    removeZones()
    for _, station in ipairs(list or {}) do createZone(station) end
end

RegisterNetEvent('vbrp-casino:client:sync', applyStations)

local function requestStations()
    QBCore.Functions.TriggerCallback('vbrp-casino:server:getStations', applyStations)
end

AddEventHandler('QBCore:Client:OnPlayerLoaded', requestStations)

------------------------------------------------------------
-- NUI
------------------------------------------------------------

local function closeUi()
    if not uiOpen then return end
    uiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    TriggerServerEvent('vbrp-casino:server:close')
end

RegisterNetEvent('vbrp-casino:client:open', function(data)
    if uiOpen then return end
    uiOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', data = data })
end)

RegisterNUICallback('close', function(_, cb)
    closeUi()
    cb('ok')
end)

-- Each NUI action goes to its own server callback; the server decides everything and the page only displays the result.
RegisterNUICallback('buyChips', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-casino:server:buyChips', function(result)
        cb(result or { success = false, message = 'No response from the casino.' })
    end, data.amount, data.account)
end)

RegisterNUICallback('sellChips', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-casino:server:sellChips', function(result)
        cb(result or { success = false, message = 'No response from the casino.' })
    end, data.amount)
end)

RegisterNUICallback('spin', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-casino:server:spin', function(result)
        cb(result or { success = false, message = 'No response from the casino.' })
    end, data.bet)
end)

RegisterNUICallback('blackjackDeal', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-casino:server:blackjackDeal', function(result)
        cb(result or { success = false, message = 'No response from the casino.' })
    end, data.bet)
end)

RegisterNUICallback('blackjackAction', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-casino:server:blackjackAction', function(result)
        cb(result or { success = false, message = 'No response from the casino.' })
    end, data.action)
end)

RegisterNUICallback('rouletteSpin', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-casino:server:rouletteSpin', function(result)
        cb(result or { success = false, message = 'No response from the casino.' })
    end, data.bets)
end)

-- the player walked away or died with the UI open
CreateThread(function()
    while true do
        Wait(1000)
        if uiOpen and (IsEntityDead(PlayerPedId()) or IsPedRagdoll(PlayerPedId())) then closeUi() end
    end
end)

------------------------------------------------------------
-- Blip and lifecycle
------------------------------------------------------------

local function createBlip()
    if not Config.Blip.enabled then return end
    local c = Config.Blip.coords
    blip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(blip, Config.Blip.sprite)
    SetBlipColour(blip, Config.Blip.colour)
    SetBlipScale(blip, Config.Blip.scale)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Config.Blip.label)
    EndTextCommandSetBlipName(blip)
end

CreateThread(createBlip)

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    local playerData = QBCore.Functions.GetPlayerData()
    if playerData and playerData.citizenid then requestStations() end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    removeZones()
    if blip then RemoveBlip(blip) end
    if uiOpen then SetNuiFocus(false, false) end
end)
