Config = {}

-- Reuses the existing 'taxi' job from qb-core jobs.lua (grades: 0 Recruit, 1 Driver, 2 Event Driver, 3 Sales, 4 Manager).
Config.Job = 'taxi'
Config.DriverGrade = 0        -- minimum grade to work (meter, calls, NPC fares)
Config.DispatcherGrade = 3    -- grade that gets the dispatcher view (boss always can)

-- Depot (same area as the Downtown Cab Co.)
Config.Depot = {
    label = 'Downtown Cab Co.',
    coords = vec3(909.5, -177.35, 74.22),   -- ox_target zone + blip
    radius = 3.0,
    returnRadius = 40.0,                    -- how close a player and cab must be to take / return a cab
    blip = { sprite = 56, colour = 5, scale = 0.8 },
    spawns = {
        vec4(899.0837, -180.4414, 73.4115, 238.7553),
        vec4(897.1274, -183.3882, 73.3531, 238.4949),
        vec4(903.4929, -191.7166, 73.3883, 60.5255),
        vec4(904.9221, -188.7516, 73.4204, 60.5921),
        vec4(906.9083, -186.0502, 73.6249, 58.2671),
        vec4(908.7374, -183.2168, 73.7542, 57.1579),
    },
}

-- Cabs by minimum grade (server validates)
Config.Vehicles = {
    { model = 'taxi',      label = 'Standard Cab',  grade = 0 },
    { model = 'dynasty',   label = 'Classic Cab',   grade = 1 },
    { model = 'schafter2', label = 'Executive Cab', grade = 2 },
    { model = 'stretch',   label = 'Limousine',     grade = 3 },
}
Config.PlatePrefix = 'TAXI'

-- Fare meter (all numbers are applied on the SERVER)
Config.Meter = {
    BaseFare    = 4.0,    -- flag-fall
    RatePerKm   = 6.0,    -- per km driven
    RatePerMin  = 0.6,    -- per minute while moving
    RateWait    = 1.2,    -- per minute while standing still
    NightPercent = 25,    -- surcharge on the subtotal at night
    NightFrom   = 22,     -- real server clock hour (0-23)
    NightTo     = 6,
    MaxFare     = 900,    -- hard cap per trip
    MinFare     = 4,
    MaxSpeed    = 75.0,   -- m/s; position jumps faster than this are ignored (teleport protection)
    MovingSpeed = 1.0,    -- m/s above which the cab counts as moving
    TickMs      = 1000,
    LeaveGrace  = 12,     -- seconds the driver / passenger may be out of the cab before the trip ends
    MaxTripMinutes = 90,
}

-- Player fares
Config.Pay = {
    TipOptions  = { 0, 5, 10, 20 },   -- percent
    MaxTip      = 300,
    PromptSeconds = 60,               -- passenger must answer within this (otherwise charged without tip/rating)
    -- rating / XP / bonus only count for real rides
    MinRatedDistance = 400.0,         -- metres
    MinRatedSeconds  = 45,
    PairCooldown = 900,               -- seconds before the same passenger/driver pair counts for bonus + XP again
    Bonus = {                         -- paid by the company on top of the fare, by the driver's average rating
        { minAvg = 4.8, percent = 12 },
        { minAvg = 4.5, percent = 8 },
        { minAvg = 4.0, percent = 4 },
    },
    MaxBonus = 60,
    MinRatingsForBonus = 5,
}

-- Calls (/taxi)
Config.Calls = {
    Cooldown = 45,        -- seconds between two /taxi of one player
    Expire = 600,         -- seconds before an unanswered call disappears
    EtaSpeed = 14.0,      -- m/s used to estimate the arrival time
}

-- NPC fares (used when no player calls)
Config.Npc = {
    Cooldown = 40,          -- seconds after an NPC ride before the next
    HourlyCap = 4000,       -- max NPC money per citizen per rolling hour (0 = off)
    PayMult = 0.9,          -- multiplier on the metered fare
    MinPay = 40,
    MaxPay = 450,
    PickupRadius = 16.0,
    DropRadius = 16.0,
    MinRideDistance = 600.0,   -- destination at least this far from the pickup (straight line)
    MaxRideDistance = 6000.0,
    MinTravelShare = 0.6,      -- cab must have driven at least this share of the straight distance
    MinSeconds = 25,
    MaxPlausibleSpeed = 60.0,  -- m/s, for the minimum ride time
    AssignTimeoutMinutes = 12, -- pickup must be reached within this
    MaxRideMinutes = 25,
    TipChance = 25, TipMin = 5, TipMax = 25,
    Models = { 'a_m_y_business_01', 'a_f_y_business_02', 'a_m_m_tourist_01', 'a_f_y_tourist_01', 'a_m_y_hipster_01', 'a_f_y_hipster_01', 'a_m_m_skater_01', 'a_f_m_downtown_01' },
    Pickups = {
        vec4(257.61, -380.57, 44.71, 340.5), vec4(-48.58, -790.12, 44.22, 340.5), vec4(240.06, -862.77, 29.73, 341.5),
        vec4(826.0, -1885.26, 29.32, 81.5), vec4(350.84, -1974.13, 24.52, 318.5), vec4(-229.11, -2043.16, 27.75, 233.5),
        vec4(-1053.23, -2716.2, 13.75, 329.5), vec4(-774.04, -1277.25, 5.15, 171.5), vec4(-1184.3, -1304.16, 5.24, 293.5),
        vec4(-1321.28, -833.8, 16.95, 140.5), vec4(-1613.99, -1015.82, 13.12, 342.5), vec4(-1392.74, -584.91, 30.24, 32.5),
        vec4(-515.19, -260.29, 35.53, 201.5), vec4(-760.84, -34.35, 37.83, 208.5), vec4(-1284.06, 297.52, 64.93, 148.5),
        vec4(-808.29, 828.88, 202.89, 200.5),
    },
    Dropoffs = {
        vec4(-1074.39, -266.64, 37.75, 117.5), vec4(-1412.07, -591.75, 30.38, 298.5), vec4(-679.9, -845.01, 23.98, 269.5),
        vec4(-158.05, -1565.3, 35.06, 139.5), vec4(442.09, -1684.33, 29.25, 320.5), vec4(1120.73, -957.31, 47.43, 289.5),
        vec4(1238.85, -377.73, 69.03, 70.5), vec4(922.24, -2224.03, 30.39, 354.5), vec4(-1604.09, -401.66, 42.35, 321.5),
        vec4(-586.48, -255.96, 35.91, 210.5), vec4(23.66, -60.23, 63.62, 341.5), vec4(550.3, 172.55, 100.11, 339.5),
        vec4(-1048.55, -2540.58, 13.69, 148.5), vec4(-9.55, -544.0, 38.63, 87.5), vec4(-7.86, -258.22, 46.9, 68.5),
        vec4(220.64, -1010.81, 29.22, 160.5), vec4(1920.93, 3703.85, 32.63, 120.5), vec4(-3232.7, 1013.16, 12.09, 177.5),
    },
}

-- XP (stored in DB, shown to the driver)
Config.Xp = {
    PerRide = 10, PerKm = 2, MaxPerRide = 40,
    Levels = {
        { xp = 0,    title = 'Rookie' },
        { xp = 300,  title = 'Driver' },
        { xp = 1000, title = 'Senior Driver' },
        { xp = 2500, title = 'Chauffeur' },
    },
}
