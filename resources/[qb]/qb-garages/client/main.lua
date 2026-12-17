local QBCore = exports['qb-core']:GetCoreObject()
local PlayerData = {}
local PlayerGang = {}
local PlayerJob = {}
local garageZones = {}
local listenForKey = false

-- Functions

local function round(num, numDecimalPlaces)
    return tonumber(string.format('%.' .. (numDecimalPlaces or 0) .. 'f', num))
end

local function CheckPlayers(vehicle)
    for i = -1, 5, 1 do
        local seat = GetPedInVehicleSeat(vehicle, i)
        if seat then
            TaskLeaveVehicle(seat, vehicle, 0)
        end
    end
    Wait(1500)
    QBCore.Functions.DeleteVehicle(vehicle)
end

-- Showroom: the selected car is spawned as a local preview at the garage's spawn point and filmed by a scripted camera
local CAM_ANGLE = 38.0 -- the camera sits this many degrees off the spawn heading (three-quarter view)
local VIEW_OFFSETS = { front = 0.0, quarter = -35.0, side = 90.0, rear = 180.0 } -- car heading relative to the camera direction
local STAT_REFS = { speed = 90.0, acceleration = 0.45, braking = 1.2, traction = 3.0 } -- same scale as the dealership bars
local showroom = {
    open = false, gen = 0, cam = nil, veh = nil, token = 0,
    heading = 0.0, target = 0.0, zoom = 1.0, spot = nil, dist = 6.0,
    lastDrag = 0, spin = true, lights = false, doors = false,
}

local function percentOf(value, reference)
    return math.max(0, math.min(100, math.floor(value / reference * 100)))
end

local function placeShowroomCam()
    local s = showroom.spot
    if not s or not showroom.cam then return end
    local ang = math.rad(s.w + CAM_ANGLE)
    local d = showroom.dist * showroom.zoom
    SetCamCoord(showroom.cam, s.x - math.sin(ang) * d, s.y + math.cos(ang) * d, s.z + 1.0 + 0.45 * showroom.zoom)
    PointCamAtCoord(showroom.cam, s.x, s.y, s.z + 0.55)
end

local function applyShowroomToggles()
    local veh = showroom.veh
    if not veh or not DoesEntityExist(veh) then return end
    SetVehicleLights(veh, showroom.lights and 2 or 0)
    for i = 0, 5 do
        if GetIsDoorValid(veh, i) then
            if showroom.doors then
                SetVehicleDoorOpen(veh, i, false, false)
            else
                SetVehicleDoorShut(veh, i, false)
            end
        end
    end
end

local function removeShowroomVehicle()
    showroom.token = showroom.token + 1
    if showroom.veh and DoesEntityExist(showroom.veh) then DeleteEntity(showroom.veh) end
    showroom.veh = nil
end

local function stopShowroom()
    if not showroom.open then return end
    showroom.open = false
    removeShowroomVehicle()
    if showroom.cam then
        RenderScriptCams(false, true, 500, true, false)
        DestroyCam(showroom.cam, false)
        showroom.cam = nil
    end
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    SetEntityVisible(ped, true, false)
end

local function pickShowroomSpot(garage)
    local spots = garage and garage.spawnPoint
    if spots and #spots > 0 then
        for i = 1, #spots do
            local p = spots[i]
            if not IsPositionOccupied(p.x, p.y, p.z, 4.0, false, true, false, false, false, 0, false) then return p end
        end
        return spots[1]
    end
    local c = GetEntityCoords(PlayerPedId())
    return vector4(c.x, c.y, c.z, GetEntityHeading(PlayerPedId()))
end

