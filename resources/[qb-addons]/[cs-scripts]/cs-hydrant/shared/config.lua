Config = {}

-- Every option below is read by the code (dead options were removed in the code audit).
-- Times are milliseconds unless the name says Minutes.

-- ═══════════════════════════════════════════
--  GENERAL
-- ═══════════════════════════════════════════
Config.Command = "hydrant" -- toggles hydrant targeting on/off for the player who types it
Config.Locale = "en"
Config.Debug = false -- 3D text above every tracked hydrant: state, pressure, quality (toggled live via the admin menu too)

-- ═══════════════════════════════════════════
--  HYDRANT PROPS
-- ═══════════════════════════════════════════
Config.HydrantModels = {
    `prop_fire_hydrant_1`,
    `prop_fire_hydrant_2`,
    `prop_fire_hydrant_2_l1`,
    `prop_fire_hydrant_4`,
}

Config.MaxDistance = 2.5 -- ox_target option distance / server-side proximity check (the server allows a small extra margin)

-- The server cannot see map props, so it creates a hydrant record the first time somebody interacts with one.
-- This cap stops a modified client from spamming interactions at random coordinates to fill memory/the DB.
Config.MaxTrackedHydrants = 1500
Config.HydrantSnapRadius = 0.75 -- coordinates this close to an already tracked hydrant are treated as that same hydrant

-- ═══════════════════════════════════════════
--  BRIDGES (auto-detect unless forced)
-- ═══════════════════════════════════════════
Config.Target = "ox_target" -- "auto" | "ox_target" (ox_target is the only wired target system)
Config.Inventory = "auto" -- "auto" | "qb-inventory" | "ox_inventory" | "ps-inventory"
Config.Notify = "auto" -- "auto" | "qb" | "ox"
Config.ProgressBar = "auto" -- "auto" | "qb" | "ox"
-- "auto" = vbrp-lockpick when started, else ox_lib skill check. Also: "vbrp-lockpick" | "ox_lib" | "none".
-- A failed/unavailable vbrp-lockpick falls back to the ox_lib skill check; "none" skips the minigame entirely.
Config.Minigame = "auto"
Config.Dispatch = "auto" -- "auto" | "ps-dispatch" | "cd_dispatch" | "qb-dispatch" | "none"

-- ═══════════════════════════════════════════
--  THIRST
-- ═══════════════════════════════════════════
Config.ThirstAmount = 60 -- baseline thirst restored per drink before pressure/quality modifiers (capped at 100)

-- ═══════════════════════════════════════════
--  TOOLS
-- ═══════════════════════════════════════════
-- The server always decides which tool (if any) the player is holding — the
-- client only ever requests "unscrew", never which tool to use.
-- durability is 0-100 metadata on the item; nil = tool never breaks.
Config.Tools = {
    drill = {
        item = "drill",
        hashProp = `hei_prop_heist_drill`,
        label = "Drill",
        unscrewTime = 3500,
        skillCheckDifficulty = { "easy", "easy", "medium" },
        noiseRadius = 25.0, -- reserved for witness roll radius (informational)
        witnessChanceMultiplier = 1.5,
        durabilityLossPerUse = 8,
        breakChance = 0.05, -- rolled only below 20 durability
    },
    wrench = {
        item = "wrench",
        hashProp = `prop_cs_wrench`,
        label = "Wrench",
        unscrewTime = 7000,
        skillCheckDifficulty = { "easy", "medium", "medium" },
        noiseRadius = 8.0,
        witnessChanceMultiplier = 0.6,
        durabilityLossPerUse = 4,
        breakChance = 0.02,
    },
    hand = {
        item = nil, -- no item required; only works on hydrants already Jammed (pre-loosened)
        hashProp = nil,
        label = "Bare Hands",
        unscrewTime = 14000,
        skillCheckDifficulty = { "medium", "medium", "hard" },
        noiseRadius = 3.0,
        witnessChanceMultiplier = 0.2,
        durabilityLossPerUse = 0,
        breakChance = 0,
        onlyWhenJammed = true,
    },
}

