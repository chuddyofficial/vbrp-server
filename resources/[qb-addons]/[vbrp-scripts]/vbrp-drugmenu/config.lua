Config = {}

--[[
============================================================
VBRP DRUG MENU - configuration
============================================================
Every tunable value lives here. Numbers are balanced against the EXISTING
loops (see README "Balance notes"):
  * qb-gangs drug run : free coke_brick pickups, sold for $800-1400 each
                        (avg $1100), one sale per 60 s per player.
                        Realistic solo: ~10-20 bricks/h (2 close pickup points,
                        5 min cooldown each) = ~$11-22k/h; every crew member has
                        their own cooldowns, so a crew multiplies that.
  * qb-gangs turf     : $750 per turf per 15 min into the gang account.
  * vbrp-drugcreator  : free plants, free crafting, no sale price at all.
The menu adds a second, capped sales channel plus processing, so total
extra income stays in the same order of magnitude as one solo runner.
]]

Config.Command = 'drugmenu'
Config.Key = '' -- optional default key mapping, '' = none (players can bind in settings)

-- Operations that may use the menu. Authorisation is decided on the server
-- from PlayerData.gang / PlayerData.job, never from the client.
Config.AllowedGangs = { 'lostmc', 'ballas', 'vagos', 'cartel', 'families', 'triads' }
-- Optional dealer jobs. [jobName] = minimum job grade that may open the menu.
-- Each such job becomes its own operation keyed "job:<name>". Empty = off.
Config.AllowedJobs = {
    -- ['dealer'] = 0,
}

-- Optional ox_target boxes that open the menu (view only needs these; actions
-- that need a spot use Config.OpsSpots below). Empty by default.
Config.TargetSpots = {
    -- { label = 'Drug ledger', coords = vector3(0.0, 0.0, 0.0), size = vector3(1.0, 1.0, 2.0) },
}

------------------------------------------------------------
-- Where physical actions may happen (server checks the ped position)
------------------------------------------------------------
-- Stash / handoff spots. `orgs` = optional list of operation keys allowed to
-- use that spot (nil = every authorised operation).
Config.OpsSpots = {
    -- { label = 'Safehouse', coords = vector3(0.0, 0.0, 0.0), radius = 15.0, orgs = { 'ballas' } },
}
-- Turfs owned by the gang (qb-gangs gang_turfs table) count as ops spots.
Config.UseOwnedTurfs = true
Config.TurfRadius = 45.0 -- qb-gangs captureRadius 40 + slack
-- Fallback if qb-gangs' config cannot be read (same coords as qb-gangs).
Config.FallbackTurfs = {
    { name = 'Vespucci Canals', coords = vector3(-1223.0, -1481.0, 4.5) },
    { name = 'Davis',           coords = vector3(105.0, -1729.0, 29.3) },
    { name = 'Grove Street',    coords = vector3(89.0, -1955.0, 20.8) },
    { name = 'La Mesa',         coords = vector3(823.0, -1290.0, 26.2) },
    { name = 'El Burro Heights',coords = vector3(1350.0, -1385.0, 34.9) },
    { name = 'Vinewood',        coords = vector3(370.0, 325.0, 103.6) },
}

-- Extra wholesale buyers for menu sales. qb-gangs sell points are used too.
Config.Buyers = {
    -- { label = 'Warehouse buyer', coords = vector3(0.0, 0.0, 0.0), radius = 6.0 },
}
Config.UseGangSellPoints = true
Config.SellRange = 6.0 -- metres around a qb-gangs sell point (same as qb-gangs)

-- Which actions must be performed at a spot. true = required.
Config.RequireSpot = {
    deposit = true,
    withdraw = true,
    distribute = true,
    processStart = true,
    processCollect = true,
    buySupplies = false, -- supplier delivers to the operation stock
}
Config.DistributeRange = 10.0 -- max metres between the giver and the receiving member

