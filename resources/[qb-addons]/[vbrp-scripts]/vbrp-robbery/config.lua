--[[
    vbrp-robbery  -  convenience store robberies (registers + safes)

    HOW IT WORKS
      * Every store in Config.Stores has one or more cash registers and one safe (ox_target prompts).
      * Register: hold a firearm (forces it open) OR carry a lockpick (picks the till, minigame).
        If you aim a gun at the clerk ped, the register opens faster (Config.Register.HoldupFactor).
      * Safe: needs a drill, advancedlockpick or lockpick (best one is used) + the lockpick minigame.
      * ALL rules are enforced on the server: police count, per-store cooldown (persisted in DB table
        vbrp_robbery_cd), per-player global cooldown, distance, alive / not cuffed / not in a vehicle,
        item possession, attempt lock (two players cannot rob the same target), minimum duration.
      * The client only asks to start and later reports finished / failed / cancelled.
      * Dispatch: server alerts on-duty police directly (store name + blip) and the robber's client also
        calls exports['ps-dispatch']:StoreRobbery() for the normal 10-90 call.

    LOCKPICK MINIGAME CONTRACT (resource vbrp-lockpick, built separately)
      exports['vbrp-lockpick']:StartAsync(tier) -> boolean    tier: easy | medium | hard | expert
      Every call is wrapped in pcall; falls back to ox_lib lib.skillCheck when the resource is missing.

    STAFF COMMAND (admin):  /robbery list | reset <storeId|all> | tp <storeId>
    DB TABLE: vbrp_robbery_cd(store_id, kind, ready_at)  - created automatically.
    TESTING: set Config.MinPolice = 0.
]]

Config = {}

Config.Debug = false

-- ---------------------------------------------------------------------------------------------
-- Rules
-- ---------------------------------------------------------------------------------------------
Config.MinPolice = 2                 -- on-duty police (job type 'leo') needed to rob. 0 = testing
Config.PlayerCooldown = 15 * 60      -- seconds a player must wait between any two successful robberies
Config.FailCooldown = 3 * 60         -- seconds a target stays locked after a failed minigame / alarm trip
Config.MaxDistance = 4.0             -- server-side max distance from the target while robbing
Config.AttemptTimeout = 150          -- seconds before an unfinished attempt releases its lock
Config.RequireFirearm = true         -- register force-open needs a gun (melee / thrown / bare hands do not count)
Config.RateLimitMs = 1500            -- min ms between requests per player per event

-- ---------------------------------------------------------------------------------------------
-- Items (all exist in qb-core shared items)
-- ---------------------------------------------------------------------------------------------
Config.Items = {
    lockpick = 'lockpick',
    advancedlockpick = 'advancedlockpick',
    drill = 'drill',
    markedbills = 'markedbills',     -- dirty money item, info = { worth = amount }
}

-- Chance (0..1) a tool is destroyed when the minigame is failed.
Config.ToolBreakChance = { lockpick = 0.45, advancedlockpick = 0.25, drill = 0.15 }

-- ---------------------------------------------------------------------------------------------
-- Register
-- ---------------------------------------------------------------------------------------------
Config.Register = {
    Pay = { min = 450, max = 1400 },       -- cash. Hard-bounded here, never client supplied
    MarkedChance = 0.20,                   -- chance the haul comes as markedbills instead of clean cash
    Duration = { min = 14000, max = 20000 }, -- ms (progress bar)
    HoldupFactor = 0.6,                    -- duration multiplier while the clerk is held at gunpoint
    LockpickTier = 'easy',                 -- minigame tier when picking the till without a gun
    LockpickDuration = 9000,
    Items = {                              -- extra loot, rolled once per register
        { name = 'lighter',  chance = 0.10, min = 1, max = 1 },
        { name = 'sandwich', chance = 0.15, min = 1, max = 2 },
    },
}

-- ---------------------------------------------------------------------------------------------
-- Safe
-- ---------------------------------------------------------------------------------------------
Config.Safe = {
    Pay = { min = 2200, max = 5200 },
    MarkedChance = 0.50,
    Duration = { min = 22000, max = 30000 },
    -- best tool in inventory is used (order matters). tier = minigame difficulty, speed = duration multiplier
    Tools = {
        { item = 'drill',            tier = 'medium', speed = 0.7 },
        { item = 'advancedlockpick', tier = 'medium', speed = 1.0 },
        { item = 'lockpick',         tier = 'hard',   speed = 1.15 },
    },
    Items = {
        { name = 'goldchain',    chance = 0.20, min = 1, max = 2 },
        { name = 'rolex',        chance = 0.10, min = 1, max = 1 },
        { name = 'diamond_ring', chance = 0.06, min = 1, max = 1 },
    },
}

-- Cooldowns (seconds) after a SUCCESSFUL robbery of that target. Targets refill when it expires.
Config.Cooldown = {
    register = 45 * 60,
    safe = 120 * 60,
}

-- ---------------------------------------------------------------------------------------------
-- Alarm / dispatch
-- ---------------------------------------------------------------------------------------------
Config.Alert = {
    RegisterStartChance = 0.55,   -- chance the clerk trips the alarm the moment you start on a register
    SafeStartChance = 1.0,        -- safes are always wired
    SilentChance = 0.5,           -- silent alarm: the robber is NOT told the cops were called
    ReportOnFinish = true,        -- always call the cops when a robbery is completed (if not already called)
    BlipSeconds = 90,             -- police blip duration
    BlipSprite = 52, BlipColour = 1,
}

