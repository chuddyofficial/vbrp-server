-- ============================================================================
--  vbrp-careers  -  client / job session
--  Draws what the server tells it to (stop zones, blips, the route card) and reports task completion.
--  It never decides a route, a duration, a payout or a position check.
-- ============================================================================
local Session   = nil    -- latest snapshot from the server
local zones     = {}     -- [stopId] = ox_target zone name
local blips     = {}     -- [stopId] = blip handle
local vehBlip   = nil
local busy      = false
local busyToken = 0
local vehicleSetupFor = nil

local BlipStyle = {
    current  = { sprite = 1,   colour = 5, scale = 0.9 },
    optional = { sprite = 1,   colour = 2, scale = 0.7 },
    vehicle  = { sprite = 477, colour = 3, scale = 0.8 },
}

local function zoneName(id) return 'vbrp_careers_stop_' .. tostring(id) end

local function stopById(id)
    if not Session then return nil end
    for _, s in ipairs(Session.stops) do
        if s.id == id then return s end
    end
    return nil
end

local function stopAvailable(id)
    if busy or not Session then return false end
    local stop = stopById(id)
    if not stop then return false end
    if not stop.optional and Session.curId ~= id then return false end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return false end
    return true
end

-- ---------------------------------------------------------------------------
--  Blips and zones
-- ---------------------------------------------------------------------------
local function makeBlip(x, y, z, style, label, route)
    local blip = AddBlipForCoord(x, y, z)
    SetBlipSprite(blip, style.sprite)
    SetBlipColour(blip, style.colour)
    SetBlipScale(blip, style.scale)
    SetBlipAsShortRange(blip, false)
    if route then SetBlipRoute(blip, true) SetBlipRouteColour(blip, style.colour) end
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label or 'Work stop')
    EndTextCommandSetBlipName(blip)
    return blip
end

local function removeStop(id)
    if zones[id] then
        pcall(function() exports['ox_target']:RemoveZone(zones[id]) end)
        zones[id] = nil
    end
    if blips[id] then
        if DoesBlipExist(blips[id]) then RemoveBlip(blips[id]) end
        blips[id] = nil
    end
end

local function beginTask(id)
    if busy or not stopAvailable(id) or CareerProgressBusy() then return end
    local stop = stopById(id)
    if not stop then return end
    busy = true
    busyToken = busyToken + 1
    local token = busyToken

    QBCore.Functions.TriggerCallback('vbrp-careers:cb:beginStop', function(ok, nonce, duration, label, animKey)
        if not ok then
            busy = false
            if nonce then CareerNotify(nonce, 'error') end
            return
        end

        local ped = PlayerPedId()
        SetEntityHeading(ped, GetHeadingFromVector_2d(stop.x - GetEntityCoords(ped).x, stop.y - GetEntityCoords(ped).y))

        local animation, loadedDict = {}, nil
        local cfg = animKey and Config.Anims[animKey]
        if cfg then
            if cfg.dict and CareerLoadAnim(cfg.dict, 3000) then
                animation = { animDict = cfg.dict, anim = cfg.clip, flags = cfg.flag or 1 }
                loadedDict = cfg.dict
            elseif cfg.scenario then
                animation = { task = cfg.scenario }
            end
        end

        local started = pcall(function()
            QBCore.Functions.Progressbar('vbrp_careers_task', label or 'Working...', duration, false, true, {
                disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
            }, animation, {}, {}, function() -- finished
                if loadedDict then RemoveAnimDict(loadedDict) end
                TriggerServerEvent('vbrp-careers:server:finishStop', nonce)
                SetTimeout(1200, function() if busyToken == token then busy = false end end)
            end, function() -- cancelled
                if loadedDict then RemoveAnimDict(loadedDict) end
                TriggerServerEvent('vbrp-careers:server:cancelStop', nonce)
                busy = false
                CareerNotify(Config.Messages.cancelled, 'error', 2500)
            end)
        end)
        if not started then
            TriggerServerEvent('vbrp-careers:server:cancelStop', nonce)
            busy = false
            return
        end
        -- failsafe so a lost callback can never leave the player unable to interact
        SetTimeout(duration + 15000, function() if busyToken == token then busy = false end end)
    end, id)

    SetTimeout(6000, function()
        if busyToken == token and not CareerProgressBusy() then busy = false end
    end)
end

local function syncStops()
    local want = {}
    for _, stop in ipairs(Session.stops) do
        if stop.optional or stop.current then want[stop.id] = stop end
    end

    for id in pairs(zones) do
        if not want[id] then removeStop(id) end
    end
    for id in pairs(blips) do
        if not want[id] then removeStop(id) end
    end

    for id, stop in pairs(want) do
        if not zones[id] then
            local name = zoneName(id)
            local ok = pcall(function()
                exports['ox_target']:AddCircleZone(name, vector3(stop.x, stop.y, stop.z), stop.r, {
                    name = name, debugPoly = false, useZ = false,
                }, {
                    options = { {
                        icon = stop.icon or 'fas fa-box',
                        label = stop.label,
                        action = function() beginTask(id) end,
                        canInteract = function() return stopAvailable(id) end,
                    } },
                    distance = 3.5,
                })
            end)
            if ok then zones[id] = name end
        end
        if not blips[id] then
            local style = stop.optional and BlipStyle.optional or BlipStyle.current
            blips[id] = makeBlip(stop.x, stop.y, stop.z, style, stop.label, not stop.optional)
        end
    end
