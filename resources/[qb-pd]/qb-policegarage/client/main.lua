QBCore = exports['qb-core']:GetCoreObject()

-- Shared with client/workshop.lua (loaded after this file): one NUI panel, one owner of the NUI focus.
GarageUI = { open = false, mode = nil }

local MenuVec = vector3(Config.MenuLocation.x, Config.MenuLocation.y, Config.MenuLocation.z)
local opening = false
local busy = false
local busyToken = 0

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function isOnDutyLeo()
    local data = QBCore.Functions.GetPlayerData()
    local job = data and data.job
    return job ~= nil and job.type == 'leo' and job.onduty == true
end
GarageUI.isOnDutyLeo = isOnDutyLeo

local function isDown()
    local ped = PlayerPedId()
    local data = QBCore.Functions.GetPlayerData()
    local meta = data and data.metadata or {}
    return IsEntityDead(ped) or IsPedDeadOrDying(ped, true) or meta['isdead'] == true or meta['inlaststand'] == true
end
GarageUI.isDown = isDown

local function notify(message, kind)
    QBCore.Functions.Notify(message, kind or 'error')
end
GarageUI.notify = notify

local function hideDrawText()
    exports['qb-core']:HideText()
end

------------------------------------------------------------
-- Panel focus: every way out ends in closePanel, which always gives the cursor back
------------------------------------------------------------

-- the 3D showroom (defined further down) is torn down by closePanel, so every exit path also ends the preview
local stopPreview

local function closePanel()
    GarageUI.open = false
    GarageUI.mode = nil
    if stopPreview then
        local ok, err = pcall(stopPreview)
        if not ok then print(('[qb-policegarage] showroom cleanup failed: %s'):format(tostring(err))) end
    end
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end
GarageUI.close = closePanel

--- Opens the panel and watches it (4 times a second, only while it is open): death, last stand, going off duty,
--- walking away or, in the workshop, leaving the vehicle all close it.
function GarageUI.show(mode, anchor, maxDistance, message)
    GarageUI.open = true
    GarageUI.mode = mode
    hideDrawText()
    SetNuiFocus(true, true)
    message.action = 'open'
    message.mode = mode
    SendNUIMessage(message)

    CreateThread(function()
        while GarageUI.open and GarageUI.mode == mode do
            Wait(250)
            if GarageUI.open and GarageUI.mode == mode then
                local ped = PlayerPedId()
                local gone = isDown() or not isOnDutyLeo() or #(GetEntityCoords(ped) - anchor) > maxDistance
                if mode == 'workshop' and not IsPedInAnyVehicle(ped, false) then gone = true end
                if mode == 'fleet' and IsPedInAnyVehicle(ped, false) then gone = true end
                if gone then closePanel() end
            end
        end
    end)
end

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    if GarageUI.open then closePanel() end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    GarageUI.open = false
    if stopPreview then pcall(stopPreview) end
    SetNuiFocus(false, false)
    exports['qb-core']:HideText()
end)

------------------------------------------------------------
-- Zones: a prompt that is refreshed twice a second while inside, and a key mapping instead of a per-frame control loop
------------------------------------------------------------

--- opts: name, coords (vector3), heading, length, width, minZ, maxZ, prompt (function returning the text or nil)
--- Returns a table whose .inside reflects whether the player is in the zone.
function GarageUI.makeZone(opts)
    local zone = { inside = false }
    local box = BoxZone:Create(opts.coords, opts.length, opts.width, {
        name = opts.name,
        heading = opts.heading,
        debugPoly = false,
        minZ = opts.minZ,
        maxZ = opts.maxZ,
    })

    local running = false
    local shown = nil

    box:onPlayerInOut(function(isInside)
        zone.inside = isInside
        if not isInside then
            if shown then
                shown = nil
                exports['qb-core']:HideText()
            end
            return
        end
        if running then return end
        running = true

        CreateThread(function()
            while zone.inside do
                local text = nil
                if not GarageUI.open and isOnDutyLeo() and not isDown() then text = opts.prompt() end
                if text ~= shown then
                    shown = text
                    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
                end
                Wait(500)
            end
            running = false
        end)
    end)

    return zone
end

------------------------------------------------------------
-- Vehicle helpers
------------------------------------------------------------