------------------------------------------------------------
-- Rank permissions (per operation, editable in the menu by the boss)
------------------------------------------------------------
-- default = minimum gang grade (0-3). Boss always passes everything.
-- 'manage_drugs' is the base permission to open the menu (same name the
-- gang dashboard uses). 'manage_perms' is boss-only and cannot be delegated.
Config.Permissions = {
    { key = 'manage_drugs',  label = 'Open the drug menu',        default = 1 },
    { key = 'view_inventory',label = 'View inventory and supplies', default = 1 },
    { key = 'deposit',       label = 'Deposit into stock',        default = 1 },
    { key = 'withdraw',      label = 'Withdraw from stock',       default = 2 },
    { key = 'distribute',    label = 'Hand stock to members',     default = 2 },
    { key = 'process',       label = 'Start and collect processing', default = 1 },
    { key = 'sell',          label = 'Sell at buyers',            default = 2 },
    { key = 'buy_supplies',  label = 'Buy supplies',              default = 2 },
    { key = 'view_sales',    label = 'View sales information',    default = 1 },
    { key = 'view_members',  label = 'View member activity',      default = 2 },
    { key = 'view_history',  label = 'View transaction history',  default = 2 },
}

-- If a gang dashboard resource is running, optionally require ITS permission
-- 'manage_drugs' as well (in addition to the rank check above).
-- Export names are assumed, calls are pcall-guarded; leave false until verified.
Config.GangMenu = {
    enabled = false,
    resource = 'vbrp-gangmenu',
    permissionExport = 'HasPermission', -- exports[resource]:HasPermission(source, 'manage_drugs')
    logExport = nil,                    -- optional exports[resource]:<name>(gang, citizenid, text)
}

------------------------------------------------------------
-- Products (what can be stocked and sold). Items MUST exist in items.lua.
------------------------------------------------------------
-- price  : wholesale base price per unit. Deliberately a bit BELOW the
--          existing qb-gangs street price (avg $1100 per coke_brick) and far
--          below the Black Market BUY prices, so there is no buy-low-sell-high
--          loop. Final price = base * (1 + rep bonus) * saturation.
-- depth  : units per hour the market absorbs at (near) full price; saturation
--          lowers the price as more of that item was sold in the last hour
--          (all operations share the same market).
-- minLevel : reputation level needed to sell it.
-- heat   : heat added per unit sold (see Config.Heat).
Config.Products = {
    coke_brick       = { category = 'Cocaine',  price = 1000, depth = 14,  minLevel = 0, heat = 3.0 },
    cokebaggy        = { category = 'Cocaine',  price = 125,  depth = 140, minLevel = 0, heat = 0.3 },
    crack_baggy      = { category = 'Cocaine',  price = 90,   depth = 120, minLevel = 1, heat = 0.3 },
    xtcbaggy         = { category = 'Pills',    price = 75,   depth = 120, minLevel = 1, heat = 0.3 },
    oxy              = { category = 'Pills',    price = 55,   depth = 120, minLevel = 1, heat = 0.2 },
    meth             = { category = 'Meth',     price = 110,  depth = 100, minLevel = 2, heat = 0.4 },
    joint            = { category = 'Weed',     price = 40,   depth = 150, minLevel = 0, heat = 0.1 },
    weed_brick       = { category = 'Weed',     price = 800,  depth = 14,  minLevel = 0, heat = 2.5 },
    weed_skunk       = { category = 'Weed',     price = 42,   depth = 160, minLevel = 0, heat = 0.1 },
    weed_whitewidow  = { category = 'Weed',     price = 48,   depth = 160, minLevel = 0, heat = 0.1 },
    weed_purplehaze  = { category = 'Weed',     price = 50,   depth = 160, minLevel = 0, heat = 0.1 },
    weed_ogkush      = { category = 'Weed',     price = 52,   depth = 160, minLevel = 1, heat = 0.1 },
    weed_amnesia     = { category = 'Weed',     price = 52,   depth = 160, minLevel = 1, heat = 0.1 },
    weed_ak47        = { category = 'Weed',     price = 50,   depth = 160, minLevel = 1, heat = 0.1 },
}

