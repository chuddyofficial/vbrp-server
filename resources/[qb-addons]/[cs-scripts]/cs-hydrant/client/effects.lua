local activeSprays = {} -- [coordsKey] = particle handle
local starting = {} -- [coordsKey] = true while a spray is still loading its asset (stops double starts)
local flowing = {} -- [coordsKey] = known hydrant entry, only hydrants that should currently spray

local wetUntil = 0
local wetSince = nil
local wetThreadRunning = false
local sprintPenaltyApplied = false
local sickToken = 0 -- bumped to cancel a running sickness loop

-- ═══════════════════════════════════════════
--  ASSET LOADING (bounded: a missing asset must not hang a thread forever)
-- ═══════════════════════════════════════════

function Hydrant_LoadPtfx(dict)
    if HasNamedPtfxAssetLoaded(dict) then return true end
    RequestNamedPtfxAsset(dict)
    local deadline = GetGameTimer() + 5000
    while not HasNamedPtfxAssetLoaded(dict) do
        if GetGameTimer() > deadline then return false end
        Wait(10)
    end
    return true
end

function Hydrant_LoadAnimDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local deadline = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > deadline then return false end
        Wait(10)
    end
    return true
end

function Hydrant_LoadModel(model)
    if HasModelLoaded(model) then return true end
    RequestModel(model)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(model) do
        if GetGameTimer() > deadline then return false end
        Wait(10)
    end
    return true
end

-- ═══════════════════════════════════════════
--  SPRAY (culled by render distance)
-- ═══════════════════════════════════════════

local function startSpray(known)
    local key = known.key or Hydrant_CoordsKey(known.coords)
    if activeSprays[key] or starting[key] then return end
    starting[key] = true

    local coords = known.coords
    if Hydrant_LoadPtfx(Config.Effects.Spray.dict) and flowing[key] then
        UseParticleFxAssetNextCall(Config.Effects.Spray.dict)
        local handle = StartParticleFxLoopedAtCoord(Config.Effects.Spray.name, coords.x, coords.y, coords.z + 0.2, 0.0, 0.0, 0.0, 1.0, false, false, false, false)
        if handle and handle ~= 0 then
            activeSprays[key] = handle
            if Config.Effects.Spray.sound then
                PlaySoundFromCoord(-1, Config.Effects.Spray.sound.name, coords.x, coords.y, coords.z, Config.Effects.Spray.sound.set, false, 20, false)
            end
        end
    end
    starting[key] = nil
end

local function stopSpray(key)
    local handle = activeSprays[key]
    if handle then
        StopParticleFxLooped(handle, false)
        RemoveParticleFx(handle, false)
    end
    activeSprays[key] = nil
end

-- Called whenever a hydrant's state changes (state bag, event or sync): keeps the "should spray" set current
-- and starts/stops the particle right away if the player is within render range.
function Effects_Refresh(known)
    local key = known.key or Hydrant_CoordsKey(known.coords)
    known.key = key

    if Config.Effects.Enabled and Hydrant_IsFlowing(known.state) then
        flowing[key] = known
        if #(GetEntityCoords(PlayerPedId()) - known.coords) <= Config.RenderCullDistance then
            CreateThread(function() startSpray(known) end)
        end
    else
        flowing[key] = nil
        stopSpray(key)
    end
end

-- Distance culling. Only walks hydrants that are flowing (usually zero), so it costs nothing when idle.
CreateThread(function()
    while true do
        Wait(3000)

        if next(flowing) ~= nil or next(activeSprays) ~= nil then
            local playerCoords = GetEntityCoords(PlayerPedId())
            local cull = Config.RenderCullDistance

            for key, known in pairs(flowing) do
                local distance = #(playerCoords - known.coords)
                if distance <= cull and not activeSprays[key] then
                    startSpray(known)
                elseif distance > cull + 10.0 and activeSprays[key] then
                    stopSpray(key) -- 10 m hysteresis so walking along the edge does not flicker
                end
            end

            -- a particle whose hydrant stopped flowing without Refresh (e.g. wiped by a resync)
            for key in pairs(activeSprays) do
                if not flowing[key] then stopSpray(key) end
            end
        end
    end
end)

function Effects_StopAllSprays()
    for key in pairs(activeSprays) do
        stopSpray(key)
    end
    starting = {}
end

-- ═══════════════════════════════════════════
--  BURST
-- ═══════════════════════════════════════════

