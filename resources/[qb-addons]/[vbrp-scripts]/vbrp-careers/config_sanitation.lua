-- ============================================================================
--  vbrp-careers  -  SANITATION (job: garbage)
--  EVERY coordinate below is from memory of the GTA V map and UNVERIFIED until someone visits it in game.
--  Stop checks are 2D (x,y) with a generous vertical tolerance, so z only needs to be roughly right.
--  A stop nobody can reach can be skipped with /skipstop (limited per route).
-- ============================================================================
Config.Sanitation = {
    career     = 'sanitation',
    label      = 'Sanitation',
    job        = 'garbage',
    hourlyCap  = 2000,          -- max cash per citizen per rolling hour from this career (before nothing else; applied after pay multiplier)

    -- Clock-in desk and the area a player must stand in to start a route (server checks the radius)
    desk = {
        coords = vector3(-321.7, -1545.9, 31.0),   -- VERIFY: Davis sanitation yard office (common garbage-job depot)
        radius = 3.0,
        blip   = { sprite = 318, colour = 25, label = 'Sanitation Depot' },
    },
    depotRadius = 30.0,

    -- Free-bay list for the job truck (first unoccupied one is used)
    spawnPoints = {
        vector4(-328.5, -1536.1, 27.55, 270.0),    -- VERIFY: bays beside the Davis yard
        vector4(-328.5, -1530.1, 27.55, 270.0),    -- VERIFY
        vector4(-328.5, -1524.1, 27.55, 270.0),    -- VERIFY
    },
    platePrefix = 'SAN',

    -- Trucks: best model the player's level allows is issued. capacity = load units.
    vehicles = {
        { model = 'trash',  label = 'Trashmaster', capacity = 80,  minLevel = 1 },
        { model = 'trash2', label = 'Trashmaster', capacity = 100, minLevel = 3 },
    },

    -- Processing yards (unload) - the truck must be within `truckRadius` of the point, the player on foot inside `radius`
    yards = {
        { key = 'davis',   label = 'Davis sanitation yard',  x = -321.7, y = -1545.9, z = 31.0, radius = 14.0 },   -- VERIFY (same area as the depot)
        { key = 'cypress', label = 'Cypress Flats processing yard', x = -428.1, y = -1728.1, z = 19.0, radius = 14.0 }, -- VERIFY: Rogers Salvage & Scrap front
    },
    returnYard   = 'davis',     -- where the truck is handed back to end the route
    unloadTruckRadius = 45.0,   -- the truck must be this close to the yard point
    unloadDuration = 8000,
    returnDuration = 4000,
    fullHeadroom = 4,           -- unload is queued once the truck has this little space left

    -- Stop kinds. load = truck units, pay = base cash (before route and level multipliers), xp = XP on completion
    kinds = {
        curbside   = { label = 'Empty curbside bins',        icon = 'fas fa-trash',      duration = 6000,  load = 6,  pay = 20, xp = 5,  anim = 'pickup', progress = 'Emptying bins...',            truckRadius = 35.0, radius = 4.5 },
        commercial = { label = 'Empty commercial dumpster',  icon = 'fas fa-dumpster',   duration = 11000, load = 14, pay = 38, xp = 9,  anim = 'throw',  progress = 'Emptying dumpster...',        truckRadius = 35.0, radius = 4.5 },
        bulky      = { label = 'Load bulky pickup',          icon = 'fas fa-couch',      duration = 9000,  load = 12, pay = 32, xp = 8,  anim = 'pickup', progress = 'Loading bulky items...',      truckRadius = 35.0, radius = 4.5 },
        recycling  = { label = 'Collect recycling',          icon = 'fas fa-recycle',    duration = 7000,  load = 8,  pay = 25, xp = 6,  anim = 'pickup', progress = 'Collecting recycling...',    truckRadius = 35.0, radius = 4.5,
                       materialChance = 30,
                       materials = { { item = 'plastic', min = 1, max = 3 }, { item = 'glass', min = 1, max = 2 },
                                     { item = 'aluminum', min = 1, max = 2 }, { item = 'cardboard', min = 1, max = 3 } } },
        -- optional side tasks (not part of the route sequence)
        litter     = { label = 'Clear litter (bonus)',       icon = 'fas fa-broom',      duration = 5000,  load = 3,  pay = 35, xp = 4,  anim = 'pickup', progress = 'Clearing litter...',         truckRadius = 60.0, radius = 4.0, optional = true },
        hazmat     = { label = 'Collect hazmat bag (bonus)', icon = 'fas fa-biohazard',  duration = 9000,  load = 2,  pay = 100, xp = 14, anim = 'pickup', progress = 'Sealing hazmat bag...',      truckRadius = 60.0, radius = 4.0, optional = true, minLevel = 3 },
    },
    maxMaterialsPerRoute = 6,
    sideTaskOffset = { 12.0, 22.0 },   -- metres from a route stop at which litter/hazmat stops are placed

    -- District point pools { x, y, z } - all VERIFY
    districts = {
        davis = { label = 'Davis / Strawberry', points = {
            { 25.7, -1347.3, 29.5 },     -- 24/7 Strawberry
            { -48.5, -1757.5, 29.4 },    -- 24/7 Davis
            { -14.8, -1441.6, 31.1 },    -- Forum Drive
            { 104.2, -1941.5, 20.8 },    -- Grove Street
            { 60.0, -1735.0, 29.4 },     -- Davis Mega Mall frontage
            { 172.0, -1562.0, 29.3 },    -- Davis Ave gas station
            { -206.0, -1585.0, 33.8 },   -- Chamberlain Hills
            { 340.0, -1395.0, 32.5 },    -- Central Los Santos Medical Center
        } },
        downtown = { label = 'Downtown', points = {
            { 195.2, -933.8, 30.7 },     -- Legion Square
            { 298.0, -584.0, 43.3 },     -- Pillbox Hill medical
            { 428.0, -984.0, 30.7 },     -- Mission Row
            { -56.0, -1097.0, 26.4 },    -- Premium Deluxe Motorsport
            { -707.0, -914.0, 19.2 },    -- LTD Little Seoul
            { 230.0, 215.0, 106.3 },     -- Pacific Standard (Vinewood)
            { -250.0, -2030.0, 29.9 },   -- Maze Bank Arena
        } },
        beach = { label = 'Vespucci / Del Perro', points = {
            { -1850.0, -1230.0, 13.0 },  -- Del Perro pier
            { -1108.0, -845.0, 19.3 },   -- Vespucci PD
            { -1195.0, -1577.0, 4.6 },   -- Muscle Beach
            { -1222.9, -907.2, 12.3 },   -- Rob's Liquor Vespucci
            { -1487.6, -379.5, 40.2 },   -- Rob's Liquor Del Perro
            { -1388.0, -586.0, 30.2 },   -- Bahama Mamas
        } },
        eastside = { label = 'Mirror Park / East Vinewood', points = {
            { 1163.4, -323.8, 69.2 },    -- 24/7 Mirror Park
            { 1135.8, -982.3, 46.4 },    -- Rob's Liquor El Rancho
            { 373.9, 326.9, 103.6 },     -- 24/7 Clinton Ave
            { 1208.0, -1402.0, 35.2 },   -- La Mesa gas station
            { 1086.0, -776.0, 58.3 },    -- Mirror Park Blvd
        } },
        industrial = { label = 'Cypress Flats / La Mesa', points = {
            { -428.1, -1728.1, 19.0 },   -- Rogers Salvage & Scrap
            { 1208.0, -1402.0, 35.2 },   -- La Mesa gas station
            { 810.0, -2157.0, 29.6 },    -- Ammu-Nation Cypress Flats
            { 829.0, -2105.0, 29.3 },    -- Cypress Flats
            { 500.0, -1313.0, 29.3 },    -- La Mesa auto shops
        } },
    },

    -- Route templates. districts/kinds are weights. stops = { min, max }. pay = route multiplier. risk: low | medium | high
    routes = {
        { key = 'residential', label = 'Residential loop',      minLevel = 1, weight = 40, pay = 1.00, risk = 'low',
          stops = { 8, 10 }, districts = { davis = 70, eastside = 30 },
          kinds = { curbside = 55, recycling = 20, bulky = 15, commercial = 10 }, litterChance = 0.5, hazmatChance = 0.0 },
        { key = 'beach',       label = 'Beachfront recycling',  minLevel = 1, weight = 25, pay = 1.10, risk = 'low',
          stops = { 8, 10 }, districts = { beach = 70, downtown = 30 },
          kinds = { recycling = 40, curbside = 35, commercial = 15, bulky = 10 }, litterChance = 0.6, hazmatChance = 0.0 },
        { key = 'downtown',    label = 'Downtown commercial',   minLevel = 2, weight = 25, pay = 1.15, risk = 'medium',
          stops = { 8, 10 }, districts = { downtown = 70, davis = 30 },
          kinds = { commercial = 45, curbside = 30, recycling = 15, bulky = 10 }, litterChance = 0.4, hazmatChance = 0.15 },
        { key = 'eastside',    label = 'East side bulky run',   minLevel = 2, weight = 20, pay = 1.15, risk = 'medium',
          stops = { 8, 10 }, districts = { eastside = 60, downtown = 25, davis = 15 },
          kinds = { bulky = 30, curbside = 40, recycling = 15, commercial = 15 }, litterChance = 0.4, hazmatChance = 0.1 },
        { key = 'industrial',  label = 'Industrial hazard run', minLevel = 3, weight = 20, pay = 1.40, risk = 'high',
          stops = { 6, 8 }, districts = { industrial = 70, davis = 30 },
          kinds = { commercial = 40, bulky = 30, recycling = 15, curbside = 15 }, litterChance = 0.3, hazmatChance = 0.7 },
    },
    risk = {
        low    = { timeMult = 1.15, feeMult = 1.0 },
        medium = { timeMult = 1.00, feeMult = 1.3 },
        high   = { timeMult = 0.90, feeMult = 1.6 },
    },

    -- Timer: soft deadline = (base + perStop * stops + perUnload * expected unloads) * risk.timeMult. Hard limit = soft * hardMult.
    timer = { baseSeconds = 300, perStopSeconds = 100, perUnloadSeconds = 120, hardMult = 1.5 },
    lateUnloadFactor = 0.85,       -- loads unloaded after the soft deadline pay this share

    bonuses = {                    -- shares of the route's base pay (all paid at hand-in)
        fullRoute   = 0.10,        -- no stop skipped
        speed       = 0.12,        -- finished within speedWithin of the soft deadline
        speedWithin = 0.80,
        lowDamage   = 0.08,        -- body health lost <= lowDamageMax
        lowDamageMax = 120,
        streakPer   = 0.03,        -- per consecutive completed route (this server session) ...
        streakMax   = 5,           -- ... up to this many
    },
    damage = { heavyAbove = 350, maxFeeShare = 0.25 },   -- fee = base * min(maxFeeShare, (lost - heavyAbove) / 1000) * risk.feeMult

    xp = { routeComplete = 20, fullRoute = 10, skip = -3, fail = -20 },
    failFine = 120,                -- taken (bank, else cash) when a route FAILS after work was done (not on /endshift)

    levels = Config.BuildLevels({
        { title = 'Trainee',      payMult = 1.00, grade = 0 },
        { title = 'Collector',    payMult = 1.08, grade = 0 },
        { title = 'Route Driver', payMult = 1.18, grade = 1 },
        { title = 'Crew Leader',  payMult = 1.30, grade = 2 },
        { title = 'Supervisor',   payMult = 1.45, grade = 3 },
    }, 200, 1.8),
}
