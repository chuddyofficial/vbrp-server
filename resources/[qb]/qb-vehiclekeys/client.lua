-----------------------
----   Variables   ----
-----------------------
local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })
local KeysList = {}
local isTakingKeys = false
local isCarjacking = false
local canCarjack = true
local AlertSend = false
local lastPickedVehicle = nil
local IsHotwiring = false
local trunkclose = true
local looped = false
local keyInsertedVehicle = nil -- the vehicle net id the physical key is currently "in", if any

local function robKeyLoop()
    if looped then return end

    looped = true
    while true do
        local sleep = 1000
        if LocalPlayer.state.isLoggedIn then
            sleep = 100

            local ped = PlayerPedId()
            local entering = GetVehiclePedIsTryingToEnter(ped)
            local carIsImmune = false
            if entering ~= 0 and not isBlacklistedVehicle(entering) then
                sleep = 2000
                local plate = QBCore.Functions.GetPlate(entering)

                local driver = GetPedInVehicleSeat(entering, -1)
                for _, veh in ipairs(Config.ImmuneVehicles) do
                    if GetEntityModel(entering) == joaat(veh) then
                        carIsImmune = true
                    end
                end
                -- Driven vehicle logic
                if driver ~= 0 and not IsPedAPlayer(driver) and not HasKeys(plate) and not carIsImmune then
                    if IsEntityDead(driver) then
                        if not isTakingKeys then
                            isTakingKeys = true

                            TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(entering), 1)
                            QBCore.Functions.Progressbar('steal_keys', Lang:t('progress.takekeys'), 2500, false, false, {
                                disableMovement = false,
                                disableCarMovement = true,
                                disableMouse = false,
                                disableCombat = true
                            }, {}, {}, {}, function() -- Done
                                TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', plate)
                                isTakingKeys = false
                            end, function()
                                isTakingKeys = false
                            end)
                        end
                    elseif Config.LockNPCDrivingCars then
                        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(entering), 2)
                    else
                        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(entering), 1)
                        TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', plate)

                        --Make passengers flee
                        local pedsInVehicle = GetPedsInVehicle(entering)
                        for _, pedInVehicle in pairs(pedsInVehicle) do
                            if pedInVehicle ~= GetPedInVehicleSeat(entering, -1) then
                                MakePedFlee(pedInVehicle)
                            end
                        end
                    end
                    -- Parked car logic
                elseif driver == 0 and entering ~= lastPickedVehicle and not HasKeys(plate) and not isTakingKeys then
                    QBCore.Functions.TriggerCallback('qb-vehiclekeys:server:checkPlayerOwned', function(playerOwned)
                        if not playerOwned then
                            if Config.LockNPCParkedCars then
                                TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(entering), 2)
                            else
                                TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(entering), 1)
                            end
                        end
                    end, plate)
                end
            end

            -- Hotwiring while in vehicle, also keeps engine off for vehicles you don't own keys to
            if IsPedInAnyVehicle(ped, false) and not IsHotwiring then
                sleep = 1000
                local vehicle = GetVehiclePedIsIn(ped)
                local plate = QBCore.Functions.GetPlate(vehicle)

                if GetPedInVehicleSeat(vehicle, -1) == PlayerPedId() and not HasKeys(plate) and not isBlacklistedVehicle(vehicle) and not AreKeysJobShared(vehicle) then
                    sleep = 0

                    local vehiclePos = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, 1.0, 0.5)
                    DrawText3D(vehiclePos.x, vehiclePos.y, vehiclePos.z, Lang:t('info.skeys'))
                    SetVehicleEngineOn(vehicle, false, false, true)

                    if IsControlJustPressed(0, 74) then
                        Hotwire(vehicle, plate)
                    end
                end
            end

            if Config.CarJackEnable and canCarjack then
                local playerid = PlayerId()
                local aiming, target = GetEntityPlayerIsFreeAimingAt(playerid)
                if aiming and (target ~= nil and target ~= 0) then
                    if DoesEntityExist(target) and IsPedInAnyVehicle(target, false) and not IsEntityDead(target) and not IsPedAPlayer(target) then
                        local targetveh = GetVehiclePedIsIn(target)
                        for _, veh in ipairs(Config.ImmuneVehicles) do
                            if GetEntityModel(targetveh) == joaat(veh) then
                                carIsImmune = true
                            end
                        end
                        if GetPedInVehicleSeat(targetveh, -1) == target and not IsBlacklistedWeapon() then
                            local pos = GetEntityCoords(ped, true)
                            local targetpos = GetEntityCoords(target, true)
                            if #(pos - targetpos) < 5.0 and not carIsImmune then
                                CarjackVehicle(target)
                            end
                        end
                    end
                end
            end
            if entering == 0 and not IsPedInAnyVehicle(ped, false) and GetSelectedPedWeapon(ped) == `WEAPON_UNARMED` then
                looped = false
                break
            end
        end
        Wait(sleep)
    end
