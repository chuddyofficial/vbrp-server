-- ============================================================================
--  vbrp-mining  -  configuration (shared: client + server; the SERVER is the only authority)
--  Every coordinate is a best estimate of real GTA V locations. Stand on the spot and use /vbrp-miningpos
--  (admins only) to read the real position, then correct it here. Anything marked VERIFY is unconfirmed.
--  Node z is not trusted: the client snaps rocks to the ground, the server only checks horizontal distance
--  plus a generous vertical tolerance.
-- ============================================================================
Config = {}

Config.Debug = false

-- Economy resource all XP / rep / coins / stats / settings / logging go through.
Config.Economy = 'vbrp-economy'
Config.Track   = 'mining'

-- ---------------------------------------------------------------------------
--  Anti exploit (server side). The client can only ask "start" and later "finished" with a one-time nonce.
-- ---------------------------------------------------------------------------
Config.Anti = {
    minElapsedFactor = 0.82,   -- "finished" must arrive after at least duration * this on the SERVER clock
    nonceTtlExtraSec = 20,     -- a started action expires this long after its duration
    startGapMs       = 900,    -- minimum gap between two action starts of one player
    reach            = 7.5,    -- horizontal metres from a node (+ vertical tolerance) allowed for mining
    zTolerance       = 25.0,   -- vertical tolerance (node z values are estimates)
    rateWindowSec    = 20,     -- RateLimit(src, 'mining_start', window, max)
    rateMax          = 14,
    nodeCooldownMs   = 2500,   -- per NODE: gap between two strikes on the same rock (any player)
    maxUnitsPerAction = 14,    -- hard quantity cap of one strike after every multiplier
}

-- ---------------------------------------------------------------------------
--  Tools. Durability lives in item info.durability (pickaxe/jackhammer are unique items).
--  Items created without info (shop, admin) are initialised to `maxDurability` on first use.
-- ---------------------------------------------------------------------------
Config.Tools = {
    pickaxe = {
        label = 'Pickaxe', minLevel = 0, durationMs = 7000,
        maxDurability = 100, wear = 2,
        qtyMult = 1.0,                 -- multiplies the common/uncommon quantity
        bonusRollChance = 0.0,         -- chance of a second drop roll
        xp = 6,
        anim = { dict = 'melee@large_wpn@streamed_core', clip = 'ground_attack_on_spot', flag = 1 },
        prop = { model = 'prop_tool_pickaxe', bone = 57005, pos = vec3(0.09, 0.03, -0.02), rot = vec3(-78.0, 13.0, 28.0) }, -- VERIFY offsets
    },
    jackhammer = {
        label = 'Jackhammer', minLevel = 5, durationMs = 4500,
        maxDurability = 150, wear = 3,
        qtyMult = 1.4, bonusRollChance = 0.0,
        -- with mining_helmet AND mining_gloves in the inventory:
        gearQtyMult = 1.8, gearBonusRollChance = 0.35, gearWearMult = 0.8,
        needsGearForBonus = true,
        xp = 9,
        anim = { dict = 'amb@world_human_const_drill@male@drill@base', clip = 'base', flag = 1 },
        prop = { model = 'prop_tool_jackham', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) }, -- VERIFY offsets
    },
}
Config.ToolOrder = { 'jackhammer', 'pickaxe' }      -- order in the target menu

Config.GearHelmet = { 'mining_helmet' }              -- any of these counts as a helmet
Config.GearGloves = 'mining_gloves'
Config.GearLight  = { 'mining_helmet', 'mining_lantern' }   -- needed in sites with requireLight = true
Config.GlovesWearMult = 0.85                          -- gloves also slow pickaxe wear

-- ---------------------------------------------------------------------------
--  XP / rep / coins
-- ---------------------------------------------------------------------------
Config.Rewards = {
    xpRare = 15, xpLegendary = 40,           -- bonus xp on top of the tool xp
    dutyXpMult = 1.10,                        -- on-duty Miner: xp bonus
    dutyQtyMult = 1.15,                       -- on-duty Miner: common/uncommon quantity bonus
    generalXpShare = 0.25,                    -- share of the mining xp also given to the 'general' track (0 = off)
    repOnDepleteNode = 1, repRare = 2, repLegendary = 5,
    coinsRare = { 1, 3 }, coinsLegendary = { 10, 25 },   -- Beach Coins (random inclusive)
}

