-- ═══════════════════════════════════════════
--  AUTHORITATIVE HYDRANT STATE
-- ═══════════════════════════════════════════
-- Every hydrant's state lives here and nowhere else. Clients keep a read-only mirror fed by
--   1. the GlobalState bag "hydrant:<coordsKey>"  (also what late joiners / other resources can read)
--   2. the 'cs-hydrant:client:hydrantStateChanged' event (coords, state, rev) sent on every state change
--   3. a full snapshot on 'cs-hydrant:client:syncHydrants' (login / resource restart)
-- Every write bumps hydrant.rev; both channels carry it so the client can drop a stale update that
-- arrives after a newer one. Bags also carry Hydrants_Epoch so leftovers from a previous run of this
-- resource (GlobalState outlives resource restarts) are ignored by clients.
--
-- Hydrants[key] = {
--   coords, key, districtId, state, pressure, quality, rev,
--   lockedBy, openedBy, openedAt (GetGameTimer ms), dirty,
--   brokenAt, brokenBy, lastRepairPayAt, hoseAt   -- runtime-only, not persisted
-- }
Hydrants = {}
Hydrants_Ready = not Config.UseDatabase -- persistence.lua flips this once the DB rows are loaded
Hydrants_Epoch = os.time() * 1000 + math.random(0, 999)

local hydrantCount = 0
local grid = {} -- spatial index: ["cx:cy"] = { [key] = hydrant }, so lookups never scan every hydrant
local CELL = 8.0

GlobalState['cs-hydrant:epoch'] = Hydrants_Epoch

local function now()
    return GetGameTimer()
end

local function cellKey(x, y)
    return ("%d:%d"):format(math.floor(x / CELL), math.floor(y / CELL))
end

-- ═══════════════════════════════════════════
--  CREATE / LOOKUP
-- ═══════════════════════════════════════════
local function resolveDistrict(coords)
    if Config.UseDistrictSupply then return Districts_Resolve(coords) end
    return Config.DefaultDistrict
end

local function buildDefault(coords)
    local district = resolveDistrict(coords)
    return {
        coords = coords,
        key = Hydrant_CoordsKey(coords),
        districtId = district.id,
        state = HydrantState.Closed,
        pressure = district.maxPressure or Config.Pressure.Max,
        quality = math.min(Config.Quality.Max, math.max(0, 70 + district.qualityModifier + math.random(-10, 10))),
        rev = 0,
        dirty = true,
    }
end

-- Adds an (already built or DB-loaded) hydrant to the table and the spatial index.
function State_Register(hydrant)
    if Hydrants[hydrant.key] then return Hydrants[hydrant.key] end
    hydrant.rev = hydrant.rev or 0
    Hydrants[hydrant.key] = hydrant
    hydrantCount = hydrantCount + 1
    local ck = cellKey(hydrant.coords.x, hydrant.coords.y)
    grid[ck] = grid[ck] or {}
    grid[ck][hydrant.key] = hydrant
    return hydrant
end

-- Nearest tracked hydrant within `radius` (3D), or nil. Only looks at neighbouring grid cells.
function State_Find(coords, radius)
    radius = radius or Config.HydrantSnapRadius
    local span = math.ceil(radius / CELL)
    local cx, cy = math.floor(coords.x / CELL), math.floor(coords.y / CELL)
    local best, bestDist
    for dx = -span, span do
        for dy = -span, span do
            local bucket = grid[("%d:%d"):format(cx + dx, cy + dy)]
            if bucket then
                for _, h in pairs(bucket) do
                    local d = #(h.coords - coords)
                    if d <= radius and (not bestDist or d < bestDist) then
                        best, bestDist = h, d
                    end
                end
            end
        end
    end
    return best, bestDist
end

-- Read-only lookup: returns the tracked hydrant, or a throw-away default (NOT stored, NOT persisted)
-- so inspecting / checking a hydrant nobody has touched yet does not create database rows.
function State_Peek(coords)
    return State_Find(coords) or buildDefault(coords)
end

-- Returns the tracked hydrant (creating it on first use). nil when the tracked-hydrant cap is reached.
function State_Get(coords)
    local existing = State_Find(coords)
    if existing then return existing end
    if hydrantCount >= Config.MaxTrackedHydrants then
        print(("^1[cs-hydrant] MaxTrackedHydrants (%d) reached; refusing to track a new hydrant at %s^0"):format(Config.MaxTrackedHydrants, tostring(coords)))
        return nil
    end
    return State_Register(buildDefault(coords))
end

function State_GetByKey(key)
    return Hydrants[key]
end

function State_GetAll()
    return Hydrants
end