Config.DefaultToolOrder = { "drill", "wrench", "hand" } -- order the server checks the player's inventory in

-- ═══════════════════════════════════════════
--  SKILL CHECK / MINIGAME CONSEQUENCES
-- ═══════════════════════════════════════════
Config.SkillCheck = {
    -- Graded fail consequences. "critical" = failing the hardest stage.
    moderateFailState = "Jammed", -- hydrant state applied on a moderate fail
    criticalFailBurst = true, -- a critical fail triggers a Burst event
}

-- ═══════════════════════════════════════════
--  TIMING (ms)
-- ═══════════════════════════════════════════
Config.DrinkTime = 3500
Config.FillBottleTime = 4000
Config.RepairTime = 8000
Config.ThawTime = 6000
Config.FlushTime = 10000

-- ═══════════════════════════════════════════
--  COOLDOWNS (ms)
-- ═══════════════════════════════════════════
Config.HydrantOpenDuration = 5 * 60 * 1000 -- how long an unattended hydrant stays open before auto-closing
Config.PlayerDrinkCooldown = 30 * 1000
-- A Jammed hydrant keeps leaking until the fire department repairs it. If nobody does, it
-- seizes shut by itself after this many minutes (0 = stays jammed until repaired).
Config.JammedAutoResolveMinutes = 30

-- ═══════════════════════════════════════════
--  WATER PRESSURE / SUPPLY
-- ═══════════════════════════════════════════
Config.Pressure = {
    Max = 100,
    DrinkCost = 4, -- pressure the hydrant loses per drink (the district loses 10% of this)
    BottleCost = 8,
    RegenPerMinute = 2, -- hydrant pressure regained per minute (district supply regains twice this)
    LowThreshold = 25, -- below this, thirst restore weakens
    LowPressureThirstMultiplier = 0.5,
    MinToDraw = 5, -- below this (hydrant or district) nothing can be drunk / bottled
    -- District load: every hydrant that is open/leaking in a district lowers that district's available
    -- pressure by this much (down to DistrictFloor), so opening many hydrants starves the whole district.
    DistrictDropPerOpenHydrant = 4,
    DistrictFloor = 20,
}

-- ═══════════════════════════════════════════
--  DISTRICTS
-- ═══════════════════════════════════════════
-- Each district shares one water supply pool and one base quality modifier (see shared/districts.lua).
Config.UseDistrictSupply = true

-- ═══════════════════════════════════════════
--  WATER QUALITY / CONTAMINATION
-- ═══════════════════════════════════════════
Config.Quality = {
    Max = 100,
    DegradePerMinuteOpen = 0.5, -- quality lost per minute a hydrant sits open
    ContaminatedThreshold = 35,
    PurificationItem = "purification_tablets",
    Effects = {
        sicknessDuration = 5 * 60 * 1000,
        vomitChance = 0.25,
        stressGain = 10,
        healthDrainPerTick = 1,
        healthTickInterval = 15000,
    },
}

-- ═══════════════════════════════════════════
--  BOTTLE FILLING
-- ═══════════════════════════════════════════
Config.BottleFilling = {
    enabled = true,
    emptyBottleItem = "empty_bottle",
    filledBottleItem = "hydrant_water_bottle",
}