-- ---------------------------------------------------------------------------
--  Drop tables. weight = relative weight; tier common|uncommon|rare|legendary; qty = {min,max} (rare/legendary always 1).
--  Effective weight = GetSetting('mining.drop.<item>') (absolute override, applies in every table) or the weight here,
--  then x mining.rare_mult (rare) / mining.legendary_mult (legendary) / mining_luck booster (rare+legendary, sqrt on uncommon).
--  Only contract item ids are used.
-- ---------------------------------------------------------------------------
Config.DropTables = {
    quarry = {
        { item = 'stone',      tier = 'common',   weight = 400, qty = { 2, 4 } },
        { item = 'coal',       tier = 'common',   weight = 160, qty = { 1, 3 } },
        { item = 'copper_ore', tier = 'common',   weight = 140, qty = { 1, 3 } },
        { item = 'iron_ore',   tier = 'common',   weight = 120, qty = { 1, 3 } },
        { item = 'tin_ore',    tier = 'common',   weight = 100, qty = { 1, 3 } },
        { item = 'quartz',     tier = 'uncommon', weight = 50,  qty = { 1, 2 } },
        { item = 'lead_ore',   tier = 'uncommon', weight = 30,  qty = { 1, 2 } },
        { item = 'gold_ore',   tier = 'rare',     weight = 4,   qty = { 1, 1 } },
    },
    open_pit = {
        { item = 'stone',      tier = 'common',   weight = 200, qty = { 2, 4 } },
        { item = 'coal',       tier = 'common',   weight = 180, qty = { 1, 3 } },
        { item = 'iron_ore',   tier = 'common',   weight = 180, qty = { 1, 3 } },
        { item = 'copper_ore', tier = 'common',   weight = 160, qty = { 1, 3 } },
        { item = 'tin_ore',    tier = 'common',   weight = 120, qty = { 1, 3 } },
        { item = 'lead_ore',   tier = 'uncommon', weight = 80,  qty = { 1, 2 } },
        { item = 'nickel_ore', tier = 'uncommon', weight = 60,  qty = { 1, 2 } },
        { item = 'silver_ore', tier = 'uncommon', weight = 40,  qty = { 1, 2 } },
        { item = 'quartz',     tier = 'uncommon', weight = 40,  qty = { 1, 2 } },
        { item = 'gold_ore',   tier = 'rare',     weight = 8,   qty = { 1, 1 } },
        { item = 'rough_sapphire', tier = 'rare', weight = 3,   qty = { 1, 1 } },
    },
    cave = {
        { item = 'coal',       tier = 'common',   weight = 140, qty = { 1, 3 } },
        { item = 'copper_ore', tier = 'common',   weight = 140, qty = { 1, 3 } },
        { item = 'iron_ore',   tier = 'common',   weight = 120, qty = { 1, 3 } },
        { item = 'tin_ore',    tier = 'common',   weight = 100, qty = { 1, 3 } },
        { item = 'lead_ore',   tier = 'uncommon', weight = 100, qty = { 1, 2 } },
        { item = 'nickel_ore', tier = 'uncommon', weight = 90,  qty = { 1, 2 } },
        { item = 'silver_ore', tier = 'uncommon', weight = 80,  qty = { 1, 2 } },
        { item = 'quartz',     tier = 'uncommon', weight = 80,  qty = { 1, 2 } },
        { item = 'gold_ore',      tier = 'rare',  weight = 22,  qty = { 1, 1 } },
        { item = 'platinum_ore',  tier = 'rare',  weight = 12,  qty = { 1, 1 } },
        { item = 'rough_emerald', tier = 'rare',  weight = 9,   qty = { 1, 1 } },
        { item = 'rough_ruby',    tier = 'rare',  weight = 8,   qty = { 1, 1 } },
        { item = 'rough_sapphire',tier = 'rare',  weight = 8,   qty = { 1, 1 } },
        { item = 'rough_diamond',    tier = 'legendary', weight = 1.2, qty = { 1, 1 } },
        { item = 'ancient_crystal',  tier = 'legendary', weight = 1.2, qty = { 1, 1 } },
    },
    meteor = {
        { item = 'iron_ore',   tier = 'common',   weight = 300, qty = { 2, 4 } },
        { item = 'nickel_ore', tier = 'uncommon', weight = 200, qty = { 1, 3 } },
        { item = 'quartz',     tier = 'uncommon', weight = 60,  qty = { 1, 2 } },
        { item = 'platinum_ore', tier = 'rare',   weight = 40,  qty = { 1, 1 } },
        { item = 'meteorite_fragment', tier = 'legendary', weight = 60, qty = { 1, 1 } },
        { item = 'ancient_crystal',    tier = 'legendary', weight = 8,  qty = { 1, 1 } },
        { item = 'rough_diamond',      tier = 'legendary', weight = 4,  qty = { 1, 1 } },
    },
}

