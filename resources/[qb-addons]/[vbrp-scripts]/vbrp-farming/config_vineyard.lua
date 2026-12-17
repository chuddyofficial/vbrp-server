-- ============================================================================
--  vbrp-farming  -  Vineyard / Winery career (job `vineyard`)
--  Flow: buy tools -> pick vine rows -> press at the winery -> add yeast (ferment, DB timer) -> bottle -> sell
--  Every number below has a comment. Money numbers are CASH dollars before the career pay multiplier.
-- ============================================================================
Config.Vineyard = {}
local V = Config.Vineyard

V.job    = 'vineyard'
V.career = 'vineyard'   -- key registered with vbrp-careers (optional dependency)

-- ---------------------------------------------------------------------------
--  Locations.  ALL UNVERIFIED (VERIFY IN GAME with /farmpos).
--  Confidence: the Chateau Marlowe winery estate (Tongva Valley, around -1890, 2050) is the well known GTA V vineyard,
--  the exact doorstep positions below are estimates (+/- 30 m). The vine row fields are LOW confidence estimates:
--  walk the rows and move each field's origin / heading until the points sit on the vines.
-- ---------------------------------------------------------------------------
V.stations = {
    -- radius = target zone radius (m); the server accepts the player within radius + Config.Anti.distSlack (2D)
    press = { label = 'Winery press',        coords = vector3(-1876.0, 2072.0, 140.9), radius = 2.5 }, -- VERIFY
    tanks = { label = 'Fermentation tanks',  coords = vector3(-1872.0, 2068.0, 140.9), radius = 2.5 }, -- VERIFY
    shop  = { label = 'Vineyard supplies',   coords = vector3(-1884.0, 2062.0, 141.0), radius = 2.5,    -- VERIFY
              ped = { model = 's_m_m_gardener_01', heading = 150.0 } },
    buyer = { label = 'Wine buyer',          coords = vector3(-1888.0, 2058.0, 141.0), radius = 2.5,    -- VERIFY
              ped = { model = 's_m_y_chef_01', heading = 60.0 } },
}
V.blip = { sprite = 85, colour = 27, scale = 0.8, label = 'Vineyard', coords = vector3(-1880.0, 2065.0, 141.0) } -- VERIFY

-- Vine fields. Rows are generated as a grid: origin + along * (i * spacing) + across * (j * rowGap).
-- heading 0 = along +Y (north), 90 = along -X (west)  (GTA heading convention).
V.fields = {
    { id = 'A', label = 'Upper rows', origin = vector3(-1850.0, 2180.0, 107.0), heading = 90.0, perRow = 6, rows = 3, spacing = 3.2, rowGap = 4.5 }, -- VERIFY low confidence
    { id = 'B', label = 'Lower rows', origin = vector3(-1850.0, 2215.0, 107.0), heading = 90.0, perRow = 6, rows = 3, spacing = 3.2, rowGap = 4.5 }, -- VERIFY low confidence
}
V.rowRadius = 1.4   -- target zone radius around each pick point (m)

-- Generates V.RowPoints = { [id] = { id, x, y, z, label } } identically on client and server
V.RowPoints = {}
do
    local id = 0
    for _, f in ipairs(V.fields) do
        local rad = math.rad(f.heading)
        local ax, ay = -math.sin(rad), math.cos(rad)  -- unit vector along the row
        local bx, by = ay, -ax                        -- unit vector across the rows
        for j = 0, f.rows - 1 do
            for i = 0, f.perRow - 1 do
                id = id + 1
                V.RowPoints[id] = {
                    id = id, label = ('%s %d-%d'):format(f.label, j + 1, i + 1),
                    x = f.origin.x + ax * i * f.spacing + bx * j * f.rowGap,
                    y = f.origin.y + ay * i * f.spacing + by * j * f.rowGap,
                    z = f.origin.z,
                }
            end
        end
    end
    V.RowCount = id
end

