-- Variables
-- The server owns the NPC ride, the cab and the fare. This client only displays, asks (callbacks) and reports "done".

local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })
local meterIsOpen = false
local meterActive = false
local lastLocation = nil
local PlayerJob = {}
local jobRequired = Config.jobRequired

-- used for polyzones
local isInsidePickupZone = false
local isInsideDropZone = false
local Notified = false
local isPlayerInsideZone = false

local meterData = {
    fareAmount = 6,
    currentFare = 0,
    distanceTraveled = 0,
}

local rideSeq = 0
local NpcData = {
    Active = false,
    RideId = 0,
    PickIdx = nil,
    DropIdx = nil,
    Npc = nil,
    NpcBlip = nil,
    DeliveryBlip = nil,
    NpcTaken = false,
    Busy = false,
    startingLength = 0,
    distanceLeft = 0,
    CrashCount = 0
}

local zone
local deliveryZone

-- events
--just to prevent some bug if the resource get restarted on production
AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    PlayerJob = QBCore.Functions.GetPlayerData().job or {}
    if Config.UseTarget then
        setupTarget()
        setupCabParkingLocation()
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    PlayerJob = QBCore.Functions.GetPlayerData().job or {}
    if Config.UseTarget then
        setupTarget()
        setupCabParkingLocation()
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerUpdated', function(key, val)
    if key == 'job' then
        PlayerJob = val
    elseif key == 'all' then
        PlayerJob = val.job
    end
end)

local dutyKey = false
local function onDuty()
    dutyKey = true
    CreateThread(function()
        while dutyKey do
            if PlayerJob.name == jobRequired then
                if IsControlJustReleased(0, 38) then
                    TriggerServerEvent('QBCore:ToggleDuty')
                    dutyKey = false
                    break
                end
            else
                break
            end
            Wait(0)
        end
    end)
end

local function resetMeter()
    meterData = {
        fareAmount = 6,
        currentFare = 0,
        distanceTraveled = 0,
        startingLength = 0,
        distanceLeft = 0
    }
end

local function whitelistedVehicle()
    local veh = GetEntityModel(GetVehiclePedIsIn(PlayerPedId(), false))
    if veh == 0 then return false end

    for i = 1, #Config.AllowedVehicles, 1 do
        if veh == joaat(Config.AllowedVehicles[i].model) then
            return true
        end
    end
    for _, m in ipairs(Config.ExtraTaxiModels or {}) do
        if veh == joaat(m) then return true end
    end
    return false
end

local function IsDriver()
    return GetPedInVehicleSeat(GetVehiclePedIsIn(PlayerPedId(), false), -1) == PlayerPedId()
end

local function DrawText3D(x, y, z, text)
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 215)
    BeginTextCommandDisplayText('STRING')
    SetTextCentre(true)
    AddTextComponentSubstringPlayerName(text)
    SetDrawOrigin(x, y, z, 0)
    EndTextCommandDisplayText(0.0, 0.0)
    local factor = (string.len(text)) / 370
    DrawRect(0.0, 0.0 + 0.0125, 0.017 + factor, 0.03, 0, 0, 0, 75)
    ClearDrawOrigin()
end

local function destroyZones()
    if zone then zone:destroy(); zone = nil end
    if deliveryZone then deliveryZone:destroy(); deliveryZone = nil end
    if isInsidePickupZone or isInsideDropZone then exports['qb-core']:HideText() end
    isInsidePickupZone = false
    isInsideDropZone = false
end

local function removeBlips()
    if NpcData.NpcBlip then RemoveBlip(NpcData.NpcBlip); NpcData.NpcBlip = nil end
    if NpcData.DeliveryBlip then RemoveBlip(NpcData.DeliveryBlip); NpcData.DeliveryBlip = nil end
end

local function ResetNpcTask()
    removeBlips()
    destroyZones()
    NpcData = {
        Active = false,
        RideId = NpcData.RideId,
        PickIdx = nil,
        DropIdx = nil,
        Npc = nil,
        NpcBlip = nil,
        DeliveryBlip = nil,
        NpcTaken = false,
        Busy = false,
        startingLength = 0,
        distanceLeft = 0,
        CrashCount = 0
    }
end

local function closeMeterIfNpc()
    if meterActive then
        SendNUIMessage({ action = 'resetMeter' })
        SendNUIMessage({ action = 'toggleMeter' })
        meterActive = false
    end