end

-- ---------------------------------------------------------------------------
--  Work vehicle
-- ---------------------------------------------------------------------------
local function setupVehicle(snap)
    if vehicleSetupFor == snap.netId then return end
    vehicleSetupFor = snap.netId
    CreateThread(function()
        local deadline = GetGameTimer() + 15000
        local veh = 0
        while GetGameTimer() < deadline do
            if NetworkDoesNetworkIdExist(snap.netId) then
                veh = NetToVeh(snap.netId)
                if veh ~= 0 and DoesEntityExist(veh) then break end
            end
            Wait(200)
        end
        if veh == 0 or not DoesEntityExist(veh) then return end

        NetworkRequestControlOfEntity(veh)
        pcall(function() exports['cdn-fuel']:SetFuel(veh, 100.0) end)
        TriggerEvent('vehiclekeys:client:SetOwner', snap.plate)
        SetVehicleEngineOn(veh, false, true, false)

        if vehBlip and DoesBlipExist(vehBlip) then RemoveBlip(vehBlip) end
        vehBlip = AddBlipForEntity(veh)
        SetBlipSprite(vehBlip, BlipStyle.vehicle.sprite)
        SetBlipColour(vehBlip, BlipStyle.vehicle.colour)
        SetBlipScale(vehBlip, BlipStyle.vehicle.scale)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Work vehicle')
        EndTextCommandSetBlipName(vehBlip)
    end)
end

local function clearAll()
    for id in pairs(zones) do removeStop(id) end
    for id in pairs(blips) do removeStop(id) end
    if vehBlip and DoesBlipExist(vehBlip) then RemoveBlip(vehBlip) end
    vehBlip = nil
    vehicleSetupFor = nil
    Session = nil
    busy = false
    SendNUIMessage({ action = 'hudHide' })
end

-- ---------------------------------------------------------------------------
--  Server events
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-careers:client:started', function(careerLabel, routeLabel)
    CareerNotify(('%s: %s. Your vehicle is marked on the map.'):format(careerLabel, routeLabel), 'success', 8000)
end)

RegisterNetEvent('vbrp-careers:client:session', function(snap)
    if type(snap) ~= 'table' or type(snap.stops) ~= 'table' then return end
    Session = snap
    syncStops()
    if snap.netId then setupVehicle(snap) end
    SendNUIMessage({
        action = 'hud',
        data = {
            career = snap.career, route = snap.route, done = snap.done, total = snap.total,
            load = snap.load, cap = snap.cap, loadLabel = snap.loadLabel, earned = snap.earned,
            remain = snap.remain, hardRemain = snap.hardRemain, task = snap.task,
        },
    })
end)

RegisterNetEvent('vbrp-careers:client:ended', function(outcome, message)
    clearAll()
    if message then
        CareerNotify(message, outcome == 'complete' and 'success' or (outcome == 'abort' and 'primary' or 'error'), 9000)
    end
end)

-- ---------------------------------------------------------------------------
--  Commands
-- ---------------------------------------------------------------------------
RegisterCommand('endshift', function()
    if not Session then return CareerNotify(Config.Messages.noSession, 'error') end
    TriggerServerEvent('vbrp-careers:server:endShift')
end, false)

RegisterCommand('skipstop', function()
    if not Session then return CareerNotify(Config.Messages.noSession, 'error') end
    TriggerServerEvent('vbrp-careers:server:skipStop')
end, false)

TriggerEvent('chat:addSuggestion', '/endshift', 'End your current route (unpaid work is forfeited)')
TriggerEvent('chat:addSuggestion', '/skipstop', 'Skip the current stop if it cannot be reached (limited per route)')

-- Desk helper used by the career client files.
local deskZones = {}

function CareerAddDesk(name, coords, radius, options)
    deskZones[#deskZones + 1] = name
    CreateThread(function()
        while GetResourceState('ox_target') ~= 'started' do Wait(500) end
        pcall(function()
            exports['ox_target']:AddCircleZone(name, coords, radius, { name = name, debugPoly = false, useZ = false },
                { options = options, distance = 3.0 })
        end)
    end)
end

function CareerAddBlip(coords, sprite, colour, label)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, sprite)
    SetBlipColour(blip, colour)
    SetBlipScale(blip, 0.8)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(blip)
    return blip
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for id in pairs(zones) do removeStop(id) end
    for id in pairs(blips) do removeStop(id) end
    if vehBlip and DoesBlipExist(vehBlip) then RemoveBlip(vehBlip) end
    for _, name in ipairs(deskZones) do
        pcall(function() exports['ox_target']:RemoveZone(name) end)
    end
end)