-- Security camera flavour lines shown to the robber after the job
Config.CameraLines = {
    'A security camera caught part of that. Move.',
    'You hear the camera servos whirring above you.',
    'The CCTV light blinks red. Do not hang around.',
    'There is a camera behind the counter. Keep your face down.',
}

-- "Hot cash" getaway: after a robbery the player is told to leave. Purely a message window.
Config.GetawaySeconds = 60

-- ---------------------------------------------------------------------------------------------
-- Clerk hold-up (optional, uses an existing ped only - never spawns anything)
-- ---------------------------------------------------------------------------------------------
Config.Clerk = {
    Enabled = true,
    Radius = 3.5,       -- search radius around the register for a non-player, non-vehicle ped
}

-- ---------------------------------------------------------------------------------------------
-- Logging / economy
-- ---------------------------------------------------------------------------------------------
Config.LogChannel = 'robbery'        -- qb-smallresources logs.lua has a 'robbery' channel
Config.GeneralXP = 0                 -- vbrp-economy has no crime track; set >0 to give 'general' XP per robbery

-- ---------------------------------------------------------------------------------------------
-- Stores. id = stable key (used in DB). Coordinates are the GTA 24/7 / LTD / Rob's Liquor counters.
-- registers = list of vec3 (add more for double-till stores). safe = vec3 (back room).
-- NOTE: coordinates are from memory: verify in game with /robbery tp <id> and adjust if a target floats.
-- ---------------------------------------------------------------------------------------------
Config.Stores = {
    strawberry = { label = '24/7 Strawberry',          registers = { vec3(24.47, -1346.62, 29.50) },   safe = vec3(28.21, -1339.14, 29.50) },
    palomino   = { label = '24/7 Palomino Freeway',    registers = { vec3(2557.46, 382.28, 108.62) },  safe = vec3(2549.30, 384.90, 108.62) },
    sandy      = { label = '24/7 Sandy Shores',        registers = { vec3(1959.40, 3740.10, 32.34) },  safe = vec3(1961.60, 3749.70, 32.34) },
    senora     = { label = '24/7 Senora Freeway',      registers = { vec3(2678.00, 3280.50, 55.24) },  safe = vec3(2672.70, 3286.60, 55.24) },
    harmony    = { label = '24/7 Harmony',             registers = { vec3(549.10, 2671.00, 42.16) },   safe = vec3(546.50, 2662.90, 42.16) },
    chiliad    = { label = '24/7 Mount Chiliad',       registers = { vec3(1728.90, 6417.30, 35.04) },  safe = vec3(1734.70, 6420.90, 35.04) },
    paleto     = { label = '24/7 Paleto Bay',          registers = { vec3(160.40, 6641.40, 31.70) },   safe = vec3(162.70, 6644.90, 31.70) },
    clinton    = { label = '24/7 Clinton Avenue',      registers = { vec3(373.90, 328.60, 103.57) },   safe = vec3(378.10, 333.40, 103.57) },
    banham     = { label = '24/7 Banham Canyon',       registers = { vec3(-3041.10, 583.90, 7.91) },   safe = vec3(-3047.90, 585.60, 7.91) },
    chumash    = { label = '24/7 Chumash',             registers = { vec3(-3242.20, 999.90, 12.83) },  safe = vec3(-3250.10, 1004.50, 12.83) },
    mirrorpark = { label = 'LTD Gasoline Mirror Park', registers = { vec3(1165.90, -324.50, 69.21) },  safe = vec3(1159.50, -314.10, 69.21) },
    littleseoul= { label = 'LTD Gasoline Little Seoul',registers = { vec3(-707.40, -914.30, 19.22) },  safe = vec3(-709.90, -904.10, 19.22) },
    richman    = { label = 'LTD Gasoline Richman Glen',registers = { vec3(-1820.50, 792.50, 138.12) }, safe = vec3(-1829.20, 798.00, 138.20) },
    elrancho   = { label = "Rob's Liquor El Rancho",   registers = { vec3(1134.20, -982.50, 46.42) },  safe = vec3(1126.80, -980.30, 45.42) },
    prosperity = { label = "Rob's Liquor Prosperity",  registers = { vec3(-1486.30, -377.50, 40.16) }, safe = vec3(-1478.90, -375.50, 39.16) },
    delperro   = { label = "Rob's Liquor Del Perro",   registers = { vec3(-1222.90, -908.30, 12.33) }, safe = vec3(-1220.90, -916.00, 11.33) },
}

-- Helper: flat list of locations (used by client targets and /robbery list)
-- Returns { {store=id, label=..., kind='register'|'safe', index=n, coords=vec3}, ... }
function Config.Locations()
    local out = {}
    for id, s in pairs(Config.Stores) do
        for i, c in ipairs(s.registers) do
            out[#out + 1] = { store = id, label = s.label, kind = 'register', index = i, coords = c }
        end
        if s.safe then
            out[#out + 1] = { store = id, label = s.label, kind = 'safe', index = 1, coords = s.safe }
        end
    end
    return out
end

-- Target key used for cooldowns / attempt locks and the DB 'kind' column
function Config.KindKey(kind, index)
    if kind == 'safe' then return 'safe' end
    return 'register_' .. tostring(index or 1)
end
