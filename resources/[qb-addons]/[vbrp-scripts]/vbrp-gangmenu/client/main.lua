-- Client: opens the NUI, forwards its requests to the server gateway and applies the few things only a client can do
-- (focus, spawning props on a server-spawned vehicle, ox_target zones). It decides nothing about permissions.
local QBCore = exports['qb-core']:GetCoreObject()

local appOpen = false
local inviteOpen = false
local busy = false
local zones = {}
local currentGang = nil

local function setFocus()
    SetNuiFocus(appOpen or inviteOpen, appOpen or inviteOpen)
end

local function serverCall(action, data, cb)
    QBCore.Functions.TriggerCallback('vbrp-gangmenu:server:call', cb, action, data or {})
end

------------------------------------------------------------
-- Open / close
------------------------------------------------------------

local function openMenu(tab)
    if appOpen then return end
    local pd = QBCore.Functions.GetPlayerData()
    if not pd or not pd.gang or not pd.gang.name or pd.gang.name == 'none' then
        QBCore.Functions.Notify('You are not in a gang.', 'error')
        return
    end
    serverCall('app.bootstrap', {}, function(res)
        if not res or not res.ok then
            QBCore.Functions.Notify('You cannot open the gang menu right now.', 'error')
            return
        end
        appOpen = true
        setFocus()
        SendNUIMessage({ action = 'open', boot = res, tab = tab })
    end)
end

local function closeMenu()
    if not appOpen then return end
    appOpen = false
    setFocus()
    SendNUIMessage({ action = 'close' })
end

RegisterCommand(Config.Command, function() openMenu() end, false)

if Config.KeyMapping and Config.KeyMapping.enabled then
    -- no default key: the player chooses one in the FiveM key bindings
    RegisterKeyMapping(Config.Command, Config.KeyMapping.description or 'Open gang menu', 'keyboard', '')
end

RegisterNUICallback('close', function(_, cb)
    closeMenu()
    cb('ok')
end)

RegisterNUICallback('call', function(body, cb)
    if type(body) ~= 'table' or type(body.action) ~= 'string' then return cb({ ok = false, error = 'invalid_request' }) end
    serverCall(body.action, body.data, function(res)
        cb(res or { ok = false, error = 'no_response' })
    end)
end)

------------------------------------------------------------
-- Vehicles: apply what the server spawned, and return a vehicle
------------------------------------------------------------

local function waitForEntity(netId)
    local tries = 0
    while not NetworkDoesEntityExistWithNetworkId(netId) and tries < 200 do
        Wait(10)
        tries = tries + 1
    end
    if not NetworkDoesEntityExistWithNetworkId(netId) then return 0 end
    local veh = NetToVeh(netId)
    tries = 0
    while (veh == 0 or not DoesEntityExist(veh)) and tries < 200 do
        Wait(10)
        veh = NetToVeh(netId)
        tries = tries + 1
    end
    return DoesEntityExist(veh) and veh or 0
end

local function applySpawn(res)
    local veh = waitForEntity(res.netId)
    if veh == 0 then
        QBCore.Functions.Notify('The vehicle did not appear. It was returned to the garage.', 'error')
        return
    end
    NetworkRequestControlOfEntity(veh)
    if type(res.props) == 'table' and next(res.props) ~= nil then
        pcall(QBCore.Functions.SetVehicleProperties, veh, res.props)
    end
    SetVehicleNumberPlateText(veh, res.plate)
    if res.livery then
        SetVehicleLivery(veh, res.livery)
        SetVehicleMod(veh, 48, res.livery, false)
    end
    SetVehicleEngineHealth(veh, (res.engine or 1000) + 0.0)
    SetVehicleBodyHealth(veh, (res.body or 1000) + 0.0)
    SetEntityHeading(veh, (res.heading or 0.0) + 0.0)
    pcall(function() exports[Config.FuelResource]:SetFuel(veh, (res.fuel or 100) + 0.0) end)
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    TriggerEvent('vehiclekeys:client:SetOwner', res.plate)
    SetVehicleEngineOn(veh, true, true, false)
end

local function currentVehicle()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 then return veh end
    veh = GetClosestVehicle(GetEntityCoords(ped), 8.0, 0, 70)
    return veh ~= 0 and veh or nil
end

local function storeVehicle(cb)
    if busy then return cb and cb({ ok = false, error = 'slow_down' }) end
    local veh = currentVehicle()
    if not veh then return cb and cb({ ok = false, error = 'no_vehicle' }) end
    busy = true

    local ped = PlayerPedId()
    local plate = QBCore.Functions.GetPlate(veh)
    local fuel = 100
    pcall(function() fuel = exports[Config.FuelResource]:GetFuel(veh) end)
    local engine = GetVehicleEngineHealth(veh)
    local body = GetVehicleBodyHealth(veh)
    local props = QBCore.Functions.GetVehicleProperties(veh)

    if IsPedInVehicle(ped, veh, false) then
        TaskLeaveVehicle(ped, veh, 0)
        Wait(1500)
    end

    serverCall('vehicles.store', { plate = plate, fuel = fuel, engine = engine, body = body, props = props }, function(res)
        busy = false
        if cb then cb(res) end
        if res and res.ok then QBCore.Functions.Notify('Vehicle returned to the gang garage.', 'success') end
    end)