local ConfigByModel = {}
for _, veh in ipairs(Config.Vehicles) do
    ConfigByModel[veh.model:lower()] = veh
end

--- The extras a unit gets when it has none saved yet: the vehicle's own defaultExtras, otherwise its category's.
--- A table turns every extra of the model off and the listed ones on; false/nil leaves the model alone.
local function defaultExtrasFor(model)
    local entry = ConfigByModel[tostring(model):lower()]
    if not entry then return nil end
    local defaults = entry.defaultExtras
    if defaults == nil then defaults = Config.ExtrasByCategory and Config.ExtrasByCategory[entry.category] end
    if type(defaults) ~= 'table' then return nil end
    return defaults
end

local function applyDefaultExtras(veh, defaults)
    for id = 0, 14 do
        if DoesExtraExist(veh, id) then
            SetVehicleExtra(veh, id, defaults[tostring(id)] and 0 or 1)
        end
    end
end

local function waitForVehicle(netId)
    local waited = 0
    while waited < 5000 do
        if NetworkDoesEntityExistWithNetworkId(netId) then
            local veh = NetToVeh(netId)
            if veh ~= 0 and DoesEntityExist(veh) then return veh end
        end
        Wait(50)
        waited = waited + 50
    end
    return nil
end

local function setFuel(veh, fuel)
    if GetResourceState(Config.FuelResource) == 'started' then
        local ok = pcall(function() exports[Config.FuelResource]:SetFuel(veh, fuel + 0.0) end)
        if ok then return end
    end
    SetVehicleFuelLevel(veh, fuel + 0.0)
end

------------------------------------------------------------
-- Showroom: while the fleet panel is open the selected unit is spawned as a LOCAL preview (never networked, the
-- server and other players never see it) at a free bay and filmed by a scripted camera. It is purely visual: if any
-- of it fails the panel keeps working without it. closePanel and onResourceStop always end it through stopPreview,
-- which deletes the preview, drops the camera and unfreezes the officer (who is only hidden locally, per frame).
------------------------------------------------------------

local CAM_ANGLE = 38.0 -- the camera sits this many degrees off the bay heading (three-quarter view)
local VIEW_OFFSETS = { front = 0.0, quarter = -35.0, side = 90.0, rear = 180.0 } -- unit heading relative to the camera
local STAT_REFS = { speed = 90.0, acceleration = 0.45, braking = 1.2, traction = 3.0 } -- same scale as the civilian garage
local SPIN_DEG_PER_SEC = 9.0
local PREVIEW_TOGGLES = { spin = true, lights = true, beacons = true, doors = true }

local preview = {
    open = false, gen = 0, token = 0, cam = nil, veh = nil, ped = nil,
    spot = nil, aim = nil, heading = 0.0, target = 0.0, zoom = 1.0, dist = 7.0, lift = 1.0,
    lastDrag = 0, spin = true, lights = false, beacons = false, doors = false,
}

local function percentOf(value, reference)
    return math.max(0, math.min(100, math.floor((tonumber(value) or 0) / reference * 100)))
end

local function placePreviewCam()
    local s, a = preview.spot, preview.aim
    if not s or not a or not preview.cam then return end
    local ang = math.rad(s.w + CAM_ANGLE)
    local d = preview.dist * preview.zoom
    SetCamCoord(preview.cam, a.x - math.sin(ang) * d, a.y + math.cos(ang) * d, a.z + preview.lift * preview.zoom)
    PointCamAtCoord(preview.cam, a.x, a.y, a.z)
end

local function applyPreviewToggles()
    local veh = preview.veh
    if not veh or not DoesEntityExist(veh) then return end
    SetVehicleLights(veh, preview.lights and 2 or 0)
    -- emergency lighting only, never the siren sound
    if SetVehicleHasMutedSirens then SetVehicleHasMutedSirens(veh, true) end
    SetVehicleSiren(veh, preview.beacons)
    for door = 0, 5 do
        if GetIsDoorValid(veh, door) then
            if preview.doors then
                SetVehicleDoorOpen(veh, door, false, false)
            else
                SetVehicleDoorShut(veh, door, false)
            end
        end
    end
end

local function removePreviewVehicle()
    preview.token = preview.token + 1
    local veh = preview.veh
    preview.veh = nil
    if veh and DoesEntityExist(veh) then
        SetEntityAsMissionEntity(veh, true, true)
        DeleteEntity(veh)
    end
