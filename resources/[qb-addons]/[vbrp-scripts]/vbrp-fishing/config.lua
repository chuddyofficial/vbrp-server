-- ============================================================================
--  vbrp-fishing  -  configuration (shared: client + server; the SERVER is the only authority)
--  Coordinates are best estimates of real GTA V locations. Stand on the spot and use /vbrp-fishingpos (admins)
--  to read the real position, then correct it here. Everything marked VERIFY is unconfirmed.
-- ============================================================================
Config = {}

Config.Debug = false
Config.Economy = 'vbrp-economy'
Config.Track = 'fishing'
Config.Job = {
    name = 'fisher',
    -- fishing level -> job grade (grades 0-4 exist in qb-core jobs.lua: Deckhand, Angler, Net Hand, First Mate, Skipper)
    grades = { { 0, 0 }, { 5, 1 }, { 12, 2 }, { 22, 3 }, { 35, 4 } },
    -- Harbourmaster (sign-on, gear shop, boat rental). Marina at Puerto Del Sol.
    master = {
        model = 's_m_y_dockwork_01',
        coords = vec4(-738.9, -1329.9, 1.6, 140.0),   -- VERIFY
        interactDistance = 2.5,
        blip = { sprite = 68, color = 3, scale = 0.85, name = 'Fishing Harbour' },
    },
    -- Fillet station (table area on the quay)
    fillet = {
        coords = vec3(-733.4, -1326.3, 1.6),          -- VERIFY
        size = vec3(1.8, 1.0, 1.6), heading = 50.0,
        interactDistance = 2.5,
    },
    -- Fish market buyer
    market = {
        model = 's_m_m_dockwork_01',
        coords = vec4(-725.6, -1323.4, 1.6, 320.0),   -- VERIFY
        interactDistance = 2.5,
        blip = { sprite = 356, color = 5, scale = 0.75, name = 'Fish Market' },
    },
}

-- ---------------------------------------------------------------------------
--  Anti exploit (server side)
-- ---------------------------------------------------------------------------
Config.Anti = {
    minElapsedFactor = 0.9,    -- "finished" must arrive after at least duration * this on the SERVER clock
    nonceTtlExtraSec = 20,
    startGapMs       = 1200,   -- minimum gap between two action starts of a player
    rateWindowSec    = 30,
    rateMax          = 10,
    castCooldownMs   = 3000,   -- after a cast finishes
    moveTolerance    = 4.5,    -- metres the player may drift from the cast position while fishing
    zTolerance       = 40.0,   -- vertical tolerance for zone checks (zone z values are estimates)
    maxFishPerAction = 4,      -- hard cap on fish of one action
    netCooldownMs    = 75000,  -- per player, between net hauls
}

-- ---------------------------------------------------------------------------
--  Gear
-- ---------------------------------------------------------------------------
Config.Rod = {
    maxDurability = 80, wear = 2,
    biteMs = { 7000, 15000 },     -- server picks the wait until the fish bites
    reelMs = { 4200, 5200 },      -- server picks the reel window
    baseChance = 0.74,            -- catch chance when the (cosmetic) reel was won
    levelBonusPerLevel = 0.004, maxChance = 0.93,
    pressureDecaySec = 15,        -- zone fishing pressure drops by 1 every N seconds
    pressureFloor = 0.5,          -- chance multiplier never below this under heavy pressure
    pressureScale = 70.0,         -- multiplier = 1 - pressure / scale
}

Config.Net = {
    minLevel = 3,
    durationMs = 16000,
    fish = { 2, 3 },                 -- fish per haul (random inclusive)
    gradeBonusAt = 3,                -- job grade 3+ (First Mate): +1 fish roll
    tearChance = 0.15,               -- chance the net is lost on a haul
    maxBoatSpeed = 4.0,              -- m/s: the boat must be (almost) drifting
    xpBase = 10, xpPerFish = 3,
}