local function startShowroom(garageIndex)
    stopShowroom()
    local spot = pickShowroomSpot(Config.Garages[garageIndex])
    showroom.gen = showroom.gen + 1
    local gen = showroom.gen
    showroom.spot = spot
    showroom.heading = spot.w + 0.0
    showroom.target = showroom.heading
    showroom.zoom = 1.0
    showroom.dist = 6.0
    showroom.spin, showroom.lights, showroom.doors = true, false, false
    showroom.open = true
    showroom.cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', spot.x, spot.y, spot.z + 1.5, 0.0, 0.0, 0.0, 45.0, false, 0)
    placeShowroomCam()
    SetCamActive(showroom.cam, true)
    RenderScriptCams(true, true, 700, true, false)
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    SetEntityVisible(ped, false, false)

    CreateThread(function()
        while showroom.open and showroom.gen == gen do
            local veh = showroom.veh
            if veh and DoesEntityExist(veh) then
                -- slow turntable (paused for a moment after the player drags), eased towards the target heading
                if showroom.spin and GetGameTimer() - showroom.lastDrag > 2500 then
                    showroom.target = (showroom.target + 0.18) % 360.0
                end
                local diff = ((showroom.target - showroom.heading + 540.0) % 360.0) - 180.0
                showroom.heading = (showroom.heading + diff * 0.14) % 360.0
                SetEntityHeading(veh, showroom.heading)
            end
            -- the player died or was dragged away while the screen was open: close everything cleanly
            if IsEntityDead(PlayerPedId()) then
                stopShowroom()
                SetNuiFocus(false, false)
                SendNUIMessage({ action = 'close' })
                break
            end
            Wait(0)
        end
    end)
end

-- Spawns the preview for one of the player's own cars and returns its performance stats (percent bars) for the UI
local function showShowroomVehicle(model, plate)
    removeShowroomVehicle()
    if not showroom.open or not showroom.spot then return nil end
    local token = showroom.token
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return nil end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then return nil end
        Wait(10)
    end
    if token ~= showroom.token or not showroom.open then return nil end

    local s = showroom.spot
    local veh = CreateVehicle(hash, s.x, s.y, s.z, showroom.heading, false, false)
    SetVehicleOnGroundProperly(veh)
    FreezeEntityPosition(veh, true)
    SetEntityInvincible(veh, true)
    SetEntityCollision(veh, false, false)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleEngineOn(veh, false, true, true)
    showroom.veh = veh
    applyShowroomToggles()

    -- frame the car by its size
    local mn, mx = GetModelDimensions(hash)
    showroom.dist = math.max(5.2, math.min(30.0, (mx.y - mn.y) * 1.9))
    placeShowroomCam()

    local topSpeed = GetVehicleModelEstimatedMaxSpeed(hash)
    local stats = {
        topMph = math.floor(topSpeed * 2.23694),
        speed = percentOf(topSpeed, STAT_REFS.speed),
        accel = percentOf(GetVehicleModelAcceleration(hash), STAT_REFS.acceleration),
        brake = percentOf(GetVehicleModelMaxBraking(hash), STAT_REFS.braking),
        grip = percentOf(GetVehicleModelMaxTraction(hash), STAT_REFS.traction),
        seats = GetVehicleModelNumberOfSeats(hash),
    }
    SetModelAsNoLongerNeeded(hash)

    -- show the owner's real paint and mods once the server answers (the car is already visible stock meanwhile)
    QBCore.Functions.TriggerCallback('qb-garages:server:getVehicleMods', function(props)
        if props and token == showroom.token and showroom.veh == veh and DoesEntityExist(veh) then
            pcall(QBCore.Functions.SetVehicleProperties, veh, props)
            applyShowroomToggles()
        end
    end, plate)

    return stats
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if showroom.open then
        stopShowroom()
        SetNuiFocus(false, false)
    end
end)

local function OpenGarageMenu(data)
    QBCore.Functions.TriggerCallback('qb-garages:server:GetGarageVehicles', function(result)
        if result == nil then return QBCore.Functions.Notify(Lang:t('error.no_vehicles'), 'error', 5000) end
        local formattedVehicles = {}
        for _, v in pairs(result) do
            local enginePercent = round(v.engine, 0)
            local bodyPercent = round(v.body, 0)
            local vname, vbrand = nil, nil
            pcall(function()
                vname = QBCore.Shared.Vehicles[v.vehicle].name
                vbrand = QBCore.Shared.Vehicles[v.vehicle].brand
            end)
            local logs = json.decode(v.logs or '[]') or {}
            table.sort(logs, function(a, b) return a.time > b.time end)
            formattedVehicles[#formattedVehicles + 1] = {
                vehicle = v.vehicle,
                vehicleLabel = vname or v.vehicle,
                brand = vbrand or '',
                plate = v.plate,
                state = v.state,
                fuel = v.fuel,
                engine = enginePercent,
                body = bodyPercent,
                distance = v.drivingdistance or 0,
                garage = Config.Garages[data.indexgarage],
                type = data.type,
                index = data.indexgarage,
                depotPrice = v.depotprice or 0,
                balance = v.balance or 0,
                logs = logs
            }
        end
        SetNuiFocus(true, true)
        -- the 3D preview is a bonus: if it cannot start the list must still open
        local ok, err = pcall(startShowroom, data.indexgarage)
        if not ok then
            print(('[garage] showroom could not start: %s'):format(tostring(err)))
            stopShowroom()
        end
        SendNUIMessage({
            action = 'VehicleList',
            garageLabel = Config.Garages[data.indexgarage].label,
            vehicles = formattedVehicles,
            vehNum = #formattedVehicles,
            resourceName = GetCurrentResourceName(),
            garageType = data.type,
            useCarImg = true
        })
    end, data.indexgarage, data.type, data.category)