function Effects_PlayBurst(coords)
    local ped = PlayerPedId()
    local distance = #(GetEntityCoords(ped) - coords)

    if Config.Effects.Enabled and distance <= Config.RenderCullDistance then
        if Hydrant_LoadPtfx(Config.Effects.Burst.dict) then
            UseParticleFxAssetNextCall(Config.Effects.Burst.dict)
            StartParticleFxNonLoopedAtCoord(Config.Effects.Burst.name, coords.x, coords.y, coords.z + 0.5, 0.0, 0.0, 0.0, 2.0, false, false, false)
        end

        if Config.Effects.Burst.sound then
            PlaySoundFromCoord(-1, Config.Effects.Burst.sound.name, coords.x, coords.y, coords.z, Config.Effects.Burst.sound.set, false, 40, false)
        end
    end

    if IsEntityDead(ped) then return end

    local vehicle = GetVehiclePedIsIn(ped, false)

    -- ragdoll only people on foot (it used to also ragdoll drivers, which kicks them out of the seat)
    if distance <= Config.Burst.RagdollRadius and vehicle == 0 then
        SetPedToRagdoll(ped, 1500, 1500, 0, false, false, false)
    end

    if distance <= Config.Burst.VehiclePushbackRadius and vehicle ~= 0 and GetPedInVehicleSeat(vehicle, -1) == ped then
        local dir = GetEntityCoords(vehicle) - coords
        local length = #dir
        if length > 0.01 then
            dir = dir / length
            local forceMag = Config.Burst.VehiclePushbackForce
            ApplyForceToEntity(vehicle, 1, dir.x * forceMag, dir.y * forceMag, 0.5, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
        end
    end

    if distance <= Config.Burst.WetnessRadius then
        Effects_ApplyWetness()
    end
end

-- ═══════════════════════════════════════════
--  WETNESS
-- ═══════════════════════════════════════════

local freezingHashes = nil
local function isColdWeather()
    if not freezingHashes then
        freezingHashes = {}
        for _, name in ipairs(Config.FreezingWeathers) do
            freezingHashes[GetHashKey(name)] = true
        end
    end
    -- the weather API reports hashes; the old code compared them to the config strings and never matched
    return freezingHashes[GetPrevWeatherTypeHashName()] == true or freezingHashes[GetNextWeatherTypeHashName()] == true
end

local function clearWetness()
    local ped = PlayerPedId()
    ClearPedWetness(ped)
    if sprintPenaltyApplied then
        SetRunSprintMultiplierForPlayer(PlayerId(), 1.0)
        sprintPenaltyApplied = false
    end
    wetUntil = 0
    wetSince = nil
end

-- One thread, only alive while the player is actually wet.
local function wetnessThread()
    if wetThreadRunning then return end
    wetThreadRunning = true
    CreateThread(function()
        while wetUntil > 0 do
            Wait(1000)
            local nowMs = GetGameTimer()

            if nowMs >= wetUntil or IsEntityDead(PlayerPedId()) then
                clearWetness() -- also gives back the sprint speed (the old code never reset the penalty)
            elseif wetSince and (nowMs - wetSince) >= Config.Wetness.coldStaminaPenaltyThreshold and isColdWeather() then
                if not sprintPenaltyApplied then
                    SetRunSprintMultiplierForPlayer(PlayerId(), 0.9)
                    sprintPenaltyApplied = true
                end
            end
        end
        wetThreadRunning = false
    end)
end

function Effects_ApplyWetness()
    if not Config.Wetness.enabled then return end

    -- wetness height persists on the ped until ClearPedWetness (calling the "this frame" native once a second
    -- did nothing visible)
    SetPedWetnessHeight(PlayerPedId(), 2.0)

    wetUntil = GetGameTimer() + Config.Wetness.dryTime
    wetSince = wetSince or GetGameTimer()
    wetnessThread()
end

RegisterNetEvent('cs-hydrant:client:applyWetness', function()
    Effects_ApplyWetness()
end)

-- ═══════════════════════════════════════════
--  SICKNESS
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-hydrant:client:applySickness', function()
    Notify.Send(Loc('quality_sick'), "error")

    local effects = Config.Quality.Effects
    local ped = PlayerPedId()

    if math.random() <= effects.vomitChance and Hydrant_LoadAnimDict("mp_player_intdrink") then
        TaskPlayAnim(ped, "mp_player_intdrink", "loop_bottle", 8.0, -8.0, -1, 1, 0, false, false, false)
        SetTimeout(3000, function()
            ClearPedTasks(PlayerPedId())
        end)
    end

    TriggerEvent('hud:client:StressLevel', effects.stressGain)

    -- a second sickness restarts the timer instead of stacking another health-drain thread
    sickToken = sickToken + 1
    local token = sickToken
    CreateThread(function()
        local elapsed = 0
        while elapsed < effects.sicknessDuration and token == sickToken do
            Wait(effects.healthTickInterval)
            elapsed = elapsed + effects.healthTickInterval

            local current = PlayerPedId()
            if token ~= sickToken or IsEntityDead(current) then break end
            SetEntityHealth(current, math.max(GetEntityHealth(current) - effects.healthDrainPerTick, 100))
        end
    end)
end)

-- ═══════════════════════════════════════════
--  CLEANUP
-- ═══════════════════════════════════════════

-- logout / character switch: drop everything that belongs to the player
function Effects_ResetPlayer()
    sickToken = sickToken + 1
    clearWetness()
end

-- resource stop: drop everything this resource created
function Effects_Cleanup()
    Effects_StopAllSprays()
    flowing = {}
    Effects_ResetPlayer()
    -- never unload "core": the base game and other scripts share it
    if Config.Effects.Spray.dict ~= "core" then RemoveNamedPtfxAsset(Config.Effects.Spray.dict) end
    if Config.Effects.Burst.dict ~= "core" then RemoveNamedPtfxAsset(Config.Effects.Burst.dict) end
end
