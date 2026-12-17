Config = {}
Config.UseTarget = GetConvar('UseTarget', 'false') == 'true'
Config.MaxSpikes = 5
Config.HandCuffItem = 'handcuffs'
Config.LicenseRank = 2
Config.ArmoryWhitelist = {}
Config.WhitelistedVehicles = {}
Config.PoliceHelicopter = 'POLMAV'
Config.FuelResource = 'cdn-fuel' -- supports any that has a GetFuel() and SetFuel() export
Config.MaxImpoundFee = 10000 -- upper limit for the depot fee an officer can set when impounding through the job menu (server-enforced)
Config.MaxBillAmount = 10000 -- upper limit for one on-the-spot bill an officer can charge through the job menu (server-enforced)

Config.AmmoLabels = {
    AMMO_PISTOL = '9x19mm parabellum bullet',
    AMMO_SMG = '9x19mm parabellum bullet',
    AMMO_RIFLE = '7.62x39mm bullet',
    AMMO_MG = '7.92x57mm mauser bullet',
    AMMO_SHOTGUN = '12-gauge bullet',
    AMMO_SNIPER = 'Large caliber bullet',
}

Config.Objects = {
    cone = { model = `prop_roadcone02a`, freeze = false },
    barrier = { model = `prop_barrier_work06a`, freeze = true },
    roadsign = { model = `prop_snow_sign_road_06g`, freeze = true },
    tent = { model = `prop_gazebo_03`, freeze = true },
    light = { model = `prop_worklight_03b`, freeze = true },
}

-- The main station positions are saved in the database: move them in game with /placer (resource vbrp-placer).
-- Paleto and the prison are not part of that and stay here.
Config.Locations = {
    duty = {
        VBRP.Get('pj_duty'),
        vector3(-449.811, 6012.909, 31.815),
    },
    vehicle = {
        VBRP.Get('pj_vehicle_1'),
        VBRP.Get('pj_vehicle_2'),
        vector4(-455.39, 6002.02, 31.34, 87.93),
    },
    stash = {
        VBRP.Get('pj_stash'),
    },
    armory = {
        VBRP.Get('pj_armory'),
    },
    locker = {
        VBRP.Get('pj_locker'),
    },
    impound = {
        VBRP.Get('pj_impound'),
        vector3(-436.14, 5982.63, 31.34),
    },
    helicopter = {
        VBRP.Get('pj_helicopter'),
        vector4(-475.43, 5988.353, 31.716, 31.34),
    },
    trash = {
        VBRP.Get('pj_trash'),
    },
    fingerprint = {
        VBRP.Get('pj_fingerprint'),
    },
    evidence = {
        VBRP.Get('pj_evidence_1'),
        VBRP.Get('pj_evidence_2'),
        VBRP.Get('pj_evidence_3'),
    },
    stations = {
        { label = 'Police Station',        coords = VBRP.Get('pj_station_blip') },
        { label = 'Prison',                coords = vector4(1845.903, 2585.873, 45.672, 272.249) },
        { label = 'Police Station Paleto', coords = vector4(-451.55, 6014.25, 31.716, 223.81) },
    },
}

