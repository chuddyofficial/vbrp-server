-- ============================================================================
--  qb-towjob  -  client
--  The server owns the truck, the call, the target car, the timers and the pay.
--  This file only: shows the desk / depot, draws blips, applies cosmetics, runs progress bars
--  and attaches / detaches the car. It never sends money, distances or rewards.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

local PlayerJob = {}
local Truck = { net = nil, ent = nil, seen = false, plate = nil }
local Session = nil       -- { kind, task, label, x, y, z, dest, state, net, ent, gen }
local Gen = 0             -- bumps on every new / ended call so stale async work can bail out
local Busy = false        -- a progress bar ticket is running
local Blips = { call = nil, dest = nil, hq = nil, depot = nil }
local DeskPed = nil
local ManualTow = nil     -- vehicle carried by /tow outside of a dispatch call (local only, no pay)
local Elements = false

local ZONE_DEPOT = 'qbtow_depot'
local DESK_MODEL = joaat('s_m_m_autoshop_01')

-- ---------------------------------------------------------------------------
--  Helpers
-- ---------------------------------------------------------------------------
local function notify(msg, kind, ms)
    QBCore.Functions.Notify(msg, kind or 'primary', ms or 5000)
end

local function isTowJob()
    return PlayerJob and PlayerJob.name == 'tow'
end

local function onDuty()
    return isTowJob() and PlayerJob.onduty
end

local function loadModel(model)
    if HasModelLoaded(model) then return true end
    RequestModel(model)
    local t = GetGameTimer() + 8000
    while not HasModelLoaded(model) and GetGameTimer() < t do Wait(25) end
    return HasModelLoaded(model)
end

local function loadDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local t = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(25) end
    return HasAnimDictLoaded(dict)
end

local function resolveVeh(netId, ms)
    local limit = GetGameTimer() + (ms or 10000)
    while GetGameTimer() < limit do
        if NetworkDoesNetworkIdExist(netId) then
            local e = NetworkGetEntityFromNetworkId(netId)
            if e and e ~= 0 and DoesEntityExist(e) then return e end
        end
        Wait(100)
    end
    return nil
end

local function takeControl(ent, ms)
    if not DoesEntityExist(ent) then return false end
    local limit = GetGameTimer() + (ms or 3000)
    while not NetworkHasControlOfEntity(ent) and GetGameTimer() < limit do
        NetworkRequestControlOfEntity(ent)
        Wait(50)
    end
    return NetworkHasControlOfEntity(ent)
end

local function removeBlip(key)
    if Blips[key] and DoesBlipExist(Blips[key]) then RemoveBlip(Blips[key]) end
    Blips[key] = nil
end

local function routeBlip(x, y, z, sprite, colour, text)
    local b = AddBlipForCoord(x, y, z)
    SetBlipSprite(b, sprite)
    SetBlipColour(b, colour)
    SetBlipScale(b, 0.8)
    SetBlipRoute(b, true)
    SetBlipRouteColour(b, colour)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandSetBlipName(b)
    return b
end

local function staticBlip(coords, sprite, text)
    local b = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(b, sprite)
    SetBlipDisplay(b, 4)
    SetBlipScale(b, 0.6)
    SetBlipAsShortRange(b, true)
    SetBlipColour(b, 15)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandSetBlipName(b)
    return b
end