end

function isBlacklistedVehicle(vehicle)
    local isBlacklisted = false
    for _, v in ipairs(Config.NoLockVehicles) do
        if joaat(v) == GetEntityModel(vehicle) then
            isBlacklisted = true
            break;
        end
    end
    if Entity(vehicle).state.ignoreLocks or GetVehicleClass(vehicle) == 13 then isBlacklisted = true end
    return isBlacklisted
end

function addNoLockVehicles(model)
    Config.NoLockVehicles[#Config.NoLockVehicles + 1] = model
end

exports('addNoLockVehicles', addNoLockVehicles)

function removeNoLockVehicles(model)
    for k, v in pairs(Config.NoLockVehicles) do
        if v == model then
            Config.NoLockVehicles[k] = nil
        end
    end
end

exports('removeNoLockVehicles', removeNoLockVehicles)



-----------------------
---- Client Events ----
-----------------------
RegisterKeyMapping('togglelocks', Lang:t('info.tlock'), 'keyboard', 'L')
RegisterCommand('togglelocks', function()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        ToggleVehicleLocksWithoutNui(GetVehicle())
    elseif Config.UseKeyfob then
        OpenMenu()
    else
        ToggleVehicleLocksWithoutNui(GetVehicle())
    end
end)

RegisterKeyMapping('engine', Lang:t('info.engine'), 'keyboard', 'G')
RegisterCommand('engine', function()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        local vehicle = GetVehiclePedIsIn(ped, false)
        if GetPedInVehicleSeat(vehicle, -1) ~= ped then return end
        InsertKey(vehicle)
        return
    end

    -- not seated: fall back to the old standing-near toggle for job-shared/legacy flows
    local vehicle = GetVehicle()
    if not vehicle then return end
    ToggleEngine(vehicle)
end)

RegisterKeyMapping('startengine', Lang:t('info.startengine'), 'keyboard', 'RSHIFT')
RegisterCommand('startengine', function()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end
    local vehicle = GetVehiclePedIsIn(ped, false)
    if GetPedInVehicleSeat(vehicle, -1) ~= ped then return end
    StartEngine(vehicle)
end)

RegisterKeyMapping('remotelock', Lang:t('info.remotelock'), 'keyboard', 'U')
RegisterCommand('remotelock', function()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return end -- use L while seated/near, this is the remote/out-of-range fob action

    local vehicle = GetRemoteKeyVehicle()
    if not vehicle then
        QBCore.Functions.Notify(Lang:t('notify.ydhk'), 'error')
        return
    end
    ToggleVehicleLocksWithoutNui(vehicle)
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName == GetCurrentResourceName() and QBCore.Functions.GetPlayerData() ~= {} then
        GetKeys()
    end
end)

-- Handles state right when the player selects their character and location.
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    GetKeys()
end)

-- Resets state on logout, in case of character change.
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    KeysList = {}
    keyInsertedVehicle = nil
end)

RegisterNetEvent('qb-vehiclekeys:client:AddKeys', function(plate)
    KeysList[plate] = true
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end

    local vehicle = GetVehiclePedIsIn(ped)
    local vehicleplate = QBCore.Functions.GetPlate(vehicle)
    if plate ~= vehicleplate then return end

    SetVehicleEngineOn(vehicle, false, false, false)
end)

RegisterNetEvent('qb-vehiclekeys:client:RemoveKeys', function(plate)
    KeysList[plate] = nil

    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end
    local vehicle = GetVehiclePedIsIn(ped, false)
    if QBCore.Functions.GetPlate(vehicle) ~= plate then return end
    if keyInsertedVehicle == NetworkGetNetworkIdFromEntity(vehicle) then
        keyInsertedVehicle = nil
    end
end)

RegisterNetEvent('qb-vehiclekeys:client:ToggleEngine', function()
    local EngineOn = GetIsVehicleEngineRunning(GetVehiclePedIsIn(PlayerPedId()))
    local vehicle = GetVehiclePedIsIn(PlayerPedId(), true)
    if HasKeys(QBCore.Functions.GetPlate(vehicle)) then
        SetVehicleEngineOn(vehicle, not EngineOn, false, true)
    end
end)