end

stopPreview = function()
    if not preview.open then return end
    preview.open = false
    preview.gen = preview.gen + 1
    removePreviewVehicle()
    if preview.cam then
        RenderScriptCams(false, true, 450, true, false)
        DestroyCam(preview.cam, false)
        preview.cam = nil
    end
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    if preview.ped and preview.ped ~= ped and DoesEntityExist(preview.ped) then FreezeEntityPosition(preview.ped, false) end
    preview.ped = nil
end

--- The first bay with no vehicle on it (Config.SpawnPoints may be vector4s or plain {x, y, z, w} tables), otherwise
--- the menu location.
local function pickPreviewSpot()
    local vehicles = GetGamePool('CVehicle')
    local clearance = tonumber(Config.BayClearance) or 3.0
    for _, point in ipairs(Config.SpawnPoints or {}) do
        local x, y, z = tonumber(point.x), tonumber(point.y), tonumber(point.z)
        if x and y and z then
            local center = vector3(x, y, z)
            local free = true
            for _, veh in ipairs(vehicles) do
                if veh ~= preview.veh and #(GetEntityCoords(veh) - center) < clearance then
                    free = false
                    break
                end
            end
            if free then return { x = x, y = y, z = z, w = (tonumber(point.w) or 0.0) + 0.0 } end
        end
    end
    local m = Config.MenuLocation
    return { x = m.x + 0.0, y = m.y + 0.0, z = m.z + 0.0, w = (tonumber(m.w) or 0.0) + 0.0 }
end

local function startPreview()
    stopPreview()
    preview.open = true -- first, so stopPreview can always clean up whatever the rest of this managed to set up
    preview.gen = preview.gen + 1
    local gen = preview.gen

    local spot = pickPreviewSpot()
    preview.spot = spot
    preview.aim = vector3(spot.x, spot.y, spot.z - 0.3)
    preview.heading = spot.w
    preview.target = spot.w
    preview.zoom, preview.dist, preview.lift = 1.0, 7.0, 1.0
    preview.spin, preview.lights, preview.beacons, preview.doors = true, false, false, false
    preview.lastDrag = 0

    local ped = PlayerPedId()
    preview.ped = ped
    FreezeEntityPosition(ped, true)

    preview.cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', spot.x, spot.y, spot.z + 1.5, 0.0, 0.0, 0.0, 42.0, false, 0)
    placePreviewCam()
    SetCamActive(preview.cam, true)
    RenderScriptCams(true, true, 700, true, false)

    CreateThread(function()
        while preview.open and preview.gen == gen do
            -- hidden for this client only and only while the showroom runs: nothing to restore afterwards
            SetEntityLocallyInvisible(PlayerPedId())
            HideHudAndRadarThisFrame()

            local veh = preview.veh
            if veh and DoesEntityExist(veh) then
                local dt = math.min(GetFrameTime(), 0.1)
                -- slow turntable (paused for a moment after the officer drags), eased towards the target heading
                if preview.spin and GetGameTimer() - preview.lastDrag > 2500 then
                    preview.target = (preview.target + SPIN_DEG_PER_SEC * dt) % 360.0
                end
                local diff = ((preview.target - preview.heading + 540.0) % 360.0) - 180.0
                preview.heading = (preview.heading + diff * math.min(1.0, dt * 8.0)) % 360.0
                SetEntityHeading(veh, preview.heading)
            end
            Wait(0)
        end
    end)
end