end

local function calculateFareAmount()
    -- display only, the server computes the real fare
    if meterIsOpen and meterActive and not NpcData.NpcTaken then -- For RP purposes
        local startPos = lastLocation
        local newPos = GetEntityCoords(PlayerPedId())
        if startPos and startPos ~= newPos then
            local newDistance = #(startPos - newPos)
            lastLocation = newPos
            meterData['distanceTraveled'] += (newDistance / 1609)
            local fareAmount = ((meterData['distanceTraveled']) * Config.Meter['defaultPrice']) + Config.Meter['startingPrice']
            meterData['currentFare'] = math.floor(fareAmount)
            SendNUIMessage({
                action = 'updateMeter',
                meterData = meterData
            })
        end
    end

    if meterIsOpen and meterActive and NpcData.NpcTaken then
        if NpcData.DeliveryBlip and DoesBlipHaveGpsRoute(NpcData.DeliveryBlip) then
            local startPos = lastLocation
            local newPos = GetEntityCoords(PlayerPedId())
            if startPos ~= newPos then
                lastLocation = newPos
                if NpcData.startingLength == 0 then NpcData.startingLength = GetGpsBlipRouteLength() end -- initial length
                NpcData.distanceLeft = GetGpsBlipRouteLength()                                           -- refresh length as driving
                local distanceTraveled = NpcData.startingLength - NpcData.distanceLeft                   -- calculate route progress
                if distanceTraveled < 0 then return end
                meterData['distanceTraveled'] = (distanceTraveled / 1609)
                local fareAmount = ((meterData['distanceTraveled']) * Config.Meter['defaultPrice']) + Config.Meter['startingPrice']
                meterData['currentFare'] = math.floor(fareAmount)
                SendNUIMessage({
                    action = 'updateMeter',
                    meterData = meterData
                })
            end
        end
    end
end

--- Counts crashes only as a HINT for the server (the server measures damage itself and may only be made stricter by this).
local function listenForVehicleDamage(rideId)
    CreateThread(function()
        local lastVehicleHealth = nil
        while NpcData.Active and NpcData.RideId == rideId do
            if NpcData.NpcTaken then
                local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
                if vehicle and vehicle ~= 0 then
                    local currentHealth = GetEntityHealth(vehicle)
                    if lastVehicleHealth and currentHealth < lastVehicleHealth then
                        NpcData.CrashCount += 1
                    end
                    lastVehicleHealth = currentHealth
                else
                    lastVehicleHealth = nil
                end
            end
            Wait(200)
        end
    end)
end

-- qb-menu

function TaxiGarage()
    local vehicleMenu = {
        {
            header = Lang:t('menu.taxi_menu_header'),
            isMenuHeader = true
        }
    }
    for _, v in pairs(Config.AllowedVehicles) do
        vehicleMenu[#vehicleMenu + 1] = {
            header = v.label,
            params = {
                event = 'qb-taxi:client:TakeVehicle',
                args = {
                    model = v.model
                }
            }
        }
    end
    -- qb-bossmenu:client:openMenu
    if PlayerJob.name == jobRequired and PlayerJob.isboss and Config.UseTarget then
        vehicleMenu[#vehicleMenu + 1] = {
            header = Lang:t('menu.boss_menu'),
            txt = '',
            params = {
                event = 'qb-bossmenu:client:forceMenu'
            }
        }
    end

    vehicleMenu[#vehicleMenu + 1] = {
        header = Lang:t('menu.close_menu'),
        txt = '',
        params = {
            event = 'qb-menu:client:closeMenu'
        }
    }
    exports['qb-menu']:openMenu(vehicleMenu)
end

function closeMenuFull()
    exports['qb-menu']:closeMenu()
end

-- The server validates job, duty, distance to the garage, picks a free bay and spawns the cab.
RegisterNetEvent('qb-taxi:client:TakeVehicle', function(data)
    if not data or type(data.model) ~= 'string' then return end
    TriggerServerEvent('qb-taxi:server:TakeVehicle', data.model)
end)