RegisterNetEvent('qb-vehiclekeys:client:GiveKeys', function(id)
    local targetVehicle = GetVehicle()
    if not targetVehicle then return end

    local targetPlate = QBCore.Functions.GetPlate(targetVehicle)
    if not HasKeys(targetPlate) then
        QBCore.Functions.Notify(Lang:t('notify.ydhk'), 'error')
        return
    end

    if id and type(id) == 'number' then                             -- Give keys to specific ID
        GiveKeys(id, targetPlate)
    elseif IsPedSittingInVehicle(PlayerPedId(), targetVehicle) then -- Give keys to everyone in vehicle
        local otherOccupants = GetOtherPlayersInVehicle(targetVehicle)
        for p = 1, #otherOccupants do
            TriggerServerEvent('qb-vehiclekeys:server:GiveVehicleKeys', GetPlayerServerId(NetworkGetPlayerIndexFromPed(otherOccupants[p])), targetPlate)
        end
    else -- Give keys to closest player
        GiveKeys(GetPlayerServerId(QBCore.Functions.GetClosestPlayer()), targetPlate)
    end
end)

RegisterNetEvent('QBCore:Client:VehicleInfo', function(data)
    if data.event == 'Entering' then
        robKeyLoop()
    end
end)

RegisterNetEvent('qb-weapons:client:DrawWeapon', function()
    Wait(2000)
    robKeyLoop()
end)

-- Lockpicking: minigame by vbrp-lockpick. The server picks the tier, validates the attempt, unlocks the
-- vehicle and decides if the pick breaks. This side only plays the animation, the minigame and the effects.
local isLockpicking = false
local lockpickSerial = 0

local function LockpickDispatch(vehicle)
    if GetResourceState('ps-dispatch') ~= 'started' then return false end
    local ok = pcall(function()
        exports['ps-dispatch']:CustomAlert({
            message = 'Vehicle break-in',
            dispatchCode = 'vehiclebreakin',
            code = '10-35',
            icon = 'fas fa-car-burst',
            priority = 2,
            coords = GetEntityCoords(PlayerPedId()),
            model = GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(vehicle))),
            plate = QBCore.Functions.GetPlate(vehicle),
            radius = 0,
            sprite = 225,
            color = 1,
            scale = 1.0,
            length = 3,
            flash = true,
            jobs = { 'leo' },
        })
    end)
    return ok
end

local function LockpickAlert(vehicle, success)
    if AlertSend then return end
    local chance = Config.PoliceAlertChance
    local hour = GetClockHours()
    if hour >= 1 and hour <= 6 then chance = Config.PoliceNightAlertChance end
    if success then chance = chance * (Config.LockpickAlertSuccessMult or 0.5) end
    if math.random() > chance then return end

    AlertSend = true
    SetTimeout(Config.AlertCooldown, function() AlertSend = false end)
    if vehicle == 0 or not LockpickDispatch(vehicle) then
        TriggerServerEvent('police:server:policeAlert', Lang:t('info.palert') .. 'lockpick')
    end
end

RegisterNetEvent('lockpicks:UseLockpick', function(isAdvanced)
    if isLockpicking then return end
    if GetResourceState('vbrp-lockpick') ~= 'started' then
        QBCore.Functions.Notify(Lang:t('notify.lpmissing'), 'error')
        return
    end

    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        QBCore.Functions.Notify(Lang:t('notify.lpinside'), 'primary')
        return
    end

    local pos = GetEntityCoords(ped)
    local vehicle = QBCore.Functions.GetClosestVehicle()
    if vehicle == nil or vehicle == 0 or #(pos - GetEntityCoords(vehicle)) > Config.LockpickDistance then
        QBCore.Functions.Notify(Lang:t('notify.vehclose'), 'error')
        return
    end
    if isBlacklistedVehicle(vehicle) then
        QBCore.Functions.Notify(Lang:t('notify.lpnolock'), 'error')
        return
    end
    if HasKeys(QBCore.Functions.GetPlate(vehicle)) then
        QBCore.Functions.Notify(Lang:t('notify.lpownkeys'), 'primary')
        return
    end
    if GetVehicleDoorLockStatus(vehicle) < 2 then
        QBCore.Functions.Notify(Lang:t('notify.lpnotlocked'), 'primary')
        return
    end

    isLockpicking = true
    lockpickSerial = lockpickSerial + 1
    local serial = lockpickSerial
    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    local advanced = isAdvanced and true or false

    QBCore.Functions.TriggerCallback('qb-vehiclekeys:server:lockpickStart', function(res)
        CreateThread(function()
            if not res or not res.ok then
                isLockpicking = false
                if res and res.msg then QBCore.Functions.Notify(Lang:t('notify.' .. res.msg), 'error') end
                return
            end

            local dict, clip = Config.LockpickAnim.Dict, Config.LockpickAnim.Clip
            TaskTurnPedToFaceEntity(ped, vehicle, 600)
            Wait(400)
            loadAnimDict(dict)
            TaskPlayAnim(ped, dict, clip, 8.0, -8.0, -1, 49, 0, false, false, false)

            exports['vbrp-lockpick']:StartAsync(res.tier, {
                durability = advanced and Config.AdvancedDurability or 1.0,
                label = advanced and 'Advanced Lockpick' or 'Lockpick',
            })

            StopAnimTask(ped, dict, clip, 1.0)
            TriggerServerEvent('qb-vehiclekeys:server:lockpickDone', netId)

            -- failsafe in case the outcome event never arrives
            Wait(5000)
            if lockpickSerial == serial then isLockpicking = false end
        end)
    end, netId, advanced, GetVehicleClass(vehicle))
end)