local function isTowVehicle(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end
    for k in pairs(Config.Vehicles) do
        if GetEntityModel(vehicle) == joaat(k) then return true end
    end
    return false
end

local function getVehicleInDirection(from, to)
    local ray = CastRayPointToPoint(from.x, from.y, from.z, to.x, to.y, to.z, 10, PlayerPedId(), 0)
    local _, _, _, _, vehicle = GetRaycastResult(ray)
    return vehicle
end

local function truckEntity()
    if Truck.ent and DoesEntityExist(Truck.ent) then return Truck.ent end
    if Truck.net and NetworkDoesNetworkIdExist(Truck.net) then
        local e = NetworkGetEntityFromNetworkId(Truck.net)
        if e and e ~= 0 and DoesEntityExist(e) then Truck.ent = e; return e end
    end
    return nil
end

-- ---------------------------------------------------------------------------
--  Attach / detach (visual only, the server measures the real distances)
-- ---------------------------------------------------------------------------
local function attachTo(target, truck)
    takeControl(target, 3000)
    local off = Config.AttachOffset
    AttachEntityToEntity(target, truck, GetEntityBoneIndexByName(truck, 'bodyshell'),
        off.x, off.y, off.z, 0, 0, 0, 1, 1, 0, 1, 0, 1)
    FreezeEntityPosition(target, true)
end

local function detachFrom(target, truck)
    if not target or not DoesEntityExist(target) then return end
    takeControl(target, 3000)
    FreezeEntityPosition(target, false)
    if truck and DoesEntityExist(truck) then
        AttachEntityToEntity(target, truck, 20, 0.0, -15.0, 1.0, 0.0, 0.0, 0.0, false, false, false, false, 20, true)
    end
    DetachEntity(target, true, true)
    SetVehicleOnGroundProperly(target)
end

-- ---------------------------------------------------------------------------
--  Progress bar ticket: callback -> bar -> Done
-- ---------------------------------------------------------------------------
local function runTicket(mode, netId, label, anim, after)
    if Busy then return end
    Busy = true
    local gen = Gen
    QBCore.Functions.TriggerCallback('qb-tow:cb:Begin', function(ok, durOrMsg, nonce)
        if not ok or type(durOrMsg) ~= 'number' or type(nonce) ~= 'string' then
            Busy = false
            if type(durOrMsg) == 'string' then notify(durOrMsg, 'error') end
            return
        end
        local a = anim or { dict = 'mini@repair', name = 'fixing_a_ped' }
        QBCore.Functions.Progressbar('qbtow_' .. mode, label, durOrMsg, false, true, {
            disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
        }, { animDict = a.dict, anim = a.name, flags = 16 }, {}, {}, function() -- done
            StopAnimTask(PlayerPedId(), a.dict, a.name, 1.0)
            Busy = false
            if gen ~= Gen then return end
            TriggerServerEvent('qb-tow:server:Done', mode, nonce)
            if after then after() end
        end, function() -- cancelled
            StopAnimTask(PlayerPedId(), a.dict, a.name, 1.0)
            Busy = false
            notify(Lang:t('error.failed'), 'error')
        end)
    end, mode, netId)
end

local function hoist()
    if not Session or not Session.ent or Session.state ~= 'assigned' then return end
    runTicket('hoist', Session.net, Lang:t('mission.towing_vehicle'))
end

local function unhoist()
    if not Session or not Session.ent or Session.state ~= 'hoisted' then return end
    local gen = Gen
    runTicket('unhoist', Session.net, Lang:t('mission.untowing_vehicle'), nil, function()
        -- the server has been told; put the car down at the drop-off while it settles the call
        local s = Session
        if not s or gen ~= Gen then return end
        Wait(250)
        detachFrom(s.ent, truckEntity())
        notify(Lang:t('mission.vehicle_takenoff'), 'success')
    end)
end

local function assist()
    if not Session or not Session.ent or Session.kind ~= 'assist' then return end
    local task = Config.AssistTasks[Session.task or '']
    runTicket('assist', Session.net, task and task.progress or Lang:t('label.vehicle'), task and task.anim or nil)
end

-- ---------------------------------------------------------------------------
--  Target entity options on the call vehicle
-- ---------------------------------------------------------------------------
local function addTargetOptions(ent)
    local options = {
        {
            icon = 'fas fa-truck-pickup', label = Lang:t('label.hoist'),
            canInteract = function() return onDuty() and Session and Session.kind == 'tow' and Session.state == 'assigned' and not Busy end,
            action = function() hoist() end,
        },
        {
            icon = 'fas fa-truck-ramp-box', label = Lang:t('label.unhoist'),
            canInteract = function() return onDuty() and Session and Session.kind == 'tow' and Session.state == 'hoisted' and not Busy end,
            action = function() unhoist() end,
        },
        {
            icon = 'fas fa-wrench',
            label = (Session and Config.AssistTasks[Session.task or ''] and Config.AssistTasks[Session.task].label or Lang:t('label.vehicle')):gsub('^%[E%]%s*', ''),
            canInteract = function() return onDuty() and Session and Session.kind == 'assist' and not Busy end,
            action = function() assist() end,
        },
    }
    exports['ox_target']:AddTargetEntity(ent, { options = options, distance = 3.0 })
end

-- ---------------------------------------------------------------------------
--  Clean-up
-- ---------------------------------------------------------------------------
local function clearSession(detach)
    local s = Session
    Session = nil
    Gen = Gen + 1
    Busy = false
    removeBlip('call')
    removeBlip('dest')
    if s and s.ent and DoesEntityExist(s.ent) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(s.ent) end)
        if detach and IsEntityAttached(s.ent) then
            detachFrom(s.ent, truckEntity())
        end
    end