-- Items crafted from vbrp-drugcreator recipes (read from its DB) are added as
-- products automatically, priced by the lab's drug type. Staff choose which
-- item a recipe produces, so this is a flat per-type price, not per item.
Config.DrugCreatorPrices = {
    joint = 40,
    pill = 70,
    powder = 90,
    liquid = 60,
    syringe = 80,
}
Config.DrugCreatorDefaults = { depth = 120, minLevel = 0, heat = 0.2, fallbackPrice = 50 }

-- Supplies are bought into the operation stock with the player's cash. They
-- are a pure money sink and are the inputs for processing and for the
-- drugcreator labs (labs consume 'chemicals' from the player's inventory).
-- Price reasoning: a drugcreator pill needs 3 chemicals = $45 and sells for
-- $70 (about +25% after the laundering fee), so the sink bites but pays.
Config.Supplies = {
    { item = 'chemicals',          price = 15, maxPerBuy = 60,  hourlyCap = 240 },
    { item = 'drug_cutting_agent', price = 40, maxPerBuy = 20,  hourlyCap = 60 },
    { item = 'drug_packaging',     price = 5,  maxPerBuy = 100, hourlyCap = 400 },
    { item = 'empty_weed_bag',     price = 3,  maxPerBuy = 100, hourlyCap = 400 },
}

------------------------------------------------------------
-- Processing recipes (server side timers, jobs persist in the DB)
------------------------------------------------------------
-- Value check (base prices, before the 12% fee and level bonuses):
--   cut_coke : in 1000 + 130 supplies = 1130, out 10 x 125 = 1250  (+10%)
--   bag_weed : in 800 + 60 bags = 860,     out 20 x 42  = 840     (-2%, volume play)
--   press_oxy: in 8 x 15 = 120,            out 3 x 55   = 165     (+37%, minus fee ~ +20%)
--   cook_meth: in 12 x 15 = 180,           out 2 x 110  = 220     (+22%, minus fee ~ +8%, level 2)
-- Value added is modest on purpose: the point is a sink for supplies and a
-- way to convert bulk to sellable units, not a money printer.
Config.Recipes = {
    { key = 'cut_coke',  label = 'Cut and bag cocaine', minLevel = 0, timeSec = 120, maxBatches = 5, xp = 4, yieldBonus = true,
      inputs = { coke_brick = 1, drug_cutting_agent = 2, drug_packaging = 10 },
      output = { item = 'cokebaggy', amount = 10 } },
    { key = 'bag_weed',  label = 'Bag weed',            minLevel = 0, timeSec = 90,  maxBatches = 5, xp = 3, yieldBonus = true,
      inputs = { weed_brick = 1, empty_weed_bag = 20 },
      output = { item = 'weed_skunk', amount = 20 } },
    { key = 'press_oxy', label = 'Press oxy',           minLevel = 1, timeSec = 100, maxBatches = 5, xp = 4, yieldBonus = true,
      inputs = { chemicals = 8 },
      output = { item = 'oxy', amount = 3 } },
    { key = 'cook_meth', label = 'Cook meth',           minLevel = 2, timeSec = 180, maxBatches = 4, xp = 6, yieldBonus = true,
      inputs = { chemicals = 12 },
      output = { item = 'meth', amount = 2 } },
}
Config.Processing = {
    baseSlots = 2,        -- concurrent jobs per operation
    slotsPerLevel = { [2] = 1, [4] = 1 }, -- extra slots unlocked at these levels
    maxSlots = 4,
}

------------------------------------------------------------
-- Stock limits
------------------------------------------------------------
Config.Stock = {
    maxPerItem = 2000,   -- units of one item the operation can hold
    maxTransfer = 100,   -- units per deposit / withdraw / distribute action
    maxDistribute = 50,
}

------------------------------------------------------------
-- Menu sales (extra, capped channel next to qb-gangs selling)
------------------------------------------------------------
Config.Sales = {
    maxUnitsPerSale = 25,
    perPlayerCooldownSec = 20,
    -- Laundering / middleman fee taken from every sale. This is the main sink.
    feePct = 12,
    -- Gross sales value one operation may make through the menu per rolling
    -- hour. One solo runner does ~$10k/h in qb-gangs, so this equals ~1.5 runners
    -- of extra capacity no matter how big the crew is.
    hourlyGrossCap = 15000,
    -- Saturation: price multiplier = max(floorMult, 1 - satStrength * soldLastHour / depth)
    satStrength = 0.5,
    floorMult = 0.5,
    -- 'cash' = paid to the seller. 'gang' = paid to the gang account through
    -- qb-management (same call qb-gangs uses for turf income; gangs only).
    payout = 'cash',
    gangLedger = 'checking',
    -- % chance a menu sale sends a ps-dispatch DrugSale alert (qb-gangs uses 35).
    dispatchChance = 25,
}

------------------------------------------------------------
-- Heat / seizure risk (sink)
------------------------------------------------------------
Config.Heat = {
    max = 100,
    decayPerHour = 40,
    seizeThreshold = 50,   -- below this no seizure risk
    maxSeizeChance = 0.30, -- chance per sale at heat 100 (scales linearly from threshold)
    seizeFraction = 0.25,  -- share of the units in that sale that is lost (and not paid)
}

------------------------------------------------------------
-- Reputation / progression. Bonuses are small and capped.
------------------------------------------------------------
Config.Reputation = {
    thresholds = { 0, 400, 1200, 3000, 6000, 10000 }, -- xp needed for level 0..5
    priceBonusPerLevel = 0.02,   priceBonusCap = 0.10,   -- sell price
    yieldBonusPerLevel = 0.02,   yieldBonusCap = 0.10,   -- processing output
    supplyDiscountPerLevel = 0.02, supplyDiscountCap = 0.10,
    xpDailyCap = 4000, -- per operation per 24 h, stops boosting
    xpPerGross = 25,   -- 1 xp per $25 of gross menu sales
    xpExternal = { harvest = 2, process_ext = 3, pickup_ext = 5, sell_ext = 15 }, -- per unit/event
}

------------------------------------------------------------
-- Logging of actions done outside the menu (members involved)
------------------------------------------------------------
-- Zero patch approach: qb-inventory fires 'qb-log:server:CreateLog' with the
-- Reason string of every AddItem/RemoveItem. We read the reasons used by
-- vbrp-drugcreator and qb-gangs. Disable if you apply the optional patches
-- from README instead (then call the LogExternal export).
Config.Hooks = {
    parseInventoryLogs = true,
    -- reason string -> { title = qb-log title, action = vbrp_drug_log action }
    reasons = {
        ['vbrp-drugcreator:harvest'] = { title = 'Item Added',   action = 'harvest' },
        ['vbrp-drugcreator:process'] = { title = 'Item Added',   action = 'process_ext' },
        ['qb-gangs:pickup']          = { title = 'Item Added',   action = 'pickup_ext' },
        ['qb-gangs:sell']            = { title = 'Item Removed', action = 'sell_ext' },
    },
    -- estimated heat per unit for external sales (qb-gangs bricks)
    externalSellHeat = 3.0,
}

-- Foreign resources read (read-only) for production / pricing info.
Config.Integration = {
    gangs = { resource = 'qb-gangs', file = 'config.lua' },
    drugcreator = { resource = 'vbrp-drugcreator', file = 'config.lua' },
    foreignCacheSec = 300,
}

------------------------------------------------------------
-- Logging table retention, rate limits
------------------------------------------------------------
Config.Log = {
    retentionDays = 30,
    maxRows = 50000,
    pruneEveryMin = 60,
    historyPageSize = 25,
}

-- Minimum milliseconds between two calls of the same kind by one player.
Config.RateLimit = {
    read = 400,
    write = 1000,
}

Config.ImageBase = 'nui://qb-inventory/html/images/'
