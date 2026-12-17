local QBCore = exports['qb-core']:GetCoreObject()

local dealerPed, dealerBlip
local uiOpen = false
local cam, previewVeh
local previewHeading = 0.0
local previewToken = 0   -- bumped on every preview request so a slow model load cannot replace a newer selection
local testing = false

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function loadVehicleModel(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return nil end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then return nil end
        Wait(10)
    end
    return hash
end

local function waitForNetVehicle(netId)
    local timeout = GetGameTimer() + 8000
    while GetGameTimer() < timeout do
        if NetworkDoesNetworkIdExist(netId) then
            local veh = NetworkGetEntityFromNetworkId(netId)
            if veh ~= 0 and DoesEntityExist(veh) then return veh end
        end
        Wait(50)
    end
    return nil
end

local function requestControl(entity)
    local timeout = GetGameTimer() + 2000
    while not NetworkHasControlOfEntity(entity) and GetGameTimer() < timeout do
        NetworkRequestControlOfEntity(entity)
        Wait(50)
    end
end

local function setFuel(veh)
    pcall(function() exports[Config.Delivery.fuelResource]:SetFuel(veh, 100.0) end)
end

local function percent(value, reference)
    return math.max(0, math.min(100, math.floor(value / reference * 100)))
end

------------------------------------------------------------
-- Showroom preview
------------------------------------------------------------

local function removePreview()
    previewToken = previewToken + 1
    if previewVeh and DoesEntityExist(previewVeh) then DeleteEntity(previewVeh) end
    previewVeh = nil
end

local function showPreview(model, color)
    removePreview()
    local token = previewToken

    local hash = loadVehicleModel(model)
    if not hash or token ~= previewToken or not uiOpen then return nil end

    local spot = Config.Showroom.spot
    local veh = CreateVehicle(hash, spot.x, spot.y, spot.z, previewHeading, false, false)
    SetVehicleOnGroundProperly(veh)
    FreezeEntityPosition(veh, true)
    SetEntityInvincible(veh, true)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleNumberPlateText(veh, 'VBRP')
    if color then SetVehicleColours(veh, color, color) end
    previewVeh = veh

    local refs = Config.StatRefs
    local topSpeed = GetVehicleModelEstimatedMaxSpeed(hash)
    local stats = {
        topSpeedMph = math.floor(topSpeed * 2.23694),
        speed = percent(topSpeed, refs.speed),
        acceleration = percent(GetVehicleModelAcceleration(hash), refs.acceleration),
        braking = percent(GetVehicleModelMaxBraking(hash), refs.braking),
        traction = percent(GetVehicleModelMaxTraction(hash), refs.traction),
        seats = GetVehicleModelNumberOfSeats(hash),
    }
    SetModelAsNoLongerNeeded(hash)
    return stats
end

local function startCamera()
    local spot = Config.Showroom.spot
    local heading = math.rad(spot.w)
    local forwardX, forwardY = -math.sin(heading), math.cos(heading)
    local rightX, rightY = math.cos(heading), math.sin(heading)
    local distance, side = Config.Showroom.cameraDistance, Config.Showroom.cameraSide

    cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA',
        spot.x + forwardX * distance + rightX * side,
        spot.y + forwardY * distance + rightY * side,
        spot.z + Config.Showroom.cameraHeight, 0.0, 0.0, 0.0, 45.0, false, 0)
    PointCamAtCoord(cam, spot.x, spot.y, spot.z + 0.6)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 800, true, false)
end

local function stopCamera()
    if cam then
        RenderScriptCams(false, true, 600, true, false)
        DestroyCam(cam, false)
        cam = nil
    end
end