Config.SecurityCameras = {
    hideradar = false,
    cameras = {
        [1] = { label = 'Pacific Bank CAM#1', coords = vector3(257.45, 210.07, 109.08), r = { x = -25.0, y = 0.0, z = 28.05 }, canRotate = false, isOnline = true },
        [2] = { label = 'Pacific Bank CAM#2', coords = vector3(232.86, 221.46, 107.83), r = { x = -25.0, y = 0.0, z = -140.91 }, canRotate = false, isOnline = true },
        [3] = { label = 'Pacific Bank CAM#3', coords = vector3(252.27, 225.52, 103.99), r = { x = -35.0, y = 0.0, z = -74.87 }, canRotate = false, isOnline = true },
        [4] = { label = 'Limited Ltd Grove St. CAM#1', coords = vector3(-53.1433, -1746.714, 31.546), r = { x = -35.0, y = 0.0, z = -168.9182 }, canRotate = false, isOnline = true },
        [5] = { label = "Rob's Liqour Prosperity St. CAM#1", coords = vector3(-1482.9, -380.463, 42.363), r = { x = -35.0, y = 0.0, z = 79.53281 }, canRotate = false, isOnline = true },
        [6] = { label = "Rob's Liqour San Andreas Ave. CAM#1", coords = vector3(-1224.874, -911.094, 14.401), r = { x = -35.0, y = 0.0, z = -6.778894 }, canRotate = false, isOnline = true },
        [7] = { label = 'Limited Ltd Ginger St. CAM#1', coords = vector3(-718.153, -909.211, 21.49), r = { x = -35.0, y = 0.0, z = -137.1431 }, canRotate = false, isOnline = true },
        [8] = { label = '24/7 Supermarkt Innocence Blvd. CAM#1', coords = vector3(23.885, -1342.441, 31.672), r = { x = -35.0, y = 0.0, z = -142.9191 }, canRotate = false, isOnline = true },
        [9] = { label = "Rob's Liqour El Rancho Blvd. CAM#1", coords = vector3(1133.024, -978.712, 48.515), r = { x = -35.0, y = 0.0, z = -137.302 }, canRotate = false, isOnline = true },
        [10] = { label = 'Limited Ltd West Mirror Drive CAM#1', coords = vector3(1151.93, -320.389, 71.33), r = { x = -35.0, y = 0.0, z = -119.4468 }, canRotate = false, isOnline = true },
        [11] = { label = '24/7 Supermarkt Clinton Ave CAM#1', coords = vector3(383.402, 328.915, 105.541), r = { x = -35.0, y = 0.0, z = 118.585 }, canRotate = false, isOnline = true },
        [12] = { label = 'Limited Ltd Banham Canyon Dr CAM#1', coords = vector3(-1832.057, 789.389, 140.436), r = { x = -35.0, y = 0.0, z = -91.481 }, canRotate = false, isOnline = true },
        [13] = { label = "Rob's Liqour Great Ocean Hwy CAM#1", coords = vector3(-2966.15, 387.067, 17.393), r = { x = -35.0, y = 0.0, z = 32.92229 }, canRotate = false, isOnline = true },
        [14] = { label = '24/7 Supermarkt Ineseno Road CAM#1', coords = vector3(-3046.749, 592.491, 9.808), r = { x = -35.0, y = 0.0, z = -116.673 }, canRotate = false, isOnline = true },
        [15] = { label = '24/7 Supermarkt Barbareno Rd. CAM#1', coords = vector3(-3246.489, 1010.408, 14.705), r = { x = -35.0, y = 0.0, z = -135.2151 }, canRotate = false, isOnline = true },
        [16] = { label = '24/7 Supermarkt Route 68 CAM#1', coords = vector3(539.773, 2664.904, 44.056), r = { x = -35.0, y = 0.0, z = -42.947 }, canRotate = false, isOnline = true },
        [17] = { label = "Rob's Liqour Route 68 CAM#1", coords = vector3(1169.855, 2711.493, 40.432), r = { x = -35.0, y = 0.0, z = 127.17 }, canRotate = false, isOnline = true },
        [18] = { label = '24/7 Supermarkt Senora Fwy CAM#1', coords = vector3(2673.579, 3281.265, 57.541), r = { x = -35.0, y = 0.0, z = -80.242 }, canRotate = false, isOnline = true },
        [19] = { label = '24/7 Supermarkt Alhambra Dr. CAM#1', coords = vector3(1966.24, 3749.545, 34.143), r = { x = -35.0, y = 0.0, z = 163.065 }, canRotate = false, isOnline = true },
        [20] = { label = '24/7 Supermarkt Senora Fwy CAM#2', coords = vector3(1729.522, 6419.87, 37.262), r = { x = -35.0, y = 0.0, z = -160.089 }, canRotate = false, isOnline = true },
        [21] = { label = 'Fleeca Bank Hawick Ave CAM#1', coords = vector3(309.341, -281.439, 55.88), r = { x = -35.0, y = 0.0, z = -146.1595 }, canRotate = false, isOnline = true },
        [22] = { label = 'Fleeca Bank Legion Square CAM#1', coords = vector3(144.871, -1043.044, 31.017), r = { x = -35.0, y = 0.0, z = -143.9796 }, canRotate = false, isOnline = true },
        [23] = { label = 'Fleeca Bank Hawick Ave CAM#2', coords = vector3(-355.7643, -52.506, 50.746), r = { x = -35.0, y = 0.0, z = -143.8711 }, canRotate = false, isOnline = true },
        [24] = { label = 'Fleeca Bank Del Perro Blvd CAM#1', coords = vector3(-1214.226, -335.86, 39.515), r = { x = -35.0, y = 0.0, z = -97.862 }, canRotate = false, isOnline = true },
        [25] = { label = 'Fleeca Bank Great Ocean Hwy CAM#1', coords = vector3(-2958.885, 478.983, 17.406), r = { x = -35.0, y = 0.0, z = -34.69595 }, canRotate = false, isOnline = true },
        [26] = { label = 'Paleto Bank CAM#1', coords = vector3(-102.939, 6467.668, 33.424), r = { x = -35.0, y = 0.0, z = 24.66 }, canRotate = false, isOnline = true },
        [27] = { label = 'Del Vecchio Liquor Paleto Bay', coords = vector3(-163.75, 6323.45, 33.424), r = { x = -35.0, y = 0.0, z = 260.00 }, canRotate = false, isOnline = true },
        [28] = { label = "Don's Country Store Paleto Bay CAM#1", coords = vector3(166.42, 6634.4, 33.69), r = { x = -35.0, y = 0.0, z = 32.00 }, canRotate = false, isOnline = true },
        [29] = { label = "Don's Country Store Paleto Bay CAM#2", coords = vector3(163.74, 6644.34, 33.69), r = { x = -35.0, y = 0.0, z = 168.00 }, canRotate = false, isOnline = true },
        [30] = { label = "Don's Country Store Paleto Bay CAM#3", coords = vector3(169.54, 6640.89, 33.69), r = { x = -35.0, y = 0.0, z = 5.78 }, canRotate = false, isOnline = true },
        [31] = { label = 'Vangelico Jewelery CAM#1', coords = vector3(-627.54, -239.74, 40.33), r = { x = -35.0, y = 0.0, z = 5.78 }, canRotate = true, isOnline = true },
        [32] = { label = 'Vangelico Jewelery CAM#2', coords = vector3(-627.51, -229.51, 40.24), r = { x = -35.0, y = 0.0, z = -95.78 }, canRotate = true, isOnline = true },
        [33] = { label = 'Vangelico Jewelery CAM#3', coords = vector3(-620.3, -224.31, 40.23), r = { x = -35.0, y = 0.0, z = 165.78 }, canRotate = true, isOnline = true },
        [34] = { label = 'Vangelico Jewelery CAM#4', coords = vector3(-622.57, -236.3, 40.31), r = { x = -35.0, y = 0.0, z = 5.78 }, canRotate = true, isOnline = true },
    },
}