RegisterNetEvent('qb-vehiclekeys:client:lockpickOutcome', function(netId, success, reason, broke)
    isLockpicking = false
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not vehicle or not DoesEntityExist(vehicle) then vehicle = 0 end

    TriggerServerEvent('hud:server:GainStress', math.random(1, 4))

    if success then
        if vehicle ~= 0 then lastPickedVehicle = vehicle end
        QBCore.Functions.Notify(Lang:t('notify.vlockpick'), 'success')
        QBCore.Functions.Notify(Lang:t('notify.lphotwire'), 'primary')
        LockpickAlert(vehicle, true)
    elseif reason ~= 'cancel' then
        QBCore.Functions.Notify(Lang:t(reason == 'snap' and 'notify.lpsnap' or 'notify.lpfail'), 'error')
        if vehicle ~= 0 and math.random() <= (Config.LockpickAlarmChance or 0) then
            SetVehicleAlarm(vehicle, true)
            StartVehicleAlarm(vehicle)
        end
        LockpickAlert(vehicle, false)
    end

    if broke then QBCore.Functions.Notify(Lang:t('notify.lpbroke'), 'error') end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then isLockpicking = false end
end)

-- Backwards Compatibility ONLY -- Remove at some point --
RegisterNetEvent('vehiclekeys:client:SetOwner', function(plate)
    TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', plate)
end)
-- Backwards Compatibility ONLY -- Remove at some point --

-----------------------
----   Functions   ----
-----------------------
function OpenMenu()
    TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 0.5, 'key', 0.3)
    SendNUIMessage({ casemenue = 'open' })
    SetNuiFocus(true, true)
end

function ToggleEngine(veh)
    if not veh then return end

    if isBlacklistedVehicle(veh) then return end

    if not HasKeys(QBCore.Functions.GetPlate(veh)) and not AreKeysJobShared(veh) then return end

    local EngineOn = GetIsVehicleEngineRunning(veh)
    if EngineOn then
        SetVehicleEngineOn(veh, false, false, true)
    else
        SetVehicleEngineOn(veh, true, true, true)
    end
end

-- Ignition flow: G inserts the physical key (must hold the item / have keys), Right Shift then starts the engine.
function InsertKey(veh)
    if not veh then return end
    if isBlacklistedVehicle(veh) then return end

    local plate = QBCore.Functions.GetPlate(veh)
    if not HasKeys(plate) and not AreKeysJobShared(veh) then
        QBCore.Functions.Notify(Lang:t('notify.ydhk'), 'error')
        return
    end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    if keyInsertedVehicle == netId then
        -- key already in, pulling it back out kills the engine
        keyInsertedVehicle = nil
        if GetIsVehicleEngineRunning(veh) then
            SetVehicleEngineOn(veh, false, false, true)
        end
        QBCore.Functions.Notify(Lang:t('notify.keyremoved'), 'primary')
        return
    end

    keyInsertedVehicle = netId
    QBCore.Functions.Notify(Lang:t('notify.keyinserted'), 'primary')
end

function StartEngine(veh)
    if not veh then return end
    if isBlacklistedVehicle(veh) then return end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    if keyInsertedVehicle ~= netId then
        QBCore.Functions.Notify(Lang:t('notify.nokeyinserted'), 'error')
        return
    end

    local plate = QBCore.Functions.GetPlate(veh)
    if not HasKeys(plate) and not AreKeysJobShared(veh) then
        keyInsertedVehicle = nil
        return
    end

    if GetIsVehicleEngineRunning(veh) then return end

    if GetResourceState('cdn-fuel') == 'started' and GetVehicleFuelLevel(veh) <= 0.0 then
        QBCore.Functions.Notify(Lang:t('notify.nofuel'), 'error')
        return
    end

    SetVehicleEngineOn(veh, true, true, true)
end

-- Clears the "key inserted" state once the player leaves the vehicle it was inserted into.
CreateThread(function()
    while true do
        Wait(1000)
        if keyInsertedVehicle then
            local ped = PlayerPedId()
            local inVehicle = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nil
            local stillInside = inVehicle and NetworkGetNetworkIdFromEntity(inVehicle) == keyInsertedVehicle
            if not stillInside then
                keyInsertedVehicle = nil
            end
        end
    end
end)