-- ═══════════════════════════════════════════
--  BURST EVENTS
-- ═══════════════════════════════════════════
Config.Burst = {
    VehicleImpactChance = 0.35, -- chance a vehicle hitting a hydrant bursts it
    VehicleImpactMinSpeed = 8.0, -- m/s (the server re-checks the vehicle's speed itself)
    VehicleImpactCooldown = 20000, -- per hydrant: ignore further impact reports for this long
    RagdollRadius = 2.0,
    VehiclePushbackRadius = 4.0,
    VehiclePushbackForce = 3.0,
    WetnessRadius = 6.0,
    DispatchOnBurst = true,
    -- A burst hydrant is out of service until the fire department repairs it. If nobody does, the city
    -- crews fix it after this many minutes (0 = stays burst until repaired).
    AutoRepairMinutes = 45,
}

-- ═══════════════════════════════════════════
--  JOB INTEGRATION
-- ═══════════════════════════════════════════
-- Job NAMES from qb-core shared/jobs.lua. A player also matches a group when their job TYPE is listed below,
-- so a new fire/police/EMS job works without editing this file.
Config.Jobs = {
    Fire = { "lsfd" },
    Police = { "lspd", "fbi" },
    EMS = { "ems" },
}

Config.JobTypes = {
    Fire = { "fire" },
    Police = { "leo" },
    EMS = { "ems" },
}

-- group: "Fire" | "Police" | "EMS"; job: a QBCore PlayerData.job table. Used by both client and server.
function Config.JobMatches(group, job)
    if type(job) ~= "table" then return false end
    for _, name in ipairs(Config.Jobs[group] or {}) do
        if job.name == name then return true end
    end
    for _, jobType in ipairs(Config.JobTypes[group] or {}) do
        if job.type == jobType then return true end
    end
    return false
end

Config.FireCanLock = true
Config.FireCanRepair = true
Config.FireCanFlush = true
Config.FireRequiresOnDuty = true -- lock/unlock/repair/flush need the fire job to be ON duty (close-cap does not)
Config.FireSeesQualityValue = true -- fire/EMS see the exact quality number, civilians only see a vague label
Config.EMSSeesQualityValue = true

-- Paid when an on-duty firefighter completes a repair. Bounded so it cannot be farmed:
-- nothing is paid for a hydrant the repairer broke themselves, for one that was broken for less than
-- MinBrokenAgeMs, twice for the same hydrant inside HydrantCooldownMs, or beyond MaxPerHour per player.
Config.Repair = {
    Enabled = true,
    Account = "bank",
    PayoutMin = 120,
    PayoutMax = 220,
    MinBrokenAgeMs = 60 * 1000,
    HydrantCooldownMs = 10 * 60 * 1000,
    MaxPerHour = 1200,
}

-- Fire hose source for vbrp-firefighter (or any other server script): see server/hose.lua.
Config.Hose = {
    Enabled = true,
    Range = 8.0, -- how close (m) the firefighter must be to the hydrant
    PressureCost = 2, -- hydrant pressure used per hose use
    MinPressure = 15, -- below this (hydrant or district) the hydrant cannot feed a hose
    CooldownMs = 1500, -- per hydrant, so a script cannot hammer the pressure
    RequireOnDuty = true,
}

-- Illegally opening a hydrant (non-fire job) that a witness saw: the police are alerted (see Config.Witness)
-- and the player is billed Fine from their bank (then cash). 0 disables the fine. Money is removed, not paid out.
Config.IllegalOpen = {
    Fine = 250,
}

-- ═══════════════════════════════════════════
--  WITNESS SYSTEM
-- ═══════════════════════════════════════════
Config.Witness = {
    enabled = true,
    baseChance = 0.15, -- combined with tool witnessChanceMultiplier and the day/night multiplier
    populationMultiplierDay = 1.0, -- 07:00-21:59
    populationMultiplierNight = 0.5,
}

-- ═══════════════════════════════════════════
--  WETNESS / WEATHER
-- ═══════════════════════════════════════════
Config.Wetness = {
    enabled = true,
    dryTime = 3 * 60 * 1000,
    coldStaminaPenaltyThreshold = 2 * 60 * 1000, -- time spent wet in cold weather before the sprint penalty
}

Config.FreezingWeathers = { "XMAS", "SNOW", "SNOWLIGHT", "BLIZZARD" }
Config.FreezeCheckMinutes = 5 -- how often the server rolls freezing while the weather is cold
Config.FreezeChance = 0.1 -- chance per closed hydrant per roll

-- ═══════════════════════════════════════════
--  SKILL PROGRESSION
-- ═══════════════════════════════════════════
Config.Skill = {
    metadataKey = "hydrantskill", -- stored in QBCore player metadata
    xpPerSuccess = 10,
    levels = { -- level = xp required, modifiers applied up to player's level
        { xp = 0, progressMultiplier = 1.0, durabilityMultiplier = 1.0 },
        { xp = 100, progressMultiplier = 0.9, durabilityMultiplier = 0.85 },
        { xp = 300, progressMultiplier = 0.75, durabilityMultiplier = 0.7 },
        { xp = 700, progressMultiplier = 0.6, durabilityMultiplier = 0.5 },
        { xp = 1500, progressMultiplier = 0.45, durabilityMultiplier = 0.35 },
    },
}

-- ═══════════════════════════════════════════
--  ANIMATIONS
-- ═══════════════════════════════════════════
Config.Animations = {
    drill = {
        dict = "anim@heists@ornate_bank@drilling",
        clip = "drill_straight_idle",
        flag = 1,
        prop = `hei_prop_heist_drill`,
        boneId = 28422, -- SKEL_R_Hand
        propPlacement = { 0.03, 0.01, 0.0, 0.0, 0.0, 0.0 },
        sound = { name = "Drill", set = "DLC_HEIST_BIOLAB_PREP_DRILL_SOUNDS" },
    },
    wrench = {
        dict = "mini@repair",
        clip = "fixing_a_ped",
        flag = 1,
        prop = `prop_cs_wrench`,
        boneId = 28422,
        propPlacement = { 0.0, 0.0, 0.0, 0.0, 0.0, 0.0 },
    },
    hand = {
        dict = "mini@repair",
        clip = "fixing_a_ped",
        flag = 1,
    },
    drink = {
        dict = "amb@world_human_drinking@coffee@male@idle_a",
        clip = "idle_c",
        flag = 49,
    },
    fillBottle = {
        dict = "amb@world_human_drinking@coffee@male@idle_a",
        clip = "idle_c",
        flag = 49,
    },
    repair = {
        dict = "mini@repair",
        clip = "fixing_a_ped",
        flag = 1,
    },
    thaw = {
        dict = "mini@repair",
        clip = "fixing_a_ped",
        flag = 1,
    },
}

-- ═══════════════════════════════════════════
--  EFFECTS
-- ═══════════════════════════════════════════
Config.Effects = {
    Enabled = true,
    Spray = {
        dict = "core",
        name = "water_cannon_jet",
        sound = { name = "Hydrant_Spray", set = "DLC_H4_Prison_Break_Sounds" },
    },
    Burst = {
        dict = "scr_agencyheistb",
        name = "scr_agency3b_boat_explosion", -- placeholder geyser-scale particle; swap for a dedicated water geyser asset
        sound = { name = "Explosion_Dam", set = "GTAO_FM_Events_Soundset" },
    },
}

Config.RenderCullDistance = 40.0 -- particles/sounds only stream for players within this range

-- ═══════════════════════════════════════════
--  PERSISTENCE / LOGGING
-- ═══════════════════════════════════════════
Config.UseDatabase = true -- tables are created automatically (CREATE TABLE IF NOT EXISTS, same schema as sql/cs-hydrant.sql)
Config.PersistSaveInterval = 60 * 1000 -- how often dirty hydrant rows are flushed to the DB

Config.Discord = {
    Enabled = false,
    WebhookURL = "",
    BotName = "Hydrant System",
    Logs = {
        unscrew = true,
        burst = true,
        contamination = true,
        lock = true,
        outage = true,
        witness = true,
        repair = true,
        hose = true,
    },
}

-- ═══════════════════════════════════════════
--  ANTI-EXPLOIT
-- ═══════════════════════════════════════════
Config.AntiExploit = {
    nonceTimeoutMs = 60 * 1000, -- a nonce not redeemed within (duration + this) is dropped
    progressTimingToleranceMs = 1500, -- allowed drift between configured duration and reported elapsed time
    rateLimit = {
        windowMs = 10000,
        maxEventsPerWindow = 12,
    },
    flagExport = nil, -- e.g. { resource = "my-anticheat", export = "Flag" } — called with (src, reason)
}

-- ═══════════════════════════════════════════
--  ADMIN
-- ═══════════════════════════════════════════
Config.AdminCommand = "hydrantadmin"
Config.AdminPermission = "admin" -- QBCore.Functions.HasPermission string