-- ---------------------------------------------------------------------------
--  Sites. offsets = {dx, dy[, dz]} from `center`, one rock node each. Node id = '<site id>:<index>'.
--  charges = strikes before a rock is depleted; respawn = seconds until it is back (random between min and max).
--  minLevel = mining level needed to mine there. requireLight = needs a mining_helmet or mining_lantern.
-- ---------------------------------------------------------------------------
Config.NodeModels = { 'prop_rock_4_a', 'prop_rock_4_b', 'prop_rock_3_a', 'prop_rock_2_a' }   -- visual rocks (client only)
Config.PropRenderDistance = 110.0
Config.TargetRadius = 1.7

Config.Sites = {
    {
        id = 'quarry', label = 'Davis Quartz Quarry', dropTable = 'quarry', minLevel = 0,
        center = vec3(2955.0, 2790.0, 41.0), -- VERIFY (Davis Quartz pit floor, Grand Senora)
        offsets = { {-28,-12}, {-18,10}, {-6,-20}, {4,8}, {14,-14}, {24,6}, {30,-22}, {-34,14}, {10,24}, {-12,26} },
        charges = { 5, 8 }, respawn = { 240, 360 },
        blip = { sprite = 618, color = 47, scale = 0.8, name = 'Mining: Quarry' },
    },
    {
        id = 'open_pit', label = 'Grand Senora Open Pit', dropTable = 'open_pit', minLevel = 5,
        center = vec3(2548.0, 2740.0, 41.0), -- VERIFY (gravel pit east of Route 68 / Grand Senora; LOW confidence)
        offsets = { {-30,0}, {-20,-16}, {-8,14}, {0,-8}, {12,18}, {20,-14}, {32,4}, {-26,22}, {8,-26}, {26,24} },
        charges = { 5, 8 }, respawn = { 300, 420 },
        blip = { sprite = 618, color = 17, scale = 0.8, name = 'Mining: Open Pit' },
    },
    {
        id = 'cave', label = 'Mount Josiah Mineshaft', dropTable = 'cave', minLevel = 12, requireLight = true, noSnap = true, -- noSnap: underground, ground probing would hit the mountain
        center = vec3(-596.0, 2090.0, 131.4), -- VERIFY (abandoned mineshaft entrance, Mount Josiah / Route 68)
        offsets = { {0,0}, {4,3}, {-4,5}, {6,-4}, {-6,-3}, {2,9}, {-3,11}, {8,6} },
        charges = { 4, 7 }, respawn = { 420, 600 },
        blip = { sprite = 618, color = 5, scale = 0.8, name = 'Mining: Mineshaft' },
    },
    {
        id = 'meteor', label = 'Fallen Star (Chiliad Summit)', dropTable = 'meteor', minLevel = 20,
        center = vec3(501.9, 5604.3, 797.9), -- VERIFY (summit of Mount Chiliad)
        offsets = { {0,0}, {6,4}, {-5,5}, {3,-7} },
        charges = { 3, 5 }, respawn = { 1500, 2100 },
        blip = { sprite = 618, color = 27, scale = 0.7, name = 'Mining: Fallen Star', hidden = true }, -- hidden = no map blip (secret site)
    },
}

-- ---------------------------------------------------------------------------
--  Miner job layer (foreman, duty, haul truck)
-- ---------------------------------------------------------------------------
Config.Job = {
    name = 'miner',
    -- grade given on sign-on from the player's mining level: { minLevel, grade }
    grades = { { 0, 0 }, { 5, 1 }, { 12, 2 }, { 22, 3 }, { 35, 4 } },
    foreman = {
        model = 's_m_y_construct_01',
        coords = vector4(2948.0, 2745.2, 43.4, 285.0), -- VERIFY (next to the Davis Quartz workshop of vbrp-minerefinery)
        interactDistance = 4.0,
        blip = { sprite = 618, color = 47, scale = 0.9, name = 'Mining Foreman' },
    },
}