local function closeShop()
    if not uiOpen then return end
    uiOpen = false
    removePreview()
    stopCamera()
    FreezeEntityPosition(PlayerPedId(), false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openShop()
    if uiOpen or testing then return end

    QBCore.Functions.TriggerCallback('vbrp-dealership:server:getCatalog', function(data)
        if not data then
            QBCore.Functions.Notify('The dealership is not available right now.', 'error')
            return
        end
        uiOpen = true
        previewHeading = Config.Showroom.spot.w
        startCamera()
        FreezeEntityPosition(PlayerPedId(), true)
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', data = data })
    end)
end

------------------------------------------------------------
-- NUI callbacks
------------------------------------------------------------

RegisterNUICallback('close', function(_, cb)
    closeShop()
    cb('ok')
end)

RegisterNUICallback('preview', function(data, cb)
    if not uiOpen or type(data) ~= 'table' then return cb({}) end
    if Config.Showroom.previewTypes[data.type] then
        cb({ stats = showPreview(data.model, tonumber(data.color)) })
    else
        removePreview()
        cb({})
    end
end)

RegisterNUICallback('rotate', function(data, cb)
    if previewVeh and DoesEntityExist(previewVeh) then
        previewHeading = (previewHeading + (tonumber(data.delta) or 0.0)) % 360.0
        SetEntityHeading(previewVeh, previewHeading)
    end
    cb('ok')
end)

RegisterNUICallback('color', function(data, cb)
    local color = tonumber(data.color)
    if previewVeh and DoesEntityExist(previewVeh) and color then SetVehicleColours(previewVeh, color, color) end
    cb('ok')
end)

RegisterNUICallback('quote', function(data, cb)
    cb(Finance.Quote(tonumber(data.price), tonumber(data.term), tonumber(data.down)) or {})
end)

RegisterNUICallback('purchase', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-dealership:server:purchase', function(result)
        cb(result or { success = false, message = 'No response from the server.' })
        if result and result.success then
            closeShop()
            -- the UI is gone by now, so confirm through the normal notification
            QBCore.Functions.Notify(result.message, 'success', 7000)
        end
    end, {
        model = data.model,
        method = data.method,
        account = data.account,
        term = data.term,
        down = data.down,
        color = data.color,
    })
end)

RegisterNUICallback('refreshMoney', function(_, cb)
    local money = QBCore.Functions.GetPlayerData().money or {}
    cb({ cash = money.cash or 0, bank = money.bank or 0 })
end)

RegisterNUICallback('getLoans', function(_, cb)
    QBCore.Functions.TriggerCallback('vbrp-dealership:server:getLoans', function(loans)
        cb(loans or {})
    end)
end)

RegisterNUICallback('payOff', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-dealership:server:payOff', function(result)
        cb(result or { success = false, message = 'No response from the server.' })
    end, data.plate)
end)

------------------------------------------------------------
-- Delivery
------------------------------------------------------------

local deliveryBlip

local function clearDeliveryBlip()
    if deliveryBlip then
        RemoveBlip(deliveryBlip)
        deliveryBlip = nil
    end
end

