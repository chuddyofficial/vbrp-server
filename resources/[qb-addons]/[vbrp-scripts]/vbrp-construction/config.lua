-- ============================================================================
--  vbrp-construction  -  configuration (shared: client + server; the SERVER is the only authority)
--  Coordinates are best estimates around the Pillbox Hill / Strawberry building site. Use /vbrpconstructionpos
--  (admins) to read the real position, then correct it here. Everything marked VERIFY is unconfirmed.
-- ============================================================================
Config = {}

Config.Debug = false
Config.Economy = 'vbrp-economy'
Config.Track = 'construction'
Config.Title = 'Construction'
Config.FlagPrefix = 'construction_'
Config.PayoutSource = 'construction_pay'
Config.Stat = 'construction_tasks'

-- Job 'construction' (grades 0-4 in qb-core jobs.lua). Work nodes need the player ON DUTY.
Config.Job = {
    name = 'construction', required = true,
    grades = { { 0, 0 }, { 5, 1 }, { 12, 2 }, { 22, 3 }, { 35, 4 } },    -- { construction level, job grade }
}

-- Site foreman: sign on / clock, shop, workbench, buyer
Config.Hub = {
    label = 'Site Foreman', menuText = 'Hi-vis on, boots on. Gather materials, build, get paid.',
    model = 's_m_y_construct_01',
    coords = vec4(-146.2, -1036.6, 27.3, 250.0),                      -- VERIFY
    interactDistance = 2.5, benchReach = 25.0, scenario = 'WORLD_HUMAN_CLIPBOARD', icon = 'fas fa-helmet-safety',
    blip = { sprite = 566, color = 47, scale = 0.85, name = 'Construction Site' },
}
Config.BenchLabel = 'Materials bench'
Config.SellHint = 'Crates are bought at a fixed price.'

Config.Anti = {
    minElapsedFactor = 0.85, nonceTtlExtraSec = 20, startGapMs = 1200, rateWindowSec = 30, rateMax = 12,
    reach = 3.0, zTolerance = 12.0,
}

Config.Rewards = {
    dutyXpMult = 1.10, generalXpShare = 0.2, payBonusPerGrade = 0.04,
    ppeBonus = { hard_hat = 0.05, hi_vis_vest = 0.05 },               -- carried in the inventory: +5 percent each on pay
}

Config.Shop = {
    { item = 'hard_hat',    price = 60, minLevel = 0, amounts = { 1 }, desc = 'Safety first. +5 percent pay while carried.' },
    { item = 'hi_vis_vest', price = 45, minLevel = 0, amounts = { 1 }, desc = 'Be seen. +5 percent pay while carried.' },
}

Config.Recipes = {
    { id = 'crate', label = 'Pack a materials crate', minLevel = 3, ms = 6000, xp = 6,
      inputs = { rebar_bundle = 1, cement_bag = 1, brick_stack = 1 }, outputs = { building_materials_crate = 1 } },
}

Config.Buyer = {
    prices = { building_materials_crate = 58 },
    maxItemsPerSale = 20, payBonusPerGrade = 0.04, requireDuty = true, source = 'construction_sell', xpPerUnits = 4,
}

Config.Anim = { process = { dict = 'mini@repair', clip = 'fixing_a_player', flags = 49 } }       -- VERIFY clip

-- ---------------------------------------------------------------------------
--  Nodes. gather: supply piles (free materials, rate limited).  work: build points (consume materials, pay cash).
--  cooldownSec = whole-server cooldown of the node after use; perPlayerCdSec = that player's own cooldown.
-- ---------------------------------------------------------------------------
local carry = { dict = 'anim@heists@box_carry@', clip = 'idle', flags = 49,
    prop = { model = 'prop_cs_cardbox_01', bone = 60309, coords = vec3(0.05, 0.05, -0.1), rotation = vec3(0.0, 0.0, 0.0) } }
local hammer = { task = 'WORLD_HUMAN_HAMMERING' }
local trowel = { dict = 'amb@world_human_const_drill@male@drill@base', clip = 'base', flags = 49 }                  -- VERIFY clip