Config.Haul = {
    enabled = true,
    minLevel = 3,                       -- mining level needed to rent
    model = 'rubble',                   -- dump truck
    deposit = 250,                      -- cash deposit, refunded on return (minus damage fee)
    damageFeeMax = 150,                 -- max fee taken from the deposit for a wrecked truck
    spawn = vector4(2936.5, 2736.0, 43.4, 190.0), -- VERIFY (free space near the foreman)
    capacityUnits = 180,                -- ore units the truck can carry
    loadPerAction = 60, loadMs = 6000,  -- one load / unload action moves up to this many units
    maxDistFromTruck = 8.0,             -- player to truck for load/unload
    loadAreaRadius = 450.0,             -- truck must be this close to a site centre or the foreman to be loaded
    depot = {
        coords = vector3(1099.0, -2003.5, 31.0), -- VERIFY (Cypress Flats foundry yard, next to vbrp-minerefinery)
        radius = 22.0,                 -- the truck and the player must be within this
        blip = { sprite = 477, color = 47, scale = 0.8, name = 'Ore Depot' },
    },
    payPerUnit = 1.0,                   -- cash per unit delivered, through CheckPayoutCap('mining_haul')
    gradeBonus = 0.04,                  -- +4% per job grade
    maxPayPerUnload = 250,
    xpPerUnits = 8,                     -- 1 mining xp per this many units delivered
    items = { 'stone', 'coal', 'copper_ore', 'iron_ore', 'tin_ore', 'lead_ore', 'nickel_ore', 'silver_ore', 'quartz' },
}

-- ---------------------------------------------------------------------------
--  Gear shop at the foreman (cash sink; tools are created server side with full durability)
-- ---------------------------------------------------------------------------
Config.ToolShop = {
    { item = 'pickaxe',       price = 350,  minLevel = 0, desc = 'Reliable. 100 durability.' },
    { item = 'jackhammer',    price = 1800, minLevel = 5, desc = 'Fast, bigger yield. Needs mining level 5.' },
    { item = 'mining_helmet', price = 140,  minLevel = 0, desc = 'Headlamp for the mineshaft; jackhammer bonus.' },
    { item = 'mining_gloves', price = 70,   minLevel = 0, desc = 'Slows tool wear; jackhammer bonus.' },
    { item = 'mining_lantern',price = 100,  minLevel = 0, desc = 'Light for the mineshaft.' },
}
Config.ShopRateWindowSec, Config.ShopRateMax = 20, 6

-- ---------------------------------------------------------------------------
--  Basic ore buyer at the mine office (the foreman). Buys common / uncommon ore for modest cash so mining is a
--  complete loop on its own. The refinery resource disables this later (Enabled = false) and takes over selling.
--  Cash goes through CheckPayoutCap(src, 'mining_buyer', amount).
-- ---------------------------------------------------------------------------
Config.BasicBuyer = {
    Enabled = false, -- vbrp-minerefinery's mine-office buyer takes over (set true if the refinery is not installed)
    maxUnitsPerSale = 400,
    prices = {
        stone = 1, coal = 2, copper_ore = 3, iron_ore = 3, tin_ore = 3,
        lead_ore = 4, nickel_ore = 5, quartz = 6, silver_ore = 7,
    },
}

-- ---------------------------------------------------------------------------
--  Texts
-- ---------------------------------------------------------------------------
Config.Text = {
    needTool   = 'You need a working pickaxe or jackhammer.',
    needLevel  = 'You need mining level %d for this.',
    needLight  = 'It is pitch dark in here. Bring a mining helmet or lantern.',
    depleted   = 'This rock is spent. It will come back later.',
    busy       = 'Someone is already working that rock.',
    tooFar     = 'You are too far from the rock.',
    broke      = 'Your %s broke!',
    wearWarn   = 'Your %s is nearly worn out (%d%% left).',
    invFull    = 'You cannot carry any more.',
    onCooldown = 'Slow down.',
}