Config = {}

Config.Debug = false
Config.Command = 'mechanic'          -- opens the tablet (needs a bay, a parts counter or a vehicle next to you)
Config.AdminAce = 'vbrp.mechadmin'   -- /mechanic admin tab: stations, vehicle resets, audit (permissions.cfg)

------------------------------------------------------------
-- Who is a mechanic
-- Every QBCore job whose type is listed here is a mechanic business (mechanic, mechanic2, mechanic3, beeker, bennys).
-- The job NAME is the shop id: stations, stock, settings and the shop account belong to it.
------------------------------------------------------------
Config.JobTypes = { 'mechanic' }
Config.ExtraJobs = {}                -- extra job names that count as mechanics
Config.RequireDuty = true            -- paid work needs the player to be on duty

function IsMechanicJob(job)
    if type(job) ~= 'table' then return false end
    for _, t in ipairs(Config.JobTypes) do
        if job.type == t then return true end
    end
    for _, n in ipairs(Config.ExtraJobs) do
        if job.name == n then return true end
    end
    return false
end

Config.Items = {
    tablet = 'mechanic_tablet',      -- usable: opens the tablet
    scanner = 'mechanic_diagusb',    -- usable in a vehicle: instant scan; also needed for roadside inspections
    toolbox = 'mechanic_toolbox',    -- needed for roadside (field) work
    basicKit = 'repairkit',          -- anyone: limp-home fix
    advancedKit = 'advancedrepairkit',
    tireKit = 'tirerepairkit',
}

------------------------------------------------------------
-- Stations (placed in game from the tablet admin tab; saved in the database)
------------------------------------------------------------
Config.StationTypes = {
    bay =   { label = 'Service bay',    radius = 4.5, color = '#3fa6ff', blip = { sprite = 446, color = 47 } },
    parts = { label = 'Parts counter',  radius = 1.8, color = '#ffb020', blip = { sprite = 566, color = 5 } },
    stash = { label = 'Shop stash',     radius = 1.4, color = '#8a5cd6' },
}
Config.Stash = { slots = 80, weight = 600000 }
Config.StationSlack = 3.0            -- extra metres the server allows around a station when checking where work happens
Config.FieldDistance = 6.0           -- roadside work: the vehicle must be this close to the mechanic

------------------------------------------------------------
-- Vehicle systems
--   part      inventory item consumed by a repair
--   restore   condition % one part restores
--   cost      what the shop pays at the parts counter per part
--   price     what the customer is charged per part used (labour included, before the shop labour multiplier)
--   level     mechanic level needed to repair this system
--   wear      share of the base wear this system takes
------------------------------------------------------------
Config.Systems = {
    { key = 'engine',       label = 'Engine',        part = 'part_engine',       restore = 40, cost = 700, price = 1300, level = 3, wear = 1.00 },
    { key = 'transmission', label = 'Transmission',  part = 'part_transmission', restore = 40, cost = 520, price = 980,  level = 3, wear = 0.80 },
    { key = 'brakes',       label = 'Brakes',        part = 'part_brakes',       restore = 50, cost = 300, price = 560,  level = 1, wear = 1.20 },
    { key = 'suspension',   label = 'Suspension',    part = 'part_suspension',   restore = 50, cost = 380, price = 690,  level = 2, wear = 1.00 },
    { key = 'tires',        label = 'Tyres',        part = 'part_tires',        restore = 50, cost = 220, price = 420,  level = 1, wear = 1.40 },
    { key = 'radiator',     label = 'Cooling',       part = 'part_radiator',     restore = 50, cost = 220, price = 410,  level = 1, wear = 0.60 },
    { key = 'electrical',   label = 'Electrical',    part = 'part_electrical',   restore = 50, cost = 260, price = 480,  level = 2, wear = 0.40 },
    { key = 'body',         label = 'Body',          part = 'part_body',         restore = 60, cost = 260, price = 480,  level = 1, wear = 0.00 },
}

-- Wear (server owned: the driver only reports what happened, the formulas live here)
Config.Wear = {
    perKm = 0.05,                    -- % lost per km by a system with wear 1.0
    speedFactor = { { 90, 1.0 }, { 150, 1.35 }, { 999, 1.8 } },   -- average km/h (up to) -> multiplier
    hardBrakePenalty = 0.35,         -- % of brakes + tyres per hard stop
    crashEngine = 0.22,              -- % of engine per 1% of native engine health lost in one report
    crashBody = 0.30,
    crashSuspension = 0.12,
    crashRadiator = 0.10,
    crashElectrical = 0.06,
    maxKmPerReport = 6.0,            -- a report covers about 60 s
    maxHardBrakes = 12,
    reportEverySeconds = 60,
    safeKm = 25.0,                   -- a vehicle that was just serviced does not wear for this many km
}