Config.Nodes = {
    pile_rebar_a  = { label = 'Take rebar bundle', icon = 'fas fa-grip-lines', coords = vec3(-154.5, -1023.0, 27.3), radius = 2.0,    -- VERIFY
        ms = 5500, cooldownSec = 20, perPlayerCdSec = 12, xp = 3, anim = carry, outputs = { { item = 'rebar_bundle', min = 1, max = 2 } }, progressLabel = 'Lifting rebar...', doneText = 'Rebar ready.' },
    pile_rebar_b  = { label = 'Take rebar bundle', icon = 'fas fa-grip-lines', coords = vec3(-176.0, -1042.0, 27.3), radius = 2.0,    -- VERIFY
        ms = 5500, cooldownSec = 20, perPlayerCdSec = 12, xp = 3, anim = carry, outputs = { { item = 'rebar_bundle', min = 1, max = 2 } }, progressLabel = 'Lifting rebar...', doneText = 'Rebar ready.' },
    pile_cement_a = { label = 'Take cement bag', icon = 'fas fa-sack', coords = vec3(-160.0, -1030.0, 27.3), radius = 2.0,            -- VERIFY
        ms = 5500, cooldownSec = 20, perPlayerCdSec = 12, xp = 3, anim = carry, outputs = { { item = 'cement_bag', min = 1, max = 2 } }, progressLabel = 'Hauling cement...', doneText = 'Cement ready.' },
    pile_cement_b = { label = 'Take cement bag', icon = 'fas fa-sack', coords = vec3(-169.0, -1049.0, 27.3), radius = 2.0,            -- VERIFY
        ms = 5500, cooldownSec = 20, perPlayerCdSec = 12, xp = 3, anim = carry, outputs = { { item = 'cement_bag', min = 1, max = 2 } }, progressLabel = 'Hauling cement...', doneText = 'Cement ready.' },
    pile_brick_a  = { label = 'Take brick stack', icon = 'fas fa-cubes', coords = vec3(-148.0, -1049.0, 27.3), radius = 2.0,          -- VERIFY
        ms = 5500, cooldownSec = 20, perPlayerCdSec = 12, xp = 3, anim = carry, outputs = { { item = 'brick_stack', min = 1, max = 2 } }, progressLabel = 'Stacking bricks...', doneText = 'Bricks ready.' },
    pile_brick_b  = { label = 'Take brick stack', icon = 'fas fa-cubes', coords = vec3(-181.0, -1028.0, 27.3), radius = 2.0,          -- VERIFY
        ms = 5500, cooldownSec = 20, perPlayerCdSec = 12, xp = 3, anim = carry, outputs = { { item = 'brick_stack', min = 1, max = 2 } }, progressLabel = 'Stacking bricks...', doneText = 'Bricks ready.' },

    found_a = { label = 'Pour foundation', icon = 'fas fa-trowel', coords = vec3(-165.0, -1015.0, 27.3), radius = 2.5,                -- VERIFY
        ms = 9000, cooldownSec = 40, perPlayerCdSec = 25, xp = 10, anim = trowel, inputs = { cement_bag = 2 }, pay = { 28, 38 }, repChance = 0.4,
        progressLabel = 'Pouring foundation...', doneText = 'Foundation poured.' },
    found_b = { label = 'Pour foundation', icon = 'fas fa-trowel', coords = vec3(-188.0, -1036.0, 27.3), radius = 2.5,                -- VERIFY
        ms = 9000, cooldownSec = 40, perPlayerCdSec = 25, xp = 10, anim = trowel, inputs = { cement_bag = 2 }, pay = { 28, 38 }, repChance = 0.4,
        progressLabel = 'Pouring foundation...', doneText = 'Foundation poured.' },
    frame_a = { label = 'Tie rebar frame', icon = 'fas fa-hammer', coords = vec3(-142.0, -1058.0, 27.3), radius = 2.5, minLevel = 2,   -- VERIFY
        ms = 9500, cooldownSec = 40, perPlayerCdSec = 25, xp = 11, anim = hammer, inputs = { rebar_bundle = 2 }, pay = { 32, 42 }, repChance = 0.4,
        progressLabel = 'Tying the frame...', doneText = 'Frame tied.' },
    frame_b = { label = 'Tie rebar frame', icon = 'fas fa-hammer', coords = vec3(-190.0, -1020.0, 27.3), radius = 2.5, minLevel = 2,   -- VERIFY
        ms = 9500, cooldownSec = 40, perPlayerCdSec = 25, xp = 11, anim = hammer, inputs = { rebar_bundle = 2 }, pay = { 32, 42 }, repChance = 0.4,
        progressLabel = 'Tying the frame...', doneText = 'Frame tied.' },
    wall_a = { label = 'Lay brick wall', icon = 'fas fa-border-all', coords = vec3(-171.0, -1062.0, 27.3), radius = 2.5, minLevel = 4,  -- VERIFY
        ms = 11000, cooldownSec = 45, perPlayerCdSec = 30, xp = 14, anim = trowel, inputs = { brick_stack = 2, cement_bag = 1 }, pay = { 40, 52 }, repChance = 0.5,
        progressLabel = 'Laying bricks...', doneText = 'Wall section done.' },
    wall_b = { label = 'Lay brick wall', icon = 'fas fa-border-all', coords = vec3(-137.0, -1036.0, 27.3), radius = 2.5, minLevel = 4,  -- VERIFY
        ms = 11000, cooldownSec = 45, perPlayerCdSec = 30, xp = 14, anim = trowel, inputs = { brick_stack = 2, cement_bag = 1 }, pay = { 40, 52 }, repChance = 0.5,
        progressLabel = 'Laying bricks...', doneText = 'Wall section done.' },
}

Config.WearWarnPercent = 20

Config.Text = {
    notOnDuty = 'Clock in with the Site Foreman first.',
    needLevel = 'You need construction level %d for that.',
    tooFar = 'You are too far away.',
    cooling = 'Someone just worked here. Give it a moment.',
    busy = 'Someone else is working here.',
    needTool = 'You need a %s.',
    needItem = 'You need more %s.',
    invFull = 'You cannot carry that.',
    failed = 'That did not work.',
    broke = 'Your %s broke!', wearWarn = 'Your %s is at %d%%.',
    capped = 'The site cannot pay out any more right now. Come back later.',
    working = 'Working...',
    signedOn = 'You are on shift. Collect materials from the piles and build at the marked work areas.',
    signOnHint = 'Pay bonus per grade, bonus XP on shift',
}