end

local function clearAll()
    clearSession(true)
    if ManualTow and DoesEntityExist(ManualTow) then
        detachFrom(ManualTow, truckEntity())
    end
    ManualTow = nil
end

local function destroyElements()
    if not Elements then return end
    Elements = false
    removeBlip('hq')
    removeBlip('depot')
    pcall(function() exports['ox_target']:RemoveZone(ZONE_DEPOT) end)
    if DeskPed and DoesEntityExist(DeskPed) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(DeskPed) end)
        DeleteEntity(DeskPed)
    end
    DeskPed = nil
end

-- ---------------------------------------------------------------------------
--  Desk ped, depot zone, blips (ox_target) and the truck menu
-- ---------------------------------------------------------------------------
local function openTruckMenu()
    local menu = { { header = Lang:t('menu.header'), isMenuHeader = true } }
    for k, label in pairs(Config.Vehicles) do
        menu[#menu + 1] = {
            header = label,
            txt = ('$%d deposit'):format(Config.BailPrice),
            params = { event = 'qb-tow:client:TakeOutVehicle', args = { vehicle = k } },
        }
    end
    menu[#menu + 1] = { header = Lang:t('menu.close_menu'), txt = '', params = { event = 'qb-menu:client:closeMenu' } }
    exports['qb-menu']:openMenu(menu)
end

local function createElements()
    if Elements then return end
    Elements = true
    local main, depot = Config.Locations.main, Config.Locations.vehicle
    Blips.hq = staticBlip(main.coords, 477, main.label)
    Blips.depot = staticBlip(depot.coords, 326, depot.label)

    -- depot: take a truck / hand it back
    exports['ox_target']:AddBoxZone(ZONE_DEPOT, vector3(depot.coords.x, depot.coords.y, depot.coords.z), 6.0, 6.0, {
        name = ZONE_DEPOT, heading = depot.coords.w, debugPoly = Config.Debug,
        minZ = depot.coords.z - 3.0, maxZ = depot.coords.z + 4.0,
    }, {
        options = {
            {
                icon = 'fas fa-truck', label = Lang:t('label.take_truck'),
                canInteract = function() return onDuty() and not Session end,
                action = function() openTruckMenu() end,
            },
            {
                icon = 'fas fa-rotate-left', label = Lang:t('label.return_truck'),
                canInteract = function() return onDuty() end,
                action = function() TriggerServerEvent('qb-tow:server:ReturnTruck') end,
            },
        },
        distance = 3.5,
    })

    -- HQ desk ped
    CreateThread(function()
        if not loadModel(DESK_MODEL) then return end
        if not Elements then return end
        local c = main.coords
        local ped = CreatePed(4, DESK_MODEL, c.x, c.y, c.z - 1.0, c.w, false, false)
        SetEntityInvincible(ped, true)
        SetBlockingOfNonTemporaryEvents(ped, true)
        FreezeEntityPosition(ped, true)
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
        SetModelAsNoLongerNeeded(DESK_MODEL)
        DeskPed = ped
        exports['ox_target']:AddTargetEntity(ped, {
            options = {
                {
                    icon = 'fas fa-id-card', label = Lang:t('label.payslip'),
                    canInteract = function() return onDuty() end,
                    action = function() TriggerServerEvent('qb-tow:server:Slip') end,
                },
                {
                    icon = 'fas fa-headset', label = Lang:t('label.dispatch'),
                    canInteract = function() return onDuty() end,
                    action = function() TriggerServerEvent('qb-tow:server:ToggleDispatch') end,
                },
            },
            distance = 2.5,
        })
    end)
end

local function refreshJob()
    if isTowJob() then
        createElements()
    else
        clearAll()
        destroyElements()
    end
end

-- ---------------------------------------------------------------------------
--  Player / job lifecycle
-- ---------------------------------------------------------------------------
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    PlayerJob = QBCore.Functions.GetPlayerData().job or {}
    refreshJob()
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    PlayerJob = {}
    clearAll()
    destroyElements()
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    PlayerJob = job or {}
    refreshJob()
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    local pd = QBCore.Functions.GetPlayerData()
    if pd and pd.job then
        PlayerJob = pd.job
        refreshJob()
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    clearAll()
    destroyElements()
end)

