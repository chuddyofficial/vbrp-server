-- ============================================================================
--  vbrp-scavenge  -  bin / dumpster scavenging
--  EVERYTHING you are likely to tweak lives in this one file.
--  Shared between client and server (the server is always the authority:
--  rewards, cooldowns and caps are decided server-side only).
-- ============================================================================
Config = {}

-- Verbose console output on client and server (rolls, keys, validation results).
Config.Debug = false

-- Master switch.
Config.Enabled = true

-- ----------------------------------------------------------------------------
--  TARGETING (ox_target)
-- ----------------------------------------------------------------------------
Config.Target = {
    distance         = 2.0,   -- interaction distance in metres
    hideInVehicle    = true,  -- no option while the player is in a vehicle
    hideWhenSearched = true,  -- no option on a container this player searched (or was told is searched)
}

-- ----------------------------------------------------------------------------
--  SERVER VALIDATION / ANTI-EXPLOIT
-- ----------------------------------------------------------------------------
Config.Server = {
    maxDistance          = 5.0,    -- ped -> container origin when a search STARTS (large dumpsters have a big origin offset)
    completeDistance     = 7.0,    -- ped -> container origin when a search COMPLETES
    keyGrid              = 1.0,    -- metres; container position is rounded to this grid to build its cooldown key
    minSearchMs          = 2500,   -- hard floor for a search duration (after skill modifiers)
    maxSearchMs          = 30000,  -- hard ceiling
    nonceTimeoutMs       = 15000,  -- extra time allowed on top of the search duration before the nonce expires
    timingToleranceMs    = 600,    -- completing earlier than (duration - this) is rejected as too fast
    rateLimit            = { windowMs = 10000, maxEvents = 12 }, -- net events per player per window
    maxTrackedContainers = 5000,   -- safety cap on the in-memory "already searched" table
    flagPrintCooldownMs  = 30000,  -- console flag messages are throttled per player
}

