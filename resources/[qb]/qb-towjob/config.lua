Config = {}

Config.UseTarget = GetConvar('UseTarget', 'false') == 'true'

Config.Debug = false

-- ---------------------------------------------------------------------------
--  Money
-- ---------------------------------------------------------------------------
Config.BailPrice = 250            -- deposit for a tow truck. Refunded to the bank when the truck is handed back.
Config.BailDamageShare = 0.5      -- at most this share of the deposit is kept when the truck comes back wrecked
Config.PayAccount = 'cash'        -- job payouts are paid in this account
Config.PaymentTax = 0             -- % taken from every payout (the old script took 15). 0 = no tax
Config.HourlyCap = 2400           -- max job money one citizen can earn in a rolling hour (counted after payMult). 0 = off

-- Tow trucks the depot hands out. key = model. SERVER spawns it, the client can only pick a key from this list.
Config.Vehicles = {
    ["flatbed"] = "Flatbed",
}

-- ---------------------------------------------------------------------------
--  Career (needs vbrp-careers; without it pay stays flat at x1.0 and XP is skipped)
-- ---------------------------------------------------------------------------
Config.Career = {
    key = 'tow',
    label = 'Towing & Recovery',
    job = 'tow',
    -- grade = job grade moved to on level-up (see jobs_patch.lua). payMult multiplies every payout.
    levels = {
        { xp = 0,    title = 'Trainee',          payMult = 1.00, grade = 0 },
        { xp = 300,  title = 'Driver',           payMult = 1.15, grade = 1 },
        { xp = 1000, title = 'Senior Driver',    payMult = 1.30, grade = 2 },
        { xp = 2500, title = 'Dispatcher-Lead',  payMult = 1.50, grade = 3 },
    },
    failXp = -12,           -- XP lost when an assignment fails after the car was hoisted / the truck was wrecked
    cancelXp = -4,          -- XP lost when a hoisted car is abandoned by cancelling
}