-- ═══════════════════════════════════════════
--  WRITE (single choke point)
-- ═══════════════════════════════════════════
local function bagPayload(hydrant)
    return {
        state = hydrant.state,
        pressure = hydrant.pressure,
        quality = hydrant.quality,
        districtId = hydrant.districtId,
        lockedBy = hydrant.lockedBy and true or false,
        coords = hydrant.coords,
        rev = hydrant.rev,
        epoch = Hydrants_Epoch,
    }
end

function State_WriteBag(hydrant)
    GlobalState[Hydrant_StateBagKey(hydrant.coords)] = bagPayload(hydrant)
end

-- Compact record used by the snapshot sync and the admin/overlay lists.
function State_Snapshot(hydrant)
    return {
        coords = hydrant.coords,
        state = hydrant.state,
        pressure = hydrant.pressure,
        quality = hydrant.quality,
        districtId = hydrant.districtId,
        rev = hydrant.rev,
    }
end

local CLEARABLE_FIELDS = { openedBy = true, openedAt = true, lockedBy = true, brokenBy = true }

-- Applies a patch, bumps the revision, refreshes the bag and, when the state changed, tells everyone.
-- Other server resources can listen to the local event 'cs-hydrant:server:stateChanged'
-- (key, coords, newState, oldState).
function State_Patch(hydrant, patch)
    local oldState = hydrant.state
    for k, v in pairs(patch) do
        -- pairs() skips nil values, so a patch can never clear a field with nil (the old code silently kept
        -- openedBy/lockedBy forever). Callers pass false to clear these fields; they are stored as nil.
        if v == false and CLEARABLE_FIELDS[k] then
            hydrant[k] = nil
        else
            hydrant[k] = v
        end
    end

    local newState = hydrant.state
    if newState ~= oldState then
        local entersBroken = (newState == HydrantState.Burst or newState == HydrantState.Jammed)
            and oldState ~= HydrantState.Burst and oldState ~= HydrantState.Jammed
        if entersBroken then
            hydrant.brokenAt = now()
            hydrant.brokenBy = patch.brokenBy -- nil unless the caller says who caused it
            if newState == HydrantState.Jammed and not patch.openedAt then
                hydrant.openedAt = now() -- timestamp for JammedAutoResolveMinutes
            end
        end
    end

    hydrant.rev = (hydrant.rev or 0) + 1
    hydrant.dirty = true
    State_WriteBag(hydrant)

    if newState ~= oldState then
        TriggerClientEvent('cs-hydrant:client:hydrantStateChanged', -1, hydrant.coords, newState, hydrant.rev)
        TriggerEvent('cs-hydrant:server:stateChanged', hydrant.key, hydrant.coords, newState, oldState)
    end
    return hydrant
end

-- Coordinate-based wrappers kept for the other server files. Return nil when the hydrant cannot be tracked.
function State_Set(coords, patch)
    local hydrant = State_Get(coords)
    if not hydrant then return nil end
    return State_Patch(hydrant, patch)
end

function State_SetState(coords, newState, extra)
    local patch = { state = newState }
    if extra then
        for k, v in pairs(extra) do
            patch[k] = v
        end
    end
    return State_Set(coords, patch)
end

function State_IsOpenLike(hydrant)
    return Hydrant_IsFlowing(hydrant.state)
end

-- ═══════════════════════════════════════════
--  DISTRICT SUPPLY
-- ═══════════════════════════════════════════
-- DistrictSupply[districtId] = { pressure, outage, load }
DistrictSupply = {}

local function getDistrictConfig(districtId)
    for _, d in ipairs(Config.Districts) do
        if d.id == districtId then return d end
    end
    return Config.DefaultDistrict
end

function State_GetDistrict(districtId)
    local supply = DistrictSupply[districtId]
    if not supply then
        local cfg = getDistrictConfig(districtId)
        supply = { pressure = cfg.maxPressure or Config.Pressure.Max, outage = false, load = 0 }
        DistrictSupply[districtId] = supply
    end
    return supply
end

local function writeDistrictBag(districtId, supply)
    GlobalState[("district:%s"):format(districtId)] = {
        outage = supply.outage,
        pressure = math.floor(supply.pressure + 0.5),
        epoch = Hydrants_Epoch,
    }
end

function State_SetDistrictOutage(districtId, outage)
    local supply = State_GetDistrict(districtId)
    supply.outage = outage and true or false
    writeDistrictBag(districtId, supply)
end

-- The pressure a drink/bottle/hose can actually draw: limited by the hydrant itself and by its district.
function State_EffectivePressure(hydrant)
    local district = State_GetDistrict(hydrant.districtId)
    return math.min(hydrant.pressure, district.pressure), district
end

