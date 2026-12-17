Config = {}

Config.Debug = false
Config.Economy = 'vbrp-economy'
Config.Track = 'recycling'

-- ---------------------------------------------------------------------------
--  Anti exploit (server side). Same action model as vbrp-mining: the client asks to START, the server answers with a
--  one-time nonce + duration, the client plays the progress bar and reports "finished"; the server re-validates.
-- ---------------------------------------------------------------------------
Config.Anti = {
    minElapsedFactor = 0.82,
    nonceTtlExtraSec = 20,
    startGapMs = 900,
    rateWindowSec = 20,
    rateMax = 12,
    zTolerance = 25.0,      -- point z values are estimates
    pointReach = 5.0,       -- horizontal metres from a collection point
    dumpsterReach = 4.0,
    pointCooldownSec = 90,      -- per player per collection point
    dumpsterCooldownSec = 240,  -- per player per dumpster (position bucket)
    dumpsterGapSec = 12,        -- per player between two dumpster searches
}

-- ---------------------------------------------------------------------------
--  Job. Grade is picked from the recycling level on sign-on: { minLevel, grade }.
-- ---------------------------------------------------------------------------
Config.Job = {
    name = 'recycler',
    grades = { { 0, 0 }, { 5, 1 }, { 12, 2 }, { 22, 3 }, { 35, 4 } },
    depot = {
        model = 's_m_y_garbage',
        coords = vector4(-428.0, -1728.0, 19.8, 80.0), -- VERIFY (Elysian Island recycling centre)
        interactDistance = 4.0,
        blip = { sprite = 365, color = 2, scale = 0.9, name = 'Recycling Depot' },
    },
    -- work counter: sorting/crushing (nonce actions) is done next to the depot ped
    workReach = 12.0,
}

-- ---------------------------------------------------------------------------
--  Collection points (fixed spots with a good yield) and dumpsters (any dumpster prop, small yield).
--  Zone centres are best-known estimates -> VERIFY in game (use a coords tool, the server z tolerance is wide).
-- ---------------------------------------------------------------------------
Config.Points = {
    { id = 'depot_yard',  label = 'Sorting pile',      coords = vector3(-413.0, -1707.0, 19.0), radius = 2.0, table = 'pile' },  -- VERIFY
    { id = 'docks_east',  label = 'Dock scrap heap',   coords = vector3(1007.0, -2531.0, 28.3), radius = 2.0, table = 'pile' },  -- VERIFY
    { id = 'cypress',     label = 'Warehouse bins',    coords = vector3(932.0, -1546.0, 30.7),  radius = 2.0, table = 'pile' },  -- VERIFY
    { id = 'davis_alley', label = 'Alley bins',        coords = vector3(119.0, -1730.0, 29.1),  radius = 2.0, table = 'pile' },  -- VERIFY
    { id = 'strawberry',  label = 'Back-lot bins',     coords = vector3(293.0, -1274.0, 29.4),  radius = 2.0, table = 'pile' },  -- VERIFY
    { id = 'la_mesa',     label = 'Industrial bins',   coords = vector3(721.0, -1067.0, 22.2),  radius = 2.0, table = 'pile' },  -- VERIFY
    { id = 'vespucci',    label = 'Canal bins',        coords = vector3(-1130.0, -1569.0, 4.4), radius = 2.0, table = 'pile' },  -- VERIFY
    { id = 'rockford',    label = 'Service-yard bins', coords = vector3(-538.0, -218.0, 37.6), radius = 2.0, table = 'pile' },  -- VERIFY
}
Config.PointBlips = false     -- keep the map clean; the depot has the blip
Config.DumpsterModels = {
    'prop_dumpster_01a', 'prop_dumpster_02a', 'prop_dumpster_02b', 'prop_dumpster_3a', 'prop_dumpster_4a', 'prop_dumpster_4b',
}

