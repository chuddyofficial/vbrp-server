Config = {}

Config.Debug = false
Config.Economy = 'vbrp-economy'
Config.Track = 'lumber'

Config.Anti = {
    minElapsedFactor = 0.82,
    nonceTtlExtraSec = 20,
    startGapMs = 900,
    rateWindowSec = 20,
    rateMax = 12,
    reach = 7.5,             -- horizontal metres from a tree (+ vertical tolerance)
    zTolerance = 25.0,       -- tree z values are estimates
    nodeCooldownMs = 2500,
    maxLogsPerAction = 4,
}

-- Tools: unique items, durability in item info.durability (items created without info are treated as full).
Config.Tools = {
    felling_axe = { label = 'Felling Axe', minLevel = 0, durationMs = 9000, maxDurability = 100, wear = 3, logsMin = 1, logsMax = 2, xp = 7,
        anim = { dict = 'melee@hatchet@streamed_core', clip = 'plyr_rear_takedown_b' },        -- VERIFY anim
        prop = { model = 'prop_tool_fireaxe', bone = 57005, pos = vec3(0.1, 0.0, -0.02), rot = vec3(-80.0, 20.0, 0.0) } }, -- VERIFY offsets
    chainsaw = { label = 'Chainsaw', minLevel = 3, durationMs = 5000, maxDurability = 120, wear = 2, logsMin = 2, logsMax = 3, xp = 9,
        anim = { dict = 'weapons@first_person@aim_rng@generic@projectile@sticky_bomb@', clip = 'plant_floor' }, -- VERIFY anim
        prop = { model = 'prop_tool_consaw', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) } },        -- VERIFY offsets
}
Config.ToolOrder = { 'felling_axe', 'chainsaw' }
Config.WearWarnPercent = 20

-- ---------------------------------------------------------------------------
--  Job
-- ---------------------------------------------------------------------------
Config.Job = {
    name = 'lumberjack',
    grades = { { 0, 0 }, { 5, 1 }, { 12, 2 }, { 22, 3 }, { 35, 4 } },
    foreman = {
        model = 's_m_y_construct_02',
        coords = vector4(-552.0, 5348.0, 70.5, 150.0), -- VERIFY (Paleto sawmill yard)
        interactDistance = 4.0,
        blip = { sprite = 480, color = 21, scale = 0.9, name = 'Lumber Camp' },
    },
    sawReach = 14.0,         -- processing benches are the yard around the foreman
}

Config.Gear = {   -- cash, sold by the foreman
    { item = 'felling_axe', price = 350, minLevel = 0, desc = 'Slow but dependable' },
    { item = 'chainsaw', price = 1800, minLevel = 3, desc = 'Fells trees fast, yields more logs' },
}

-- ---------------------------------------------------------------------------
--  Tree sites (server owns the state; clients only render props). Offsets are generated on a spiral around the centre.
--  Centres are best-known estimates -> VERIFY (props snap to ground on the client; server z tolerance is wide).
-- ---------------------------------------------------------------------------
Config.TreeModels = { 'prop_tree_pine_01', 'prop_tree_pine_02', 'prop_tree_cedar_02', 'prop_tree_cedar_03' } -- VERIFY models load
Config.TreeRespawnSec = 600
Config.TreeCount = 14
Config.Sites = {
    { id = 'forest_west',  label = 'West Forest',  center = vec3(-640.0, 5290.0, 72.0), minLevel = 0, blip = { sprite = 480, color = 21, scale = 0.7, name = 'Logging area' } }, -- VERIFY
    { id = 'forest_north', label = 'North Forest', center = vec3(-470.0, 5460.0, 66.0), minLevel = 0, blip = { sprite = 480, color = 21, scale = 0.7, name = 'Logging area' } }, -- VERIFY
}
Config.RenderDistance = 110.0
Config.TargetRadius = 2.2

-- ---------------------------------------------------------------------------
--  Sawmill recipes (at the camp). Server removes inputs and adds outputs.
-- ---------------------------------------------------------------------------
Config.Recipes = {
    { id = 'planks',   label = 'Saw planks',        minLevel = 0, ms = 6000, xp = 4, inputs = { timber_log = 3 }, outputs = { wood_plank = 9 } },
    { id = 'firewood', label = 'Split firewood',    minLevel = 2, ms = 6000, xp = 4, inputs = { timber_log = 3 }, outputs = { firewood_bundle = 6 } },
}

-- Yard buyer (cash). Every sale goes through CheckPayoutCap(src, 'lumber_sell', amount).
Config.Buyer = {
    maxItemsPerSale = 120,
    payBonusPerGrade = 0.04,
    prices = { timber_log = 22, wood_plank = 9, firewood_bundle = 13 },
}

Config.Text = {
    needTool = 'You need a working felling axe or chainsaw.',
    needLevel = 'You need lumber level %d for this.',
    notLumberjack = 'Clock in at the lumber camp first.',
    tooFar = 'You are too far from the tree.',
    depleted = 'This tree is already down. It will grow back later.',
    busy = 'Someone is already working that tree.',
    invFull = 'You cannot carry any more.',
    broke = 'Your %s broke!',
    wearWarn = 'Your %s is nearly worn out (%d%% left).',
}