end

local function DepositVehicle(veh, data)
    local plate = QBCore.Functions.GetPlate(veh)
    QBCore.Functions.TriggerCallback('qb-garages:server:canDeposit', function(canDeposit)
        if canDeposit then
            local bodyDamage = math.ceil(GetVehicleBodyHealth(veh))
            local engineDamage = math.ceil(GetVehicleEngineHealth(veh))
            local totalFuel = exports[Config.FuelResource]:GetFuel(veh)
            TriggerServerEvent('qb-garages:server:saveVehicleProps', plate, QBCore.Functions.GetVehicleProperties(veh))
            TriggerServerEvent('qb-garages:server:updateVehicleStats', plate, totalFuel, engineDamage, bodyDamage)
            CheckPlayers(veh)
            QBCore.Functions.Notify(Lang:t('success.vehicle_parked'), 'primary', 4500)
        else
            QBCore.Functions.Notify(Lang:t('error.not_owned'), 'error', 3500)
        end
    end, plate, data.type, data.indexgarage, 1)
end

local function IsVehicleAllowed(classList, vehicle)
    if not Config.ClassSystem then return true end
    for _, class in ipairs(classList) do
        if GetVehicleClass(vehicle) == class then
            return true
        end
    end
    return false
end

local function CreateBlips(setloc)
    local Garage = AddBlipForCoord(setloc.takeVehicle.x, setloc.takeVehicle.y, setloc.takeVehicle.z)
    SetBlipSprite(Garage, setloc.blipNumber)
    SetBlipDisplay(Garage, 4)
    SetBlipScale(Garage, 0.60)
    SetBlipAsShortRange(Garage, true)
    SetBlipColour(Garage, setloc.blipColor)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(setloc.blipName)
    EndTextCommandSetBlipName(Garage)
end

local function CreateZone(index, garage, zoneType)
    local zone = PolyZone:Create(garage.zone.shape, {
        name = zoneType .. '_' .. index,
        minZ = garage.zone.minZ,
        maxZ = garage.zone.maxZ,
        debugPoly = false,
        data = {
            indexgarage = index,
            type = garage.type,
            category = garage.category
        }
    })
    return zone
end

