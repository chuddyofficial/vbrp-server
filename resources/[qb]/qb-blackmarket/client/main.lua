local QBCore = exports['qb-core']:GetCoreObject()
local insideHackZone = false
local jackPed = nil
local jackDespawnTimer = nil

local HackZone = PolyZone:Create(Config.HackZone.points, {
    name = 'qb-blackmarket-hackzone',
    minZ = Config.HackZone.minZ,
    maxZ = Config.HackZone.maxZ,
    debugGrid = Config.Debug,
    gridDivisions = 25
})

CreateThread(function()
    while true do
        local coord = GetEntityCoords(PlayerPedId())
        insideHackZone = HackZone:isPointInside(coord)
        Wait(500)
    end
end)

local function DeleteJackPed()
    if jackPed and DoesEntityExist(jackPed) then
        exports['ox_target']:RemoveTargetEntity(jackPed)
        DeleteEntity(jackPed)
    end
    jackPed = nil
    if jackDespawnTimer then
        jackDespawnTimer = nil
    end
end

local function HandleHackResult(success)
    TriggerEvent('mhacking:hide')
    TriggerServerEvent('qb-blackmarket:server:hackResult', success)
end

RegisterNetEvent('qb-blackmarket:client:attemptHack', function()
    if not insideHackZone then
        QBCore.Functions.Notify('No wifi', 'error', 5000)
        return
    end

    TriggerEvent('mhacking:show')
    TriggerEvent('mhacking:start', math.random(Config.Hacking.minDifficulty, Config.Hacking.maxDifficulty), math.random(Config.Hacking.minRounds, Config.Hacking.maxRounds), HandleHackResult)
    QBCore.Functions.Notify('You just connected to Lester\'s wifi', 'success', 5000)
end)

RegisterNetEvent('qb-blackmarket:Getjacklocation', function()
    DeleteJackPed()

    local model = Config.model
    local coords = Config.Coords[math.random(#Config.Coords)]

    RequestModel(model)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(model) do
        if GetGameTimer() > timeout then
            if Config.Debug then print('[qb-blackmarket] Jack ped model failed to load') end
            return
        end
        Wait(0)
    end

    jackPed = CreatePed(0, model, coords.x, coords.y, coords.z, coords.w, true, false)
    SetEntityAsMissionEntity(jackPed, true, true)
    SetBlockingOfNonTemporaryEvents(jackPed, true)
    SetPedDiesWhenInjured(jackPed, false)
    SetPedCanRagdoll(jackPed, false)
    SetEntityInvincible(jackPed, true)
    SetEntityCanBeDamaged(jackPed, false)
    SetPedCanBeTargetted(jackPed, false)
    SetPedCanBeShotInVehicle(jackPed, false)
    SetEntityMaxHealth(jackPed, 500)
    SetEntityHealth(jackPed, 500)
    SetModelAsNoLongerNeeded(model)

    exports['ox_target']:AddTargetEntity(jackPed, {
        options = {
            {
                type = 'client',
                event = 'qb-blackmarket:client:openCatalogFresh',
                icon = 'fas fa-face-laugh-wink',
                label = 'Crazy Jack',
                canInteract = function(entity)
                    return DoesEntityExist(entity) and GetEntityHealth(entity) > Config.JackMinHealth
                end,
            }
        },
        distance = 1.5,
    })

    SetNewWaypoint(coords.x, coords.y)

    if Config.JackDespawnTime and Config.JackDespawnTime > 0 then
        jackDespawnTimer = GetGameTimer() + (Config.JackDespawnTime * 1000)
        local myTimer = jackDespawnTimer
        CreateThread(function()
            Wait(Config.JackDespawnTime * 1000)
            if jackDespawnTimer == myTimer then
                DeleteJackPed()
            end
        end)
    end
end)

local marketOpen = false

local function CloseMarket()
    if not marketOpen then return end
    marketOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

RegisterNetEvent('qb-blackmarket:client:openCatalogFresh', function()
    TriggerServerEvent('qb-blackmarket:server:requestMenu')
end)

RegisterNetEvent('qb-blackmarket:client:openMenu', function(payload)
    marketOpen = true
    SetNuiFocus(true, true)

    local cash = 0
    local playerData = QBCore.Functions.GetPlayerData()
    if playerData and playerData.money then
        cash = playerData.money.cash or 0
    end

    SendNUIMessage({
        action = 'open',
        header = payload.header,
        imageResource = payload.imageResource,
        imagePath = payload.imagePath,
        items = payload.items,
        cash = cash,
    })
end)

RegisterNetEvent('qb-blackmarket:client:purchaseResult', function(success, message, itemName, newStock, newCash)
    SendNUIMessage({ action = 'purchaseResult', success = success, message = message })
    if success and itemName and newStock ~= nil then
        SendNUIMessage({ action = 'stockUpdate', item = itemName, stock = newStock })
    end
    if newCash ~= nil then
        SendNUIMessage({ action = 'setCash', cash = newCash })
    end
end)

RegisterNUICallback('nuiReady', function(_, cb)
    print('[qb-blackmarket] [client] NUI page confirmed loaded and app.js executed successfully')
    cb('ok')
end)

RegisterNUICallback('close', function(_, cb)
    CloseMarket()
    cb('ok')
end)

RegisterNUICallback('buyItem', function(data, cb)
    if data and data.item then
        TriggerServerEvent('qb-blackmarket:server:buyItem', { item = data.item, quantity = tonumber(data.quantity) or 1 })
    end
    cb('ok')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        DeleteJackPed()
        CloseMarket()
    end
end)