Config.Forensics = {
    ped = { coords = VBRP.Get('pj_forensics_ped'), model = 's_m_m_scientist_01' },
    menuRadius = 2.0,
}

Config.ShootingRange = {
    lanes = {
        { player = VBRP.Get('pj_range_player_1'), target = VBRP.Get('pj_range_target_1') },
        { player = VBRP.Get('pj_range_player_2'), target = VBRP.Get('pj_range_target_2') },
        { player = VBRP.Get('pj_range_player_3'), target = VBRP.Get('pj_range_target_3') },
        { player = VBRP.Get('pj_range_player_4'), target = VBRP.Get('pj_range_target_4') },
        { player = VBRP.Get('pj_range_player_5'), target = VBRP.Get('pj_range_target_5') },
        { player = VBRP.Get('pj_range_player_6'), target = VBRP.Get('pj_range_target_6') },
    },
    targetModel = `prop_target_01a`,
    resetTime = 4000, -- ms before a hit target pops back up
    ammoItem = 'pistol_ammo',
    weapon = 'WEAPON_PISTOL',
    ammoPerRound = 12,
}

-- Police garage, vehicle workshop, and vehicle shop now live in their own
-- resources (qb-policegarage, qb-policevehicleshop) alongside this one.

Config.EnableRadars = true -- alerts for flagged plates
Config.Radars = {
    vector3(1051.42, 331.11, 84.00),
    vector3(544.43, -373.24, 33.14),
    vector3(-2612.10, 2940.81, 16.67),
    vector3(287.94, -517.44, 42.89),
    vector3(2792.73, 4407.68, 48.44),
    vector3(577.11, -1028.32, 37.07),
    vector3(114.83, -797.89, 30.97),
    vector3(74.33, -163.30, 54.67),
    vector3(28.19, -971.05, 28.96),
}