-- Finds the nearest vehicle the player holds keys for within Config.RemoteKeyDist, regardless of GetVehicle()'s tighter proximity gate.
function GetRemoteKeyVehicle()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local vehicles = GetGamePool('CVehicle')
    local closestVehicle, closestDistance = nil, Config.RemoteKeyDist

    for i = 1, #vehicles do
        local veh = vehicles[i]
        local plate = QBCore.Functions.GetPlate(veh)
        if HasKeys(plate) or AreKeysJobShared(veh) then
            local distance = #(pos - GetEntityCoords(veh))
            if distance <= closestDistance then
                closestVehicle = veh
                closestDistance = distance
            end
        end
    end

    return closestVehicle
end

function ToggleVehicleLocksWithoutNui(veh)
    if not veh then return end

    if isBlacklistedVehicle(veh) then
        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(veh), 1)
        return
    end

    if not HasKeys(QBCore.Functions.GetPlate(veh)) and not AreKeysJobShared(veh) then
        QBCore.Functions.Notify(Lang:t('notify.ydhk'), 'error')
        return
    end

    local ped = PlayerPedId()
    local vehLockStatus, curVeh = GetVehicleDoorLockStatus(veh), GetVehiclePedIsIn(ped, false)
    local object = 0

    if curVeh == 0 then
        if Config.LockToggleAnimation.Prop then
            object = CreateObject(joaat(Config.LockToggleAnimation.Prop), 0, 0, 0, true, true, true)
            while not DoesEntityExist(object) do Wait(1) end
            AttachEntityToEntity(object, ped, GetPedBoneIndex(ped, Config.LockToggleAnimation.PropBone),
                0.1, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
        end

        loadAnimDict(Config.LockToggleAnimation.AnimDict)
        TaskPlayAnim(ped, Config.LockToggleAnimation.AnimDict, Config.LockToggleAnimation.Anim, 8.0, -8.0, -1, 52, 0, false, false, false)
        TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 5.0, Config.LockAnimSound, 0.5)
    end

    Citizen.CreateThread(function()
        if curVeh == 0 then Wait(Config.LockToggleAnimation.WaitTime) end
        if IsEntityPlayingAnim(ped, Config.LockToggleAnimation.AnimDict, Config.LockToggleAnimation.Anim, 3) then
            StopAnimTask(ped, Config.LockToggleAnimation.AnimDict, Config.LockToggleAnimation.Anim, 8.0)
        end
        TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 5, Config.LockToggleSound, 0.3)

        if object ~= 0 and DoesEntityExist(object) then
            DeleteObject(object)
            object = 0
        end
    end)

    NetworkRequestControlOfEntity(veh)
    if vehLockStatus == 1 then
        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(veh), 2)
        QBCore.Functions.Notify(Lang:t('notify.vlock'), 'primary')
    else
        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(veh), 1)
        QBCore.Functions.Notify(Lang:t('notify.vunlock'), 'success')
    end

    SetVehicleLights(veh, 2)
    Wait(250)
    SetVehicleLights(veh, 1)
    Wait(200)
    SetVehicleLights(veh, 0)
    Wait(300)
    ClearPedTasks(ped)
end

function GiveKeys(id, plate)
    local distance = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(GetPlayerPed(GetPlayerFromServerId(id))))
    if distance <= 0.0 or distance >= 1.5 then
        QBCore.Functions.Notify(Lang:t('notify.nonear'), 'error')
        return
    end

    TriggerServerEvent('qb-vehiclekeys:server:GiveVehicleKeys', id, plate)
end

function GetKeys()
    QBCore.Functions.TriggerCallback('qb-vehiclekeys:server:GetVehicleKeys', function(keysList)
        KeysList = keysList
    end)
end

function HasKeys(plate)
    return KeysList[plate]
end

exports('HasKeys', HasKeys)

function loadAnimDict(dict)
    while not HasAnimDictLoaded(dict) do
        RequestAnimDict(dict)
        Wait(0)
    end
end

-- If in vehicle returns that, otherwise tries 3 different raycasts to get the vehicle they are facing.
-- Raycasts picture: https://i.imgur.com/FRED0kV.png

function GetVehicle()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local vehicle = GetVehiclePedIsIn(PlayerPedId())
    while vehicle == 0 do
        vehicle = QBCore.Functions.GetClosestVehicle()
        if #(pos - GetEntityCoords(vehicle)) > Config.LockToggleDist then
            -- TODO: Assess adding vehicle or nil here.
            return
        end
    end
    if not IsEntityAVehicle(vehicle) then vehicle = nil end
    return vehicle
end

