-- Killcam: when another player (or an NPC, see Config.Killcam.OnlyPlayers) puts you down, the camera looks over
-- their shoulder for a few seconds. Started from the damage handler in dead.lua, which pauses the downed/dead
-- screen while VBRPKillcamActive() is true. The NUI gets one { mode = 'killcam' } message and a 'hide' at the end.

local kc = {
    token = 0,      -- bumped on every start and finish, so an old thread never touches a newer killcam
    state = nil,    -- nil | 'pending' (asking the server for the name) | 'active' (camera on screen)
    guardUntil = 0, -- failsafe expiry for VBRPKillcamActive(): the death screen can never stay paused
    startedAt = 0,  -- the damage event fires several times per death: one killcam per ~10 s
    cam = nil,
    shown = false,  -- the 'killcam' overlay was sent, so a 'hide' is owed
}

-- GTA damage types that QBCore.Shared.Weapons does not know
local envCauses = {
    [`WEAPON_RUN_OVER_BY_CAR`] = 'Vehicle',
    [`WEAPON_RAMMED_BY_CAR`] = 'Vehicle',
    [`VEHICLE_WEAPON_ROTORS`] = 'Helicopter rotors',
    [`WEAPON_HELI_CRASH`] = 'Helicopter crash',
    [`WEAPON_FALL`] = 'Fall',
    [`WEAPON_DROWNING`] = 'Drowning',
    [`WEAPON_DROWNING_IN_VEHICLE`] = 'Drowning',
    [`WEAPON_EXPLOSION`] = 'Explosion',
    [`WEAPON_FIRE`] = 'Fire',
    [`WEAPON_BLEEDING`] = 'Blood loss',
    [`WEAPON_ELECTRIC_FENCE`] = 'Electric fence',
    [`WEAPON_BARBED_WIRE`] = 'Barbed wire',
    [`WEAPON_EXHAUSTION`] = 'Exhaustion',
    [`WEAPON_HIT_BY_WATER_CANNON`] = 'Water cannon',
    [`WEAPON_ANIMAL`] = 'Animal attack',
    [`WEAPON_COUGAR`] = 'Animal attack',
}

-- weapon hashes can arrive signed or unsigned, the tables are keyed by the signed form
local function hashLookup(tbl, hash)
    if type(tbl) ~= 'table' or type(hash) ~= 'number' or hash == 0 then return nil end
    local value = tbl[hash]
    if value == nil and hash > 0x7FFFFFFF then
        value = tbl[hash - 0x100000000]
    elseif value == nil and hash < 0 then
        value = tbl[hash + 0x100000000]
    end
    return value
end

-- readable label for what did the damage: weapon label, GTA damage type, 'Vehicle', or nil when unknown
function VBRPDeathCauseLabel(attacker, weapon, viaVehicle)
    local item = hashLookup(QBCore.Shared and QBCore.Shared.Weapons, weapon)
    if type(item) == 'table' and type(item.label) == 'string' then return item.label end
    local env = hashLookup(envCauses, weapon)
    if env then return env end
    if viaVehicle or (type(attacker) == 'number' and attacker > 0 and DoesEntityExist(attacker) and IsEntityAVehicle(attacker)) then
        return 'Vehicle'
    end
    return nil
end

-- dead.lua skips its downed/dead UI pushes and the screen effects while this is true
function VBRPKillcamActive()
    return kc.state ~= nil and GetGameTimer() < kc.guardUntil
end

local function releaseCam(instant)
    local cam = kc.cam
    if not cam then return end
    kc.cam = nil
    local rendering = GetRenderingCam()
    -- another script's camera (hospital bed...) took over: leave the screen to it and only drop ours
    if rendering == -1 or rendering == cam or not DoesCamExist(rendering) then
        if instant then
            RenderScriptCams(false, false, 0, true, false)
        else
            RenderScriptCams(false, true, 600, true, false)
        end
    end
    if DoesCamExist(cam) then DestroyCam(cam, false) end
end

-- ends the killcam with this token (no-op when it already ended): camera back, overlay hidden
local function finish(token, instant)
    if token ~= kc.token or not kc.state then return end
    kc.token = kc.token + 1
    kc.state = nil
    kc.guardUntil = 0
    releaseCam(instant)
    if kc.shown then
        kc.shown = false
        VBRPDeathUI({ mode = 'hide' }) -- dead.lua puts the downed/dead screen back on its next tick
    end
end

local function cancelKillcam(instant)
    finish(kc.token, instant)
end