-- ---------------------------------------------------------------------------
--  Fishing zones.  kind = 'shore' (rod, on foot) or 'deep' (net, from the rental boat)
--  weights = relative species weights; minLevel = fishing level to fish there.
--  Species rules in Config.Species (level gate, time-of-day multipliers).
-- ---------------------------------------------------------------------------
Config.Zones = {
    { id = 'pier_delperro', kind = 'shore', label = 'Del Perro Pier', minLevel = 0,
      center = vec3(-1846.0, -1244.0, 8.6), radius = 22.0,        -- VERIFY (pier end)
      weights = { fish_bass = 50, fish_crab = 30, fish_salmon = 8 },
      blip = { sprite = 68, color = 3, scale = 0.7, name = 'Fishing Spot' } },
    { id = 'pier_chumash', kind = 'shore', label = 'Chumash Pier', minLevel = 0,
      center = vec3(-3427.0, 967.0, 8.3), radius = 22.0,          -- VERIFY
      weights = { fish_bass = 40, fish_crab = 35, fish_salmon = 12 },
      blip = { sprite = 68, color = 3, scale = 0.7, name = 'Fishing Spot' } },
    { id = 'pier_paleto', kind = 'shore', label = 'Paleto Bay Pier', minLevel = 0,
      center = vec3(-275.7, 6637.0, 7.5), radius = 22.0,          -- VERIFY
      weights = { fish_bass = 35, fish_salmon = 30, fish_crab = 25 },
      blip = { sprite = 68, color = 3, scale = 0.7, name = 'Fishing Spot' } },
    { id = 'alamo_shore', kind = 'shore', label = 'Alamo Sea Shore', minLevel = 2,
      center = vec3(1331.0, 4275.0, 30.8), radius = 30.0,         -- VERIFY (LOW confidence)
      weights = { fish_bass = 55, fish_salmon = 35 },
      blip = { sprite = 68, color = 3, scale = 0.7, name = 'Fishing Spot' } },

    { id = 'deep_delperro', kind = 'deep', label = 'Pacific Shelf', minLevel = 4,
      center = vec3(-2450.0, -1600.0, 0.0), radius = 260.0,       -- VERIFY open water
      weights = { fish_bass = 20, fish_crab = 30, fish_salmon = 15, fish_tuna = 8 },
      blip = { sprite = 427, color = 38, scale = 0.7, name = 'Net Fishing: Pacific Shelf', radiusBlip = true } },
    { id = 'deep_chumash', kind = 'deep', label = 'Chumash Deep', minLevel = 10,
      center = vec3(-3750.0, 1150.0, 0.0), radius = 300.0,        -- VERIFY open water
      weights = { fish_bass = 10, fish_crab = 15, fish_salmon = 30, fish_tuna = 25 },
      blip = { sprite = 427, color = 38, scale = 0.7, name = 'Net Fishing: Chumash Deep', radiusBlip = true } },
    { id = 'deep_south', kind = 'deep', label = 'Southern Banks', minLevel = 16,
      center = vec3(1100.0, -3700.0, 0.0), radius = 320.0,        -- VERIFY open water
      weights = { fish_bass = 5, fish_crab = 20, fish_salmon = 20, fish_tuna = 45 },
      blip = { sprite = 427, color = 38, scale = 0.7, name = 'Net Fishing: Southern Banks', radiusBlip = true } },
}

Config.ZoneById = {}
for _, z in ipairs(Config.Zones) do Config.ZoneById[z.id] = z end