function AreKeysJobShared(veh)
    local vehName = GetDisplayNameFromVehicleModel(GetEntityModel(veh))
    local vehPlate = QBCore.Functions.GetPlate(veh)
    local jobName = QBCore.Functions.GetPlayerData().job.name
    local onDuty = QBCore.Functions.GetPlayerData().job.onduty
    for job, v in pairs(Config.SharedKeys) do
        if job == jobName then
            if Config.SharedKeys[job].requireOnduty and not onDuty then return false end
            for _, vehicle in pairs(v.vehicles) do
                if string.upper(vehicle) == string.upper(vehName) then
                    if not HasKeys(vehPlate) then
                        TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', vehPlate)
                    end
                    return true
                end
            end
        end
    end
    return false
end

function ToggleVehicleLocks(veh)
    if not veh then return end

    if isBlacklistedVehicle(veh) then
        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(veh), 1)
        return
    end

    if not HasKeys(QBCore.Functions.GetPlate(veh)) and not AreKeysJobShared(veh) then
        QBCore.Functions.Notify(Lang:t('notify.ydhk'), 'error')
        return
    end

    local ped = PlayerPedId()
    local vehLockStatus = GetVehicleDoorLockStatus(veh)
    loadAnimDict('anim@mp_player_intmenu@key_fob@')
    TaskPlayAnim(ped, 'anim@mp_player_intmenu@key_fob@', 'fob_click', 3.0, 3.0, -1, 49, 0, false, false, false)
    TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 5, 'lock', 0.3)
    NetworkRequestControlOfEntity(veh)
    while NetworkGetEntityOwner(veh) ~= 128 do
        NetworkRequestControlOfEntity(veh)
        Wait(0)
    end
    if vehLockStatus == 1 then
        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(veh), 2)
        QBCore.Functions.Notify(Lang:t('notify.vlock'), 'primary')
    end
    SetVehicleLights(veh, 2)
    Wait(250)
    SetVehicleLights(veh, 1)
    Wait(200)
    SetVehicleLights(veh, 0)
    Wait(300)
    ClearPedTasks(ped)
end

function ToggleVehicleunLocks(veh)
    if not veh then return end

    if isBlacklistedVehicle(veh) then
        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(veh), 1)
        return
    end

    if not HasKeys(QBCore.Functions.GetPlate(veh)) and not AreKeysJobShared(veh) then
        QBCore.Functions.Notify(Lang:t('notify.ydhk'), 'error')
        return
    end

    local ped = PlayerPedId()
    local vehLockStatus = GetVehicleDoorLockStatus(veh)
    loadAnimDict('anim@mp_player_intmenu@key_fob@')
    TaskPlayAnim(ped, 'anim@mp_player_intmenu@key_fob@', 'fob_click', 3.0, 3.0, -1, 49, 0, false, false, false)
    TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 5, 'lock', 0.3)
    NetworkRequestControlOfEntity(veh)
    if vehLockStatus == 2 then
        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(veh), 1)
        QBCore.Functions.Notify(Lang:t('notify.vunlock'), 'success')
    end
    SetVehicleLights(veh, 2)
    Wait(250)
    SetVehicleLights(veh, 1)
    Wait(200)
    SetVehicleLights(veh, 0)
    Wait(300)
    ClearPedTasks(ped)
end

function ToggleVehicleTrunk(veh)
    if not veh then return end

    if isBlacklistedVehicle(veh) then
        TriggerServerEvent('qb-vehiclekeys:server:setVehLockState', NetworkGetNetworkIdFromEntity(veh), 1)
        return
    end

    if not HasKeys(QBCore.Functions.GetPlate(veh)) and not AreKeysJobShared(veh) then
        QBCore.Functions.Notify(Lang:t('notify.ydhk'), 'error')
        return
    end

    local ped = PlayerPedId()
    local boot = GetEntityBoneIndexByName(GetVehiclePedIsIn(PlayerPedId(), false), 'boot')
    loadAnimDict('anim@mp_player_intmenu@key_fob@')
    TaskPlayAnim(ped, 'anim@mp_player_intmenu@key_fob@', 'fob_click', 3.0, 3.0, -1, 49, 0, false, false, false)
    TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 5, 'lock', 0.3)
    NetworkRequestControlOfEntity(veh)

    if boot == -1 and not DoesEntityExist(veh) then return end

    SetVehicleLights(veh, 2)
    Wait(150)
    SetVehicleLights(veh, 0)
    Wait(150)
    SetVehicleLights(veh, 2)
    Wait(150)
    SetVehicleLights(veh, 0)
    Wait(150)
    if trunkclose then
        SetVehicleDoorOpen(veh, 5)
    else
        SetVehicleDoorShut(veh, 5)
    end
    trunkclose = not trunkclose
    ClearPedTasks(ped)
end

