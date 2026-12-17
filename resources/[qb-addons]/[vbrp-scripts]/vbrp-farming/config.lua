-- ============================================================================
--  vbrp-farming  -  core configuration (shared: client + server)
--  Career specific settings: config_vineyard.lua and config_vendor.lua
--  EVERY coordinate in this resource is UNVERIFIED until somebody has stood on it in game.
--  Use /farmpos in game (prints your position to the F8 console and a notification) to correct them.
-- ============================================================================
Config = {}

Config.Debug = false

-- ---------------------------------------------------------------------------
--  Anti exploit (server side rules; the client never decides a reward, a duration or a position)
-- ---------------------------------------------------------------------------
Config.Anti = {
    minElapsedFactor = 0.85,  -- a task may be finished after at least this share of its duration (server clock)
    nonceTtlExtraSec = 25,    -- a started task is void this long after its duration
    requestGapMs     = 350,   -- minimum gap between two requests of the same kind from one player
    distSlack        = 2.0,   -- metres added to every station radius for the SERVER position check (2D)
    zTolerance       = 15.0,  -- vertical tolerance of that check (heights in this config are approximate)
}

-- ---------------------------------------------------------------------------
--  Optional ox_lib skill check (client side only: the server cannot verify the result)
--  A passed check only grants a small, capped quality bonus (see the career configs); skipping it loses nothing else.
-- ---------------------------------------------------------------------------
Config.SkillCheck = {
    enabled    = true,                   -- used only when the ox_lib resource is started
    difficulty = { 'easy', 'easy', 'medium' },
    inputs     = { 'w', 'a', 's', 'd' },
}

-- Progress bar animations (a missing dictionary falls back to no animation / a scenario)
Config.Anims = {
    pick     = { dict = 'amb@prop_human_bum_bin@idle_b', clip = 'idle_d', flag = 1 },   -- VERIFY the clip looks right
    prune    = { dict = 'amb@prop_human_bum_bin@idle_b', clip = 'idle_d', flag = 1 },
    inspect  = { scenario = 'WORLD_HUMAN_CLIPBOARD' },
    press    = { dict = 'mini@repair', clip = 'fixing_a_ped', flag = 1 },
    pour     = { dict = 'mp_common', clip = 'givetake1_a', flag = 1 },
    handover = { dict = 'mp_common', clip = 'givetake1_a', flag = 1 },
    grill    = { scenario = 'PROP_HUMAN_BBQ' },
    assemble = { scenario = 'PROP_HUMAN_BBQ' },
    clean    = { scenario = 'WORLD_HUMAN_MAID_CLEAN' },
}

Config.Messages = {
    notOnDuty = 'You must hold the right job and be on duty.',
    busy      = 'You are already doing something.',
    tooFar    = 'You are too far away.',
    tooSoon   = 'Slow down.',
    cancelled = 'Cancelled.',
    noMoney   = 'You cannot afford that.',
    noRoom    = 'You cannot carry that.',
    error     = 'Something went wrong, try again.',
}

-- Model hash checks for decorative peds / props are client side only and have no gameplay effect.