--- Spawns the preview of one model and returns its performance stats for the UI, or nil (model missing, not streamed
--- in time, or a newer selection took over meanwhile).
local function showPreviewVehicle(model, plate)
    removePreviewVehicle()
    if not preview.open or not preview.spot then return nil end
    local token = preview.token
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return nil end

    RequestModel(hash)
    local timeout = GetGameTimer() + 6000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout or token ~= preview.token or not preview.open then
            SetModelAsNoLongerNeeded(hash)
            return nil
        end
        Wait(10)
    end
    if token ~= preview.token or not preview.open then
        SetModelAsNoLongerNeeded(hash)
        return nil
    end

    local s = preview.spot
    local veh = CreateVehicle(hash, s.x, s.y, s.z, preview.heading, false, false)
    if not veh or veh == 0 then
        SetModelAsNoLongerNeeded(hash)
        return nil
    end
    preview.veh = veh
    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleOnGroundProperly(veh)
    FreezeEntityPosition(veh, true)
    SetEntityInvincible(veh, true)
    SetEntityCollision(veh, false, false)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleDirtLevel(veh, 0.0)
    SetVehicleEngineOn(veh, false, true, true)
    if plate and plate ~= '' then SetVehicleNumberPlateText(veh, plate) end

    -- the loadout the unit would get when it is taken out (purely visual; ULC models keep their own extras)
    local defaults = defaultExtrasFor(model)
    if defaults then applyDefaultExtras(veh, defaults) end
    applyPreviewToggles()

    -- frame the unit by its size: a bike sits close, the riot van further away
    local mn, mx = GetModelDimensions(hash)
    local c = GetEntityCoords(veh)
    preview.aim = vector3(c.x, c.y, c.z + (mn.z + mx.z) * 0.5)
    preview.dist = math.max(5.0, math.min(22.0, (mx.y - mn.y) * 1.85))
    preview.lift = 0.45 + (mx.z - mn.z) * 0.4
    placePreviewCam()

    local topSpeed = GetVehicleModelEstimatedMaxSpeed(hash)
    local stats = {
        topMph = math.floor(topSpeed * 2.23694 + 0.5),
        speed = percentOf(topSpeed, STAT_REFS.speed),
        accel = percentOf(GetVehicleModelAcceleration(hash), STAT_REFS.acceleration),
        brake = percentOf(GetVehicleModelMaxBraking(hash), STAT_REFS.braking),
        grip = percentOf(GetVehicleModelMaxTraction(hash), STAT_REFS.traction),
        seats = GetVehicleModelNumberOfSeats(hash),
    }
    SetModelAsNoLongerNeeded(hash)
    return stats
end

local function previewActive()
    return preview.open and GarageUI.open and GarageUI.mode == 'fleet'
end

------------------------------------------------------------
-- Take out: the server claims the unit and hands back a bay, spawnvehicle then creates it there
------------------------------------------------------------

local function takeOutUnit(unit)
    QBCore.Functions.TriggerCallback('qb-policegarage:server:spawnvehicle', function(netId, props, health)
        if not netId then
            notify(Lang:t('error.spawn_failed'))
            return
        end

        local veh = waitForVehicle(netId)
        if not veh then
            -- the server made the vehicle but it never reached this client: give the unit back
            notify(Lang:t('error.spawn_failed'))
            QBCore.Functions.TriggerCallback('qb-policegarage:server:recallVehicle', function() end)
            return
        end

        local waited = 0
        while not NetworkHasControlOfEntity(veh) and waited < 1000 do
            NetworkRequestControlOfEntity(veh)
            Wait(50)
            waited = waited + 50
        end

        props = type(props) == 'table' and props or {}
        health = type(health) == 'table' and health or {}

        local hasSavedExtras = type(props.extras) == 'table' and next(props.extras) ~= nil
        if not hasSavedExtras then
            local defaults = defaultExtrasFor(unit.model)
            if defaults then applyDefaultExtras(veh, defaults) end
        end

        QBCore.Functions.SetVehicleProperties(veh, props)
        SetVehicleNumberPlateText(veh, unit.plate)
        SetVehicleEngineHealth(veh, (tonumber(health.engine) or 1000.0) + 0.0)
        SetVehicleBodyHealth(veh, (tonumber(health.body) or 1000.0) + 0.0)
        setFuel(veh, tonumber(health.fuel) or 100.0)

        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
        TriggerEvent('vehiclekeys:client:SetOwner', unit.plate)
        SetVehicleEngineOn(veh, true, true, true)
        notify(Lang:t('success.issued'), 'success')
    end, unit.plate, unit.model, unit.point)
end

--- Shared by both take-out buttons: `route` is the server callback, `arg` its argument.
local function requestTakeOut(route, arg, cb)
    if not GarageUI.open or GarageUI.mode ~= 'fleet' or busy then return cb({ ok = false }) end

    busy = true
    busyToken = busyToken + 1
    local token = busyToken
    SetTimeout(10000, function()
        if busyToken == token then busy = false end
    end)

    QBCore.Functions.TriggerCallback(route, function(unit, reason)
        if busyToken == token then busy = false end

        if type(unit) ~= 'table' or not unit.plate or not unit.point then
            return cb({ ok = false, message = type(reason) == 'string' and reason or Lang:t('error.not_authorized') })
        end

        cb({ ok = true, message = Lang:t('success.issued') })
        closePanel()
        takeOutUnit(unit)
    end, arg)