-- ---------------------------------------------------------------------------
--  Locations   (VERIFY = every coordinate below must be visited in game)
-- ---------------------------------------------------------------------------
Config.Locations = {
    ["main"] = {
        label = "Towing HQ",
        coords = vector4(471.39, -1311.03, 29.21, 114.5), -- original coordinate. Walk in = career status / payslip
    },
    ["vehicle"] = {
        label = "Flatbed",
        coords = vector4(489.65, -1331.82, 29.33, 306.5), -- original coordinate. Walk in = truck menu / hand the truck back
    },
    -- the yard (impound) where wrecks are delivered.
    ["dropoff"] = {
        label = "Vehicle Drop Off Location",
        coords = vector3(491.00, -1314.69, 29.25), -- original coordinate
    },
    -- spots for tow trucks. The server uses the first one with no vehicle within Config.Dispatch.bayClearance.
    ["truckbays"] = {
        vector4(489.65, -1331.82, 29.33, 306.5),   -- original spawn point
        vector4(492.03, -1335.04, 29.33, 306.5),   -- VERIFY: computed 4 m to the right of the original bay, may be on a kerb or a wall
        vector4(487.27, -1328.60, 29.33, 306.5),   -- VERIFY: computed 4 m to the left of the original bay
    },
    -- other places a car can be delivered to. dest = key used by Config.Jobs[*].dest
    ["destinations"] = {
        yard = { label = 'Hayes Tow Yard', coords = vector3(491.00, -1314.69, 29.25), blip = 'yard' },
        customs = { label = 'LS Customs (Burton)', coords = vector3(-337.38, -136.92, 38.57), blip = 'customs' }, -- VERIFY: approximate entrance of the Burton workshop
    },
    -- breakdown / wreck locations (original 40 points). The target car is spawned by the server when the driver gets close.
    -- VERIFY: some of these were chosen for client spawning and may sit on a pavement or a wall; remove any that look wrong.
    ["towspots"] = {
        [1] =  { coords = vector3(-2480.8720703125, -211.96409606934, 17.397672653198)},
        [2] =  { coords = vector3(-2723.392578125, 13.207388877869, 15.12806892395)},
        [3] =  { coords = vector3(-3169.6235351563, 976.18127441406, 15.038360595703)},
        [4] =  { coords = vector3(-3139.7568359375, 1078.7182617188, 20.189767837524)},
        [5] =  { coords = vector3(-1656.9357910156, -246.16479492188, 54.510955810547)},
        [6] =  { coords = vector3(-1586.6560058594, -647.56115722656, 29.441320419312)},
        [7] =  { coords = vector3(-1036.1470947266, -491.05856323242, 36.214912414551)},
        [8] =  { coords = vector3(-1029.1884765625, -475.53167724609, 36.416831970215)},
        [9] =  { coords = vector3(75.212287902832, 164.8522644043, 104.69123077393)},
        [10] = { coords = vector3(-534.60491943359, -756.71801757813, 31.599143981934)},
        [11] = { coords = vector3(487.24212646484, -30.827201843262, 88.856712341309)},
        [12] = { coords = vector3(-772.20111083984, -1281.8114013672, 4.5642876625061)},
        [13] = { coords = vector3(-663.84173583984, -1206.9936523438, 10.171216011047)},
        [14] = { coords = vector3(719.12451171875, -767.77545166016, 24.892364501953)},
        [15] = { coords = vector3(-970.95465087891, -2410.4453125, 13.344270706177)},
        [16] = { coords = vector3(-1067.5234375, -2571.4064941406, 13.211874008179)},
        [17] = { coords = vector3(-619.23968505859, -2207.2927246094, 5.5659561157227)},
        [18] = { coords = vector3(1192.0831298828, -1336.9086914063, 35.106426239014)},
        [19] = { coords = vector3(-432.81033325195, -2166.0505371094, 9.8885231018066)},
        [20] = { coords = vector3(-451.82403564453, -2269.34765625, 7.1719741821289)},
        [21] = { coords = vector3(939.26702880859, -2197.5390625, 30.546691894531)},
        [22] = { coords = vector3(-556.11486816406, -1794.7312011719, 22.043060302734)},
        [23] = { coords = vector3(591.73504638672, -2628.2197265625, 5.5735430717468)},
        [24] = { coords = vector3(1654.515625, -2535.8325195313, 74.491394042969)},
        [25] = { coords = vector3(1642.6146240234, -2413.3159179688, 93.139915466309)},
        [26] = { coords = vector3(1371.3223876953, -2549.525390625, 47.575256347656)},
        [27] = { coords = vector3(383.83779907227, -1652.8695068359, 37.278503417969)},
        [28] = { coords = vector3(27.219129562378, -1030.8818359375, 29.414621353149)},
        [29] = { coords = vector3(229.26435852051, -365.91101074219, 43.750762939453)},
        [30] = { coords = vector3(-85.809432983398, -51.665500640869, 61.10591506958)},
        [31] = { coords = vector3(-4.5967531204224, -670.27124023438, 31.85863494873)},
        [32] = { coords = vector3(-111.89884185791, 91.96940612793, 71.080169677734)},
        [33] = { coords = vector3(-314.26129150391, -698.23309326172, 32.545776367188)},
        [34] = { coords = vector3(-366.90979003906, 115.53963470459, 65.575706481934)},
        [35] = { coords = vector3(-592.06726074219, 138.20733642578, 60.074813842773)},
        [36] = { coords = vector3(-1613.8572998047, 18.759860992432, 61.799819946289)},
        [37] = { coords = vector3(-1709.7995605469, 55.105819702148, 65.706237792969)},
        [38] = { coords = vector3(-521.88830566406, -266.7805480957, 34.940990447998)},
        [39] = { coords = vector3(-451.08666992188, -333.52026367188, 34.021533966064)},
        [40] = { coords = vector3(322.36480712891, -1900.4990234375, 25.773607254028)},
    },
}

