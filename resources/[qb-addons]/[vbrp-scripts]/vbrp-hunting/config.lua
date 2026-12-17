Config = {}

Config.Debug = false          -- prints the hit bone when skinning + spawn info (client)
Config.StaffPermission = 'admin'

-- ---------------------------------------------------------------------------
--  Licence
-- ---------------------------------------------------------------------------
Config.License = {
    item  = 'hunting_license',
    fee   = 750,              -- cash first, then bank
    -- the licence item carries the owner's citizenid; someone else's licence is not valid
}

-- ---------------------------------------------------------------------------
--  NPCs (coords are a best guess around Paleto, move them freely)
-- ---------------------------------------------------------------------------
Config.Ranger = {
    model = 's_m_y_ranger_01',
    coords = vector4(-679.6, 5835.9, 17.33, 140.0),
    blip = { sprite = 442, color = 25, scale = 0.8, label = 'Hunting Ranger' },
}
Config.Butcher = {
    model = 's_m_y_chef_01',
    coords = vector4(-96.3, 6212.7, 31.03, 45.0),
    blip = { sprite = 480, color = 1, scale = 0.8, label = 'Butcher & Fur Trader' },
}
Config.NpcUseDistance = 6.0   -- server side distance check

-- ---------------------------------------------------------------------------
--  Zones. status: 'open' | 'closed' (closed season) | 'protected' (reserve). Closed/protected = poaching.
--  cap = hard cap of live animals in that zone (server enforced). Change live with /hunting zone <id> <status>
-- ---------------------------------------------------------------------------
Config.Zones = {
    { id = 1, label = 'Paleto Forest',      coords = vector3(-938.6, 4824.0, 313.9),  radius = 450.0, cap = 24, status = 'open',
      species = { deer = 4, boar = 3, coyote = 2, rabbit = 4 } },
    { id = 2, label = 'Raton Canyon',       coords = vector3(-560.0, 4480.0, 120.0),  radius = 380.0, cap = 20, status = 'open',
      species = { deer = 3, boar = 2, coyote = 3, rabbit = 4 } },
    { id = 3, label = 'Chiliad Reserve',    coords = vector3(450.0, 5600.0, 760.0),   radius = 350.0, cap = 14, status = 'protected',
      species = { deer = 4, boar = 2, coyote = 1, rabbit = 2 } },
}
Config.ZoneBlip = { color = 25, alpha = 70 }      -- radius blip, shown for every zone (closed/protected in red)

-- ---------------------------------------------------------------------------
--  Spawning (client spawns near its player, server registers + caps + cleans)
-- ---------------------------------------------------------------------------
Config.Spawn = {
    tickMs         = 6000,
    perPlayer      = 7,           -- animals one player keeps alive around them
    perTick        = 2,
    minDist        = 70.0,
    maxDist        = 150.0,
    despawnDist    = 260.0,       -- client deletes its alive animals farther than this
    serverDespawn  = 340.0,       -- server deletes animals with no player this close
    lifeSec        = 1500,        -- alive animal lifetime
    deadSec        = 600,         -- carcass lifetime
    regMaxPlayerDist = 260.0,
}

Config.Species = {
    deer   = { model = 'a_c_deer',      label = 'Deer',   flee = 55.0, xp = 40 },
    boar   = { model = 'a_c_boar',      label = 'Boar',   flee = 30.0, xp = 35 },
    coyote = { model = 'a_c_coyote',    label = 'Coyote', flee = 45.0, xp = 30 },
    rabbit = { model = 'a_c_rabbit_01', label = 'Rabbit', flee = 25.0, xp = 10 },
}

-- ---------------------------------------------------------------------------
--  Field dressing
-- ---------------------------------------------------------------------------
Config.SkinMs = 7000
Config.RequireKnife = true
Config.Knives = { 'weapon_knife', 'weapon_switchblade', 'weapon_huntsmanknife', 'weapon_bayonetknife', 'weapon_gutknife', 'weapon_flipknife', 'weapon_karambitknife', 'hunting_knife' }
Config.MustBeOwnKill = true       -- the carcass must have been killed by the skinner (when the server can tell)

-- weapons that give a clean kill. Anything else (or unknown) caps the quality.
Config.CleanWeapons = { joaat('weapon_huntingrifle'), joaat('weapon_sniperrifle'), joaat('weapon_marksmanrifle'), joaat('weapon_marksmanrifle_mk2') }

-- Hit bone -> quality tier. GetPedLastDamageBone ids (verify in game with Config.Debug = true).
Config.Bones = {
    prime = { [31086] = true, [39317] = true, [65068] = true, [12844] = true },                 -- head / neck
    good  = { [24816] = true, [24817] = true, [24818] = true, [10706] = true, [64729] = true,
              [23553] = true, [57597] = true, [11816] = false },                                 -- chest / spine
    -- everything else (limbs, pelvis, unknown) = poor
}
Config.PrimeStreakLimit = 7       -- more than this many prime in the last 10 skins gets downgraded to good (anti-spoof)

-- meat/pelt/trophy per species. qty = {min,max}. Trophy only on prime.
Config.Yield = {
    deer   = { meat = 'venison',   qty = {3, 5}, pelt = 'pelt_deer',   trophy = 'trophy_deer' },
    boar   = { meat = 'boar_meat', qty = {3, 4}, pelt = 'pelt_boar',   trophy = 'trophy_boar' },
    coyote = { meat = nil,                       pelt = 'pelt_coyote', peltQty = {1, 2}, trophy = 'trophy_coyote' },
    rabbit = { meat = 'game_meat', qty = {1, 2}, pelt = 'pelt_rabbit' },
}
Config.Quality = {
    poor  = { meat = 0.6, peltChance = 0.5, trophyChance = 0.0, xp = 0.5, label = 'Poor (mangled)' },
    good  = { meat = 1.0, peltChance = 1.0, trophyChance = 0.0, xp = 1.0, label = 'Good' },
    prime = { meat = 1.2, peltChance = 1.0, trophyChance = 0.7, xp = 1.5, label = 'Prime (clean kill)' },
}

-- ---------------------------------------------------------------------------
--  Levels / perks
-- ---------------------------------------------------------------------------
Config.XP = { perLevel = 150, maxLevel = 10 }   -- level = min(maxLevel, floor(xp / perLevel) + 1)
Config.Perks = {
    primeUpgradePerLevel = 0.04,   -- chance per level above 1 to bump poor->good / good->prime
    extraMeatLevel       = 5,      -- from this level +1 meat on good/prime
    priceBonusPerLevel   = 0.02,   -- sell price bonus per level above 1
}

-- ---------------------------------------------------------------------------
--  Butcher / fur trader. Daily drift +-driftPct, deterministic per day.
-- ---------------------------------------------------------------------------
Config.Market = {
    driftPct = 0.10,
    maxUnitsPerSale = 60,
    prices = {
        game_meat = 25, venison = 60, boar_meat = 45,
        pelt_rabbit = 20, pelt_coyote = 55, pelt_boar = 70, pelt_deer = 90,
        trophy_coyote = 300, trophy_boar = 380, trophy_deer = 450,
    },
}

-- ---------------------------------------------------------------------------
--  Poaching (hunting rifle aimed at animals in closed/protected zone, outside zones, or without licence)
-- ---------------------------------------------------------------------------
Config.Poach = {
    fine = 1500,
    cooldownSec = 60,             -- one fine per player per minute
    dispatch = true,              -- ps-dispatch Hunting alert
    weapon = joaat('weapon_huntingrifle'),
}
