-- ============================================================================
--  vbrp-careers  -  core configuration (shared by client and server)
--  Career specific settings live in config_sanitation.lua and config_courier.lua.
-- ============================================================================
Config = {}

Config.Debug = false

-- ---------------------------------------------------------------------------
--  Progression core
-- ---------------------------------------------------------------------------
Config.MaxXpPerCall       = 500    -- AddXP is clamped to +/- this per call
Config.AutoPromote        = true   -- raise the job grade when a level carries a `grade` (never demotes)
Config.AllowDelevel       = false  -- false: a failure can take XP away but never below the start of the current level
Config.SaveIntervalSeconds = 300   -- dirty progress is flushed to the database this often (also on drop/unload/stop)

-- Level curve helper: XP needed to REACH `level` (level 1 = 0 XP).
--   xp = floor(base * (level - 1) ^ power + 0.5)
-- With base 200 / power 1.8: L2 200, L3 696, L4 1445, L5 2420.
function Config.XpForLevel(level, base, power)
    if level <= 1 then return 0 end
    return math.floor(base * ((level - 1) ^ power) + 0.5)
end

-- Builds a `levels` list for RegisterCareer from { title, payMult, grade } rows.
function Config.BuildLevels(rows, base, power)
    local levels = {}
    for i, row in ipairs(rows) do
        levels[i] = {
            xp      = Config.XpForLevel(i, base or 200, power or 1.8),
            title   = row.title,
            payMult = row.payMult or 1.0,
            grade   = row.grade,
        }
    end
    return levels
end

-- ---------------------------------------------------------------------------
--  Shared job rules (both careers)
-- ---------------------------------------------------------------------------
Config.Jobs = {
    stopZoneTolerance   = 3.0,    -- metres added to a stop's radius for the SERVER position check (2D)
    stopZTolerance      = 20.0,   -- vertical tolerance for that check (stop heights are approximate)
    minElapsedFactor    = 0.85,   -- the client may finish a task after at least this share of its duration
    nonceTtlExtraSec    = 20,     -- a started task is void this long after its duration
    tickSeconds         = 2,      -- server supervision tick (vehicle alive, abandonment, timers)
    abandonDistance     = 160.0,  -- metres from the job vehicle ...
    abandonSeconds      = 90,     -- ... for this long = abandoned (failure)
    idleFailSeconds     = 900,    -- no task finished for this long = the session is closed
    startCooldownSeconds = 20,    -- between ending one job and starting the next
    maxSkips            = 2,      -- /skipstop allowed per route (for stops nobody can reach)
    destroyedEngineHealth = -1000.0, -- engine health at or below this (server read) = the vehicle is wrecked
    spawnClearance      = 4.0,   -- a bay is free when no vehicle is closer than this
    blockedVehicleNotice = 'All bays are occupied right now, try again in a moment.',
}

-- Animations used by the task progress bars (a missing dict falls back to no animation).
Config.Anims = {
    pickup   = { dict = 'anim@heists@narcotics@trash', clip = 'pickup', flag = 1 },
    throw    = { dict = 'anim@heists@narcotics@trash', clip = 'throw_b', flag = 1 },
    handover = { dict = 'mp_common', clip = 'givetake1_a', flag = 1 },
    paperwork = { scenario = 'WORLD_HUMAN_CLIPBOARD' },
}

Config.Messages = {
    notOnDuty   = 'You must be on duty with the right job.',
    busy        = 'You already have an active job. Finish it or use /endshift.',
    tooFar      = 'You are too far away.',
    tooSoon     = 'Slow down.',
    noSession   = 'You have no active route.',
    cancelled   = 'Cancelled.',
}