-- ---------------------------------------------------------------------------
--  Dispatch rules
-- ---------------------------------------------------------------------------
Config.Dispatch = {
    requestCooldown = 20,        -- seconds between two dispatch requests of one driver
    cancelCooldown = 45,         -- extra wait after cancelling an assignment
    minSpotDistance = 300.0,     -- a new call is at least this far from the driver (falls back to any spot)
    recentSpots = 6,             -- a driver does not get the same spot again within this many calls
    spawnRadius = 200.0,         -- the target car is created by the server when the driver is this close (2D)
    bayClearance = 2.5,          -- a truck bay / call scene must be free of vehicles within this radius
    destRadius = 18.0,           -- the truck AND the car must be this close (2D) to the destination to hand over
    destZTolerance = 8.0,
    hoistRange = 12.0,           -- truck to target when hoisting (3D, server measured)
    playerTruckRange = 40.0,     -- the driver must be this close to the truck when hoisting / unhoisting
    hoistMs = 5000,              -- progress bar length for hoist / unhoist
    minElapsedFactor = 0.85,     -- the client must have waited this share of a progress bar (server clock)
    assistRange = 4.5,           -- roadside assist: distance on foot to the car
    targetMovedFail = 90.0,      -- target moved this far from its spot before being hoisted = somebody took it
    cargoLostDistance = 28.0,    -- hoisted car is this far from the truck = it fell off
    failTruckBody = 300,         -- tow truck body health (0-1000) below this = assignment failed (truck wrecked)
    failTargetBody = 80,         -- target body health at or below this (or dead) = beyond recovery
    towMinTravelShare = 0.5,     -- driven distance with the car hoisted must be at least this share of the straight line to the destination
    maxPlausibleSpeed = 70.0,    -- m/s; larger position jumps between two checks are not counted as driving
    tick = 1500,                 -- ms between supervisor checks (server side, one loop for everybody)
    nonceTtl = 90,               -- seconds a progress-bar ticket stays valid
}

Config.Pay = {
    perKm = 10,                  -- $ per km driven with the car hoisted (server measured, before payMult)
    perKmMax = 40,               -- max $ from distance on one tow
    speedFraction = 0.55,        -- finished within this share of the time limit = speed bonus
    speedBonus = 0.15,           -- +15% of the job pay
    careBonus = 0.15,            -- +15% when the car lost no more than careLoss body health on the way
    careLoss = 40,               -- body health points (0-1000)
    conditionTolerance = 80,     -- damage up to this is free of penalty
    conditionMaxLoss = 500,      -- damage at/above this pays only minFactor
    minFactor = 0.5,
    streakPer = 0.02,            -- +2% per completed assignment in a row (memory only) ...
    streakMax = 5,               -- ... up to 5
}

Config.Reward = {
    item = 'cryptostick',        -- VERIFY the item exists in qb-core/shared/items.lua, otherwise nothing is given
    chance = 10,                 -- % per completed TOW (not assists)
    perHour = 3,                 -- max per citizen per rolling hour
}

