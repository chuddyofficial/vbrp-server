local QBCore = exports['qb-core']:GetCoreObject()

local inBoost = false

local function isEligibleVehicle(veh)
    if not DoesEntityExist(veh) then return false end
    if not IsEntityAVehicle(veh) then return false end
    if IsPedAPlayer(GetPedInVehicleSeat(veh, -1)) then return false end -- occupied by a player
    if GetResourceState('qb-vehiclekeys') == 'started' then
        local plate = QBCore.Functions.GetPlate(veh)
        if exports['qb-vehiclekeys']:HasKeys(plate) then return false end -- don't let players "boost" their own car
    end
    if Config.ExcludedVehicleClasses[GetVehicleClass(veh)] then return false end
    return true
end

local function findNearbyVehicle()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local vehicles = GetGamePool('CVehicle')
    local closest, closestDistance = nil, 5.0

    for i = 1, #vehicles do
        local veh = vehicles[i]
        if isEligibleVehicle(veh) then
            local distance = #(pos - GetEntityCoords(veh))
            if distance <= closestDistance then
                closest = veh
                closestDistance = distance
            end
        end
    end

    return closest
end

local stageLabels = {
    'Bypassing alarm...',
    'Cracking ignition lock...',
    'Rerouting immobilizer...',
}

-- resolved by the 'hackResult' NUI callback once the player finishes (or fails/times out) the current stage
local pendingHackResolve = nil

RegisterNUICallback('hackResult', function(data, cb)
    if pendingHackResolve then
        local resolve = pendingHackResolve
        pendingHackResolve = nil
        resolve(data and data.success or false)
    end
    cb('ok')
end)

local function runHackStage(stageCfg)
    local p = promise.new()
    pendingHackResolve = function(success) p:resolve(success) end
    SendNUIMessage({ action = 'startHack', nodeCount = stageCfg.nodeCount, memorizeTime = stageCfg.memorizeTime, inputTime = stageCfg.inputTime, flashTime = stageCfg.flashTime })
    return Citizen.Await(p)
end

local function runHackSequence()
    local total = #Config.HackStages
    for i, stageCfg in ipairs(Config.HackStages) do
        SendNUIMessage({
            action = 'progress',
            status = stageLabels[i] or ('Stage ' .. i .. '...'),
            percent = math.floor(((i - 1) / total) * 100),
            stageIndex = i,
            stageTotal = total,
        })
        Wait(600)

        local success = runHackStage(stageCfg)
        if not success then
            SendNUIMessage({ action = 'stageResult', ok = false, text = 'Stage ' .. i .. ' failed - alarm tripped.' })
            return false
        end
        SendNUIMessage({ action = 'stageResult', ok = true, text = 'Stage ' .. i .. ' cleared.', percent = math.floor((i / total) * 100) })
        Wait(500)
    end
    return true
end

local function startBoost(vehicle)
    if inBoost then return end
    inBoost = true

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    local plate = QBCore.Functions.GetPlate(vehicle)

    -- the terminal is a real interactive minigame now, so it needs mouse focus for the hacking grid
    SendNUIMessage({ action = 'open', plate = plate })
    SetNuiFocus(true, true)

    CreateThread(function()
        Wait(200) -- let the NUI render before the first stage pops
        local success = runHackSequence()

        SetNuiFocus(false, false)
        SendNUIMessage({ action = 'close' })

        if not success then
            QBCore.Functions.Notify('You botched it and backed off.', 'error')
            inBoost = false
            return
        end

        if not DoesEntityExist(vehicle) then
            QBCore.Functions.Notify('The car is gone.', 'error')
            inBoost = false
            return
        end

        local ped = PlayerPedId()
        if #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) > Config.MaxDistance then
            QBCore.Functions.Notify('You wandered too far from the car.', 'error')
            inBoost = false
            return
        end

        TriggerServerEvent('qb-carboost:server:completeBoost', netId, plate)
        inBoost = false
    end)
end

RegisterNetEvent('qb-carboost:client:use', function()
    if inBoost then
        QBCore.Functions.Notify('Already working on something.', 'error')
        return
    end

    local vehicle = findNearbyVehicle()
    if not vehicle then
        QBCore.Functions.Notify('No vehicle nearby to boost.', 'error')
        return
    end

    startBoost(vehicle)
end)

local function findAnyNearbyVehicle()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local vehicles = GetGamePool('CVehicle')
    local closest, closestDistance = nil, 3.0

    for i = 1, #vehicles do
        local veh = vehicles[i]
        if DoesEntityExist(veh) and IsEntityAVehicle(veh) then
            local distance = #(pos - GetEntityCoords(veh))
            if distance <= closestDistance then
                closest = veh
                closestDistance = distance
            end
        end
    end

    return closest
end

RegisterNetEvent('qb-carboost:client:useForger', function()
    local vehicle = findAnyNearbyVehicle()
    if not vehicle then
        QBCore.Functions.Notify('No vehicle nearby.', 'error')
        return
    end

    local plate = QBCore.Functions.GetPlate(vehicle)
    local netId = NetworkGetNetworkIdFromEntity(vehicle)

    QBCore.Functions.Progressbar('qb_carboost_forge', 'Printing key...', 4000, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true,
    }, {}, {}, {}, function() -- done
        TriggerServerEvent('qb-carboost:server:forgeKey', netId, plate)
    end, function() -- cancelled
        QBCore.Functions.Notify('Cancelled.', 'error')
    end)
end)

RegisterNetEvent('qb-carboost:client:triggerDispatch', function()
    if GetResourceState('ps-dispatch') ~= 'started' then return end
    -- VehicleTheft() reads the vehicle the player is currently seated in; boosting doesn't require
    -- staying inside the car, so only fire the alert if that's still true when the boost completes.
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        exports['ps-dispatch']:VehicleTheft()
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    if inBoost then
        SetNuiFocus(false, false)
    end
end)