end

------------------------------------------------------------
-- Store
------------------------------------------------------------

local storing = false

local function storeCurrentVehicle()
    if storing then return end
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end
    local veh = GetVehiclePedIsIn(ped, false)
    if GetPedInVehicleSeat(veh, -1) ~= ped then
        notify(Lang:t('error.not_driver'))
        return
    end

    local plate = QBCore.Functions.GetPlate(veh)
    if not plate or plate == '' then return end

    local fuel = 100.0
    if GetResourceState(Config.FuelResource) == 'started' then
        local ok, value = pcall(function() return exports[Config.FuelResource]:GetFuel(veh) end)
        if ok and tonumber(value) then fuel = tonumber(value) end
    end
    local engine = math.ceil(GetVehicleEngineHealth(veh))
    local body = math.ceil(GetVehicleBodyHealth(veh))
    local props = QBCore.Functions.GetVehicleProperties(veh)

    storing = true
    SetTimeout(10000, function() storing = false end)

    QBCore.Functions.TriggerCallback('qb-policegarage:server:store', function(ok, reason)
        storing = false
        if not ok then
            notify(type(reason) == 'string' and reason or Lang:t('error.store_failed'))
            return
        end

        -- the server removes units it spawned itself; anything still standing (a unit bought at the shop) goes here
        if DoesEntityExist(veh) then
            if IsPedInVehicle(ped, veh, false) then TaskLeaveVehicle(ped, veh, 16) end
            Wait(300)
            if DoesEntityExist(veh) then QBCore.Functions.DeleteVehicle(veh) end
        end
        notify(Lang:t('success.stored'), 'success')
    end, plate, fuel, engine, body, props)
end

------------------------------------------------------------
-- Open
------------------------------------------------------------

local function openFleet()
    if GarageUI.open or opening then return end
    if not isOnDutyLeo() then return notify(Lang:t('error.not_on_duty')) end
    if IsPedInAnyVehicle(PlayerPedId(), false) then return end

    opening = true
    SetTimeout(8000, function() opening = false end)

    QBCore.Functions.TriggerCallback('qb-policegarage:server:getFleet', function(fleet)
        opening = false
        if GarageUI.open then return end
        if type(fleet) ~= 'table' then return notify(Lang:t('error.fleet_failed')) end
        if not isOnDutyLeo() or isDown() or IsPedInAnyVehicle(PlayerPedId(), false) then return end

        -- the 3D preview is a bonus: if it cannot start, the panel opens without it
        local showroom, err = pcall(startPreview)
        if not showroom then
            print(('[qb-policegarage] showroom could not start: %s'):format(tostring(err)))
            pcall(stopPreview)
        end
        GarageUI.show('fleet', MenuVec, Config.CloseDistance, { fleet = fleet, showroom = showroom })
    end)
end

local zone = GarageUI.makeZone({
    name = 'policegarage_zone',
    coords = MenuVec,
    heading = Config.MenuLocation.w,
    length = Config.Zone.length,
    width = Config.Zone.width,
    minZ = Config.MenuLocation.z - 1,
    maxZ = Config.MenuLocation.z + 2,
    prompt = function()
        if IsPedInAnyVehicle(PlayerPedId(), false) then return Lang:t('info.store_prompt') end
        return Lang:t('info.open_prompt')
    end,
})

-- the depot: a second zone where a vehicle is driven in and returned (the terminal zone still stores too)
local StoreVec = vector3(Config.StoreLocation.x, Config.StoreLocation.y, Config.StoreLocation.z)
local storeIsTerminal = #(StoreVec - MenuVec) < 0.5
local storeZone = { inside = false }
if not storeIsTerminal then
    storeZone = GarageUI.makeZone({
        name = 'policegarage_store_zone',
        coords = StoreVec,
        heading = Config.StoreLocation.w,
        length = Config.StoreZone.length,
        width = Config.StoreZone.width,
        minZ = Config.StoreLocation.z - 1,
        maxZ = Config.StoreLocation.z + Config.StoreZone.height,
        prompt = function()
            if IsPedInAnyVehicle(PlayerPedId(), false) then return Lang:t('info.store_prompt') end
            return nil
        end,
    })