local function CreateBlipsZones()
    PlayerData = QBCore.Functions.GetPlayerData()
    PlayerGang = PlayerData.gang
    PlayerJob = PlayerData.job

    for index, garage in pairs(Config.Garages) do
        local zone
        if garage.showBlip then
            CreateBlips(garage)
        end
        if garage.type == 'job' and (PlayerJob.name == garage.job or PlayerJob.type == garage.jobType) then
            zone = CreateZone(index, garage, 'job')
        elseif garage.type == 'gang' and PlayerGang.name == garage.job then
            zone = CreateZone(index, garage, 'gang')
        elseif garage.type == 'depot' then
            zone = CreateZone(index, garage, 'depot')
        elseif garage.type == 'public' then
            zone = CreateZone(index, garage, 'public')
        end

        if zone then
            garageZones[#garageZones + 1] = zone
        end
    end

    local comboZone = ComboZone:Create(garageZones, { name = 'garageCombo', debugPoly = false })

    comboZone:onPlayerInOut(function(isPointInside, _, zone)
        if isPointInside then
            listenForKey = true
            CreateThread(function()
                while listenForKey do
                    Wait(0)
                    if IsControlJustReleased(0, 38) then
                        if GetVehiclePedIsUsing(PlayerPedId()) ~= 0 then
                            if zone.data.type == 'depot' then return end
                            local currentVehicle = GetVehiclePedIsUsing(PlayerPedId())
                            if not IsVehicleAllowed(zone.data.category, currentVehicle) then
                                QBCore.Functions.Notify(Lang:t('error.not_correct_type'), 'error', 3500)
                                return
                            end
                            DepositVehicle(currentVehicle, zone.data)
                        else
                            OpenGarageMenu(zone.data)
                        end
                    end
                end
            end)

            local displayText = Lang:t('info.car_e')
            if zone.data.vehicle == 'sea' then
                displayText = Lang:t('info.sea_e')
            elseif zone.data.vehicle == 'air' then
                displayText = Lang:t('info.air_e')
            elseif zone.data.vehicle == 'rig' then
                displayText = Lang:t('info.rig_e')
            elseif zone.data.type == 'depot' then
                displayText = Lang:t('info.depot_e')
            end
            --exports['qb-core']:DrawText(displayText, 'left')
            exports["karma-interaction"]:showInteraction('E', displayText)
        else
            listenForKey = false
            exports["karma-interaction"]:hideInteraction()
            --exports['qb-core']:HideText()
        end
    end)
end

local function doCarDamage(currentVehicle, stats, props)
    local engine = stats.engine + 0.0
    local body = stats.body + 0.0
    SetVehicleEngineHealth(currentVehicle, engine)
    SetVehicleBodyHealth(currentVehicle, body)
    if not next(props) then return end
    if props.doorStatus then
        for k, v in pairs(props.doorStatus) do
            if v then SetVehicleDoorBroken(currentVehicle, tonumber(k), true) end
        end
    end
    if props.tireBurstState then
        for k, v in pairs(props.tireBurstState) do
            if v then SetVehicleTyreBurst(currentVehicle, tonumber(k), true) end
        end
    end
    if props.windowStatus then
        for k, v in pairs(props.windowStatus) do
            if not v then SmashVehicleWindow(currentVehicle, tonumber(k)) end
        end
    end
end

function GetSpawnPoint(garage)
    local location = nil
    if #garage.spawnPoint > 1 then
        local maxTries = #garage.spawnPoint
        for i = 1, maxTries do
            local randomIndex = math.random(1, #garage.spawnPoint)
            local chosenSpawnPoint = garage.spawnPoint[randomIndex]
            local isOccupied = IsPositionOccupied(
                chosenSpawnPoint.x,
                chosenSpawnPoint.y,
                chosenSpawnPoint.z,
                5.0,   -- range
                false,
                true,  -- checkVehicles
                false, -- checkPeds
                false,
                false,
                0,
                false
            )
            if not isOccupied then
                location = chosenSpawnPoint
                break
            end
        end
    elseif #garage.spawnPoint == 1 then
        location = garage.spawnPoint[1]
    end
    if not location then
        QBCore.Functions.Notify(Lang:t('error.vehicle_occupied'), 'error')
    end
    return location
end

-- NUI Callbacks

RegisterNUICallback('callback', function(data, cb)
    -- the preview answers with the car's performance stats once the model has streamed in
    if data.action == "preview" then
        CreateThread(function()
            local stats = showShowroomVehicle(tostring(data.model or ''), tostring(data.plate or ''))
            cb({ stats = stats or {} })
        end)
        return
    end
    cb('ok')
    if data.action == "nuiFocus" then
        stopShowroom()
        SetNuiFocus(false, false)
    elseif data.action == "clearPreview" then
        removeShowroomVehicle()
    elseif data.action == "rotate" then
        -- delta > 0: the player dragged to the right
        showroom.target = (showroom.target + (tonumber(data.delta) or 0.0)) % 360.0
        showroom.lastDrag = GetGameTimer()
    elseif data.action == "zoom" then
        -- delta > 0: zoom in
        showroom.zoom = math.max(0.55, math.min(1.5, showroom.zoom - (tonumber(data.delta) or 0.0)))
        placeShowroomCam()
    elseif data.action == "view" then
        local offset = VIEW_OFFSETS[data.name]
        if offset and showroom.spot then
            showroom.target = (showroom.spot.w + CAM_ANGLE + offset) % 360.0
            showroom.spin = false
            showroom.lastDrag = GetGameTimer()
        end
    elseif data.action == "spin" then
        showroom.spin = data.on and true or false
    elseif data.action == "lights" then
        showroom.lights = data.on and true or false
        applyShowroomToggles()
    elseif data.action == "doors" then
        showroom.doors = data.on and true or false
        applyShowroomToggles()
    elseif data.action == "takeOutVehicle" then
        stopShowroom() -- the preview must be gone before the real car spawns on the same spot
        TriggerEvent('qb-garages:client:takeOutGarage', data.data)
    elseif data.action == "trackVehicle" then
        TriggerServerEvent('qb-garages:server:trackVehicle', data.plate)
    elseif data.action == "takeOutDepo" then
        stopShowroom()
        local depotPrice = (data.data and data.data.depotPrice) or data.depotPrice or 0
        if depotPrice ~= 0 then
            TriggerServerEvent('qb-garages:server:PayDepotPrice', data.data)
        else
            TriggerEvent('qb-garages:client:takeOutGarage', data.data)
        end
    end
end)

-- RegisterNUICallback('closeGarage', function(_, cb)
--     SetNuiFocus(false, false)
--     cb('ok')
-- end)

-- RegisterNUICallback('takeOutVehicle', function(data, cb)
--     TriggerEvent('qb-garages:client:takeOutGarage', data)
--     cb('ok')
-- end)

-- RegisterNUICallback('trackVehicle', function(plate, cb)
--     TriggerServerEvent('qb-garages:server:trackVehicle', plate)
--     cb('ok')
-- end)

-- RegisterNUICallback('takeOutDepo', function(data, cb)
--     local depotPrice = data.depotPrice
--     if depotPrice ~= 0 then
--         TriggerServerEvent('qb-garages:server:PayDepotPrice', data)
--     else
--         TriggerEvent('qb-garages:client:takeOutGarage', data)
--     end
--     cb('ok')
-- end)

-- Events

RegisterNetEvent('qb-garages:client:trackVehicle', function(coords)
    SetNewWaypoint(coords.x, coords.y)
end)

local function CheckPlate(vehicle, plateToSet)
    local vehiclePlate = promise.new()
    CreateThread(function()
        while true do
            Wait(500)
            if GetVehicleNumberPlateText(vehicle) == plateToSet then
                vehiclePlate:resolve(true)
                return
            else
                SetVehicleNumberPlateText(vehicle, plateToSet)
            end
        end
    end)
    return vehiclePlate
end

RegisterNetEvent('qb-garages:client:takeOutGarage', function(data)
    QBCore.Functions.TriggerCallback('qb-garages:server:IsSpawnOk', function(spawn)
        if spawn then
            local location = GetSpawnPoint(Config.Garages[data.index])
            if not location then return end
            -- the server decides which vehicle spawns and updates its state/history; it only needs the plate and garage
            QBCore.Functions.TriggerCallback('qb-garages:server:spawnvehicle', function(netId, properties, vehPlate, reason)
                if not netId then
                    QBCore.Functions.Notify(reason or Lang:t('error.not_depot'), 'error', 5000)
                    return
                end
                while not NetworkDoesNetworkIdExist(netId) do Wait(10) end
                local veh = NetworkGetEntityFromNetworkId(netId)
                Citizen.Await(CheckPlate(veh, vehPlate))
                QBCore.Functions.SetVehicleProperties(veh, properties)
                exports[Config.FuelResource]:SetFuel(veh, data.stats.fuel)
                TriggerEvent('vehiclekeys:client:SetOwner', vehPlate)
                if Config.Warp then TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1) end
                if Config.VisuallyDamageCars then doCarDamage(veh, data.stats, properties) end
                SetVehicleEngineOn(veh, true, true, false)
            end, data.plate, data.index, location)
        else
            QBCore.Functions.Notify(Lang:t('error.not_depot'), 'error', 5000)
        end
    end, data.plate, data.type)
end)

-- Housing calls

local houseGarageZones = {}
local listenForKeyHouse = false
local houseComboZones = nil

local function CreateHouseZone(index, garage, zoneType)
    local houseZone = CircleZone:Create(garage.takeVehicle, 5.0, {
        name = zoneType .. '_' .. index,
        debugPoly = false,
        useZ = true,
        data = {
            indexgarage = index,
            type = zoneType,
            category = garage.category
        }
    })

    if houseZone then
        houseGarageZones[#houseGarageZones + 1] = houseZone

        if not houseComboZones then
            houseComboZones = ComboZone:Create(houseGarageZones, { name = 'houseComboZones', debugPoly = false })
        else
            houseComboZones:AddZone(houseZone)
        end
    end

    houseComboZones:onPlayerInOut(function(isPointInside, _, zone)
        if isPointInside then
            listenForKeyHouse = true
            CreateThread(function()
                while listenForKeyHouse do
                    Wait(0)
                    if IsControlJustReleased(0, 38) then
                        if GetVehiclePedIsUsing(PlayerPedId()) ~= 0 then
                            local currentVehicle = GetVehiclePedIsUsing(PlayerPedId())
                            DepositVehicle(currentVehicle, zone.data)
                        else
                            OpenGarageMenu(zone.data)
                        end
                    end
                end
            end)
            exports["karma-interaction"]:showInteraction('E', Lang:t('info.house_garage'))
            --exports['qb-core']:DrawText(Lang:t('info.house_garage'), 'left')
        else
            listenForKeyHouse = false
            exports["karma-interaction"]:hideInteraction()
            --exports['qb-core']:HideText()
        end
    end)
end

local function ZoneExists(zoneName)
    for _, zone in ipairs(houseGarageZones) do
        if zone.name == zoneName then
            return true
        end
    end
    return false
end

local function RemoveHouseZone(zoneName)
    local removedZone = houseComboZones:RemoveZone(zoneName)
    if removedZone then
        removedZone:destroy()
    end
    for index, zone in ipairs(houseGarageZones) do
        if zone.name == zoneName then
            table.remove(houseGarageZones, index)
            break
        end
    end
end

RegisterNetEvent('qb-garages:client:setHouseGarage', function(house, hasKey) -- event sent periodically from housing
    if not house then return end
    local formattedHouseName = string.gsub(string.lower(house), ' ', '')
    local zoneName = 'house_' .. formattedHouseName
    if Config.Garages[formattedHouseName] then
        if hasKey and not ZoneExists(zoneName) then
            CreateHouseZone(formattedHouseName, Config.Garages[formattedHouseName], 'house')
        elseif not hasKey and ZoneExists(zoneName) then
            RemoveHouseZone(zoneName)
        end
    else
        QBCore.Functions.TriggerCallback('qb-garages:server:getHouseGarage', function(garageInfo) -- create garage if not exist
            local garageCoords = json.decode(garageInfo.garage)
            Config.Garages[formattedHouseName] = {
                houseName = house,
                takeVehicle = vector3(garageCoords.x, garageCoords.y, garageCoords.z),
                spawnPoint = {
                    vector4(garageCoords.x, garageCoords.y, garageCoords.z, garageCoords.w or garageCoords.h)
                },
                label = garageInfo.label,
                type = 'house',
                category = Config.VehicleClass['all']
            }
        end, house)
    end
end)

RegisterNetEvent('qb-garages:client:houseGarageConfig', function(houseGarages)
    for _, garageConfig in pairs(houseGarages) do
        local formattedHouseName = string.gsub(string.lower(garageConfig.label), ' ', '')
        if garageConfig.takeVehicle and garageConfig.takeVehicle.x and garageConfig.takeVehicle.y and garageConfig.takeVehicle.z and garageConfig.takeVehicle.w then
            Config.Garages[formattedHouseName] = {
                houseName = garageConfig.houseName or garageConfig.label, -- was `house`, which is not defined in this event
                takeVehicle = vector3(garageConfig.takeVehicle.x, garageConfig.takeVehicle.y, garageConfig.takeVehicle.z),
                spawnPoint = {
                    vector4(garageConfig.takeVehicle.x, garageConfig.takeVehicle.y, garageConfig.takeVehicle.z, garageConfig.takeVehicle.w)
                },
                label = garageConfig.label,
                type = 'house',
                category = Config.VehicleClass['all']
            }
        end
    end
end)

RegisterNetEvent('qb-garages:client:addHouseGarage', function(house, garageInfo) -- event from housing on garage creation
    local formattedHouseName = string.gsub(string.lower(house), ' ', '')
    Config.Garages[formattedHouseName] = {
        houseName = house,
        takeVehicle = vector3(garageInfo.takeVehicle.x, garageInfo.takeVehicle.y, garageInfo.takeVehicle.z),
        spawnPoint = {
            vector4(garageInfo.takeVehicle.x, garageInfo.takeVehicle.y, garageInfo.takeVehicle.z, garageInfo.takeVehicle.w)
        },
        label = garageInfo.label,
        type = 'house',
        category = Config.VehicleClass['all']
    }
end)

-- Handlers

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    CreateBlipsZones()
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    CreateBlipsZones()
end)

RegisterNetEvent('QBCore:Client:OnGangUpdate', function(gang)
    PlayerGang = gang
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    PlayerJob = job
end)
