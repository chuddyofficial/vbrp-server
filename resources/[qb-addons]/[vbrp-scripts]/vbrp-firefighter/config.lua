Config = {}

Config.FireJob = 'lsfd'
Config.ResponderJobs = { lsfd = true, ems = true }       -- who can carry rescue victims
Config.DispatchJobs = { 'lsfd', 'ems' }

-- Anti grief / pacing
Config.MaxActive = 3                 -- concurrent incidents (all sources)
Config.CivCooldown = 90              -- seconds between civilian-caused (export) fires
Config.StaffCooldown = 5
Config.AutoMin, Config.AutoMax = 15 * 60, 25 * 60   -- random city incident interval (s)
Config.AutoNeedOnDuty = 1            -- on-duty LSFD required for auto incidents
Config.MinDuration = 15              -- s before an incident may be reported cleared
Config.Expire = 25 * 60              -- s before an incident self-cleans
Config.ClaimRange = 120.0            -- a client this close ignites a pending incident

-- Fire shape per size (1 small, 2 medium, 3 large)
Config.FireCount = { 6, 11, 18 }
Config.FireRadius = { 5.0, 9.0, 14.0 }
Config.AutoSizeWeights = { 55, 35, 10 }   -- % chance size 1/2/3
Config.RescueChance = { 0.0, 0.5, 1.0 }   -- by size

-- Pay (bank). Pool split by contribution among on-duty LSFD within range.
Config.Payout = { 500, 1100, 1900 }
Config.DeptRevenue = { 300, 700, 1200 }   -- credited to lsfd society ledger (if qb-management present)
Config.MinPay, Config.MaxPerPlayer = 50, 1500
Config.MaxPerHour = 5000                  -- per player
Config.MinCreditToPay = 3                 -- total extinguish credit needed for pay
Config.RescueBonus = 450

-- Areas where fires may never start
Config.NoFire = {
    { vec3(299.0, -584.0, 43.3), 90.0 },     -- Pillbox
    { vec3(441.0, -981.0, 30.7), 70.0 },     -- Mission Row PD
    { vec3(-1108.0, -845.0, 19.3), 60.0 },   -- Vespucci PD
    { vec3(1839.0, 3672.0, 34.0), 70.0 },    -- Sandy medical / SO
    { vec3(-247.0, 6331.0, 32.4), 70.0 },    -- Paleto medical
    { vec3(-441.0, 6012.0, 31.7), 50.0 },    -- Paleto SO
    { vec3(199.0, -1643.0, 29.8), 60.0 },    -- Davis fire station
    { vec3(-540.0, -214.0, 37.6), 50.0 },    -- City hall
}

-- Random city incident spots (z is re-grounded client side)
Config.Spots = {
    { vec3(200.0, -935.0, 30.7), 'Legion Square' },
    { vec3(-1620.0, -1000.0, 13.0), 'Del Perro' },
    { vec3(1066.0, -723.0, 57.8), 'Mirror Park' },
    { vec3(-620.0, -230.0, 38.0), 'Rockford Hills' },
    { vec3(100.0, -1950.0, 20.8), 'Davis' },
    { vec3(1963.0, 3745.0, 32.3), 'Sandy Shores' },
    { vec3(-130.0, 6405.0, 31.4), 'Paleto Bay' },
    { vec3(-1189.0, -1519.0, 4.4), 'Vespucci Beach' },
    { vec3(380.0, -1880.0, 25.9), 'Rancho' },
    { vec3(-47.0, -1757.0, 29.4), 'Strawberry' },
}

-- Rescue victims are handed over here (Pillbox ambulance bay)
Config.DropZone = vec3(298.5, -584.5, 43.26)
Config.DropRadius = 12.0

-- Fire station (Davis) services. Coordinates are best guesses: verify in game.
Config.Station = {
    menu = vec3(204.0, -1649.0, 29.8),               -- target sphere: truck / gear
    truckSlots = {
        vec4(191.5, -1654.0, 29.8, 320.0),
        vec4(194.5, -1658.5, 29.8, 320.0),
        vec4(188.0, -1649.5, 29.8, 320.0),
    },
    truckModel = 'firetruk',
    useRange = 6.0,
    gearCooldown = 120,
}