-- ---------------------------------------------------------------------------
--  Menu / depot events
-- ---------------------------------------------------------------------------
RegisterNetEvent('qb-tow:client:TakeOutVehicle', function(data)
    exports['qb-menu']:closeMenu()
    if type(data) ~= 'table' or type(data.vehicle) ~= 'string' then return end
    TriggerServerEvent('qb-tow:server:TakeTruck', data.vehicle)
end)

RegisterNetEvent('qb-tow:client:TruckReady', function(netId, plate)
    Truck = { net = netId, ent = nil, seen = false, plate = plate }
    local veh = resolveVeh(netId, 10000)
    if not veh then return end
    Truck.ent = veh
    Truck.seen = true
    takeControl(veh, 3000)
    SetVehicleNumberPlateText(veh, plate)
    pcall(function() exports['cdn-fuel']:SetFuel(veh, 100.0) end)
    TriggerEvent('vehiclekeys:client:SetOwner', QBCore.Functions.GetPlate(veh))
    SetVehicleEngineOn(veh, true, true, false)
    for i = 1, 9 do SetVehicleExtra(veh, i, 0) end
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
end)

-- ---------------------------------------------------------------------------
--  Dispatch events
-- ---------------------------------------------------------------------------
RegisterNetEvent('qb-tow:client:Assign', function(a)
    if type(a) ~= 'table' or not isTowJob() then return end
    clearSession(true)
    Session = {
        kind = a.kind, task = a.task, label = a.label, dest = a.dest, state = 'assigned',
        x = a.x, y = a.y, z = a.z, gen = Gen,
    }
    Blips.call = routeBlip(a.x, a.y, a.z, 225, 3, Lang:t('label.call_blip') .. ': ' .. tostring(a.label))
end)

RegisterNetEvent('qb-tow:client:TargetSpawned', function(netId, info)
    local s = Session
    if not s or type(info) ~= 'table' then return end
    local gen = Gen
    local veh = resolveVeh(netId, 10000)
    if not veh or gen ~= Gen or Session ~= s then return end
    s.net, s.ent = netId, veh

    -- cosmetics only: the server measures the real condition itself
    if takeControl(veh, 3000) then
        local dmg = math.max(0.0, math.min(1.0, tonumber(info.damage) or 0.0))
        if dmg > 0.0 then
            SetVehicleBodyHealth(veh, 1000.0 * (1.0 - dmg))
            for _ = 1, math.floor(dmg * 8) do
                local o = GetOffsetFromEntityInWorldCoords(veh, math.random(-10, 10) / 10.0, math.random(-20, 20) / 10.0, 0.3)
                SetVehicleDamage(veh, o.x - GetEntityCoords(veh).x, o.y - GetEntityCoords(veh).y, 0.3, 200.0 * dmg, 100.0 * dmg, true)
            end
        end
        if info.engine == 'dead' then
            SetVehicleEngineHealth(veh, 0.0)
            SetVehicleEngineOn(veh, false, true, true)
            SetVehicleUndriveable(veh, true)
        elseif info.engine == 'smoke' then
            SetVehicleEngineHealth(veh, 150.0)
            SetVehicleEngineOn(veh, false, true, true)
        end
        SetVehicleDoorsLocked(veh, 2)
        SetVehicleHandbrake(veh, true)
        pcall(function() exports['cdn-fuel']:SetFuel(veh, 0.0) end)
    end
    addTargetOptions(veh)
end)