-- ---------------------------------------------------------------------------
--  Items (names must exist in qb-core shared items: see items_to_add.lua)
-- ---------------------------------------------------------------------------
V.items = {
    shears     = 'vb_shears',
    basket     = 'vb_basket',
    grapePrime = 'vb_grapes_prime',
    grapeStd   = 'vb_grapes_standard',
    yeast      = 'vb_yeast',
    bottle     = 'vb_bottle',
    spray      = 'vb_pest_spray',
    wine = { poor = 'vb_wine_poor', standard = 'vb_wine_standard', fine = 'vb_wine_fine', reserve = 'vb_wine_reserve' },
}

-- Supply shop. price = cash per unit (sink); max = most units per purchase.
V.shop = {
    { item = 'vb_shears',     label = 'Pruning shears',       price = 60,  max = 2  },  -- wears out: see pick.shearsBreakChance
    { item = 'vb_basket',     label = 'Harvest basket',       price = 120, max = 1  },  -- one-off equipment
    { item = 'vb_yeast',      label = 'Wine yeast',           price = 20,  max = 10 },  -- 1 per batch (ferment sink)
    { item = 'vb_bottle',     label = 'Empty wine bottle',    price = 4,   max = 30 },  -- 1 per bottle (bottling sink)
    { item = 'vb_pest_spray', label = 'Vine pest spray',      price = 15,  max = 10 },  -- 1 per treated row
}

-- ---------------------------------------------------------------------------
--  Progression (registered with vbrp-careers when it is running; flat level 1 values otherwise)
--  basket       grapes the player may carry at once
--  tanks        batches (pressed + fermenting + waiting to be bottled) a player may have at once
--  hourlyCap    max cash from this career's sales/bonuses in a rolling hour (before the cap, pay is x payMult)
--  primeBonus   added to the chance that a picked bunch is prime quality
--  fermentMult  fermentation time multiplier
--  contamination chance per press that the batch is contaminated and lost
--  grade        job grade the player is promoted to (see jobs_patch.lua)
-- ---------------------------------------------------------------------------
V.levels = {
    { xp = 0,    title = 'Picker',         payMult = 1.00, grade = 0, basket = 30, tanks = 1, hourlyCap = 800,  primeBonus = 0.00, fermentMult = 1.00, contamination = 0.07  },
    { xp = 350,  title = 'Cellar Hand',    payMult = 1.06, grade = 1, basket = 36, tanks = 2, hourlyCap = 1050, primeBonus = 0.05, fermentMult = 1.00, contamination = 0.05  },
    { xp = 1400, title = 'Vintner',        payMult = 1.14, grade = 2, basket = 44, tanks = 2, hourlyCap = 1250, primeBonus = 0.10, fermentMult = 0.95, contamination = 0.035 },
    { xp = 3600, title = 'Master Vintner', payMult = 1.22, grade = 3, basket = 50, tanks = 3, hourlyCap = 1400, primeBonus = 0.15, fermentMult = 0.90, contamination = 0.02  },
}

-- ---------------------------------------------------------------------------
--  Picking
-- ---------------------------------------------------------------------------
V.pick = {
    durationMs         = { min = 4000, max = 5500 }, -- server picks the duration
    cooldownMs         = 1500,                       -- per player, between two picks
    yield              = { min = 3, max = 5 },       -- bunches per pick
    regrowMinutes      = 18,                         -- a picked row is empty this long (global per row, shared by all players)
    regrowJitter       = 0.20,                       -- +/- share of the regrow time
    overripeMinutes    = 40,                         -- a ripe row left unpicked this long turns over-ripe
    overripeYieldMult  = 0.5,                        -- over-ripe rows give half the bunches, never prime
    pestChance         = 0.12,                       -- chance a row is infested when it ripens
    pestYieldMult      = 0.5,                        -- an infested row picked untreated gives half the bunches
    primeBase          = 0.35,                       -- base chance a bunch is prime quality
    primePruned        = 0.20,                       -- extra if the row was pruned this cycle
    primeSkill         = 0.10,                       -- extra if the (client side) skill check was passed
    primeMax           = 0.90,                       -- hard cap on the prime chance
    shearsBreakChance  = 0.02,                       -- per pick/prune the shears break (sink)
    skillCheckChance   = 0.5,                        -- share of picks that ask for the optional skill check (needs ox_lib)
}

