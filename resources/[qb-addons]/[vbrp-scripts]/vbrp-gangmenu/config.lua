Config = {}

------------------------------------------------------------
-- Opening
------------------------------------------------------------
Config.Command = 'gangmenu'
-- Optional key. RegisterKeyMapping is registered with NO default key; players bind it in Settings > Key Bindings > FiveM.
Config.KeyMapping = { enabled = true, description = 'Open gang menu' }

-- Gangs from QBCore.Shared.Gangs that never get a menu ('none' is always excluded).
Config.ExcludedGangs = {}

-- Fuel resource used when spawning gang vehicles (export SetFuel/GetFuel). Calls are wrapped in pcall.
Config.FuelResource = 'cdn-fuel'

------------------------------------------------------------
-- Permissions
-- Order here is the order shown in the UI. The boss grade (isboss in Shared.Gangs) always has all of them.
------------------------------------------------------------
Config.Permissions = {
    { key = 'invite',             label = 'Invite members',      desc = 'Invite nearby players without a gang.' },
    { key = 'remove',             label = 'Remove members',      desc = 'Remove members of a lower rank.' },
    { key = 'promote',            label = 'Promote',             desc = 'Raise a lower-ranked member, up to one rank below your own.' },
    { key = 'demote',             label = 'Demote',              desc = 'Lower a lower-ranked member.' },
    { key = 'deposit',            label = 'Deposit funds',       desc = 'Pay money into the gang account.' },
    { key = 'manage_funds',       label = 'Withdraw funds',      desc = 'Withdraw from the gang account within the rank limit.' },
    { key = 'manage_vehicles',    label = 'Manage vehicles',     desc = 'Add vehicles to the gang fleet and recall them.' },
    { key = 'manage_stash',       label = 'Gang stash',          desc = 'Open the gang stash.' },
    { key = 'manage_drugs',       label = 'Drug operations',     desc = 'See drug running and selling operations.' },
    { key = 'manage_territories', label = 'Territories',         desc = 'See capture progress and territory income details.' },
    { key = 'view_logs',          label = 'View logs',           desc = 'Read the gang activity log and fund history.' },
    { key = 'manage_settings',    label = 'Gang settings',       desc = 'Edit the gang description, motto and colour.' },
    { key = 'manage_permissions', label = 'Manage permissions',  desc = 'Edit rank names and permissions of lower ranks.' },
}

-- Defaults by grade LEVEL. A grade uses the entry with the highest level that is <= its own level, so new grades added
-- to Shared.Gangs work without touching this file. Per-gang overrides: Config.Gangs.<gang>.ranks[level]; database
-- overrides (edited in the menu) win over both.
Config.DefaultRankPermissions = {
    [0] = { 'deposit' },
    [1] = { 'deposit', 'invite', 'manage_stash' },
    [2] = { 'deposit', 'invite', 'remove', 'promote', 'demote', 'manage_stash', 'manage_vehicles', 'manage_drugs',
            'manage_territories', 'view_logs', 'manage_funds' },
}

------------------------------------------------------------
-- Members
------------------------------------------------------------
Config.MaxMembers = 40            -- per gang
Config.Invite = {
    maxDistance = 25.0,           -- target must be this close to the inviter (server checked)
    expireSeconds = 60,
    declineCooldownSeconds = 30,  -- the same target cannot be invited again for this long after declining/timing out
    startGrade = nil,             -- nil = the lowest grade of the gang
}
Config.Boss = {
    allowPromoteToBoss = true,    -- a boss may promote someone to a boss grade
}
Config.MemberListLimit = 200

