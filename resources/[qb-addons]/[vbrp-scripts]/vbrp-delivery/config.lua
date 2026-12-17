-- ============================================================================
--  vbrp-delivery  -  configuration (shared: client + server; the SERVER is the only authority)
--  Open activity (no job): rent the depot van, take a route of parcels, deliver door to door.
--  Coordinates are best estimates of real GTA V streets; use /vbrpdeliverypos (admins) to read the real position.
--  Everything marked VERIFY is unconfirmed.
-- ============================================================================
Config = {}

Config.Debug = false
Config.Economy = 'vbrp-economy'
Config.Track = 'delivery'
Config.PayoutSource = 'delivery_route'
Config.Title = 'Delivery'

Config.Depot = {
    label = 'Dispatch Clerk',
    model = 's_m_m_postal_01',
    coords = vec4(78.9, 112.6, 81.2, 160.0),                  -- VERIFY (Vinewood postal depot)
    interactDistance = 2.5,
    blip = { sprite = 478, color = 5, scale = 0.85, name = 'Parcel Depot' },
    vanSpawn = vec4(70.0, 120.5, 79.1, 158.0),                -- VERIFY open ground near the depot
    returnRadius = 40.0,
}

Config.Van = {
    model = 'speedo',
    deposit = 150,                                            -- cash, refunded on return minus damage
    damageFeeMax = 90,
}

Config.Route = {
    baseStops = 3, levelPerExtraStop = 5, maxStops = 8,       -- stops = min(maxStops, baseStops + floor(level / levelPerExtraStop))
    maxSec = 2400,                                            -- an unfinished route expires (van removed, deposit lost)
    deliverMs = 4000,
    stopRadius = 7.0,                                         -- the player must be this close (horizontal) to the stop
    zTolerance = 8.0,
    topSpeed = 45.0,                                          -- m/s; a leg cannot be driven faster (anti teleport)
    leaveSlackSec = 8,
}

Config.Pay = {
    base = 20, perKm = 14,                                    -- per stop: base + legKm * perKm
    levelBonusPerLevel = 0.005, levelBonusMax = 0.15,
    onTimeBonusPct = 0.10, avgSpeed = 14.0, slackSec = 60,    -- on time = leg time <= dist / avgSpeed + slack
    maxPerStop = 75, minPerStop = 15,
    routeBonus = 30,                                          -- paid with the last stop
}

Config.XP = { perStop = 8, routeBonus = 15, rep = 1, generalShare = 0.2 }

Config.Anti = {
    minElapsedFactor = 0.85, nonceTtlExtraSec = 20, startGapMs = 1000, rateWindowSec = 30, rateMax = 12,
    depotReach = 4.0,
}

-- Door-step stops. VERIFY all (they are street-side spots, truck-friendly).
Config.Stops = {
    { id = 's01', label = 'Vinewood Boulevard', coords = vec3(298.0, 180.0, 104.2) },
    { id = 's02', label = 'Eclipse Boulevard', coords = vec3(-777.0, 304.0, 85.7) },
    { id = 's03', label = 'Rockford Plaza', coords = vec3(-198.0, -243.0, 36.4) },
    { id = 's04', label = 'Alta Street', coords = vec3(-37.0, -23.0, 69.0) },
    { id = 's05', label = 'Mirror Park Boulevard', coords = vec3(1051.0, -772.0, 58.0) },
    { id = 's06', label = 'Elgin Avenue', coords = vec3(373.0, -66.0, 67.7) },
    { id = 's07', label = 'Strawberry Avenue', coords = vec3(-45.0, -1446.0, 31.6) },
    { id = 's08', label = 'Forum Drive', coords = vec3(105.0, -1938.0, 20.8) },
    { id = 's09', label = 'Davis Avenue', coords = vec3(165.0, -1708.0, 29.3) },
    { id = 's10', label = 'Carson Avenue', coords = vec3(309.0, -1388.0, 31.8) },
    { id = 's11', label = 'Popular Street', coords = vec3(822.0, -1031.0, 26.4) },
    { id = 's12', label = 'Little Seoul', coords = vec3(-663.0, -854.0, 24.5) },
    { id = 's13', label = 'Del Perro Beach', coords = vec3(-1369.0, -604.0, 29.3) },
    { id = 's14', label = 'Vespucci Boulevard', coords = vec3(-1108.0, -1527.0, 4.7) },
    { id = 's15', label = 'Bay City Avenue', coords = vec3(-1306.0, -1203.0, 4.7) },
    { id = 's16', label = 'Prosperity Street', coords = vec3(-1442.0, -224.0, 49.8) },
    { id = 's17', label = 'West Eclipse Boulevard', coords = vec3(-1190.0, 479.0, 87.0) },
    { id = 's18', label = 'Sandy Shores Main Street', coords = vec3(1858.0, 3748.0, 33.0) },
    { id = 's19', label = 'Grapeseed Main Street', coords = vec3(1695.0, 4776.0, 41.9) },
    { id = 's20', label = 'Paleto Boulevard', coords = vec3(-135.0, 6341.0, 31.5) },
}

Config.Text = {
    needLevel = 'You need delivery level %d for that.',
    tooFar = 'You are too far away.',
    invFull = 'You cannot carry the parcels.',
}
