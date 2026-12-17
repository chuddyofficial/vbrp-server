-- ============================================================================
--  vbrp-careers  -  COURIER & FREIGHT (job: trucker)
--  EVERY coordinate below is from memory of the GTA V map and UNVERIFIED until someone visits it in game.
--  Position checks are 2D (x,y) with a generous vertical tolerance; /skipstop frees a player from an unreachable drop.
-- ============================================================================
Config.Courier = {
    career    = 'courier',
    label     = 'Courier & Freight',
    job       = 'trucker',
    hourlyCap = 2400,           -- max cash per citizen per rolling hour from this career (after the pay multiplier)

    desk = {
        coords = vector3(153.7, -3211.9, 5.9),     -- VERIFY: freight depot, Elysian Island docks (common trucker-job depot)
        radius = 3.0,
        blip   = { sprite = 477, colour = 28, label = 'Courier & Freight Depot' },
    },
    depotRadius = 30.0,
    spawnPoints = {
        vector4(141.2, -3204.1, 5.86, 288.5),      -- VERIFY: bays beside the depot
        vector4(141.2, -3198.0, 5.86, 288.5),      -- VERIFY
        vector4(141.2, -3192.0, 5.86, 288.5),      -- VERIFY
    },
    platePrefix = 'DLV',

    loadBaseMs = 2500, loadPerDropMs = 1200, loadMaxMs = 12000,   -- loading the van at the depot
    returnDuration = 4000,
    depotVanRadius = 40.0,      -- the van must be this close to the depot to load / hand in

    offers = { count = 3, ttlSeconds = 120 },

    -- Parcel types. pay/xp per drop. minLevel = level that unlocks the type.
    parcels = {
        standard = { label = 'Standard parcel',  pay = 22, xp = 6,  handoverMs = 4000, minLevel = 1, icon = 'fas fa-box' },
        fragile  = { label = 'Fragile parcel',   pay = 30, xp = 8,  handoverMs = 5500, minLevel = 1, icon = 'fas fa-wine-glass',
                     tolerance = 60, breakAt = 180, breakMaxPenalty = 0.8, destroyedAt = 320 },   -- body points lost since loading
        express  = { label = 'Express parcel',   pay = 36, xp = 10, handoverMs = 4000, minLevel = 2, icon = 'fas fa-bolt',
                     windowBase = 60, windowPerMetre = 1 / 8, early = 0.7, earlyMult = 1.4, onTimeMult = 1.2, lateMult = 0.6, hardMult = 1.5 },
        cold     = { label = 'Cold chain parcel', pay = 40, xp = 11, handoverMs = 5000, minLevel = 3, icon = 'fas fa-snowflake',
                     windowBase = 240, windowPerMetre = 1 / 8, onTimeMult = 1.5, lateMult = 0.6, hardMult = 1.4 },   -- window runs from loading
        freight  = { label = 'Freight pallets',  pay = 29, xp = 9,  handoverMs = 6500, minLevel = 3, icon = 'fas fa-pallet', internal = true },
    },
    maxExpressPerRoute = 2,
    maxColdPerRoute = 1,

    vehicles = {
        speedo    = { model = 'speedo',    label = 'Speedo',    minLevel = 1 },
        boxville2 = { model = 'boxville2', label = 'Boxville',  minLevel = 2 },
        mule      = { model = 'mule',      label = 'Mule',      minLevel = 3 },
    },

    -- Drop pools { x, y, z } - all VERIFY
    districts = {
        city = { label = 'Downtown / Vinewood', points = {
            { 195.2, -933.8, 30.7 },     -- Legion Square
            { 298.0, -584.0, 43.3 },     -- Pillbox Hill medical
            { 428.0, -984.0, 30.7 },     -- Mission Row
            { -813.0, 179.0, 72.2 },     -- Rockford Hills mansion
            { 7.9, 548.2, 176.0 },       -- Vinewood Hills house
            { 230.0, 215.0, 106.3 },     -- Pacific Standard
            { 373.9, 326.9, 103.6 },     -- 24/7 Clinton Ave
        } },
        south = { label = 'Strawberry / Davis', points = {
            { -14.8, -1441.6, 31.1 },    -- Forum Drive
            { 104.2, -1941.5, 20.8 },    -- Grove Street
            { 25.7, -1347.3, 29.5 },     -- 24/7 Strawberry
            { -48.5, -1757.5, 29.4 },    -- 24/7 Davis
            { 340.0, -1395.0, 32.5 },    -- Central LS Medical
            { -1037.0, -2737.0, 20.2 },  -- LSIA terminal
        } },
        beach = { label = 'Vespucci / Del Perro', points = {
            { -1850.0, -1230.0, 13.0 },  -- Del Perro pier
            { -1108.0, -845.0, 19.3 },   -- Vespucci PD
            { -1195.0, -1577.0, 4.6 },   -- Muscle Beach
            { -1222.9, -907.2, 12.3 },   -- Rob's Liquor Vespucci
            { -1487.6, -379.5, 40.2 },   -- Rob's Liquor Del Perro
            { -1388.0, -586.0, 30.2 },   -- Bahama Mamas
        } },
        east = { label = 'Mirror Park / El Rancho', points = {
            { 1163.4, -323.8, 69.2 },    -- 24/7 Mirror Park
            { 1135.8, -982.3, 46.4 },    -- Rob's Liquor El Rancho
            { 1208.0, -1402.0, 35.2 },   -- La Mesa gas station
            { 1086.0, -776.0, 58.3 },    -- Mirror Park Blvd
        } },
    },

    -- Route templates. weights pick drop districts / parcel types. drops = { min, max }. pay = route multiplier.
    routes = {
        { key = 'local',   label = 'Local courier round',  vehicle = 'speedo',    minLevel = 1, pay = 1.00, drops = { 3, 4 },
          districts = { south = 40, city = 40, beach = 20 },
          parcels = { standard = 60, fragile = 25, express = 15, cold = 0 } },
        { key = 'multi',   label = 'Multi-drop route',     vehicle = 'boxville2', minLevel = 2, pay = 1.10, drops = { 5, 6 },
          districts = { south = 30, city = 30, beach = 20, east = 20 },
          parcels = { standard = 50, fragile = 25, express = 20, cold = 5 } },
        { key = 'freight', label = 'Freight pallet run',   vehicle = 'mule',      minLevel = 3, pay = 1.30, drops = { 4, 5 },
          districts = { south = 30, city = 30, beach = 20, east = 20 }, allFreight = true,
          parcels = { standard = 0, fragile = 0, express = 0, cold = 0 } },
        { key = 'longhaul', label = 'Long-haul freight',   vehicle = 'mule',      minLevel = 4, pay = 1.00, longHaul = true },
    },

    -- Long-haul: depot -> far depot -> back. base pay per leg (before level multiplier)
    longHaul = {
        far = { label = 'Sandy Shores freight yard', x = 1853.0, y = 3686.0, z = 34.3, radius = 14.0 },  -- VERIFY: placeholder in front of the Sandy Shores sheriff station, replace with a real yard
        leg1Pay = 250, leg2Pay = 210, leg1Xp = 25, leg2Xp = 25,
        loadMs = 6000, unloadMs = 7000, truckRadius = 40.0,
        softSeconds = 1800, hardMult = 1.4,
    },

    -- Timers for ordinary routes: soft = (base + perStop * drops) * timeMult; hard = soft * hardMult
    timer = { baseSeconds = 240, perStopSeconds = 150, hardMult = 1.5 },
    dropTruckRadius = 30.0,

    bonuses = {
        perfect = 0.10,          -- no skipped / failed / broken delivery
        speed = 0.10, speedWithin = 0.80,
        lowDamage = 0.06, lowDamageMax = 100,
        streakPer = 0.03, streakMax = 5,
    },
    damage = { heavyAbove = 300, maxFeeShare = 0.25 },
    xp = { routeComplete = 15, perfect = 10, longHaulComplete = 30, skip = -3, failedDelivery = -5, fail = -15 },
    failFine = 100,

    levels = Config.BuildLevels({
        { title = 'Rookie Driver',   payMult = 1.00, grade = 0 },
        { title = 'Courier',         payMult = 1.08, grade = 1 },
        { title = 'Freight Driver',  payMult = 1.18, grade = 2 },
        { title = 'Long-Haul Driver', payMult = 1.30, grade = 3 },
        { title = 'Fleet Lead',      payMult = 1.45, grade = 4 },
    }, 200, 1.8),
}