Config.SearchMs = { pile = 7000, dumpster = 5500 }
Config.SearchXP = { pile = 5, dumpster = 3 }
Config.SearchRep = { pile = 1, dumpster = 0 }

-- Drop tables: { item, weight, min, max, minLevel }. Every item id must exist in qb-core items.lua (checked at start).
Config.Drops = {
    pile = {
        { item = 'plastic',           weight = 26, min = 2, max = 5, minLevel = 0 },
        { item = 'glass',             weight = 20, min = 2, max = 4, minLevel = 0 },
        { item = 'cardboard',         weight = 22, min = 2, max = 5, minLevel = 0 },
        { item = 'tin_can',           weight = 22, min = 3, max = 7, minLevel = 0 },
        { item = 'metalscrap',        weight = 14, min = 1, max = 4, minLevel = 0 },
        { item = 'rubber',            weight = 10, min = 1, max = 3, minLevel = 2 },
        { item = 'aluminum',          weight = 8,  min = 1, max = 3, minLevel = 4 },
        { item = 'scrap_electronics', weight = 5,  min = 1, max = 2, minLevel = 6 },
        { item = 'copper_wire',       weight = 3,  min = 1, max = 2, minLevel = 10 },
    },
    dumpster = {
        { item = 'plastic',    weight = 28, min = 1, max = 3, minLevel = 0 },
        { item = 'cardboard',  weight = 26, min = 1, max = 3, minLevel = 0 },
        { item = 'tin_can',    weight = 26, min = 1, max = 4, minLevel = 0 },
        { item = 'glass',      weight = 18, min = 1, max = 2, minLevel = 0 },
        { item = 'metalscrap', weight = 6,  min = 1, max = 2, minLevel = 0 },
    },
}
Config.LevelBonusEvery = 12     -- +1 to the rolled quantity every N levels (max +3), pile only
Config.RollsPile = 2            -- items rolled per pile search
Config.RollsDumpster = 1

-- ---------------------------------------------------------------------------
--  Processing at the depot (server runs the recipe: removes inputs, adds outputs, nothing from the client but the id)
-- ---------------------------------------------------------------------------
Config.Recipes = {
    { id = 'crush_cans',   label = 'Crush cans',            minLevel = 0,  ms = 6000, xp = 4, inputs = { tin_can = 10 },                           outputs = { crushed_cans = 1 } },
    { id = 'bale_bag',     label = 'Sort a recycling bag',  minLevel = 2,  ms = 7000, xp = 6, inputs = { plastic = 5, glass = 5, cardboard = 5 },    outputs = { recycling_bag = 1 } },
    { id = 'strip_wire',   label = 'Strip electronics',     minLevel = 6,  ms = 8000, xp = 8, inputs = { scrap_electronics = 1 },                  outputs = { copper_wire = 2, metalscrap = 1 } },
    { id = 'smelt_copper', label = 'Bundle copper wire',    minLevel = 10, ms = 8000, xp = 8, inputs = { copper_wire = 4 },                        outputs = { copper = 2 } },
}

-- ---------------------------------------------------------------------------
--  Depot buyer (cash, modest). Every sale goes through CheckPayoutCap(src, 'recycling_sell', amount).
-- ---------------------------------------------------------------------------
Config.Buyer = {
    maxItemsPerSale = 120,
    payBonusPerGrade = 0.04,   -- +4% per job grade
    prices = {
        tin_can = 2, plastic = 4, glass = 3, cardboard = 3, metalscrap = 6, rubber = 5, aluminum = 8,
        crushed_cans = 12, scrap_electronics = 28, copper_wire = 18, copper = 30, recycling_bag = 60,
    },
}

Config.Text = {
    notRecycler = 'Clock in as a recycler at the depot first.',
    tooFar = 'You are too far from it.',
    invFull = 'You cannot carry any more.',
    cooldown = 'This spot was picked clean. Come back later.',
    nothing = 'You found nothing useful.',
}