-- Recomputes every district's pressure from how many hydrants are flowing in it. Opening many
-- hydrants in one district starves the whole district; closing them lets it recover.
local function updateDistrictPressure(stepSeconds)
    local load = {}
    for _, h in pairs(Hydrants) do
        if Hydrant_IsFlowing(h.state) then
            load[h.districtId] = (load[h.districtId] or 0) + 1
        end
    end

    local seen = {}
    for districtId in pairs(load) do seen[districtId] = true end
    for districtId in pairs(DistrictSupply) do seen[districtId] = true end

    for districtId in pairs(seen) do
        local supply = State_GetDistrict(districtId)
        local maxPressure = getDistrictConfig(districtId).maxPressure or Config.Pressure.Max
        local count = load[districtId] or 0
        local ceiling = math.max(Config.Pressure.DistrictFloor, maxPressure - count * Config.Pressure.DistrictDropPerOpenHydrant)
        ceiling = math.min(ceiling, maxPressure)

        local before = supply.pressure
        if supply.pressure > ceiling then
            supply.pressure = ceiling -- load drop is immediate
        elseif supply.pressure < ceiling then
            -- recovery: twice the per-hydrant regen rate, scaled to this tick's length
            supply.pressure = math.min(ceiling, supply.pressure + Config.Pressure.RegenPerMinute * 2 * (stepSeconds / 60))
        end
        supply.load = count

        if math.floor(before + 0.5) ~= math.floor(supply.pressure + 0.5) then
            supply.dirty = true
            writeDistrictBag(districtId, supply)
        end
    end
end

-- ═══════════════════════════════════════════
--  TIMERS
-- ═══════════════════════════════════════════
-- Fast tick (15 s): auto-close, jam / burst expiry, district pressure.
CreateThread(function()
    local STEP = 15000
    while true do
        Wait(STEP)
        if Hydrants_Ready then
            local nowMs = now()
            local jamMs = (Config.JammedAutoResolveMinutes or 0) * 60000
            local burstMs = (Config.Burst.AutoRepairMinutes or 0) * 60000

            for _, hydrant in pairs(Hydrants) do
                local st = hydrant.state
                if st == HydrantState.Open and hydrant.openedAt and (nowMs - hydrant.openedAt) >= Config.HydrantOpenDuration then
                    State_Patch(hydrant, { state = HydrantState.Closed, openedBy = false, openedAt = false })
                elseif st == HydrantState.Jammed and jamMs > 0 and hydrant.openedAt and (nowMs - hydrant.openedAt) >= jamMs then
                    State_Patch(hydrant, { state = HydrantState.Closed, openedBy = false, openedAt = false })
                elseif st == HydrantState.Burst and burstMs > 0 and hydrant.brokenAt and (nowMs - hydrant.brokenAt) >= burstMs then
                    State_Patch(hydrant, { state = HydrantState.Closed, quality = Config.Quality.Max })
                end
            end

            updateDistrictPressure(STEP / 1000)
        end
    end
end)

-- Slow tick (60 s): pressure regen and water quality decay.
CreateThread(function()
    while true do
        Wait(60000)
        if Hydrants_Ready then
            for _, hydrant in pairs(Hydrants) do
                local maxPressure = getDistrictConfig(hydrant.districtId).maxPressure or Config.Pressure.Max
                local changed = false

                if hydrant.pressure < maxPressure then
                    hydrant.pressure = math.min(maxPressure, hydrant.pressure + Config.Pressure.RegenPerMinute)
                    changed = true
                end

                if State_IsOpenLike(hydrant) then
                    hydrant.quality = math.max(0, hydrant.quality - Config.Quality.DegradePerMinuteOpen)
                    changed = true
                    if hydrant.quality < Config.Quality.ContaminatedThreshold then
                        State_Patch(hydrant, { state = HydrantState.Contaminated, openedBy = false, openedAt = false })
                        changed = false -- State_Patch already refreshed the bag
                    end
                end

                if changed then
                    hydrant.dirty = true
                    State_WriteBag(hydrant)
                end
            end
        end
    end
end)

-- ═══════════════════════════════════════════
--  LIFECYCLE
-- ═══════════════════════════════════════════
-- Publishes the loaded rows to GlobalState and tells connected clients to resync.
-- persistence.lua (or the no-database path below) calls this once the table is filled.
function State_MarkReady()
    for _, hydrant in pairs(Hydrants) do
        if hydrant.state ~= HydrantState.Closed then
            State_WriteBag(hydrant)
        end
    end
    for districtId, supply in pairs(DistrictSupply) do
        writeDistrictBag(districtId, supply)
    end
    Hydrants_Ready = true
    TriggerEvent('cs-hydrant:server:ready')
    for _, id in ipairs(GetPlayers()) do
        TriggerEvent('cs-hydrant:internal:sendSync', tonumber(id))
    end
end

if not Config.UseDatabase then
    CreateThread(function()
        Wait(0)
        State_MarkReady()
    end)
end