end

RegisterCommand('qb-policegarage:interact', function()
    if GarageUI.open or isDown() or not isOnDutyLeo() then return end
    if storeZone.inside and IsPedInAnyVehicle(PlayerPedId(), false) then
        return storeCurrentVehicle()
    end
    if not zone.inside then return end
    if IsPedInAnyVehicle(PlayerPedId(), false) then
        storeCurrentVehicle()
    else
        openFleet()
    end
end, false)

------------------------------------------------------------
-- Names floating above the garage spots (ground ring + small card), only for on-duty police nearby
------------------------------------------------------------

local function labelText(str, x, y, scale, r, g, b, a)
    SetTextFont(4)
    SetTextScale(0.0, scale)
    SetTextColour(r, g, b, a)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(str)
    EndTextCommandDisplayText(x, y)
end

local function drawSpotLabel(pos, ground, title, sub, r, g, b, dist, maxDist)
    local fade = math.max(0.0, math.min(1.0, (maxDist - dist) / 6.0))
    local alpha = math.floor(255 * fade)
    if alpha <= 0 then return end
    DrawMarker(25, pos.x, pos.y, ground + 0.03, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.4, 1.4, 1.0, r, g, b, math.floor(alpha * 0.5), false, false, 2, false, nil, nil, false)
    local onScreen, sx, sy = GetScreenCoordFromWorldCoord(pos.x, pos.y, ground + 1.9)
    if not onScreen then return end
    local k = math.max(0.6, math.min(1.0, 10.0 / math.max(dist, 1.0)))
    local w = 0.105 * k
    local h = (sub and 0.046 or 0.03) * k
    DrawRect(sx, sy, w, h, 10, 12, 20, math.floor(alpha * 0.78))
    DrawRect(sx, sy - h / 2 + 0.0015, w, 0.003, r, g, b, alpha)
    if sub then
        labelText(title, sx, sy - h * 0.42, 0.3 * k, 255, 255, 255, alpha)
        labelText(sub, sx, sy + h * 0.02, 0.2 * k, 175, 184, 200, alpha)
    else
        labelText(title, sx, sy - h * 0.4, 0.28 * k, 255, 255, 255, alpha)
    end
end

CreateThread(function()
    local L = Config.Labels
    if not L or not L.Enabled then return end
    local maxDist = L.DrawDistance or 28.0
    while true do
        local sleep = 1000
        if isOnDutyLeo() and not isDown() and not GarageUI.open then
            local pos = GetEntityCoords(PlayerPedId())
            local near = false
            local d = #(pos - MenuVec)
            if d < maxDist then
                near = true
                drawSpotLabel(MenuVec, MenuVec.z - 1.0, L.Take.title, L.Take.sub, 255, 79, 158, d, maxDist)
            end
            if not storeIsTerminal then
                d = #(pos - StoreVec)
                if d < maxDist then
                    near = true
                    drawSpotLabel(StoreVec, StoreVec.z - 1.0, L.Store.title, L.Store.sub, 47, 216, 238, d, maxDist)
                end
            end
            if L.Bay then
                for i, bay in ipairs(Config.SpawnPoints or {}) do
                    local bp = vector3(bay.x, bay.y, bay.z)
                    d = #(pos - bp)
                    if d < maxDist * 0.6 then
                        near = true
                        drawSpotLabel(bp, bp.z - 0.3, ('%s %d'):format(L.Bay.title or 'BAY', i), L.Bay.sub, 255, 255, 255, d, maxDist * 0.6)
                    end
                end
            end
            sleep = near and 0 or 500
        end
        Wait(sleep)
    end
end)
RegisterKeyMapping('qb-policegarage:interact', Lang:t('info.key_label'), 'keyboard', 'E')

-- ox_target / other resources can still open the panel by event
RegisterNetEvent('qb-policegarage:client:openCategories', function()
    openFleet()
end)

------------------------------------------------------------
-- NUI callbacks (names must match html/script.js: close, refresh, takeVehicle, takeStored, recall)
------------------------------------------------------------

RegisterNUICallback('close', function(_, cb)
    closePanel()
    cb({ ok = true })
end)

