-- ============================================================================
--  vbrp-trucking  -  configuration (shared: client + server; the SERVER is the only authority)
--  Coordinates are best estimates of real GTA V locations. Anything marked VERIFY is unconfirmed: stand on the
--  spot and use /vbrp-truckingpos (admins only) to read the real position, then correct it here.
-- ============================================================================
Config = {}

Config.Debug   = false
Config.Economy = 'vbrp-economy'
Config.Track   = 'trucking'
Config.PayoutSource = 'trucking_haul'      -- CheckPayoutCap source key (setting payout.hourly_cap.trucking_haul overrides)

-- ---------------------------------------------------------------------------
--  Job (existing qb-core job 'trucker', grades 0-4). Grade follows trucking level.
-- ---------------------------------------------------------------------------
Config.Job = {
    name = 'trucker',
    grades = { { 0, 0 }, { 5, 1 }, { 12, 2 }, { 22, 3 }, { 35, 4 } },   -- { minLevel, grade }
}

-- ---------------------------------------------------------------------------
--  Depot (Elysian Island / Port of Los Santos) - dispatcher, truck bay, return area
-- ---------------------------------------------------------------------------
Config.Depot = {
    dispatcher = {
        model = 's_m_m_trucker_01',
        coords = vec4(153.7, -3213.8, 5.9, 270.0),     -- VERIFY (Elysian Island truck yard)
        interactDistance = 2.5,
        blip = { sprite = 477, color = 47, scale = 0.85, name = 'Freight Depot' },
    },
    truckSpawn = vec4(141.0, -3204.0, 5.9, 270.0),     -- VERIFY the bay is open ground (truck faces +x, trailer behind it at -x)
    trailerGap = 11.5,                                 -- metres behind the cab the trailer is created
    returnRadius = 45.0,                               -- truck must be this close to the bay centre to be returned
    bayClearRadius = 9.0,                              -- a vehicle inside this radius blocks a new rental
}

-- ---------------------------------------------------------------------------
--  Company truck (server spawned, keys given to the renter) and its deposit
-- ---------------------------------------------------------------------------
Config.Truck = {
    model = 'phantom',
    deposit = 200,                                     -- cash, refunded on return minus damage / fuel fees
    cancelFeePct = 0.30,                               -- share of the deposit kept when a contract is cancelled at the depot
    damageFeeMax = 120,                                -- max fee for engine/body damage (scaled from health lost)
    fuel = {                                           -- company fuel card: refuel before returning or pay the difference
        startPct = 100.0,
        freeUsagePct = 15.0,                           -- fuel burned up to this much is free
        feePerPct = 1.0,                               -- cash per fuel % below (100 - free)
        maxFee = 60,
    },
}

-- ---------------------------------------------------------------------------
--  Cargo classes (level gated). Pay = (base + km * perKm) * level bonus, then penalties, clamped.
--  Trailer models are standard GTA V trailers; mark any that do not stream on your build -- VERIFY
-- ---------------------------------------------------------------------------
Config.Classes = {
    general   = { label = 'General freight',   icon = 'fas fa-box',          minLevel = 0,  trailer = 'trailers',     base = 55, perKm = 12, xp = 14, rep = 2, tier = 1 },
    produce   = { label = 'Produce and retail', icon = 'fas fa-apple-whole', minLevel = 6,  trailer = 'trailers2',    base = 65, perKm = 13, xp = 17, rep = 2, tier = 2 },  -- VERIFY model
    fuel      = { label = 'Fuel tanker',        icon = 'fas fa-gas-pump',    minLevel = 12, trailer = 'tanker',       base = 75, perKm = 15, xp = 22, rep = 3, tier = 3, fragile = true },
    timber    = { label = 'Timber',             icon = 'fas fa-tree',        minLevel = 18, trailer = 'trailerlogs',  base = 80, perKm = 16, xp = 26, rep = 3, tier = 4 },
    container = { label = 'Container freight',  icon = 'fas fa-container-storage', minLevel = 25, trailer = 'docktrailer', base = 90, perKm = 17, xp = 32, rep = 4, tier = 5 }, -- VERIFY model
    hazmat    = { label = 'Hazardous liquids',  icon = 'fas fa-biohazard',   minLevel = 35, trailer = 'tanker2',      base = 105, perKm = 19, xp = 40, rep = 5, tier = 6, fragile = true }, -- VERIFY model
}
Config.ClassOrder = { 'general', 'produce', 'fuel', 'timber', 'container', 'hazmat' }