RegisterNetEvent('qb-taxi:client:VehicleReady', function(netId, plate)
    local timeout = GetGameTimer() + 5000
    while not NetworkDoesNetworkIdExist(netId) and GetGameTimer() < timeout do Wait(50) end
    if not NetworkDoesNetworkIdExist(netId) then return end
    local veh = NetToVeh(netId)
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < timeout do
        Wait(50)
        veh = NetToVeh(netId)
    end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end

    closeMenuFull()
    exports['cdn-fuel']:SetFuel(veh, 100.0)
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    TriggerEvent('vehiclekeys:client:SetOwner', plate or QBCore.Functions.GetPlate(veh))
    SetVehicleEngineOn(veh, true, true)
end)

-- NPC ride (server driven)

local function startPickupLoop(rideId)
    local spot = Config.NPCLocations.TakeLocations[NpcData.PickIdx]
    if Config.UseTarget then return end
    CreateThread(function()
        while NpcData.Active and NpcData.RideId == rideId and not NpcData.NpcTaken do
            local pos = GetEntityCoords(PlayerPedId())
            local dist = #(pos - vector3(spot.x, spot.y, spot.z))
            if dist < 25 then
                DrawMarker(0, spot.x, spot.y, spot.z + 1.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 0.5, 0.5, 255, 0, 0, 255, 1, 0, 0, 1, 0, 0, 0)
                if dist < 5 then
                    DrawText3D(spot.x, spot.y, spot.z, Lang:t('info.call_npc'))
                    if IsControlJustPressed(0, 38) then
                        TriggerEvent('qb-taxi:client:BeginPickup')
                    end
                end
                Wait(1)
            else
                Wait(500)
            end
        end
    end)
end

local function startDropLoop(rideId)
    local spot = Config.NPCLocations.DeliverLocations[NpcData.DropIdx]
    if Config.UseTarget then return end
    CreateThread(function()
        while NpcData.Active and NpcData.RideId == rideId do
            local pos = GetEntityCoords(PlayerPedId())
            local dist = #(pos - vector3(spot.x, spot.y, spot.z))
            if dist < 25 then
                DrawMarker(2, spot.x, spot.y, spot.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 0.5, 0.5, 255, 0, 0, 255, 0, 0, 0, 1, 0, 0, 0)
                if dist < 5 then
                    DrawText3D(spot.x, spot.y, spot.z, Lang:t('info.drop_off_npc'))
                    if IsControlJustPressed(0, 38) then
                        TriggerEvent('qb-taxi:client:BeginDrop')
                    end
                end
                Wait(1)
            else
                Wait(500)
            end
        end
    end)
end

local function createNpcPickUpLocation()
    local pz = Config.PZLocations.TakeLocations[NpcData.PickIdx]
    if not pz then return end
    zone = BoxZone:Create(pz.coord, pz.height, pz.width, {
        heading = pz.heading,
        debugPoly = false,
        minZ = pz.minZ,
        maxZ = pz.maxZ,
    })

    zone:onPlayerInOut(function(isPlayerInside)
        if isPlayerInside then
            if whitelistedVehicle() and not isInsidePickupZone and not NpcData.NpcTaken then
                isInsidePickupZone = true
                exports['qb-core']:DrawText(Lang:t('info.call_npc'), Config.DefaultTextLocation)
                local rideId = NpcData.RideId
                CreateThread(function()
                    while isInsidePickupZone and NpcData.Active and NpcData.RideId == rideId and not NpcData.NpcTaken do
                        if IsControlJustPressed(0, 38) then
                            exports['qb-core']:KeyPressed()
                            TriggerEvent('qb-taxi:client:BeginPickup')
                        end
                        Wait(1)
                    end
                end)
            end
        else
            if isInsidePickupZone then exports['qb-core']:HideText() end
            isInsidePickupZone = false
        end
    end)
end

local function createNpcDeliveryLocation()
    local pz = Config.PZLocations.DropLocations[NpcData.DropIdx]
    if not pz then return end
    deliveryZone = BoxZone:Create(pz.coord, pz.height, pz.width, {
        heading = pz.heading,
        debugPoly = false,
        minZ = pz.minZ,
        maxZ = pz.maxZ,
    })

    deliveryZone:onPlayerInOut(function(isPlayerInside)
        if isPlayerInside then
            if whitelistedVehicle() and not isInsideDropZone and NpcData.NpcTaken then
                isInsideDropZone = true
                exports['qb-core']:DrawText(Lang:t('info.drop_off_npc'), Config.DefaultTextLocation)
                local rideId = NpcData.RideId
                CreateThread(function()
                    while isInsideDropZone and NpcData.Active and NpcData.RideId == rideId do
                        if IsControlJustPressed(0, 38) then
                            exports['qb-core']:KeyPressed()
                            TriggerEvent('qb-taxi:client:BeginDrop')
                        end
                        Wait(1)
                    end
                end)
            end
        else
            if isInsideDropZone then exports['qb-core']:HideText() end
            isInsideDropZone = false
        end
    end)