------------------------------------------------------------
-- Funds (uses the qb-management gang ledger, org type 'gang')
------------------------------------------------------------
Config.Funds = {
    ledger = 'checking',          -- must match qb-gangs Config.Turf.incomeLedger and be in qb-management Config.Ledgers
    accounts = { 'cash', 'bank' },-- accounts a player may pay from / receive to
    minAmount = 1,
    maxDeposit = 250000,          -- per transaction
    maxWithdraw = 50000,          -- per transaction
    cooldownSeconds = 5,          -- per player between two money transactions
    gangDailyLimit = 150000,      -- total withdrawn by the whole gang per rolling 24h (0 = no limit)
    bossDailyLimit = 100000,      -- per boss per rolling 24h
    maxRankDailyLimit = 100000,   -- ceiling for limits set in the menu
    -- per-member rolling 24h limit by grade level (same "highest level <= grade" lookup as permissions)
    rankDailyLimits = { [0] = 0, [1] = 0, [2] = 25000 },
    balanceVisibleToAll = true,   -- false = only members with deposit/manage_funds/view_logs see the balance
    historyLimit = 50,
}

------------------------------------------------------------
-- Stash (qb-inventory, id gang_<name>)
------------------------------------------------------------
Config.Stash = {
    slots = 60,
    weight = 400000,
    slotsPerLevel = 0,            -- extra slots per gang level above 1
    weightPerLevel = 0,
    distance = 3.0,               -- server side distance check to a configured stash location
    requireLocation = true,       -- true: only openable next to Config.Gangs.<gang>.stash
    openCooldownMs = 1500,
    targetRadius = 1.0,
}

------------------------------------------------------------
-- Vehicles (player_vehicles, garage = gang_<name>)
------------------------------------------------------------
Config.Vehicles = {
    ownerPrefix = 'GANG',         -- citizenid stored for fleet rows is prefix + upper(gang) cut to 11 chars (keeps them out of personal garages)
    defaultFleetSize = 3,         -- per model, unless the vehicle overrides fleetSize
    priceFactor = 0.0,            -- fraction of the shared-vehicle price charged to the gang account when registering a unit (0 = free); an entry may set price
    maxDistance = 40.0,           -- garage actions further than this from Config.Gangs.<gang>.garage.menu are refused
    takeOutCooldownSeconds = 8,
    claimSeconds = 20,
    bayClearance = 3.0,
    bayHoldMs = 4000,
    outsideGraceSeconds = 180,
    reconcileIntervalSeconds = 120,
    abandonedAfterSeconds = 900,
    maxPropsBytes = 60000,
    categories = {
        { key = 'street',  label = 'Street' },
        { key = 'muscle',  label = 'Muscle' },
        { key = 'bikes',   label = 'Bikes' },
        { key = 'utility', label = 'Utility' },
    },
    -- Used by every gang that has no list of its own (Config.Gangs.<gang>.vehicles). Fields: model (must exist in
    -- qb-core shared vehicles), label, category, minGrade, minLevel (gang level), fleetSize, price, liveries = { ... }.
    default = {
        { model = 'sultan',   label = 'Karin Sultan',    category = 'street',  minGrade = 1, minLevel = 1 },
        { model = 'buccaneer',label = 'Albany Buccaneer',category = 'muscle',  minGrade = 1, minLevel = 1 },
        { model = 'faggio',   label = 'Pegassi Faggio',  category = 'bikes',   minGrade = 0, minLevel = 1, fleetSize = 4 },
        { model = 'burrito3', label = 'Declasse Burrito',category = 'utility', minGrade = 2, minLevel = 2, fleetSize = 2 },
    },
}

------------------------------------------------------------
-- Reputation and levels
------------------------------------------------------------
Config.Rep = {
    hourlyCap = 300,              -- positive rep a gang can earn per rolling hour
    dailyCap = 1200,              -- ... per rolling 24 hours
    sources = {                   -- amounts granted by the qb-gangs hooks
        turfCapture = 150,
        turfIncome = 10,          -- rep per owned turf, each time qb-gangs pays territory income
        drugSale = 5,
    },
    maxPerCall = 1000,            -- hard ceiling for one AddRep call
}