-- the ped behind an entity: a vehicle counts as its driver
local function pedFrom(entity)
    if type(entity) ~= 'number' or entity <= 0 or not DoesEntityExist(entity) then return nil, false end
    if IsEntityAVehicle(entity) then
        local driver = GetPedInVehicleSeat(entity, -1)
        if driver ~= 0 and DoesEntityExist(driver) then return driver, true end
        return nil, true
    end
    if IsEntityAPed(entity) then return entity, false end
    return nil, false
end

local function resolveKiller(victimPed, attacker)
    local killer, viaVehicle = pedFrom(attacker)
    if not killer then
        -- the attacker was no ped (or is gone): ask the game who it thinks killed us
        local fallback, fallbackVehicle = pedFrom(GetPedSourceOfDeath(victimPed))
        if not fallback then
            fallback, fallbackVehicle = pedFrom((NetworkGetEntityKillerOfPlayer(PlayerId())))
        end
        killer, viaVehicle = fallback, viaVehicle or fallbackVehicle
    end
    return killer, viaVehicle
end

-- the server only answers right after a death, for an online player close by (server/main.lua)
local function fetchKillerName(serverId)
    local done, result = false, nil
    QBCore.Functions.TriggerCallback('qb-ambulancejob:server:getKillerInfo', function(info)
        done, result = true, info
    end, serverId)
    -- never hang on a slow server: carry on without a name
    local deadline = GetGameTimer() + 1500
    while not done and GetGameTimer() < deadline do Wait(50) end
    if type(result) == 'table' and type(result.name) == 'string' and result.name ~= '' then
        return result.name:sub(1, 64)
    end
    return nil
end

-- over-the-shoulder framing, recomputed every frame (s keeps the smoothed values between frames)
local function aim(cam, killerPed, s, snap)
    if DoesEntityExist(killerPed) then
        s.head = GetPedBoneCoords(killerPed, 31086, 0.0, 0.0, 0.0) -- killer gone mid-killcam: hold the last spot
    end
    local kh = s.head
    local vh = GetPedBoneCoords(PlayerPedId(), 31086, 0.0, 0.0, 0.0)
    local dx, dy = vh.x - kh.x, vh.y - kh.y
    local flat = math.sqrt(dx * dx + dy * dy)
    if flat > 0.05 then s.fx, s.fy = dx / flat, dy / flat end
    local fx, fy = s.fx, s.fy
    -- behind the killer's head along the line of fire, a bit to the right (right = fy, -fx) and up
    local tx, ty, tz = kh.x - fx * 1.1 + fy * 0.45, kh.y - fy * 1.1 - fx * 0.45, kh.z + 0.45
    if StartExpensiveSynchronousShapeTestLosProbe then
        -- a wall behind the killer: put the camera just in front of it instead of inside it (1 map + 16 objects)
        local ray = StartExpensiveSynchronousShapeTestLosProbe(kh.x, kh.y, kh.z, tx, ty, tz, 17, DoesEntityExist(killerPed) and killerPed or 0, 7)
        local _, hit, hitPos = GetShapeTestResult(ray)
        if (hit == true or hit == 1) and hitPos then
            local bx, by, bz = hitPos.x - kh.x, hitPos.y - kh.y, hitPos.z - kh.z
            local len = math.sqrt(bx * bx + by * by + bz * bz)
            local keep = math.max(0.0, len - 0.2) / math.max(len, 0.001)
            tx, ty, tz = kh.x + bx * keep, kh.y + by * keep, kh.z + bz * keep
        end
    end
    -- farther away = narrower lens: 55 degrees up close, 28 from about 60 m
    local dist = #(vh - kh)
    local fov = 55.0 - 27.0 * math.min(1.0, math.max(0.0, (dist - 3.0) / 57.0))
    if snap then
        s.x, s.y, s.z, s.ax, s.ay, s.az, s.fov = tx, ty, tz, vh.x, vh.y, vh.z, fov
    else
        -- light smoothing against head bob; a big jump (killer in a fast vehicle) is followed directly
        local a = 1.0 - math.exp(-GetFrameTime() * 10.0)
        local mx, my, mz = tx - s.x, ty - s.y, tz - s.z
        if mx * mx + my * my + mz * mz > 4.0 then a = 1.0 end
        s.x, s.y, s.z = s.x + mx * a, s.y + my * a, s.z + mz * a
        s.ax, s.ay, s.az = s.ax + (vh.x - s.ax) * a, s.ay + (vh.y - s.ay) * a, s.az + (vh.z - s.az) * a
        s.fov = s.fov + (fov - s.fov) * a
    end
    SetCamCoord(cam, s.x, s.y, s.z)
    PointCamAtCoord(cam, s.ax, s.ay, s.az)
    SetCamFov(cam, s.fov)