Config.Pay = {
    levelBonusPerLevel = 0.005,    -- +0.5 percent per trucking level
    levelBonusMax = 0.20,
    minPay = 40,
    maxPay = 300,                  -- hard cap of one haul after every bonus
    -- cargo damage penalty: damage = 1 - bodyHealth/1000 (worst value seen); pay lost = damage * damageFactor (capped)
    damageFactor = 0.9,
    damageFactorFragile = 1.4,
    damagePenaltyMax = 0.60,
    -- time: budget = routeDist / avgSpeed + slack; running late costs up to lateMaxPct of the pay
    avgSpeed = 13.0,               -- m/s used for the delivery window
    slackSec = 150,
    lateMaxPct = 0.25,
    -- small clean-delivery bonus when the cargo is almost undamaged and on time
    cleanBonusPct = 0.05,
}

-- ---------------------------------------------------------------------------
--  Destinations (real GTA V locations; truck + trailer must stop inside `radius`)
-- ---------------------------------------------------------------------------
Config.MinRouteDist = 1800.0       -- destinations closer than this to the depot are not offered
Config.Destinations = {
    { id = 'cypress',     label = 'Cypress Flats Foundry Yard',   coords = vec3(1099.0, -2003.5, 31.0),  radius = 35.0 },  -- VERIFY (same spot as the mining depot)
    { id = 'lsia_cargo',  label = 'LSIA Cargo Apron',             coords = vec3(-1270.0, -3380.0, 13.9), radius = 40.0 },  -- VERIFY
    { id = 'chumash',     label = 'Great Ocean Highway Services', coords = vec3(-2097.0, -320.0, 13.1),  radius = 35.0 },  -- VERIFY
    { id = 'sandy',       label = 'Sandy Shores Airfield',        coords = vec3(1736.0, 3292.0, 41.2),   radius = 40.0 },  -- VERIFY
    { id = 'alamo_lab',   label = 'Alamo Sea Industrial Unit',    coords = vec3(1391.0, 3605.0, 34.9),   radius = 30.0 },  -- VERIFY
    { id = 'grapeseed',   label = 'Grapeseed Fuel Stop',          coords = vec3(1698.0, 4923.0, 42.1),   radius = 30.0 },  -- VERIFY
    { id = 'oneil',       label = 'Grapeseed Farm Yard',          coords = vec3(2440.0, 4970.0, 45.8),   radius = 35.0 },  -- VERIFY
    { id = 'harmony',     label = 'Route 68 Harmony Stop',        coords = vec3(2540.0, 2615.0, 37.9),   radius = 35.0 },  -- VERIFY
    { id = 'quartz',      label = 'Davis Quartz Quarry',          coords = vec3(2954.0, 2788.0, 41.0),   radius = 35.0 },  -- VERIFY (mining quarry centre)
    { id = 'power',       label = 'Palmer-Taylor Power Station',  coords = vec3(2706.0, 1568.0, 24.5),   radius = 40.0 },  -- VERIFY
    { id = 'tongva',      label = 'Tongva Valley Estate',         coords = vec3(-1887.0, 2061.0, 141.0), radius = 35.0 },  -- VERIFY
    { id = 'paleto',      label = 'Paleto Bay Fuel Stop',         coords = vec3(-94.0, 6419.0, 31.5),    radius = 30.0 },  -- VERIFY
}

-- ---------------------------------------------------------------------------
--  Contract board
-- ---------------------------------------------------------------------------
Config.Board = {
    offers = 4,                    -- contracts per board refresh
    ttlSec = 600,                  -- an offered contract expires
    maxSec = 3600,                 -- a taken contract expires (truck + trailer removed, deposit lost)
}

-- ---------------------------------------------------------------------------
--  Anti exploit (server side)
-- ---------------------------------------------------------------------------
Config.Anti = {
    minElapsedFactor = 0.82,       -- unload "finished" must arrive after at least duration * this on the SERVER clock
    nonceTtlExtraSec = 20,
    startGapMs = 900,
    rateWindowSec = 20,
    rateMax = 10,
    maxSpeed = 62.0,               -- m/s; faster trailer movement between two samples counts as a teleport
    topSpeedForMinTime = 42.0,     -- m/s; fastest believable average, sets the minimum haul time
    minTravelFrac = 0.70,          -- server-measured trailer path must be at least this share of the straight route
    maxTeleports = 1,              -- more than this many teleport samples voids the payout
    sampleSec = 3,                 -- server samples the trailer position this often
    maxPlayerFromTrailer = 150.0,  -- renter further than this (m) from the trailer for too long cancels the contract
    farGraceSamples = 40,          -- samples (sampleSec each) the renter may stay far away before the contract is cancelled
    unloadReach = 22.0,            -- renter must be this close to the trailer to sign off
    interactReach = 4.5,           -- dispatcher interaction distance (+3 server slack)
}

Config.UnloadMs = 7000

-- ---------------------------------------------------------------------------
--  Milestones: small Beach Coin bonus for the Nth completed haul (stat trucking_hauls)
-- ---------------------------------------------------------------------------
Config.Milestones = { [10] = 5, [50] = 15, [100] = 30, [250] = 60 }

Config.Text = {
    invFull = 'You cannot carry the manifest.',
}