Config.Levels = {
    { level = 1,  rep = 0,     title = 'Street Crew',      unlocks = { 'Gang account', 'Stash' } },
    { level = 2,  rep = 250,   title = 'Block Runners',    unlocks = { 'Utility vehicles' } },
    { level = 3,  rep = 750,   title = 'Neighbourhood Name' },
    { level = 4,  rep = 1750,  title = 'Established Set' },
    { level = 5,  rep = 3500,  title = 'District Power' },
    { level = 6,  rep = 6500,  title = 'Feared Name' },
    { level = 7,  rep = 11000, title = 'Citywide Outfit' },
    { level = 8,  rep = 18000, title = 'Syndicate' },
    { level = 9,  rep = 28000, title = 'Old Money' },
    { level = 10, rep = 42000, title = 'Untouchable' },
}

------------------------------------------------------------
-- Logs
------------------------------------------------------------
Config.Logs = {
    retentionDays = 60,
    pageSize = 25,
    -- actions shown in the dashboard feed to every member (everything else needs view_logs)
    publicActions = { member_joined = true, member_left = true, level_up = true, turf_captured = true, member_promoted = true },
}

------------------------------------------------------------
-- Rate limits (server side, per player)
------------------------------------------------------------
Config.RateLimit = {
    burst = 14,                   -- requests allowed ...
    windowMs = 5000,              -- ... per window
    mutateMs = 600,               -- min interval between two state-changing requests
}

------------------------------------------------------------
-- Per-gang data. Anything not listed here uses the defaults above. Gangs come from QBCore.Shared.Gangs.
-- The coordinates below are PLACEHOLDERS taken from the qb-gangs turf list: move them to the real HQ before going live.
--   stash  = vector3 (one or a list of vector3)
--   garage = { menu = vector4, spawns = { vector4, ... } }
--   vehicles = { ... } replaces Config.Vehicles.default for that gang
--   color = '#rrggbb' default accent
--   maxMembers, ranks = { [level] = { label = '', permissions = { 'invite' }, withdrawLimit = 0 } }
------------------------------------------------------------
Config.Gangs = {
    families = {
        color = '#3fa34d',
        stash = vector3(89.0, -1955.0, 20.8),
        garage = { menu = vector4(92.0, -1950.0, 20.8, 320.0),
                   spawns = { vector4(97.0, -1944.0, 20.8, 320.0), vector4(101.0, -1940.0, 20.8, 320.0) } },
    },
    ballas = {
        color = '#8a5cd6',
        stash = vector3(105.0, -1729.0, 29.3),
        garage = { menu = vector4(108.0, -1725.0, 29.3, 50.0),
                   spawns = { vector4(113.0, -1720.0, 29.3, 50.0), vector4(117.0, -1716.0, 29.3, 50.0) } },
    },
    vagos = {
        color = '#e0b43a',
        stash = vector3(823.0, -1290.0, 26.2),
        garage = { menu = vector4(826.0, -1286.0, 26.2, 0.0),
                   spawns = { vector4(831.0, -1281.0, 26.2, 0.0), vector4(835.0, -1277.0, 26.2, 0.0) } },
    },
    cartel = {
        color = '#d9604a',
        stash = vector3(1350.0, -1385.0, 34.9),
        garage = { menu = vector4(1353.0, -1381.0, 34.9, 80.0),
                   spawns = { vector4(1358.0, -1376.0, 34.9, 80.0), vector4(1362.0, -1372.0, 34.9, 80.0) } },
    },
    triads = {
        color = '#d94a6a',
        stash = vector3(-1223.0, -1481.0, 4.5),
        garage = { menu = vector4(-1220.0, -1477.0, 4.5, 30.0),
                   spawns = { vector4(-1215.0, -1472.0, 4.5, 30.0), vector4(-1211.0, -1468.0, 4.5, 30.0) } },
    },
    lostmc = {
        color = '#6ea8fe',
        stash = vector3(370.0, 325.0, 103.6),
        garage = { menu = vector4(373.0, 329.0, 103.6, 250.0),
                   spawns = { vector4(378.0, 334.0, 103.6, 250.0), vector4(382.0, 338.0, 103.6, 250.0) } },
    },
}