function GetOtherPlayersInVehicle(vehicle)
    local otherPeds = {}
    for seat = -1, GetVehicleModelNumberOfSeats(GetEntityModel(vehicle)) - 2 do
        local pedInSeat = GetPedInVehicleSeat(vehicle, seat)
        if IsPedAPlayer(pedInSeat) and pedInSeat ~= PlayerPedId() then
            otherPeds[#otherPeds + 1] = pedInSeat
        end
    end
    return otherPeds
end

function GetPedsInVehicle(vehicle)
    local otherPeds = {}
    for seat = -1, GetVehicleModelNumberOfSeats(GetEntityModel(vehicle)) - 2 do
        local pedInSeat = GetPedInVehicleSeat(vehicle, seat)
        if not IsPedAPlayer(pedInSeat) and pedInSeat ~= 0 then
            otherPeds[#otherPeds + 1] = pedInSeat
        end
    end
    return otherPeds
end

function IsBlacklistedWeapon()
    local weapon = GetSelectedPedWeapon(PlayerPedId())
    if weapon == nil then return false end

    for _, v in pairs(Config.NoCarjackWeapons) do
        if weapon == joaat(v) then
            return true
        end
    end
    return false
end

local HotwireTiers = { 'easy', 'medium', 'hard', 'expert' }

local function HotwireTier(vehicle)
    local tier = Config.ClassTiers[GetVehicleClass(vehicle)] or Config.DefaultVehicleTier or 'medium'
    local idx = 2
    for i, t in ipairs(HotwireTiers) do if t == tier then idx = i end end
    idx = math.max(1, math.min(#HotwireTiers, idx + (Config.HotwireTierShift or 0)))
    return HotwireTiers[idx]
end

local function HotwireRun(vehicle, plate)
    local ped = PlayerPedId()
    local dict, clip = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', 'machinic_loop_mechandplayer'
    local usedMinigame = false

    -- Step 1: bridge the wires (minigame). Passing guarantees the keys after a shorter wiring time.
    if Config.HotwireMinigame and GetResourceState('vbrp-lockpick') == 'started' then
        usedMinigame = true
        loadAnimDict(dict)
        TaskPlayAnim(ped, dict, clip, 8.0, -8.0, -1, 49, 0, false, false, false)
        local ok, why = exports['vbrp-lockpick']:StartAsync(HotwireTier(vehicle), { label = 'Hotwire' })
        StopAnimTask(ped, dict, clip, 1.0)
        if not ok then
            if why ~= 'cancel' then
                TriggerServerEvent('hud:server:GainStress', math.random(1, 4))
                QBCore.Functions.Notify(Lang:t('notify.fvlockpick'), 'error')
                SetVehicleAlarm(vehicle, true)
                SetVehicleAlarmTimeLeft(vehicle, 6000)
                AttemptPoliceAlert('steal')
                Wait(Config.TimeBetweenHotwires)
            end
            IsHotwiring = false
            return
        end
    end

    -- Step 2: wiring time (progress bar), same flow as before
    local hotwireTime
    if usedMinigame then
        hotwireTime = math.random(Config.minHotwireTimeMinigame, Config.maxHotwireTimeMinigame)
    else
        hotwireTime = math.random(Config.minHotwireTime, Config.maxHotwireTime)
    end

    SetVehicleAlarm(vehicle, true)
    SetVehicleAlarmTimeLeft(vehicle, hotwireTime)
    QBCore.Functions.Progressbar('hotwire_vehicle', Lang:t('progress.hskeys'), hotwireTime, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true
    }, {
        animDict = dict,
        anim = clip,
        flags = 16
    }, {}, {}, function() -- Done
        StopAnimTask(ped, dict, clip, 1.0)
        TriggerServerEvent('hud:server:GainStress', math.random(1, 4))
        if usedMinigame or math.random() <= Config.HotwireChance then
            TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', plate)
        else
            QBCore.Functions.Notify(Lang:t('notify.fvlockpick'), 'error')
        end
        Wait(Config.TimeBetweenHotwires)
        IsHotwiring = false
    end, function() -- Cancel
        StopAnimTask(ped, dict, clip, 1.0)
        IsHotwiring = false
    end)
    SetTimeout(10000, function()
        AttemptPoliceAlert('steal')
    end)
end

function Hotwire(vehicle, plate)
    if IsHotwiring then return end
    IsHotwiring = true -- set immediately so the key loop cannot start a second attempt
    CreateThread(function() HotwireRun(vehicle, plate) end)
end

function CarjackVehicle(target)
    if not Config.CarJackEnable then return end

    isCarjacking = true
    canCarjack = false
    loadAnimDict('mp_am_hold_up')
    local vehicle = GetVehiclePedIsUsing(target)
    local occupants = GetPedsInVehicle(vehicle)
    for p = 1, #occupants do
        local ped = occupants[p]
        CreateThread(function()
            TaskPlayAnim(ped, 'mp_am_hold_up', 'holdup_victim_20s', 8.0, -8.0, -1, 49, 0, false, false, false)
            PlayPain(ped, 6, 0)
            FreezeEntityPosition(vehicle, true)
            SetVehicleUndriveable(vehicle, true)
        end)
        Wait(math.random(200, 500))
    end
    -- Cancel progress bar if: Ped dies during robbery, car gets too far away
    CreateThread(function()
        while isCarjacking do
            local distance = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(target))
            if IsPedDeadOrDying(target) or distance > 7.5 then
                TriggerEvent('progressbar:client:cancel')
                FreezeEntityPosition(vehicle, false)
                SetVehicleUndriveable(vehicle, false)
            end
            Wait(100)
        end
    end)
    QBCore.Functions.Progressbar('rob_keys', Lang:t('progress.acjack'), Config.CarjackingTime, false, true, {}, {}, {}, {}, function()
        local hasWeapon, weaponHash = GetCurrentPedWeapon(PlayerPedId(), true)
        if not hasWeapon or not isCarjacking then return end

        local carjackChance
        if Config.CarjackChance[tostring(GetWeapontypeGroup(weaponHash))] then
            carjackChance = Config.CarjackChance[tostring(GetWeapontypeGroup(weaponHash))]
        else
            carjackChance = 0.5
        end

        if math.random() <= carjackChance then
            local plate = QBCore.Functions.GetPlate(vehicle)
            for p = 1, #occupants do
                local ped = occupants[p]
                CreateThread(function()
                    FreezeEntityPosition(vehicle, false)
                    SetVehicleUndriveable(vehicle, false)
                    TaskLeaveVehicle(ped, vehicle, 0)
                    PlayPain(ped, 6, 0)
                    Wait(1250)
                    ClearPedTasksImmediately(ped)
                    PlayPain(ped, math.random(7, 8), 0)
                    MakePedFlee(ped)
                end)
            end
            TriggerServerEvent('hud:server:GainStress', math.random(1, 4))
            TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', plate)
        else
            QBCore.Functions.Notify(Lang:t('notify.cjackfail'), 'error')
            FreezeEntityPosition(vehicle, false)
            SetVehicleUndriveable(vehicle, false)
            MakePedFlee(target)
            TriggerServerEvent('hud:server:GainStress', math.random(1, 4))
        end
        isCarjacking = false
        Wait(2000)
        AttemptPoliceAlert('carjack')
        Wait(Config.DelayBetweenCarjackings)
        canCarjack = true
    end, function()
        MakePedFlee(target)
        isCarjacking = false
        Wait(Config.DelayBetweenCarjackings)
        canCarjack = true
    end)
end

function AttemptPoliceAlert(type)
    if AlertSend then return end

    local chance = Config.PoliceAlertChance
    if GetClockHours() >= 1 and GetClockHours() <= 6 then
        chance = Config.PoliceNightAlertChance
    end
    if math.random() <= chance then
        TriggerServerEvent('police:server:policeAlert', Lang:t('info.palert') .. type)
    end
    AlertSend = true
    SetTimeout(Config.AlertCooldown, function()
        AlertSend = false
    end)
end

function MakePedFlee(ped)
    SetPedFleeAttributes(ped, 0, 0)
    TaskReactAndFleePed(ped, PlayerPedId())
end

function DrawText3D(x, y, z, text)
    SetTextScale(0.35, 0.35)
    if GetConvar('qb_locale', 'en') == 'en' then
        SetTextFont(4)
    else
        SetTextFont(1)
    end
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 215)
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(text)
    SetDrawOrigin(x, y, z, 0)
    DrawText(0.0, 0.0)
    local factor = (string.len(text)) / 370
    DrawRect(0.0, 0.0 + 0.0125, 0.017 + factor, 0.03, 0, 0, 0, 75)
    ClearDrawOrigin()
end

-----------------------
----   NUICallback   ----
-----------------------
RegisterNUICallback('closui', function()
    SetNuiFocus(false, false)
end)

RegisterNUICallback('unlock', function()
    ToggleVehicleunLocks(GetVehicle())
    SetNuiFocus(false, false)
end)

RegisterNUICallback('lock', function()
    ToggleVehicleLocks(GetVehicle())
    SetNuiFocus(false, false)
end)

RegisterNUICallback('trunk', function()
    ToggleVehicleTrunk(GetVehicle())
    SetNuiFocus(false, false)
end)

RegisterNUICallback('engine', function()
    ToggleEngine(GetVehicle())
    SetNuiFocus(false, false)
end)
