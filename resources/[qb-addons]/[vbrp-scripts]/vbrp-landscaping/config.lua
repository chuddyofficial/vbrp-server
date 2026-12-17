-- ============================================================================
--  vbrp-landscaping  -  configuration (shared: client + server; the SERVER is the only authority)
--  Open activity (no job): trim hedges (hedge trimmer), fertilise lawns, spread mulch; sell the garden waste.
--  Coordinates are best estimates around the Mirror Park gardens; use /vbrplandscapingpos (admins) to read the real
--  position. Everything marked VERIFY is unconfirmed.
-- ============================================================================
Config = {}

Config.Debug = false
Config.Economy = 'vbrp-economy'
Config.Track = 'landscaping'
Config.Title = 'Landscaping'
Config.FlagPrefix = 'landscaping_'
Config.PayoutSource = 'landscaping_pay'
Config.Stat = 'landscaping_tasks'
Config.Job = nil

Config.Hub = {
    label = 'Garden Centre Owner', menuText = 'Tools, fertiliser and mulch. I also take garden waste for compost.',
    model = 's_m_m_gardener_01',
    coords = vec4(1070.6, -682.4, 57.5, 90.0),                        -- VERIFY
    interactDistance = 2.5, benchReach = 20.0, scenario = 'WORLD_HUMAN_GARDENER_PLANT', icon = 'fas fa-seedling',
    blip = { sprite = 351, color = 25, scale = 0.85, name = 'Garden Centre' },
}
Config.SellHint = 'Garden waste is turned into compost.'

Config.Anti = {
    minElapsedFactor = 0.85, nonceTtlExtraSec = 20, startGapMs = 1200, rateWindowSec = 30, rateMax = 12,
    reach = 3.0, zTolerance = 12.0,
}
Config.Rewards = { generalXpShare = 0.2 }

Config.Tools = {
    hedge_trimmer = { maxDurability = 60, wear = 1 },
}

Config.Shop = {
    { item = 'hedge_trimmer',  price = 320, minLevel = 0, amounts = { 1 },     desc = 'Electric trimmer. Wears down with use.' },
    { item = 'fertilizer_bag', price = 14,  minLevel = 0, amounts = { 1, 5 }, desc = 'One bag per lawn.' },
    { item = 'mulch_bag',      price = 12,  minLevel = 0, amounts = { 1, 5 }, desc = 'One bag per flower bed.' },
}

Config.Recipes = {}

Config.Buyer = {
    prices = { garden_waste_bag = 9 },
    maxItemsPerSale = 40, source = 'landscaping_sell', xpPerUnits = 8,
}

-- ---------------------------------------------------------------------------
--  Garden spots. hedge = needs the trimmer, yields a waste bag; lawn = consumes fertiliser; bed = consumes mulch.
-- ---------------------------------------------------------------------------
local trim = { dict = 'anim@heists@box_carry@', clip = 'idle', flags = 49 }                        -- VERIFY clip (cosmetic)
local garden = { task = 'WORLD_HUMAN_GARDENER_PLANT' }
local rake = { task = 'WORLD_HUMAN_GARDENER_LEAF_BLOWER' }