-- ----------------------------------------------------------------------------
--  COOLDOWNS AND CAPS
-- ----------------------------------------------------------------------------
Config.Cooldowns = {
    containerMinutes    = 45,    -- default: how long a searched container stays "already searched" (override per type: cooldownMinutes)
    playerSeconds       = 6,     -- minimum gap between two searches by the same player
    hourlyCap           = 30,    -- max completed searches per player per window below
    hourlyWindowSeconds = 3600,  -- window length (fixed window, starts at the player's first search; tracked per character)
}

-- ----------------------------------------------------------------------------
--  RARE FINDS
--  Chance per search comes from the container type (rareChance). On top of that:
--    * per-player cap per calendar day (stored in the player's metadata)
--    * per-item SERVER-WIDE caps per hour/day (dailyCap / hourlyCap on each entry below,
--      stored with resource KVP so they survive restarts)
-- ----------------------------------------------------------------------------
Config.Rare = {
    enabled          = true,
    chanceMultiplier = 1.0,  -- global multiplier on every container's rareChance
    perPlayerPerDay  = 3,    -- max rare finds per character per calendar day
}

-- ----------------------------------------------------------------------------
--  SKILL (player metadata)
--  XP is stored in Player metadata under metadataKey. Effects are intentionally modest;
--  the caps below are applied in code no matter what the level table says.
-- ----------------------------------------------------------------------------
Config.Skill = {
    enabled       = true,
    metadataKey   = 'scavenging',
    xpPerLoot     = 3,     -- search that found something
    xpPerEmpty    = 1,     -- search that found nothing
    xpPerRare     = 8,     -- bonus for a rare find
    maxXp         = 1000,
    notifyLevelUp = true,
    command       = 'scavenging', -- /scavenging shows your level; set to nil to disable the command
    levels = {
        -- xp: needed XP | timeMultiplier: search time | extraRollChance: chance of one extra loot roll
        -- rareMultiplier: x rare chance | emptyMultiplier: x empty chance | injuryMultiplier: x chance of cutting yourself
        { xp = 0,   label = 'Beginner',       timeMultiplier = 1.00, extraRollChance = 0.00, rareMultiplier = 1.00, emptyMultiplier = 1.00, injuryMultiplier = 1.00 },
        { xp = 60,  label = 'Rummager',       timeMultiplier = 0.95, extraRollChance = 0.05, rareMultiplier = 1.05, emptyMultiplier = 0.95, injuryMultiplier = 0.90 },
        { xp = 180, label = 'Forager',        timeMultiplier = 0.90, extraRollChance = 0.10, rareMultiplier = 1.10, emptyMultiplier = 0.90, injuryMultiplier = 0.80 },
        { xp = 400, label = 'Scavenger',      timeMultiplier = 0.85, extraRollChance = 0.15, rareMultiplier = 1.20, emptyMultiplier = 0.85, injuryMultiplier = 0.70 },
        { xp = 800, label = 'Dumpster Diver', timeMultiplier = 0.80, extraRollChance = 0.20, rareMultiplier = 1.30, emptyMultiplier = 0.75, injuryMultiplier = 0.60 },
    },
    caps = { -- absolute limits applied after the level lookup
        minTimeMultiplier   = 0.70,
        maxExtraRollChance  = 0.25,
        maxRareMultiplier   = 1.50,
        minEmptyMultiplier  = 0.60,
        minInjuryMultiplier = 0.50,
    },
}

-- ----------------------------------------------------------------------------
--  LOOT ENGINE LIMITS
-- ----------------------------------------------------------------------------
Config.Loot = {
    maxRolls = 6, -- absolute cap on loot rolls per search (after skill bonuses)
}

-- ----------------------------------------------------------------------------
--  FAILURE OUTCOMES (chances are set per container type under `failures`)
-- ----------------------------------------------------------------------------
Config.Failures = {
    enabled = true,
    cut = {                       -- cut your hand: you still get the loot, but lose a little health
        damage    = { min = 4, max = 9 },
        minHealth = 120,          -- health is never reduced below this (GTA: 100 = dead), so it can't kill
    },
    rat = {                       -- a rat scares you off: no loot from this container
        model      = 'a_c_rat',
        lifetimeMs = 7000,
    },
    noise = {                     -- you make a racket: other players within radius get a notification
        radius          = 45.0,
        throttleSeconds = 20,     -- per player; stops one player spamming others
    },
}

-- ----------------------------------------------------------------------------
--  ANIMATIONS  (dict is requested and awaited with a timeout; scenario is the fallback)
--  Both dicts below are already used by other resources on this server.
-- ----------------------------------------------------------------------------
Config.AnimLoadTimeoutMs = 3000
Config.Animations = {
    bin    = { dict = 'amb@prop_human_bum_bin@idle_b', clip = 'idle_d',     flag = 49, scenario = 'PROP_HUMAN_BUM_BIN' },
    ground = { dict = 'pickup_object',                 clip = 'pickup_low', flag = 1,  scenario = 'PROP_HUMAN_BUM_BIN' },
}

-- ----------------------------------------------------------------------------
--  LEFTOVER FOOD (item `leftover_food`, defined in items_to_add.lua)
--  This resource registers the "use" handler itself, so it needs no qb-smallresources edit.
-- ----------------------------------------------------------------------------
Config.Leftovers = {
    enabled    = true,
    item       = 'leftover_food',
    time       = 4500,                   -- ms to eat
    hunger     = { min = 8, max = 16 },  -- hunger restored (0-100 scale)
    sickChance = 0.15,                   -- chance of a stomach ache
    sickDamage = { min = 3, max = 7 },
}

-- ----------------------------------------------------------------------------
--  LOGGING
--  Rare finds are always printed to the console when `console` is true.
--  `discord` uses the existing qb-log pattern (qb-log:server:CreateLog, handled in qb-smallresources).
--  `channel` must be a name configured in qb-smallresources/server/logs.lua.
-- ----------------------------------------------------------------------------
Config.Logging = {
    console = true,
    discord = true,
    channel = 'playerinventory',
    flags   = false, -- also send anti-exploit flags through qb-log (channel below)
    flagChannel = 'anticheat',
}

-- ----------------------------------------------------------------------------
--  CONTAINER TYPES
--  models       : GTA prop model names (verified against the game object list shipped in ps_lib)
--  lootTable    : key into Config.LootTables
--  rareTable    : key into Config.RareTables (default 'default')
--  rolls        : number of weighted loot rolls per search
--  emptyChance  : chance the container yields nothing
--  rareChance   : chance of ONE extra roll on the rare table (if the container was not empty)
--  searchTime   : ms, random between min and max (then reduced by skill)
--  cooldownMinutes : optional override of Config.Cooldowns.containerMinutes
--  failures     : { cut, rat, noise } chances 0.0 - 1.0
--  anim         : key into Config.Animations
--  The same model must not appear in two types.
-- ----------------------------------------------------------------------------
Config.Containers = {
    dumpster = {
        label       = 'Dumpster',
        targetLabel = 'Search Dumpster',
        icon        = 'fas fa-dumpster',
        models = {
            'prop_dumpster_01a', 'prop_dumpster_3a', 'prop_dumpster_4a', 'prop_dumpster_4b',
            'prop_cs_dumpster_01a',
        },
        lootTable   = 'dumpster',
        rareTable   = 'default',
        rolls       = { min = 2, max = 4 },
        emptyChance = 0.10,
        rareChance  = 0.025,
        searchTime  = { min = 7000, max = 10000 },
        failures    = { cut = 0.06, rat = 0.05, noise = 0.10 },
        anim        = 'bin',
    },

    alley = { -- smaller wheeled dumpsters behind restaurants / in back alleys: food heavy
        label       = 'Back-alley bin',
        targetLabel = 'Search Back-alley Bin',
        icon        = 'fas fa-utensils',
        models      = { 'prop_dumpster_02a', 'prop_dumpster_02b' },
        lootTable   = 'alley',
        rareTable   = 'default',
        rolls       = { min = 2, max = 3 },
        emptyChance = 0.12,
        rareChance  = 0.020,
        searchTime  = { min = 6000, max = 9000 },
        failures    = { cut = 0.05, rat = 0.07, noise = 0.10 },
        anim        = 'bin',
    },

    street_bin = {
        label       = 'Street bin',
        targetLabel = 'Search Bin',
        icon        = 'fas fa-trash',
        models = {
            'prop_bin_01a', 'prop_bin_02a', 'prop_bin_03a', 'prop_bin_04a', 'prop_bin_05a', 'prop_bin_06a',
            'prop_bin_07a', 'prop_bin_07b', 'prop_bin_07c', 'prop_bin_07d', 'prop_bin_08a', 'prop_bin_08open',
            'prop_bin_09a', 'prop_bin_10a', 'prop_bin_10b', 'prop_bin_11a', 'prop_bin_11b', 'prop_bin_12a',
            'prop_bin_13a', 'prop_bin_14a', 'prop_bin_14b', 'prop_bin_delpiero', 'prop_bin_delpiero_b',
            'prop_cs_bin_01', 'prop_cs_bin_02', 'prop_cs_bin_03',
        },
        lootTable   = 'street_bin',
        rareTable   = 'default',
        rolls       = { min = 1, max = 3 },
        emptyChance = 0.20,
        rareChance  = 0.012,
        searchTime  = { min = 5000, max = 7000 },
        failures    = { cut = 0.03, rat = 0.03, noise = 0.05 },
        anim        = 'bin',
    },

    beach_bin = { -- Vice Beach boardwalk bins
        label       = 'Beach bin',
        targetLabel = 'Search Beach Bin',
        icon        = 'fas fa-umbrella-beach',
        models      = { 'prop_bin_beach_01a', 'prop_bin_beach_01d' },
        lootTable   = 'beach_bin',
        rareTable   = 'default',
        rolls       = { min = 1, max = 3 },
        emptyChance = 0.18,
        rareChance  = 0.015,
        searchTime  = { min = 4500, max = 6500 },
        failures    = { cut = 0.05, rat = 0.03, noise = 0.04 },
        anim        = 'bin',
    },

    recycling = {
        label       = 'Recycling bin',
        targetLabel = 'Search Recycling Bin',
        icon        = 'fas fa-recycle',
        models = {
            'prop_recyclebin_01a', 'prop_recyclebin_02_c', 'prop_recyclebin_02_d', 'prop_recyclebin_02a',
            'prop_recyclebin_02b', 'prop_recyclebin_03_a', 'prop_recyclebin_04_a', 'prop_recyclebin_04_b',
            'prop_recyclebin_05_a',
        },
        lootTable   = 'recycling',
        rareTable   = 'default',
        rolls       = { min = 2, max = 4 },
        emptyChance = 0.12,
        rareChance  = 0.008,
        searchTime  = { min = 5000, max = 7500 },
        failures    = { cut = 0.07, rat = 0.02, noise = 0.06 },
        anim        = 'bin',
    },

    bag = { -- bin bags dumped on the pavement
        label       = 'Bin bag',
        targetLabel = 'Search Bin Bag',
        icon        = 'fas fa-trash',
        models = {
            'prop_rub_binbag_01', 'prop_rub_binbag_01b', 'prop_rub_binbag_03', 'prop_rub_binbag_03b',
            'prop_rub_binbag_04', 'prop_rub_binbag_05', 'prop_rub_binbag_06', 'prop_rub_binbag_08',
            'prop_rub_binbag_sd_01', 'prop_rub_binbag_sd_02', 'prop_cs_rub_binbag_01', 'prop_ld_binbag_01',
            'p_binbag_01_s',
        },
        lootTable   = 'bag',
        rareTable   = 'default',
        rolls       = { min = 1, max = 3 },
        emptyChance = 0.18,
        rareChance  = 0.012,
        searchTime  = { min = 4000, max = 6000 },
        failures    = { cut = 0.08, rat = 0.05, noise = 0.04 },
        anim        = 'ground',
    },

    skip = { -- construction skips: building scrap
        label       = 'Skip',
        targetLabel = 'Search Skip',
        icon        = 'fas fa-dumpster',
        models = {
            'prop_skip_01a', 'prop_skip_02a', 'prop_skip_03', 'prop_skip_04', 'prop_skip_05a', 'prop_skip_05b',
            'prop_skip_06a', 'prop_skip_08a', 'prop_skip_08b', 'prop_skip_10a',
        },
        lootTable   = 'skip',
        rareTable   = 'construction',
        rolls       = { min = 2, max = 4 },
        emptyChance = 0.08,
        rareChance  = 0.010,
        searchTime  = { min = 8000, max = 12000 },
        failures    = { cut = 0.10, rat = 0.04, noise = 0.12 },
        anim        = 'bin',
    },
}

-- ----------------------------------------------------------------------------
--  LOOT TABLES  { item, min, max, weight, info? }
--    item   : an item that exists in qb-core/shared/items.lua (or items_to_add.lua once merged).
--             The special item name 'cash' pays money (Player.Functions.AddMoney) instead of an item.
--    weight : relative chance within the table (any positive number)
--    info   : optional item metadata table passed to AddItem, e.g. info = { quality = 50 }
--  Entries whose item does not exist are skipped at startup with a console warning, so the
--  resource is safe to run before items_to_add.lua has been merged.
-- ----------------------------------------------------------------------------
Config.LootTables = {
    dumpster = {
        { item = 'plastic',       min = 1, max = 3, weight = 20 },
        { item = 'cardboard',     min = 1, max = 3, weight = 16 },
        { item = 'tin_can',       min = 1, max = 3, weight = 16 },
        { item = 'spoiled_food',  min = 1, max = 2, weight = 14 },
        { item = 'empty_bottle',  min = 1, max = 3, weight = 14 },
        { item = 'metalscrap',    min = 1, max = 2, weight = 12 },
        { item = 'glass',         min = 1, max = 2, weight = 10 },
        { item = 'rubber',        min = 1, max = 2, weight = 8 },
        { item = 'leftover_food', min = 1, max = 1, weight = 7 },
        { item = 'cash',          min = 1, max = 6, weight = 6 },
        { item = 'aluminum',      min = 1, max = 2, weight = 5 },
        { item = 'iron',          min = 1, max = 1, weight = 4 },
        { item = 'copper',        min = 1, max = 1, weight = 4 },
        { item = 'lighter',       min = 1, max = 1, weight = 3 },
        { item = 'steel',         min = 1, max = 1, weight = 2 },
        { item = 'bandage',       min = 1, max = 1, weight = 2 },
    },

    alley = {
        { item = 'leftover_food', min = 1, max = 3, weight = 30 },
        { item = 'spoiled_food',  min = 1, max = 3, weight = 22 },
        { item = 'cardboard',     min = 1, max = 3, weight = 16 },
        { item = 'empty_bottle',  min = 1, max = 3, weight = 16 },
        { item = 'glass',         min = 1, max = 2, weight = 10 },
        { item = 'plastic',       min = 1, max = 2, weight = 10 },
        { item = 'tin_can',       min = 1, max = 2, weight = 8 },
        { item = 'cash',          min = 1, max = 5, weight = 5 },
        { item = 'sandwich',      min = 1, max = 1, weight = 3 },
        { item = 'tosti',         min = 1, max = 1, weight = 3 },
        { item = 'beer',          min = 1, max = 1, weight = 3 },
        { item = 'water_bottle',  min = 1, max = 1, weight = 3 },
        { item = 'kurkakola',     min = 1, max = 1, weight = 3 },
        { item = 'aluminum',      min = 1, max = 1, weight = 3 },
        { item = 'lighter',       min = 1, max = 1, weight = 2 },
    },

    street_bin = {
        { item = 'plastic',       min = 1, max = 2, weight = 22 },
        { item = 'tin_can',       min = 1, max = 2, weight = 20 },
        { item = 'empty_bottle',  min = 1, max = 2, weight = 18 },
        { item = 'cardboard',     min = 1, max = 2, weight = 16 },
        { item = 'spoiled_food',  min = 1, max = 1, weight = 12 },
        { item = 'leftover_food', min = 1, max = 1, weight = 8 },
        { item = 'cash',          min = 1, max = 4, weight = 6 },
        { item = 'glass',         min = 1, max = 1, weight = 4 },
        { item = 'metalscrap',    min = 1, max = 1, weight = 4 },
        { item = 'lighter',       min = 1, max = 1, weight = 4 },
        { item = 'coffee',        min = 1, max = 1, weight = 3 },
        { item = 'twerks_candy',  min = 1, max = 1, weight = 3 },
        { item = 'snikkel_candy', min = 1, max = 1, weight = 3 },
        { item = 'rolling_paper', min = 1, max = 1, weight = 3 },
        { item = 'kurkakola',     min = 1, max = 1, weight = 2 },
        { item = 'water_bottle',  min = 1, max = 1, weight = 2 },
    },

    beach_bin = {
        { item = 'empty_bottle',  min = 1, max = 3, weight = 26 },
        { item = 'tin_can',       min = 1, max = 3, weight = 20 },
        { item = 'plastic',       min = 1, max = 3, weight = 18 },
        { item = 'leftover_food', min = 1, max = 2, weight = 16 },
        { item = 'spoiled_food',  min = 1, max = 2, weight = 10 },
        { item = 'glass',         min = 1, max = 2, weight = 9 },
        { item = 'cardboard',     min = 1, max = 2, weight = 6 },
        { item = 'kurkakola',     min = 1, max = 1, weight = 6 },
        { item = 'lighter',       min = 1, max = 1, weight = 6 },
        { item = 'beer',          min = 1, max = 1, weight = 5 },
        { item = 'cash',          min = 1, max = 8, weight = 5 },
        { item = 'water_bottle',  min = 1, max = 1, weight = 4 },
        { item = 'rolling_paper', min = 1, max = 1, weight = 4 },
        { item = 'sandwich',      min = 1, max = 1, weight = 3 },
    },

    recycling = {
        { item = 'empty_bottle',  min = 2, max = 4, weight = 30 },
        { item = 'glass',         min = 1, max = 3, weight = 22 },
        { item = 'plastic',       min = 1, max = 4, weight = 22 },
        { item = 'tin_can',       min = 2, max = 4, weight = 20 },
        { item = 'cardboard',     min = 1, max = 3, weight = 16 },
        { item = 'aluminum',      min = 1, max = 2, weight = 10 },
        { item = 'metalscrap',    min = 1, max = 1, weight = 5 },
        { item = 'cash',          min = 1, max = 3, weight = 2 },
    },

    bag = {
        { item = 'spoiled_food',  min = 1, max = 3, weight = 28 },
        { item = 'plastic',       min = 1, max = 3, weight = 18 },
        { item = 'leftover_food', min = 1, max = 2, weight = 14 },
        { item = 'cardboard',     min = 1, max = 2, weight = 12 },
        { item = 'tin_can',       min = 1, max = 2, weight = 10 },
        { item = 'empty_bottle',  min = 1, max = 2, weight = 10 },
        { item = 'glass',         min = 1, max = 1, weight = 5 },
        { item = 'rubber',        min = 1, max = 1, weight = 4 },
        { item = 'cash',          min = 1, max = 3, weight = 3 },
        { item = 'lighter',       min = 1, max = 1, weight = 2 },
    },

    skip = {
        { item = 'metalscrap',    min = 1, max = 3, weight = 24 },
        { item = 'iron',          min = 1, max = 2, weight = 14 },
        { item = 'steel',         min = 1, max = 2, weight = 10 },
        { item = 'rubber',        min = 1, max = 2, weight = 10 },
        { item = 'plastic',       min = 1, max = 3, weight = 10 },
        { item = 'copper',        min = 1, max = 2, weight = 9 },
        { item = 'aluminum',      min = 1, max = 2, weight = 9 },
        { item = 'glass',         min = 1, max = 2, weight = 8 },
        { item = 'cardboard',     min = 1, max = 2, weight = 6 },
        { item = 'tin_can',       min = 1, max = 2, weight = 4 },
    },
}

-- ----------------------------------------------------------------------------
--  RARE TABLES  { item, min, max, weight, info?, hourlyCap?, dailyCap? }
--  hourlyCap / dailyCap are SERVER-WIDE limits on how many times that item can be found
--  per hour / per calendar day (counted per find, not per item). Leave nil for no cap.
--  Once an entry's cap is reached it is skipped; if every entry is capped there is no rare find.
-- ----------------------------------------------------------------------------
Config.RareTables = {
    default = {
        { item = 'cash',          min = 40, max = 120, weight = 40, hourlyCap = 6, dailyCap = 30 }, -- a forgotten wad of notes
        { item = 'goldchain',     min = 1,  max = 1,   weight = 22, hourlyCap = 1, dailyCap = 3 },
        { item = 'painkillers',   min = 1,  max = 2,   weight = 14, hourlyCap = 3, dailyCap = 10 },
        { item = 'diamond_ring',  min = 1,  max = 1,   weight = 14, hourlyCap = 1, dailyCap = 2 },
        { item = 'rolex',         min = 1,  max = 1,   weight = 8,  hourlyCap = 1, dailyCap = 1 },
        { item = 'tenkgoldchain', min = 1,  max = 1,   weight = 6,  hourlyCap = 1, dailyCap = 1 },
    },
    construction = {
        { item = 'copper',        min = 2,  max = 4,   weight = 30, hourlyCap = 10, dailyCap = 40 },
        { item = 'steel',         min = 2,  max = 3,   weight = 25, hourlyCap = 10, dailyCap = 40 },
        { item = 'aluminum',      min = 2,  max = 3,   weight = 25, hourlyCap = 10, dailyCap = 40 },
        { item = 'cash',          min = 30, max = 90,  weight = 15, hourlyCap = 6,  dailyCap = 30 }, -- a builder's lost wages
    },
}

-- ----------------------------------------------------------------------------
--  MESSAGES  (string.format placeholders are noted; keep them)
-- ----------------------------------------------------------------------------
Config.Messages = {
    searching       = 'Searching the %s...',              -- container label (lower case)
    cancelled       = 'You stopped searching.',
    found           = 'You found: %s',                    -- item list
    rareFound       = 'Something catches your eye: %s',   -- item list
    nothing         = 'You dig around but only find old trash.',
    full            = 'Your pockets are full. You had to leave behind: %s', -- item list
    cut             = 'You cut your hand on something sharp.',
    rat             = 'A rat darts out of the %s and scares you off!', -- container label (lower case)
    noiseSelf       = 'You knock something over. That was loud.',
    noiseHeard      = 'You hear someone clattering through the bins nearby.',
    alreadySearched = 'This %s has already been picked clean. Try again later.', -- container label (lower case)
    busy            = 'Someone else is already searching this.',
    inVehicle       = 'You cannot do that from a vehicle.',
    cannotNow       = 'You cannot do that right now.',
    tooFar          = 'You are too far away.',
    slowDown        = 'Slow down, take a moment.',
    hourlyCap       = 'You have searched enough for now. Come back in about %d minute(s).', -- minutes
    generic         = 'You cannot search that.',
    disabled        = 'Scavenging is currently disabled.',
    error           = 'Something went wrong. Try again.',
    levelUp         = 'Scavenging level up: %s',          -- level label
    skillInfo       = 'Scavenging: %s (%d XP)',           -- level label, xp
    eating          = 'Eating leftovers...',
    ateSick         = 'That did not sit well with your stomach.',
    ateOk           = 'It is not great, but it fills the gap.',
    cantEat         = 'You cannot eat right now.',
}