-- ---------------------------------------------------------------------------
--  Assignment pool
--  kind 'tow'    : hoist the car and deliver it to dest ('yard' or 'customs', see Config.Locations.destinations)
--  kind 'assist' : roadside assist on foot (no towing). task decides the animation / label
--  weight = relative chance, minLevel = career level needed (level 1 when vbrp-careers is missing)
--  pay = base $ (before distance pay, bonuses and payMult), xp = career XP, minutes = time limit
--  damage = how wrecked the car looks (0-1, client side cosmetics; payment is measured from health at hoist time)
--  strict = condition penalty starts earlier / care bonus needs less damage (valuable cars)
-- ---------------------------------------------------------------------------
Config.Jobs = {
    { key = 'breakdown_compact', kind = 'tow', label = 'Breakdown - compact car', weight = 20, minLevel = 1, pay = 85,  xp = 22, minutes = 16, dest = 'yard',    damage = 0.0, engine = 'smoke',
      models = { 'blista', 'panto', 'issi2', 'brioso' } },
    { key = 'breakdown_sedan',   kind = 'tow', label = 'Breakdown - sedan',        weight = 20, minLevel = 1, pay = 100, xp = 25, minutes = 16, dest = 'customs', damage = 0.0, engine = 'smoke',
      models = { 'asea', 'premier', 'ingot', 'stanier', 'fugitive', 'intruder' } },
    { key = 'breakdown_suv',     kind = 'tow', label = 'Breakdown - SUV',          weight = 12, minLevel = 1, pay = 118, xp = 28, minutes = 18, dest = 'customs', damage = 0.0, engine = 'smoke',
      models = { 'baller', 'granger', 'dubsta', 'landstalker', 'cavalcade' } },
    { key = 'breakdown_van',     kind = 'tow', label = 'Breakdown - van',          weight = 10, minLevel = 2, pay = 135, xp = 30, minutes = 20, dest = 'yard',    damage = 0.0, engine = 'smoke',
      models = { 'speedo', 'burrito3', 'minivan', 'rumpo' } },
    { key = 'wreck_sedan',       kind = 'tow', label = 'Accident - sedan',         weight = 14, minLevel = 1, pay = 125, xp = 32, minutes = 18, dest = 'yard',    damage = 0.6, engine = 'dead',
      models = { 'asea', 'premier', 'ingot', 'stanier', 'fugitive' } },
    { key = 'wreck_suv',         kind = 'tow', label = 'Accident - SUV',           weight = 10, minLevel = 2, pay = 150, xp = 36, minutes = 20, dest = 'yard',    damage = 0.7, engine = 'dead',
      models = { 'baller', 'granger', 'dubsta', 'cavalcade' } },
    { key = 'wreck_pickup',      kind = 'tow', label = 'Accident - pickup',        weight = 8,  minLevel = 2, pay = 160, xp = 38, minutes = 22, dest = 'yard',    damage = 0.7, engine = 'dead',
      models = { 'bison', 'sadler', 'bobcatxl' } },
    { key = 'recovery_sports',   kind = 'tow', label = 'Recovery - sports car',    weight = 7,  minLevel = 3, pay = 190, xp = 45, minutes = 22, dest = 'customs', damage = 0.2, engine = 'smoke', strict = true,
      models = { 'buffalo', 'sultan', 'jester', 'feltzer2', 'carbonizzare' } },
    { key = 'recovery_luxury',   kind = 'tow', label = 'Recovery - luxury car',    weight = 5,  minLevel = 3, pay = 230, xp = 52, minutes = 24, dest = 'customs', damage = 0.1, engine = 'smoke', strict = true,
      models = { 'schafter2', 'cognoscenti', 'windsor', 'oracle2', 'zion' } },

    -- roadside assist side tasks. Short and low paid, they never involve towing.
    { key = 'assist_jump', kind = 'assist', task = 'jump', label = 'Roadside assist - jump start', weight = 10, minLevel = 1, pay = 55, xp = 12, minutes = 10, duration = 9000, damage = 0.0, engine = 'dead',
      models = { 'blista', 'asea', 'premier', 'ingot', 'granger', 'panto' } },
    { key = 'assist_tyre', kind = 'assist', task = 'tyre', label = 'Roadside assist - flat tyre',  weight = 8,  minLevel = 1, pay = 65, xp = 14, minutes = 10, duration = 12000, damage = 0.0, engine = 'ok',
      models = { 'baller', 'dubsta', 'fugitive', 'stanier', 'minivan' } },
    { key = 'assist_fuel', kind = 'assist', task = 'fuel', label = 'Roadside assist - out of fuel', weight = 8,  minLevel = 1, pay = 50, xp = 10, minutes = 10, duration = 8000,  damage = 0.0, engine = 'ok',
      models = { 'blista', 'issi2', 'asea', 'premier', 'speedo' } },
}

-- progress bar text / animation per assist task
Config.AssistTasks = {
    jump = { label = '[E] Jump start the car', progress = 'Connecting the jump leads...', anim = { dict = 'mini@repair', name = 'fixing_a_ped' } },
    tyre = { label = '[E] Change the tyre',    progress = 'Changing the tyre...',         anim = { dict = 'mini@repair', name = 'fixing_a_ped' } },
    fuel = { label = '[E] Pour in fuel',       progress = 'Pouring in fuel...',           anim = { dict = 'mini@repair', name = 'fixing_a_ped' } },
}

-- how a hoisted car is attached to the flatbed (original values)
Config.AttachOffset = vector3(0.0, -2.35, 1.15)