Config.Nodes = {
    hedge_1 = { label = 'Trim the hedge', icon = 'fas fa-scissors', tool = 'hedge_trimmer', coords = vec3(1083.5, -697.0, 57.9), radius = 2.5,      -- VERIFY
        ms = 8000, cooldownSec = 240, perPlayerCdSec = 20, xp = 7, anim = rake, outputs = { { item = 'garden_waste_bag', min = 1, max = 1 } }, pay = { 22, 30 }, repChance = 0.25,
        progressLabel = 'Trimming the hedge...', doneText = 'Neat hedge.' },
    hedge_2 = { label = 'Trim the hedge', icon = 'fas fa-scissors', tool = 'hedge_trimmer', coords = vec3(1099.0, -711.0, 58.4), radius = 2.5,      -- VERIFY
        ms = 8000, cooldownSec = 240, perPlayerCdSec = 20, xp = 7, anim = rake, outputs = { { item = 'garden_waste_bag', min = 1, max = 1 } }, pay = { 22, 30 }, repChance = 0.25,
        progressLabel = 'Trimming the hedge...', doneText = 'Neat hedge.' },
    hedge_3 = { label = 'Trim the hedge', icon = 'fas fa-scissors', tool = 'hedge_trimmer', coords = vec3(1117.5, -724.0, 58.0), radius = 2.5,      -- VERIFY
        ms = 8000, cooldownSec = 240, perPlayerCdSec = 20, xp = 7, anim = rake, outputs = { { item = 'garden_waste_bag', min = 1, max = 1 } }, pay = { 22, 30 }, repChance = 0.25,
        progressLabel = 'Trimming the hedge...', doneText = 'Neat hedge.' },
    hedge_4 = { label = 'Trim the hedge', icon = 'fas fa-scissors', tool = 'hedge_trimmer', coords = vec3(1060.0, -708.0, 57.3), radius = 2.5, minLevel = 3,   -- VERIFY
        ms = 9000, cooldownSec = 240, perPlayerCdSec = 20, xp = 9, anim = rake, outputs = { { item = 'garden_waste_bag', min = 1, max = 2 } }, pay = { 28, 36 }, repChance = 0.3,
        progressLabel = 'Trimming the hedge...', doneText = 'Neat hedge.' },

    lawn_1 = { label = 'Fertilise the lawn', icon = 'fas fa-spray-can', coords = vec3(1090.0, -668.0, 57.0), radius = 3.0,                          -- VERIFY
        ms = 8000, cooldownSec = 200, perPlayerCdSec = 20, xp = 9, anim = garden, inputs = { fertilizer_bag = 1 }, pay = { 30, 42 }, repChance = 0.3,
        progressLabel = 'Spreading fertiliser...', doneText = 'Lawn fertilised.' },
    lawn_2 = { label = 'Fertilise the lawn', icon = 'fas fa-spray-can', coords = vec3(1105.0, -690.0, 58.0), radius = 3.0,                          -- VERIFY
        ms = 8000, cooldownSec = 200, perPlayerCdSec = 20, xp = 9, anim = garden, inputs = { fertilizer_bag = 1 }, pay = { 30, 42 }, repChance = 0.3,
        progressLabel = 'Spreading fertiliser...', doneText = 'Lawn fertilised.' },
    lawn_3 = { label = 'Fertilise the lawn', icon = 'fas fa-spray-can', coords = vec3(1125.0, -706.0, 58.0), radius = 3.0, minLevel = 2,            -- VERIFY
        ms = 8500, cooldownSec = 200, perPlayerCdSec = 20, xp = 10, anim = garden, inputs = { fertilizer_bag = 1 }, pay = { 32, 44 }, repChance = 0.3,
        progressLabel = 'Spreading fertiliser...', doneText = 'Lawn fertilised.' },

    bed_1 = { label = 'Spread mulch', icon = 'fas fa-leaf', coords = vec3(1078.0, -690.5, 57.8), radius = 2.5,                                       -- VERIFY
        ms = 7000, cooldownSec = 200, perPlayerCdSec = 20, xp = 8, anim = garden, inputs = { mulch_bag = 1 }, pay = { 28, 38 }, repChance = 0.3,
        progressLabel = 'Spreading mulch...', doneText = 'Bed mulched.' },
    bed_2 = { label = 'Spread mulch', icon = 'fas fa-leaf', coords = vec3(1112.0, -700.0, 58.2), radius = 2.5,                                       -- VERIFY
        ms = 7000, cooldownSec = 200, perPlayerCdSec = 20, xp = 8, anim = garden, inputs = { mulch_bag = 1 }, pay = { 28, 38 }, repChance = 0.3,
        progressLabel = 'Spreading mulch...', doneText = 'Bed mulched.' },
    bed_3 = { label = 'Spread mulch', icon = 'fas fa-leaf', coords = vec3(1095.0, -725.0, 57.5), radius = 2.5, minLevel = 2,                         -- VERIFY
        ms = 7500, cooldownSec = 200, perPlayerCdSec = 20, xp = 9, anim = garden, inputs = { mulch_bag = 1 }, pay = { 30, 40 }, repChance = 0.3,
        progressLabel = 'Spreading mulch...', doneText = 'Bed mulched.' },
}

Config.WearWarnPercent = 20

Config.Text = {
    notOnDuty = 'You cannot do that right now.',
    needLevel = 'You need landscaping level %d for that.',
    tooFar = 'You are too far away.',
    cooling = 'This spot was just done. Try another one.',
    busy = 'Someone else is working here.',
    needTool = 'You need a %s.',
    needItem = 'You need more %s.',
    invFull = 'You cannot carry that.',
    failed = 'That did not work.',
    broke = 'Your %s broke!', wearWarn = 'Your %s is at %d%%.',
    capped = 'The garden centre cannot pay out any more right now. Come back later.',
    working = 'Working...',
    signedOn = '', signOnHint = '',
}