-- What a worn system does to the car. Thresholds are condition %.
Config.Effects = {
    engine =       { { below = 60, power = 0.90 }, { below = 40, power = 0.78 }, { below = 25, power = 0.64, misfire = true }, { below = 12, power = 0.50, misfire = true, stall = true, smoke = true } },
    transmission = { { below = 55, drive = 0.94 }, { below = 30, drive = 0.84 }, { below = 12, drive = 0.72 } },
    brakes =       { { below = 60, brake = 0.88 }, { below = 35, brake = 0.70 }, { below = 15, brake = 0.50 } },
    suspension =   { { below = 55, force = 0.92 }, { below = 30, force = 0.80 }, { below = 12, force = 0.66 } },
    tires =        { { below = 55, traction = 0.95 }, { below = 30, traction = 0.86 }, { below = 12, traction = 0.74, burst = true } },
    radiator =     { { below = 30, overheat = true } },
    electrical =   { { below = 40, flicker = true }, { below = 20, flicker = true, noStart = 0.35 } },
}

-- Check-engine style summary used for "roadworthy"
Config.RoadworthyMin = 55            -- average condition at or above this (and no system under 20) is roadworthy
Config.BeyondRepair = 12             -- average condition at or below this: total loss, the car can only be scrapped

------------------------------------------------------------
-- Performance tuning (permanent, saved per plate)
------------------------------------------------------------
Config.Tuning = {
    minCondition = 60,               -- the related system must be at least this healthy
    stats = {
        engine =       { label = 'Engine',        modType = 11, prices = { 2400, 4200, 6800, 10500 }, levels = { 4, 5, 6, 7 }, system = 'engine' },
        brakes =       { label = 'Brakes',        modType = 12, prices = { 900, 1700, 2800 },         levels = { 3, 4, 5 },    system = 'brakes' },
        transmission = { label = 'Transmission',  modType = 13, prices = { 1500, 2800, 4600 },        levels = { 4, 5, 6 },    system = 'transmission' },
        suspension =   { label = 'Suspension',    modType = 15, prices = { 1100, 2000, 3300, 5000 },  levels = { 3, 4, 5, 6 }, system = 'suspension' },
        turbo =        { label = 'Turbo',         toggle = 18,  prices = { 4800 },                    levels = { 6 },          system = 'engine' },
    },
}

Config.EngineSwaps = {
    { key = 'stock',            label = 'Stock engine',          price = 0,     level = 1, desc = 'Back to the factory engine.',          dyno = 1.00, modLevel = 1 },
    { key = 'performance',      label = 'Performance build',     price = 7000,  level = 6, desc = 'Balanced internals, a clear all-round gain.', dyno = 1.35, modLevel = 3 },
    { key = 'forced_induction', label = 'Forced induction',      price = 10500, level = 7, desc = 'Turbo setup: big top end, lazier low end.', dyno = 1.60, modLevel = 4 },
    { key = 'race_spec',        label = 'Race-spec engine',      price = 16500, level = 8, desc = 'Full race build, the most the shop can do.', dyno = 1.85, modLevel = 4 },
}

-- Fine tuning of the handling (needs level), each value is a percentage offset from the car's own numbers.
Config.Handling = {
    level = 6, price = 650, range = 10,
    sliders = {
        { key = 'gearing',  label = 'Gearing (top speed vs. pull)', float = 'fInitialDriveMaxFlatVel', side = 'higher gearing = higher top speed' },
        { key = 'springs',  label = 'Spring stiffness',            float = 'fSuspensionForce',        side = 'stiffer = flatter cornering, harsher ride' },
        { key = 'brakebias',label = 'Brake balance (front)',       float = 'fBrakeBiasFront',         side = 'more front = stable, less = turn-in' },
        { key = 'aero',     label = 'Downforce',                   float = 'fDownforceModifier',      side = 'more grip at speed, less top speed' },
    },
}

Config.Dyno = { price = 250, seconds = 10, baseHp = 300, baseTorque = 280, baseZeroToSixty = 6.2, perStage = 35 }

------------------------------------------------------------
-- Cosmetics studio (previewed live, charged when the customer accepts the quote)
-- A price per category key; anything not listed uses `default`.
------------------------------------------------------------
Config.Cosmetics = {
    default = 450,
    prices = {
        paint = 420, secondary = 320, pearl = 300, wheelcolor = 260, wheeltype = 700, wheels = 900, tint = 300, plate = 200,
        neon = 800, neoncolor = 250, xenon = 450, xenoncolor = 250, livery = 1400, extra = 150, horn = 300, smoke = 350,
        [0] = 700, [1] = 650, [2] = 650, [3] = 600, [4] = 700, [5] = 450, [6] = 500, [7] = 650, [8] = 400, [9] = 400, [10] = 650,
        [14] = 300, [22] = 450, [23] = 900, [24] = 900, [25] = 380, [26] = 280, [27] = 380, [28] = 320, [29] = 320, [30] = 320,
        [31] = 320, [32] = 320, [33] = 320, [34] = 320, [35] = 320, [36] = 360, [37] = 360, [38] = 360, [39] = 360, [40] = 360,
        [41] = 360, [42] = 360, [43] = 360, [44] = 360, [45] = 360, [46] = 360, [47] = 360, [48] = 1400,
    },
    level = 2,
}