Config.CarItems = {
    [1] = { name = 'heavyarmor', amount = 2, info = {}, type = 'item', slot = 1, },
    [2] = { name = 'empty_evidence_bag', amount = 10, info = {}, type = 'item', slot = 2, },
    [3] = { name = 'police_stormram', amount = 1, info = {}, type = 'item', slot = 3, },
}

-- DUTY KIT: issued automatically when a 'leo' job goes on duty, reclaimed when they go off duty / change job / log in off duty.
-- Only items issued here are taken back (weapons and unique items carry info.issued = 'duty'; stackable items are tracked
-- per character in metadata 'dutykit' and removed up to the issued count). minGrade is optional (job grade level).
-- weapon = true items get a serial + quality from qb-inventory and are un-equipped before they are taken.
-- Do not put carbines/shotguns here: those stay an armory/supervisor decision.
Config.DutyKit = {
    Enabled = true,
    Items = {
        { item = 'weapon_glock22',      amount = 1, weapon = true }, -- PD Glock 22 service pistol (swap for weapon_combatpistol if wanted)
        { item = 'ammo_9mm',            amount = 2 },                 -- 2 spare magazines (1 item = 30 rounds, see qb-weapons Config.AmmoTypes; auto-loaded)
        { item = 'weapon_stungun',      amount = 1, weapon = true },
        { item = 'weapon_nightstick',   amount = 1, weapon = true },
        { item = 'weapon_flashlight',   amount = 1, weapon = true },  -- also needed to search for casings at a scene
        { item = 'handcuffs',           amount = 1 },
        { item = 'radio',               amount = 1 },
        { item = 'armor',               amount = 1 },
        { item = 'empty_evidence_bag',  amount = 5 },                 -- consumed by casing / blood / fingerprint collection
        { item = 'police_tablet',       amount = 1 },                 -- MDT tablet
        { item = 'bodycam',             amount = 1 },                 -- body camera: put on / turn on from the item menu
        { item = 'gsr_kit',             amount = 2 },                 -- gunshot residue swab tests
    },
}

-- GUNSHOT RESIDUE: players report their own shots (rate limited, server stores the time). An on-duty officer uses a
-- gsr_kit on the nearest player; positive if that player fired within WindowMinutes and was not cleared.
Config.GSR = {
    Enabled = true,
    WindowMinutes = 30,
    Range = 3.0,          -- metres, checked on the server
    ConsumeKit = true,    -- one kit per test
    UseCooldownMs = 3000, -- per officer
    ReportMinIntervalMs = 1500, -- server-side limit on shot reports per player
}