RegisterNUICallback('refresh', function(_, cb)
    if not GarageUI.open or GarageUI.mode ~= 'fleet' then return cb({ ok = false }) end
    QBCore.Functions.TriggerCallback('qb-policegarage:server:getFleet', function(fleet)
        if type(fleet) ~= 'table' then return cb({ ok = false, message = Lang:t('error.fleet_failed') }) end
        cb({ ok = true, fleet = fleet })
    end)
end)

RegisterNUICallback('takeVehicle', function(data, cb)
    if type(data) ~= 'table' or type(data.model) ~= 'string' or #data.model > 64 then return cb({ ok = false }) end
    requestTakeOut('qb-policegarage:server:spawnNewVehicle', data.model, cb)
end)

RegisterNUICallback('takeStored', function(data, cb)
    if type(data) ~= 'table' or type(data.plate) ~= 'string' or #data.plate > 8 then return cb({ ok = false }) end
    requestTakeOut('qb-policegarage:server:takeStoredVehicle', data.plate, cb)
end)

RegisterNUICallback('recall', function(_, cb)
    if not GarageUI.open or GarageUI.mode ~= 'fleet' or busy then return cb({ ok = false }) end
    busy = true
    busyToken = busyToken + 1
    local token = busyToken
    SetTimeout(10000, function()
        if busyToken == token then busy = false end
    end)

    QBCore.Functions.TriggerCallback('qb-policegarage:server:recallVehicle', function(ok, reason)
        if busyToken == token then busy = false end
        if ok then return cb({ ok = true, message = Lang:t('success.recalled') }) end
        cb({ ok = false, message = type(reason) == 'string' and reason or Lang:t('error.no_unit_out') })
    end)
end)

------------------------------------------------------------
-- Showroom NUI callbacks (html/script.js): previewShow, previewClear, previewRotate, previewZoom, previewView,
-- previewToggle. All of them are no-ops unless the fleet panel and its showroom are open.
------------------------------------------------------------

RegisterNUICallback('previewShow', function(data, cb)
    if type(data) ~= 'table' or type(data.model) ~= 'string' or data.model == '' or #data.model > 64 or not previewActive() then
        return cb({ ok = false })
    end
    local plate = type(data.plate) == 'string' and data.plate:sub(1, 8) or nil
    CreateThread(function()
        local ok, stats = pcall(showPreviewVehicle, data.model, plate)
        if not ok then
            print(('[qb-policegarage] preview of %s failed: %s'):format(data.model, tostring(stats)))
            stats = nil
        end
        if stats then cb({ ok = true, stats = stats }) else cb({ ok = false }) end
    end)
end)

RegisterNUICallback('previewClear', function(_, cb)
    if preview.open then removePreviewVehicle() end
    cb({ ok = true })
end)

RegisterNUICallback('previewRotate', function(data, cb)
    cb({ ok = true })
    local delta = type(data) == 'table' and tonumber(data.delta) or nil
    if not previewActive() or not delta or delta ~= delta then return end
    -- delta > 0: the officer dragged to the right
    preview.target = (preview.target + math.max(-180.0, math.min(180.0, delta))) % 360.0
    preview.lastDrag = GetGameTimer()
end)

RegisterNUICallback('previewZoom', function(data, cb)
    cb({ ok = true })
    local delta = type(data) == 'table' and tonumber(data.delta) or nil
    if not previewActive() or not delta or delta ~= delta then return end
    -- delta > 0: zoom in
    preview.zoom = math.max(0.55, math.min(1.5, preview.zoom - math.max(-0.5, math.min(0.5, delta))))
    placePreviewCam()
end)

RegisterNUICallback('previewView', function(data, cb)
    cb({ ok = true })
    local offset = type(data) == 'table' and VIEW_OFFSETS[data.name] or nil
    if not previewActive() or not offset or not preview.spot then return end
    preview.target = (preview.spot.w + CAM_ANGLE + offset) % 360.0
    preview.spin = false
    preview.lastDrag = GetGameTimer()
end)

RegisterNUICallback('previewToggle', function(data, cb)
    cb({ ok = true })
    if not previewActive() or type(data) ~= 'table' or not PREVIEW_TOGGLES[data.name] then return end
    preview[data.name] = data.on == true
    if data.name ~= 'spin' then applyPreviewToggles() end
end)