------------------------------------------------------------
-- Orders (quotes)
------------------------------------------------------------
Config.Orders = {
    quoteSeconds = 120,              -- the customer has this long to answer a quote
    customerRange = 18.0,            -- the customer must be this close to the mechanic when the quote is made
    maxLines = 25,
    historyLimit = 60,
    freeForBoss = true,              -- a boss may do a job at no charge (own and staff cars)
}

------------------------------------------------------------
-- Money
------------------------------------------------------------
Config.Shop = {
    ledger = 'checking',             -- qb-management ledger of the shop (org type 'job')
    defaultLabour = 1.0,             -- shop labour multiplier
    labourMin = 0.5, labourMax = 2.0,
    defaultCommission = 30,          -- % of an order the mechanic earns (paid from the shop account on completion)
    commissionMax = 60,
    buyLimitPerDay = 60,             -- parts one mechanic may buy per day at the counter (stops one person draining the shop account)
    buyMaxPerTrip = 10,
}

------------------------------------------------------------
-- Mechanic levels
------------------------------------------------------------
Config.Levels = {
    { level = 1, xp = 0,     title = 'Apprentice' },
    { level = 2, xp = 300,   title = 'Technician' },
    { level = 3, xp = 900,   title = 'Journeyman' },
    { level = 4, xp = 2000,  title = 'Specialist' },
    { level = 5, xp = 3800,  title = 'Senior Tech' },
    { level = 6, xp = 6500,  title = 'Master Tech' },
    { level = 7, xp = 10500, title = 'Tuner' },
    { level = 8, xp = 16000, title = 'Legend' },
}
Config.XP = { perOrderDollar = 0.012, perRepairLine = 12, perTuneLine = 25, craft = 10, minPerOrder = 15 }

------------------------------------------------------------
-- Crafting at the parts counter (cheaper than buying, slower, gives XP)
------------------------------------------------------------
Config.Materials = {
    metalscrap = { label = 'Metal scrap', price = 15 },
    steel =      { label = 'Steel',       price = 25 },
    plastic =    { label = 'Plastic',     price = 12 },
    rubber =     { label = 'Rubber',      price = 18 },
    copper =     { label = 'Copper',      price = 22 },
}
Config.Craft = {
    part_engine =       { seconds = 25, level = 3, needs = { metalscrap = 5, steel = 3, plastic = 2 } },
    part_transmission = { seconds = 22, level = 3, needs = { metalscrap = 4, steel = 2, plastic = 1 } },
    part_brakes =       { seconds = 15, level = 1, needs = { metalscrap = 3, rubber = 2 } },
    part_suspension =   { seconds = 18, level = 2, needs = { metalscrap = 3, rubber = 2, steel = 1 } },
    part_tires =        { seconds = 14, level = 1, needs = { rubber = 4, metalscrap = 1 } },
    part_radiator =     { seconds = 12, level = 1, needs = { metalscrap = 2, rubber = 1 } },
    part_electrical =   { seconds = 14, level = 2, needs = { copper = 3, plastic = 2 } },
    part_body =         { seconds = 15, level = 1, needs = { metalscrap = 4, plastic = 2 } },
}

------------------------------------------------------------
-- Roadside (field) work: needs the toolbox, any mechanic on duty, never tuning or cosmetics
------------------------------------------------------------
Config.Field = { maxRestore = 70, priceMultiplier = 1.4, repairSeconds = 9 }

-- Limp-home kits anyone can use (not saved to the condition, just gets the car moving)
Config.Kits = {
    repairkit = { engine = 450.0, body = 450.0, seconds = 12 },
    advancedrepairkit = { engine = 650.0, body = 650.0, seconds = 10 },
    tirerepairkit = { seconds = 8 },
}

------------------------------------------------------------
-- Work animation / timing
------------------------------------------------------------
Config.Work = { secondsPerLine = 7, fixedDeformation = true }

------------------------------------------------------------
-- Rate limits (server, per player)
------------------------------------------------------------
Config.RateLimit = { general = { window = 10, max = 40 }, write = { window = 10, max = 10 } }
Config.AuditRetentionDays = 120