end

local function run(token, k)
    local cfg = Config.Killcam
    local name
    if k.serverId and cfg.ShowName then
        Wait(400) -- let the server see this ped dead before asking, it checks that
        if token ~= kc.token then return end
        name = fetchKillerName(k.serverId)
        if token ~= kc.token then return end
    end
    if isInHospitalBed then return end

    local duration = math.min(30, math.max(1, tonumber(cfg.Duration) or 6))
    local canSkip = type(cfg.SkipKey) == 'number'
    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    kc.cam = cam
    kc.state = 'active'
    local startAt = GetGameTimer()
    local endAt = startAt + duration * 1000
    local skipFrom = startAt + 500 -- a SPACE still held/spammed from the fight does not skip it instantly
    kc.guardUntil = endAt + 2000

    local s = { head = k.head, fx = k.fx, fy = k.fy }
    aim(cam, k.ped, s, true)
    RenderScriptCams(true, true, 700, true, false)
    kc.shown = true
    VBRPDeathUI({
        mode = 'killcam',
        name = cfg.ShowName and name or nil,
        id = cfg.ShowId and k.serverId or nil,
        weapon = cfg.ShowWeapon and k.weapon or nil,
        distance = cfg.ShowDistance and k.distance or nil,
        duration = duration,
        canSkip = canSkip,
        npc = not k.isPlayer,
    })

    local sawDown = false
    while true do
        Wait(0)
        if token ~= kc.token then return end -- cancelled (revive, unload, resource stop): already cleaned up
        local now = GetGameTimer()
        if now >= endAt then return end
        -- the control thread in dead.lua disables every control while down, hence the Disabled variant
        if canSkip and now >= skipFrom and IsDisabledControlJustPressed(0, cfg.SkipKey) then return end
        if isInHospitalBed or not DoesCamExist(cam) then return end
        -- revived: the downed/dead state was there and is gone again
        if isDead or InLaststand then
            sawDown = true
        elseif sawDown then
            return
        end
        aim(cam, k.ped, s, false)
    end
end

-- called from the damage handler (dead.lua) on a fresh death, before SetLaststand(true) yields.
-- Never waits: everything slow runs in its own thread.
function VBRPStartKillcam(victim, attacker, weapon)
    local cfg = Config.Killcam
    if not cfg or not cfg.Enabled then return end
    local now = GetGameTimer()
    if kc.state or (kc.startedAt > 0 and now - kc.startedAt < 10000) then return end

    local victimPed = PlayerPedId()
    local killerPed, viaVehicle = resolveKiller(victimPed, attacker)
    if not killerPed or killerPed == victimPed or killerPed == victim then return end -- unknown killer or suicide

    local isPlayer = IsPedAPlayer(killerPed)
    local serverId
    if isPlayer then
        local player = NetworkGetPlayerIndexFromPed(killerPed)
        if player == PlayerId() then return end
        if player ~= -1 then
            serverId = GetPlayerServerId(player)
            if not serverId or serverId <= 0 then serverId = nil end
        end
    elseif cfg.OnlyPlayers then
        return
    end

    local distance = #(GetEntityCoords(killerPed) - GetEntityCoords(victimPed))
    if distance > (tonumber(cfg.MaxDistance) or 250.0) then return end

    local fwd = GetEntityForwardVector(killerPed)
    local flen = math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y)
    local k = {
        ped = killerPed,
        serverId = serverId,
        isPlayer = isPlayer,
        weapon = VBRPDeathCauseLabel(attacker, weapon, viaVehicle),
        distance = math.floor(distance * 10 + 0.5) / 10,
        head = GetPedBoneCoords(killerPed, 31086, 0.0, 0.0, 0.0),
        fx = flen > 0.01 and fwd.x / flen or 0.0, -- only used while killer and victim overlap
        fy = flen > 0.01 and fwd.y / flen or 1.0,
    }

    kc.token = kc.token + 1
    local token = kc.token
    kc.state = 'pending'
    kc.startedAt = now
    kc.guardUntil = now + 3000 -- covers the 400 ms wait + 1.5 s name timeout

    CreateThread(function()
        local ok, err = pcall(run, token, k)
        if not ok then print(('[qb-ambulancejob] killcam stopped: %s'):format(tostring(err))) end
        finish(token, false) -- camera and screen are always handed back
    end)
end

-- Events

-- revived (EMS, first aid, admin, hospital bed): stop right away
RegisterNetEvent('hospital:client:Revive', function()
    cancelKillcam(false)
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    cancelKillcam(true)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    cancelKillcam(true) -- never leave a script camera behind
end)