end

RegisterNUICallback('storeVehicle', function(_, cb)
    storeVehicle(function(res) cb(res or { ok = false, error = 'no_response' }) end)
end)

RegisterNUICallback('takeOutVehicle', function(body, cb)
    if busy then return cb({ ok = false, error = 'slow_down' }) end
    busy = true
    serverCall('vehicles.takeOut', { plate = type(body) == 'table' and body.plate or nil }, function(res)
        if res and res.ok then
            closeMenu()
            CreateThread(function()
                applySpawn(res)
                busy = false
            end)
            cb({ ok = true })
        else
            busy = false
            cb(res or { ok = false, error = 'no_response' })
        end
    end)
end)

------------------------------------------------------------
-- Invite prompt
------------------------------------------------------------

RegisterNetEvent('vbrp-gangmenu:client:invite', function(info)
    if type(info) ~= 'table' then return end
    inviteOpen = true
    setFocus()
    SendNUIMessage({ action = 'invite', gang = info.gang, from = info.from, seconds = info.seconds })
end)

RegisterNetEvent('vbrp-gangmenu:client:inviteClosed', function()
    inviteOpen = false
    setFocus()
    SendNUIMessage({ action = 'inviteClosed' })
end)

RegisterNUICallback('inviteRespond', function(body, cb)
    local accept = type(body) == 'table' and body.accept == true
    inviteOpen = false
    setFocus()
    serverCall('invite.respond', { accept = accept }, function(res)
        cb(res or { ok = false })
    end)
end)

------------------------------------------------------------
-- World interaction (ox_target): stash and garage of the player's own gang
------------------------------------------------------------

local function clearZones()
    for _, name in ipairs(zones) do
        pcall(function() exports['ox_target']:RemoveZone(name) end)
    end
    zones = {}
end

local function refreshZones()
    clearZones()
    local pd = QBCore.Functions.GetPlayerData()
    local gang = pd and pd.gang and pd.gang.name
    currentGang = gang
    if not gang or gang == 'none' then return end
    if GetResourceState('ox_target') ~= 'started' then return end

    QBCore.Functions.TriggerCallback('vbrp-gangmenu:server:getLocations', function(loc)
        if not loc or loc.gang ~= currentGang then return end

        for i, c in ipairs(loc.stash or {}) do
            local name = ('vbrp_gangstash_%s_%d'):format(loc.gang, i)
            exports['ox_target']:AddCircleZone(name, vector3(c.x, c.y, c.z), loc.radius or 1.0, { name = name, debugPoly = false, useZ = true }, {
                options = {
                    { type = 'server', event = 'vbrp-gangmenu:server:openStash', icon = 'fas fa-box-open', label = 'Gang stash',
                      canInteract = function() return currentGang == loc.gang end },
                },
                distance = 2.5,
            })
            zones[#zones + 1] = name
        end

        if loc.garage then
            local name = ('vbrp_ganggarage_%s'):format(loc.gang)
            exports['ox_target']:AddCircleZone(name, vector3(loc.garage.x, loc.garage.y, loc.garage.z), 1.5, { name = name, debugPoly = false, useZ = true }, {
                options = {
                    { type = 'client', event = 'vbrp-gangmenu:client:garage', icon = 'fas fa-car', label = 'Gang garage',
                      canInteract = function() return currentGang == loc.gang and not IsPedInAnyVehicle(PlayerPedId(), false) end },
                    { type = 'client', event = 'vbrp-gangmenu:client:returnVehicle', icon = 'fas fa-warehouse', label = 'Return gang vehicle',
                      canInteract = function() return currentGang == loc.gang and IsPedInAnyVehicle(PlayerPedId(), false) end },
                },
                distance = 4.0,
            })
            zones[#zones + 1] = name
        end
    end)
end

RegisterNetEvent('vbrp-gangmenu:client:garage', function() openMenu('vehicles') end)
RegisterNetEvent('vbrp-gangmenu:client:returnVehicle', function() storeVehicle(nil) end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(2000, refreshZones) end)
RegisterNetEvent('QBCore:Client:OnGangUpdate', function() SetTimeout(500, refreshZones) end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    clearZones()
    currentGang = nil
    closeMenu()
end)

AddEventHandler('onResourceStart', function(resource)
    if resource == GetCurrentResourceName() then SetTimeout(2000, refreshZones) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        clearZones()
        SetNuiFocus(false, false)
    end
end)