-- ---------------------------------------------------------------------------
--  Species. minLevel = fishing level needed to land it; time = multiplier per time band.
--  Bands (hour of day): dawn 5-8, day 8-17, dusk 17-21, night 21-5.
-- ---------------------------------------------------------------------------
Config.Species = {
    fish_bass   = { minLevel = 0,  xp = 8,  time = { dawn = 1.5, day = 0.9, dusk = 1.4, night = 0.7 } },
    fish_crab   = { minLevel = 0,  xp = 7,  time = { dawn = 0.8, day = 0.9, dusk = 1.0, night = 1.6 } },
    fish_salmon = { minLevel = 2,  xp = 12, time = { dawn = 1.3, day = 1.0, dusk = 1.3, night = 0.6 } },
    fish_tuna   = { minLevel = 6,  xp = 22, time = { dawn = 1.2, day = 1.2, dusk = 1.0, night = 0.5 } },
}
Config.TimeBands = { { 5, 8, 'dawn' }, { 8, 17, 'day' }, { 17, 21, 'dusk' } }  -- anything else = night

-- Fillet: 1 fish -> N fish_fillet (crabs cannot be filleted)
Config.Fillet = {
    durationMs = 4500,
    yield = { fish_bass = 2, fish_salmon = 2, fish_tuna = 4 },
    xp = 4,
    maxPerAction = 5,          -- fish processed per use of the station (one progress bar each batch)
}

-- ---------------------------------------------------------------------------
--  Rewards
-- ---------------------------------------------------------------------------
Config.Rewards = {
    dutyXpMult = 1.10,                 -- on-duty Fisher
    dutyPriceMult = 1.10,              -- the market pays on-duty Fishers a little more
    generalXpShare = 0.2,
    repEveryCatches = 8,               -- +1 rep every N catches (server counted)
    repTuna = 1,
    milestoneEvery = 200,              -- every N fish caught (lifetime stat): small Beach Coins
    milestoneCoins = 4,
}

-- ---------------------------------------------------------------------------
--  Gear shop (cash).  amounts = quantities offered in the menu.
-- ---------------------------------------------------------------------------
Config.Shop = {
    { item = 'fishing_rod',  price = 180, minLevel = 0, amounts = { 1 },      desc = 'Rod and reel. Wears down with use.' },
    { item = 'fishing_bait', price = 5,   minLevel = 0, amounts = { 10, 25 }, desc = 'One bait is used per cast.' },
    { item = 'fishing_net',  price = 150, minLevel = 3, amounts = { 1 },      desc = 'For net fishing from a boat. Can tear.' },
}
Config.ShopRate = { window = 20, max = 8 }

-- ---------------------------------------------------------------------------
--  Fish market (cash).  Price drops while the market is saturated, recovers over time.
-- ---------------------------------------------------------------------------
Config.Market = {
    prices = { fish_bass = 16, fish_crab = 20, fish_salmon = 26, fish_tuna = 55, fish_fillet = 16 },
    maxUnitsPerSale = 60,
    saturationCap = 90,        -- units sold (per item, server wide) that push the price to its floor
    saturationFloor = 0.6,
    recoverSecPerUnit = 12,    -- one unit of saturation recovers every N seconds
}

-- ---------------------------------------------------------------------------
--  Rental boats (server spawned and tracked)
-- ---------------------------------------------------------------------------
Config.Boats = {
    { model = 'dinghy', label = 'Dinghy',  minLevel = 3,  deposit = 300 },
    { model = 'squalo', label = 'Squalo',  minLevel = 10, deposit = 650 },
}
Config.BoatSpawn = vec4(-743.5, -1351.5, 0.12, 232.0)    -- VERIFY open water at the marina mouth
Config.BoatReturnRadius = 55.0                           -- boat must be this close to the harbourmaster to return
Config.BoatDamageFeeMax = 150

Config.Text = {
    needLevel = 'You need fishing level %d for that.',
    tooFar = 'You are too far away.',
    onCooldown = 'Slow down a little.',
    needRod = 'You need a fishing rod with some life left in it.',
    needBait = 'You are out of bait.',
    needNet = 'You need a fishing net.',
    notInZone = 'There is nothing biting around here. Try a marked fishing spot.',
    invFull = 'You cannot carry that.',
    broke = 'Your %s broke!',
    wearWarn = 'Your %s is at %d%%.',
}