-- Grade numbers below line up with qb-core's lspd ladder:
-- 0 Cadet, 1 Recruit, 2-4 Officer I-III, 5 FTO, 6-8 Detective I-III,
-- 9-10 Sergeant I-II, 11-12 Lieutenant I-II, 13-14 Captain I-II,
-- 15 Commander, 16 Deputy Chief, 17 Assistant Chief, 18 Chief of Police.
-- MenuGarage() unions every grade from 0 up to the player's grade, so a
-- vehicle listed at grade N is available to that grade and everything above it.
-- 2023 Liberty 1 Mega Pack (see [qb-vehicles]/[lspd]) replaces the vanilla stock models below,
-- matching qb-policevehicleshop/config.lua and qb-policegarage/config.lua's grade tiers.
Config.AuthorizedVehicles = {
    [0] = {
        ['11cvpi'] = '2011 Crown Victoria',
        ['10charger'] = '2010 Charger',
        ['14charger'] = '2014 Charger',
        ['02tahoe'] = '2002 Tahoe',
        ['13FPIU'] = '2013 Police Interceptor Utility',
        ['14tahoe'] = '2014 Tahoe',
    },
    [2] = {
        policeb = 'Patrol Motorcycle',
        ['18charger'] = '2018 Charger',
        ['16FPIU'] = '2016 Police Interceptor Utility',
        ['18tahoe'] = '2018 Tahoe',
        ['18fpis'] = '2018 Police Interceptor Sedan',
    },
    [6] = {
        ['20FPIU'] = '2020 Police Interceptor Utility',
        ['21durango'] = '2021 Durango',
        ['14f250'] = '2014 F250',
        ['16rams'] = '2016 Ram',
        ['18f150'] = '2018 F150',
    },
    [9] = {
        ['newtahoe'] = '2021 Tahoe',
        ['15expedition'] = '2015 Expedition',
        gator = 'K9/Utility Gator',
    },
    [11] = {
        riot = 'SWAT Riot Van',
    },
    [13] = {
        riot2 = 'SWAT APC',
    },
}

-- 2023 Liberty 1 Mega Pack default extras per model, applied automatically whenever the
-- vehicle spawns (rank-gated via Config.AuthorizedVehicles above; the extras profile itself
-- is keyed by model since a given car is only ever issued at one grade tier anyway).
-- Extra legend (see [qb-vehicles]/[lspd]/lspd_18charger/ulc.lua for the full writeup):
--   1 lightbar   2 pushbar   3 pushbar lights off   4 cruise lights   7 visor lights
--   8/10 rear+front lightbar (slaved to 1)   9 grille/headlight/fog off   12 visor emissive (slaved to 7)
-- Patrol-tier cars (grade 0-2): lightbar + pushbar on, everything else left at model default.
-- Supervisor-tier cars (grade 6+): also enables visor lights for a fuller light package.
-- QBCore.Shared.SetDefaultVehicleExtras turns OFF every extra first, then applies exactly
-- what's listed here - unlisted extras (5 wobble antenna, 6 side runners, 11 spotlight) stay
-- off by default and are still manually controllable in-game via ULC/trainer.
local patrolExtras = { ['1'] = true, ['2'] = true }
local supervisorExtras = { ['1'] = true, ['2'] = true, ['7'] = true }

Config.VehicleSettings = {
    -- --- Sedans ---
    ['11cvpi']    = { extras = patrolExtras },
    ['10charger'] = { extras = patrolExtras },
    ['14charger'] = { extras = patrolExtras },
    ['18charger'] = { extras = patrolExtras },

    -- --- SUVs / Interceptor Utilities ---
    ['02tahoe']      = { extras = patrolExtras },
    ['13FPIU']       = { extras = patrolExtras },
    ['14tahoe']      = { extras = patrolExtras },
    ['16FPIU']       = { extras = patrolExtras },
    ['18tahoe']      = { extras = patrolExtras },
    ['18fpis']       = { extras = patrolExtras },
    ['20FPIU']       = { extras = supervisorExtras },
    ['21durango']    = { extras = supervisorExtras },
    ['newtahoe']     = { extras = supervisorExtras },
    ['15expedition'] = { extras = supervisorExtras },

    -- --- Trucks ---
    ['14f250'] = { extras = supervisorExtras },
    ['16rams'] = { extras = supervisorExtras },
    ['18f150'] = { extras = supervisorExtras },

    -- --- Utility / SWAT ---
    ['gator'] = { extras = supervisorExtras },
    ['riot']  = { extras = { ['1'] = true, ['2'] = true } },
    ['riot2'] = { extras = { ['1'] = true, ['2'] = true } },
}