RegisterNetEvent('qb-tow:client:Hoisted', function(d)
    local s = Session
    if not s or type(d) ~= 'table' then return end
    s.state = 'hoisted'
    s.dest = d
    removeBlip('call')
    removeBlip('dest')
    Blips.dest = routeBlip(d.x, d.y, d.z, 225, 3, Lang:t('label.dest_blip') .. ': ' .. tostring(d.label))
    notify(Lang:t('mission.goto_dest', { dest = d.label }), 'primary', 6000)

    local truck = truckEntity()
    if s.ent and truck and DoesEntityExist(s.ent) then
        attachTo(s.ent, truck)
        notify(Lang:t('mission.vehicle_towed'), 'success')
    end
end)

RegisterNetEvent('qb-tow:client:End', function()
    clearSession(true)
end)

-- ---------------------------------------------------------------------------
--  /tow : hoist / lower with the call car, or carry any car locally (no pay) when there is no call
-- ---------------------------------------------------------------------------
RegisterNetEvent('qb-tow:client:TowVehicle', function()
    if Busy then return end
    if Session then
        if Session.state == 'assigned' then hoist() elseif Session.state == 'hoisted' then unhoist() end
        return
    end

    local ped = PlayerPedId()
    local truck = truckEntity()
    if not truck or not isTowVehicle(truck) then truck = GetVehiclePedIsIn(ped, true) end
    if not isTowVehicle(truck) then return notify(Lang:t('error.not_towing_vehicle'), 'error') end
    if IsPedInAnyVehicle(ped, false) then return notify(Lang:t('error.not_towing_vehicle'), 'error') end

    Busy = true
    local label = ManualTow and Lang:t('mission.untowing_vehicle') or Lang:t('mission.towing_vehicle')
    local target
    if not ManualTow then
        local from = GetEntityCoords(ped)
        target = getVehicleInDirection(from, GetOffsetFromEntityInWorldCoords(ped, 0.0, 5.0, 0.0))
        if not target or target == 0 or target == truck or not DoesEntityExist(target)
            or #(GetEntityCoords(truck) - GetEntityCoords(target)) >= 11.0 then
            Busy = false
            return notify(Lang:t('error.vehicle_not_correct'), 'error')
        end
    end
    QBCore.Functions.Progressbar('qbtow_manual', label, 5000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, { animDict = 'mini@repair', anim = 'fixing_a_ped', flags = 16 }, {}, {}, function()
        StopAnimTask(PlayerPedId(), 'mini@repair', 'fixing_a_ped', 1.0)
        Busy = false
        if ManualTow then
            detachFrom(ManualTow, truck)
            ManualTow = nil
            notify(Lang:t('mission.vehicle_takenoff'), 'success')
        elseif target and DoesEntityExist(target) then
            attachTo(target, truck)
            ManualTow = target
            notify(Lang:t('mission.vehicle_towed'), 'success')
        end
    end, function()
        StopAnimTask(PlayerPedId(), 'mini@repair', 'fixing_a_ped', 1.0)
        Busy = false
        notify(Lang:t('error.failed'), 'error')
    end)
end)

-- ---------------------------------------------------------------------------
--  Threads
-- ---------------------------------------------------------------------------
-- death: drop everything local (the server closes the call on its own)
CreateThread(function()
    while true do
        Wait(1000)
        if (Session or ManualTow) and IsEntityDead(PlayerPedId()) then
            clearAll()
        end
    end
end)

-- the server deleted the truck (handed back / wrecked / disconnect): forget it
CreateThread(function()
    while true do
        Wait(2000)
        if Truck.net then
            local e = truckEntity()
            if e then
                Truck.seen = true
            elseif Truck.seen then
                Truck = { net = nil, ent = nil, seen = false, plate = nil }
            end
        end
    end
end)

-- drop-off marker while carrying a call car
CreateThread(function()
    while true do
        local s = Session
        if s and s.state == 'hoisted' and s.dest and s.dest.x then
            local r = s.dest.radius or 18.0
            DrawMarker(1, s.dest.x, s.dest.y, s.dest.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, r * 2, r * 2, 2.0, 200, 0, 0, 90, false, false, 2, false, nil, nil, false)
            Wait(0)
        else
            Wait(1000)
        end
    end
end)