end

local function spawnCustomer(spot)
    local Gender = math.random(1, #Config.NpcSkins)
    local PedSkin = math.random(1, #Config.NpcSkins[Gender])
    local model = joaat(Config.NpcSkins[Gender][PedSkin])
    RequestModel(model)
    local timeout = GetGameTimer() + 8000
    while not HasModelLoaded(model) and GetGameTimer() < timeout do Wait(0) end
    if not HasModelLoaded(model) then return nil end
    local ped = CreatePed(3, model, spot.x, spot.y, spot.z - 0.98, spot.w, true, true)
    PlaceObjectOnGroundProperly(ped)
    FreezeEntityPosition(ped, true)
    SetModelAsNoLongerNeeded(model)
    return ped
end

RegisterNetEvent('qb-taxi:client:DoTaxiNpc', function()
    if not PlayerJob.onduty then return QBCore.Functions.Notify(Lang:t('error.not_on_duty'), 'error') end
    if not whitelistedVehicle() then return QBCore.Functions.Notify(Lang:t('error.not_in_taxi')) end
    if NpcData.Active or NpcData.Busy then return QBCore.Functions.Notify(Lang:t('error.already_mission')) end

    NpcData.Busy = true
    QBCore.Functions.TriggerCallback('qb-taxi:cb:RequestRide', function(ok, result)
        NpcData.Busy = false
        if not ok then
            if result then QBCore.Functions.Notify(result, 'error') end
            return
        end
        local spot = Config.NPCLocations.TakeLocations[result]
        if not spot then
            TriggerServerEvent('qb-taxi:server:Cancel')
            return
        end

        rideSeq += 1
        NpcData.RideId = rideSeq
        NpcData.PickIdx = result
        NpcData.Active = true
        NpcData.NpcTaken = false
        NpcData.CrashCount = 0

        NpcData.Npc = spawnCustomer(spot)
        QBCore.Functions.Notify(Lang:t('info.npc_on_gps'), 'success')

        if Config.UseTarget then createNpcPickUpLocation() end

        NpcData.NpcBlip = AddBlipForCoord(spot.x, spot.y, spot.z)
        SetBlipColour(NpcData.NpcBlip, 3)
        SetBlipRoute(NpcData.NpcBlip, true)
        SetBlipRouteColour(NpcData.NpcBlip, 3)
        startPickupLoop(NpcData.RideId)
    end)
end)

-- E at the pickup spot: ask the server for a boarding ticket, then report it
RegisterNetEvent('qb-taxi:client:BeginPickup', function()
    if not NpcData.Active or NpcData.NpcTaken or NpcData.Busy then return end
    NpcData.Busy = true
    local rideId = NpcData.RideId
    QBCore.Functions.TriggerCallback('qb-taxi:cb:Begin', function(ok, dur, nonce)
        if not ok or NpcData.RideId ~= rideId or not NpcData.Active then
            if NpcData.RideId == rideId then NpcData.Busy = false end
            if not ok and dur then QBCore.Functions.Notify(dur, 'error') end
            return
        end
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local maxSeats, freeSeat = GetVehicleMaxNumberOfPassengers(veh), nil
        for i = maxSeats - 1, 0, -1 do
            if IsVehicleSeatFree(veh, i) then
                freeSeat = i
                break
            end
        end

        meterIsOpen = true
        meterActive = true
        lastLocation = GetEntityCoords(ped)
        SendNUIMessage({ action = 'openMeter', toggle = true, meterData = Config.Meter })
        SendNUIMessage({ action = 'toggleMeter' })
        resetMeter()

        if DoesEntityExist(NpcData.Npc) then
            ClearPedTasksImmediately(NpcData.Npc)
            FreezeEntityPosition(NpcData.Npc, false)
            TaskEnterVehicle(NpcData.Npc, veh, -1, freeSeat or 0, 1.0, 0)
        end

        Wait(dur)
        if NpcData.RideId ~= rideId or not NpcData.Active then return end
        TriggerServerEvent('qb-taxi:server:PickedUp', nonce)
        -- safety: allow a retry if the server never answers
        SetTimeout(10000, function()
            if NpcData.RideId == rideId and NpcData.Active and not NpcData.NpcTaken then NpcData.Busy = false end
        end)
    end, 'pickup')
end)

-- server confirmed the pickup, the dropoff is chosen by the server
RegisterNetEvent('qb-taxi:client:RideStarted', function(dropIdx)
    if not NpcData.Active then return end
    local spot = Config.NPCLocations.DeliverLocations[dropIdx]
    if not spot then return end
    NpcData.DropIdx = dropIdx
    NpcData.Busy = false

    if NpcData.NpcBlip then RemoveBlip(NpcData.NpcBlip); NpcData.NpcBlip = nil end
    NpcData.DeliveryBlip = AddBlipForCoord(spot.x, spot.y, spot.z)
    SetBlipColour(NpcData.DeliveryBlip, 3)
    SetBlipRoute(NpcData.DeliveryBlip, true)
    SetBlipRouteColour(NpcData.DeliveryBlip, 3)

    QBCore.Functions.Notify(Lang:t('info.go_to_location'))
    resetMeter()
    NpcData.startingLength = 0
    lastLocation = GetEntityCoords(PlayerPedId())
    NpcData.NpcTaken = true
    if zone then zone:destroy(); zone = nil end
    isInsidePickupZone = false
    if Config.UseTarget then createNpcDeliveryLocation() end
    listenForVehicleDamage(NpcData.RideId)
    startDropLoop(NpcData.RideId)
end)

-- E at the dropoff: ask the server for an alighting ticket, then report it with the crash hint
RegisterNetEvent('qb-taxi:client:BeginDrop', function()
    if not NpcData.Active or not NpcData.NpcTaken or NpcData.Busy then return end
    NpcData.Busy = true
    local rideId = NpcData.RideId
    QBCore.Functions.TriggerCallback('qb-taxi:cb:Begin', function(ok, dur, nonce)
        if not ok or NpcData.RideId ~= rideId or not NpcData.Active then
            if NpcData.RideId == rideId then NpcData.Busy = false end
            if not ok and dur then QBCore.Functions.Notify(dur, 'error') end
            return
        end
        SendNUIMessage({ action = 'toggleMeter' })
        meterActive = false
        SendNUIMessage({ action = 'resetMeter' })
        Wait(dur)
        if NpcData.RideId ~= rideId or not NpcData.Active then return end
        TriggerServerEvent('qb-taxi:server:DroppedOff', nonce, NpcData.CrashCount)
        SetTimeout(10000, function()
            if NpcData.RideId == rideId and NpcData.Active then NpcData.Busy = false end
        end)
    end, 'drop')
end)

-- server paid the ride: the customer thanks and leaves
RegisterNetEvent('qb-taxi:client:RideDone', function(clean)
    local npc = NpcData.Npc
    if not npc or not DoesEntityExist(npc) then return end
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    if veh ~= 0 then TaskLeaveVehicle(npc, veh, 0) end
    SetEntityAsMissionEntity(npc, false, true)
    SetEntityAsNoLongerNeeded(npc)
    local spot = NpcData.PickIdx and Config.NPCLocations.TakeLocations[NpcData.PickIdx]
    if spot then TaskGoStraightToCoord(npc, spot.x, spot.y, spot.z, 1.0, -1, 0.0, 0.0) end
    if Config.Advanced.Speech.Enabled then
        PlayPedAmbientSpeechNative(npc, clean and Config.Advanced.Speech.Happy or Config.Advanced.Speech.Grateful, 'SPEECH_PARAMS_ALLOW_REPEAT')
    end
    QBCore.Functions.Notify(Lang:t('info.person_was_dropped_off'), 'success')
    SetTimeout(60000, function()
        if DoesEntityExist(npc) then DeletePed(npc) end
    end)
    NpcData.Npc = nil -- keep it out of the clean-up below
end)

RegisterNetEvent('qb-taxi:client:Crash', function(count, big)
    if not NpcData.Active then return end
    if count > NpcData.CrashCount then NpcData.CrashCount = count end
    local npc = NpcData.Npc
    if Config.Advanced.Speech.Enabled and npc and DoesEntityExist(npc) then
        PlayPedAmbientSpeechNative(npc, big and Config.Advanced.Speech.Scared or Config.Advanced.Speech.Angry, 'SPEECH_PARAMS_ALLOW_REPEAT')
    end
    local left = Config.Advanced.MaxCrashesAllowed - count
    if left > 0 then
        QBCore.Functions.Notify(string.format(Lang:t('error.crash_warning'), left, left == 1 and Lang:t('error.time') or Lang:t('error.times')), 'error')
    end
end)

-- sent by the server whenever a ride ends (completed, failed, cancelled, off duty ...)
RegisterNetEvent('qb-taxi:client:CancelTaxiNpc', function()
    if not NpcData.Active and not NpcData.Busy and not NpcData.NpcBlip then return end
    if NpcData.Npc and DoesEntityExist(NpcData.Npc) then
        SetEntityAsMissionEntity(NpcData.Npc, false, true)
        DeleteEntity(NpcData.Npc)
    end
    closeMeterIfNpc()
    ResetNpcTask()
end)

RegisterCommand('canceltaxinpc', function()
    if NpcData.Active then TriggerServerEvent('qb-taxi:server:Cancel') end
end, false)

-- player-to-player meter (display only)

RegisterNetEvent('qb-taxi:client:toggleMeter', function()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        if whitelistedVehicle() then
            if not meterIsOpen and IsDriver() then
                SendNUIMessage({
                    action = 'openMeter',
                    toggle = true,
                    meterData = Config.Meter
                })
                meterIsOpen = true
            else
                SendNUIMessage({
                    action = 'openMeter',
                    toggle = false
                })
                meterIsOpen = false
            end
        else
            QBCore.Functions.Notify(Lang:t('error.missing_meter'), 'error')
        end
    else
        QBCore.Functions.Notify(Lang:t('error.no_vehicle'), 'error')
    end
end)

RegisterNetEvent('qb-taxi:client:enableMeter', function()
    if meterIsOpen then
        SendNUIMessage({
            action = 'toggleMeter'
        })
    else
        QBCore.Functions.Notify(Lang:t('error.not_active_meter'), 'error')
    end
end)

-- NUI Callbacks

RegisterNUICallback('enableMeter', function(data, cb)
    meterActive = data.enabled
    if not meterActive then resetMeter() end
    lastLocation = GetEntityCoords(PlayerPedId())
    cb('ok')
end)

-- Threads
CreateThread(function()
    local TaxiBlip = AddBlipForCoord(Config.Location)
    SetBlipSprite(TaxiBlip, 198)
    SetBlipDisplay(TaxiBlip, 4)
    SetBlipScale(TaxiBlip, 0.6)
    SetBlipAsShortRange(TaxiBlip, true)
    SetBlipColour(TaxiBlip, 5)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Lang:t('info.blip_name'))
    EndTextCommandSetBlipName(TaxiBlip)
end)

CreateThread(function()
    while true do
        Wait(2000)
        calculateFareAmount()
    end
end)

CreateThread(function()
    while true do
        if not IsPedInAnyVehicle(PlayerPedId(), false) then
            if meterIsOpen then
                SendNUIMessage({
                    action = 'openMeter',
                    toggle = false
                })
                meterIsOpen = false
            end
        end
        Wait(200)
    end
end)

RegisterNetEvent('qb-taxijob:client:requestcab', function()
    TaxiGarage()
end)

-- hand the cab back (server deletes only the cab it spawned for this player)
local function returnCab()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then
        TriggerServerEvent('qb-taxi:server:ReturnVehicle')
        return
    end
    local vehicle = GetVehiclePedIsIn(ped, false)
    if meterIsOpen then
        TriggerEvent('qb-taxi:client:toggleMeter')
        meterActive = false
    end
    TaskLeaveVehicle(ped, vehicle, 0)
    Wait(2000) -- 2 second delay just to ensure the player is out of the vehicle
    TriggerServerEvent('qb-taxi:server:ReturnVehicle')
end

-- added checks to disable distance checking if polyzone option is used
CreateThread(function()
    while true do
        if not Config.UseTarget then
            local inRange = false
            if LocalPlayer.state.isLoggedIn then
                local Player = QBCore.Functions.GetPlayerData()
                if Player.job.name == jobRequired then
                    local ped = PlayerPedId()
                    local pos = GetEntityCoords(ped)
                    local vehDist = #(pos - vector3(Config.parkLocation.x, Config.parkLocation.y, Config.parkLocation.z))
                    if vehDist < 30 then
                        inRange = true
                        DrawMarker(2, Config.parkLocation.x, Config.parkLocation.y, Config.parkLocation.z, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.3, 0.5, 0.2, 200, 0, 0, 222, false, false, false, true, false, false, false)
                        if vehDist < 1.5 then
                            if whitelistedVehicle() then
                                DrawText3D(Config.parkLocation.x, Config.parkLocation.y, Config.parkLocation.z + 0.3, Lang:t('info.vehicle_parking'))
                                if IsControlJustReleased(0, 38) then
                                    returnCab()
                                end
                            else
                                DrawText3D(Config.parkLocation.x, Config.parkLocation.y, Config.parkLocation.z + 0.3, Lang:t('info.job_vehicles'))
                                if IsControlJustReleased(0, 38) then
                                    if PlayerJob.onduty then
                                        TaxiGarage()
                                    else
                                        QBCore.Functions.Notify(Lang:t('error.not_on_duty'), 'error')
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if not inRange then
                Wait(3000)
            end
        end
        Wait(3)
    end
end)

-- POLY & TARGET Conversion code

-- setup ox_target
function setupTarget()
    CreateThread(function()
        exports['ox_target']:SpawnPed({
            model = 'a_m_m_indian_01',
            coords = vector4(901.34, -170.06, 74.08, 228.81),
            minusOne = true,
            freeze = true,
            invincible = true,
            blockevents = true,
            animDict = 'abigail_mcs_1_concat-0',
            anim = 'csb_abigail_dual-0',
            flag = 1,
            scenario = 'WORLD_HUMAN_AA_COFFEE',
            target = {
                options = {
                    {
                        type = 'client',
                        event = 'qb-taxijob:client:requestcab',
                        icon = 'fas fa-sign-in-alt',
                        label = '🚕 Request Taxi Cab',
                        job = jobRequired,
                    }
                },
                distance = 2.5,
            },
            spawnNow = true,
            currentpednumber = 0,
        })
    end)
end

function setupCabParkingLocation()
    local taxiParking = BoxZone:Create(vector3(908.62, -173.82, 74.51), 11.0, 38.2, {
        name = 'qb-taxi',
        heading = 55,
        --debugPoly=true
    })

    taxiParking:onPlayerInOut(function(isPlayerInside)
        if isPlayerInside and not Notified and Config.UseTarget then
            if whitelistedVehicle() then
                exports['qb-core']:DrawText(Lang:t('info.vehicle_parking'), Config.DefaultTextLocation)
                Notified = true
                isPlayerInsideZone = true
            end
        else
            exports['qb-core']:HideText()
            Notified = false
            isPlayerInsideZone = false
        end
    end)
end

-- thread to handle vehicle parking
CreateThread(function()
    while true do
        if isPlayerInsideZone then
            if IsControlJustReleased(0, 38) then
                exports['qb-core']:KeyPressed()
                if IsPedInAnyVehicle(PlayerPedId(), false) then
                    returnCab()
                end
            end
            Wait(1)
        else
            Wait(250)
        end
    end
end)

CreateThread(function()
    local v = Config.Duty
    local dutyZone = BoxZone:Create(
        vector3(v.x, v.y, v.z), 3.75, 3, {
            name = 'duty_zone',
            debugPoly = false,
            minZ = v.z - 1,
            maxZ = v.z + 1,
        })

    dutyZone:onPlayerInOut(function(isPointInside)
        if isPointInside then
            dutyKey = true
            if not PlayerJob.onduty then
                exports['qb-core']:DrawText(Lang:t('info.on_duty'), 'left')
            else
                exports['qb-core']:DrawText(Lang:t('info.off_duty'), 'left')
            end
            onDuty()
        else
            dutyKey = false
            exports['qb-core']:HideText()
        end
    end)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if NpcData.Npc and DoesEntityExist(NpcData.Npc) then DeleteEntity(NpcData.Npc) end
    removeBlips()
end)