-- Side tasks (paid through the same hourly cap)
V.prune = { durationMs = 6000, pay = 10, xp = 4 }                           -- only on a regrowing row, once per row per cycle
V.pest  = { durationMs = 4000, pay = 40, xp = 6, xpClean = 1 }              -- treat an infested row (needs a spray); a clean row only gives xpClean

-- ---------------------------------------------------------------------------
--  Pressing (winery press): turns grapes into a batch of must kept in the cellar (database)
-- ---------------------------------------------------------------------------
V.press = {
    minGrapes     = 10,     -- fewest grapes a press will take
    maxGrapes     = 25,     -- most grapes per batch
    baseMs        = 6000,   -- duration = baseMs + grapes * perGrapeMs
    perGrapeMs    = 150,
    cooldownMs    = 3000,
    grapesPerBottle = 5,    -- bottles = floor(grapes / this)  (10 grapes = 2 bottles, 25 grapes = 5 bottles)
    -- quality score (0-100) = qualityBase + 62 * (share of prime grapes) + (level - 1) * qualityPerLevel + random(-var, var)
    qualityBase   = 30,
    qualityPerLevel = 2,
    qualityVariance = 6,
}

-- Quality grades by score (first match from the top). Wine item and base price per bottle (cash, before demand/pay mult).
V.grades = {
    { key = 'reserve',  min = 85, label = 'Reserve',  price = 95 },
    { key = 'fine',     min = 65, label = 'Fine',     price = 62 },
    { key = 'standard', min = 40, label = 'Standard', price = 40 },
    { key = 'poor',     min = 0,  label = 'Poor',     price = 14 },
}

-- ---------------------------------------------------------------------------
--  Fermentation / cellar (server side timers in the database: survives restarts)
-- ---------------------------------------------------------------------------
V.cellar = {
    fermentMinutes    = 22,   -- real time minutes from adding yeast to ready (x level fermentMult, +/- jitter)
    fermentJitter     = 0.10,
    yeastMs           = 5000, -- progress bar for adding yeast
    bottleBaseMs      = 3000, -- bottling progress = base + bottles * perBottle
    bottlePerBottleMs = 900,
    pressedSpoilMinutes = 45, -- unfermented must left this long oxidises: batch lost
    graceMinutes      = 40,   -- a ready batch can wait this long without losing quality
    decayStepMinutes  = 20,   -- afterwards it loses decayPerStep quality every step
    decayPerStep      = 18,
    vinegarBelow      = 8,    -- quality below this = vinegar: the batch is lost
    cooldownMs        = 2000,
}

-- ---------------------------------------------------------------------------
--  Market
-- ---------------------------------------------------------------------------
V.market = {
    demandMin = 0.80,   -- daily demand multiplier is drawn per calendar day from [demandMin, demandMax]
    demandMax = 1.25,   -- (deterministic per server date, so a restart does not change it)
    maxPerSale = 20,    -- bottles per sale action
    sellBaseMs = 1500,  -- progress duration = base + bottles * perBottle
    sellPerBottleMs = 250,
    -- Restaurant contracts: regenerated daily, shared by all players, progress stored in the database
    contracts = {
        count       = 3,
        grades      = { 'fine', 'fine', 'reserve' },      -- pool drawn from (a delivered bottle of this grade or better counts)
        qty         = { min = 3, max = 6 },
        priceMult   = { min = 1.35, max = 1.70 },         -- x base price of the contract grade; ignores the daily demand multiplier
        restaurants = { 'The Vinewood Terrace', 'Del Perro Bistro', 'Rockford Hills Brasserie', 'Little Seoul Wine Bar', 'Vespucci Grill House' },
    },
    xpPerBottle   = 1,
    xpContractBottle = 3,
}

-- XP for the other steps
V.xp = { pick = 2, pickPrimeBonus = 1, press = 6, ferment = 3, bottlePer = 3, bottleFineBonus = 4, bottleReserveBonus = 10, contaminated = 1 }

V.rateMs = 350 -- per player minimum gap between begin requests (also see Config.Anti)
