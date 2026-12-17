Config = {}

-- gangs eligible for turf/drug gameplay (matches QBCore.Shared.Gangs keys, excludes 'none')
Config.Gangs = { 'lostmc', 'ballas', 'vagos', 'cartel', 'families', 'triads' }

------------------------------------------------------------
-- Turf wars
------------------------------------------------------------

Config.Turf = {
    captureRadius = 40.0,
    minPlayersToCapture = 2, -- gang members required inside the zone to make capture progress tick
    captureTimeSeconds = 120, -- time an uncontested capture takes
    checkInterval = 5000, -- ms between capture progress ticks
    incomeInterval = 15, -- minutes between turf income payouts
    incomePerTurf = 750, -- $ paid to the owning gang's account per owned turf, per payout
    incomeLedger = 'checking', -- qb-management ledger (orgType 'gang') that receives turf income; must be in qb-management Config.Ledgers
    presenceSlack = 10.0, -- extra metres beyond captureRadius the server tolerates when verifying a reported presence
}

Config.Turfs = {
    { name = 'Vespucci Canals', coords = vector3(-1223.0, -1481.0, 4.5) },
    { name = 'Davis',           coords = vector3(105.0, -1729.0, 29.3) },
    { name = 'Grove Street',    coords = vector3(89.0, -1955.0, 20.8) },
    { name = 'La Mesa',         coords = vector3(823.0, -1290.0, 26.2) },
    { name = 'El Burro Heights',coords = vector3(1350.0, -1385.0, 34.9) },
    { name = 'Vinewood',        coords = vector3(370.0, 325.0, 103.6) },
}

-- fast lookup set built from Config.Turfs, used by server to validate reported turf names
Config.TurfNames = {}
for _, turf in ipairs(Config.Turfs) do
    Config.TurfNames[turf.name] = true
end

------------------------------------------------------------
-- Drug running / selling loop
------------------------------------------------------------

Config.Drugs = {
    item = 'coke_brick', -- must exist in qb-core/shared/items.lua
    packageWeight = 1, -- how many packages one pickup run yields
    pickupTime = 8000, -- ms progress bar for grabbing a package
    sellTime = 6000, -- ms progress bar for selling a package
    sellPriceMin = 800,
    sellPriceMax = 1400,
    pickupCooldown = 300, -- seconds before the same pickup point can be used again
    sellCooldown = 60, -- seconds between sells at the same sell point (per player)
    dispatchChance = 35, -- % chance a sell triggers a ps-dispatch SuspiciousActivity alert
    pickupRange = 5.0, -- max metres from a Config.DrugPickups point the server accepts a pickup (target distance + slack)
    sellRange = 6.0, -- max metres from a Config.DrugSellPoints point the server accepts a sale
}

Config.DrugPickups = {
    vector3(925.0, -1235.0, 27.2),
    vector3(-1168.0, -1571.0, 4.6),
    vector3(1698.0, 4924.0, 42.0),
}

Config.DrugSellPoints = {
    vector3(-31.0, -1435.0, 30.9),   -- south-central Los Santos
    vector3(-2966.0, 483.0, 15.2),   -- west coast highway / Pacific Bluffs
}