--- Marks the delivered car on the map until the buyer gets in, or the configured time runs out.
local function markDelivery(coords, veh)
    local cfg = Config.Delivery.blip
    if not cfg or not cfg.enabled or not coords then return end
    clearDeliveryBlip()

    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    deliveryBlip = blip
    SetBlipSprite(blip, cfg.sprite)
    SetBlipColour(blip, cfg.colour)
    SetBlipScale(blip, cfg.scale)
    SetBlipRoute(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(cfg.label)
    EndTextCommandSetBlipName(blip)

    CreateThread(function()
        local untilTime = GetGameTimer() + (cfg.seconds or 120) * 1000
        while deliveryBlip == blip and GetGameTimer() < untilTime do
            Wait(500)
            if veh and DoesEntityExist(veh) and GetVehiclePedIsIn(PlayerPedId(), false) == veh then break end
        end
        if deliveryBlip == blip then clearDeliveryBlip() end
    end)
end

RegisterNetEvent('vbrp-dealership:client:delivered', function(netId, plate, color, coords)
    local veh = waitForNetVehicle(netId)
    if not veh then
        -- the car exists on the server but has not streamed in yet: still point the buyer at it
        markDelivery(coords, nil)
        QBCore.Functions.Notify('Your vehicle is waiting at the delivery spot, marked on your map.', 'primary', 7000)
        return
    end

    requestControl(veh)
    SetVehicleNumberPlateText(veh, plate)
    if color then SetVehicleColours(veh, color, color) end
    setFuel(veh)
    TriggerEvent('vehiclekeys:client:SetOwner', plate)
    SetVehicleEngineOn(veh, true, true, false)

    FreezeEntityPosition(PlayerPedId(), false)
    -- the buyer is seated straight away when they are close enough; otherwise they follow the blip to it
    local playerPos = GetEntityCoords(PlayerPedId())
    if #(playerPos - GetEntityCoords(veh)) <= (Config.Delivery.warpDistance or 45.0) then
        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    else
        markDelivery(coords, veh)
    end
end)

------------------------------------------------------------
-- Test drive
------------------------------------------------------------

local function finishTestDrive()
    if not testing then return end
    testing = false
    -- move the player out first, then the server removes the vehicle
    SetEntityCoords(PlayerPedId(), Config.TestDrive.returnCoords.x, Config.TestDrive.returnCoords.y, Config.TestDrive.returnCoords.z, false, false, false, false)
    TriggerServerEvent('vbrp-dealership:server:endTestDrive')
    QBCore.Functions.Notify('Test drive finished.', 'primary')
end

local function startTestDrive(result)
    CreateThread(function()
        local veh = waitForNetVehicle(result.netId)
        if not veh then
            TriggerServerEvent('vbrp-dealership:server:endTestDrive')
            return
        end

        testing = true
        requestControl(veh)
        setFuel(veh)
        TriggerEvent('vehiclekeys:client:SetOwner', result.plate)
        FreezeEntityPosition(PlayerPedId(), false)
        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
        SetVehicleEngineOn(veh, true, true, false)
        QBCore.Functions.Notify(('Test drive started. You have %d seconds.'):format(result.time), 'primary')

        local endsAt = GetGameTimer() + result.time * 1000
        local warned = false
        local outSince
        while testing and GetGameTimer() < endsAt do
            Wait(500)
            if GetVehiclePedIsIn(PlayerPedId(), false) ~= veh then
                outSince = outSince or GetGameTimer()
                if GetGameTimer() - outSince > 4000 then break end
            else
                outSince = nil
            end
            if not warned and endsAt - GetGameTimer() < 10000 then
                warned = true
                QBCore.Functions.Notify('10 seconds left on the test drive.', 'primary')
            end
        end
        finishTestDrive()
    end)
end

RegisterNUICallback('testDrive', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-dealership:server:testDrive', function(result)
        cb(result or { success = false, message = 'No response from the server.' })
        if result and result.success then
            closeShop()
            startTestDrive(result)
        end
    end, data.model)
end)

-- the server's own timer fired before the client finished (client lag or a stuck loop)
RegisterNetEvent('vbrp-dealership:client:testDriveEnded', function()
    if testing then
        testing = false
        SetEntityCoords(PlayerPedId(), Config.TestDrive.returnCoords.x, Config.TestDrive.returnCoords.y, Config.TestDrive.returnCoords.z, false, false, false, false)
    end
end)

------------------------------------------------------------
-- Dealer ped, target and blip
------------------------------------------------------------

local function createDealer()
    local model = joaat(Config.Dealer.ped)
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(0) end

    local c = Config.Dealer.coords
    dealerPed = CreatePed(4, model, c.x, c.y, c.z - 1.0, c.w, false, true)
    FreezeEntityPosition(dealerPed, true)
    SetEntityInvincible(dealerPed, true)
    SetBlockingOfNonTemporaryEvents(dealerPed, true)
    SetModelAsNoLongerNeeded(model)

    exports['ox_target']:AddTargetEntity(dealerPed, {
        options = {
            {
                icon = 'fas fa-car',
                label = 'Browse Vehicles',
                action = function() openShop() end,
            },
        },
        distance = 2.5,
    })

    local blip = Config.Dealer.blip
    if blip.enabled then
        dealerBlip = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(dealerBlip, blip.sprite)
        SetBlipColour(dealerBlip, blip.colour)
        SetBlipScale(dealerBlip, blip.scale)
        SetBlipAsShortRange(dealerBlip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(blip.label)
        EndTextCommandSetBlipName(dealerBlip)
    end
end

CreateThread(createDealer)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if uiOpen then
        removePreview()
        stopCamera()
        FreezeEntityPosition(PlayerPedId(), false)
        SetNuiFocus(false, false)
    end
    if dealerPed and DoesEntityExist(dealerPed) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(dealerPed) end)
        DeleteEntity(dealerPed)
    end
    if dealerBlip then RemoveBlip(dealerBlip) end
    clearDeliveryBlip()
end)
