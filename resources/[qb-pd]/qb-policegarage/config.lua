Config = {}

Config.GarageKey = 'policegarage' -- value stored in player_vehicles.garage for vehicles parked here
-- Positions are saved in the database: move them in game with /placer (resource vbrp-placer), not here.
Config.MenuLocation = VBRP.Get('pg_menu')
Config.SpawnPoints = VBRP.GetList('pg_bays')
-- Where officers return (depot) a police vehicle: drive the car in and press [E]. Saved in the database, move it with /placer.
-- When it was never placed the garage terminal spot is used, so storing keeps working as before.
Config.StoreLocation = VBRP.Get('pg_store')
if Config.StoreLocation.x == 0.0 and Config.StoreLocation.y == 0.0 then Config.StoreLocation = Config.MenuLocation end
Config.StoreZone = VBRP.GetSize('pg_store', { length = 5.0, width = 4.0, height = 3.0 })

-- Names floating above the garage spots (a ground ring plus a small card), drawn for on-duty police only
Config.Labels = {
    Enabled = true,
    DrawDistance = 28.0,
    Take  = { title = 'POLICE GARAGE', sub = 'Take out a vehicle' },
    Store = { title = 'VEHICLE DEPOT', sub = 'Drive in to return your vehicle' },
    Bay   = { title = 'BAY', sub = nil },     -- 'BAY 1', 'BAY 2' ... above each parking bay; set Bay = false to hide them
}
Config.FuelResource = 'cdn-fuel'

-- Client side: the [E] prompt only shows inside this box around Config.MenuLocation (metres, rotated with its heading)
-- and the fleet panel closes by itself if the officer walks further than CloseDistance away from it.
Config.Zone = VBRP.GetSize('pg_menu', { length = 3.0, width = 3.0 }) -- resized with the arrow keys in /placer
Config.CloseDistance = 8.0

-- Server side rules (every one of these is enforced by the server, the client only mirrors them for the UI)
Config.MaxDistance = 40.0            -- garage actions from officers (or vehicles being stored) further than this from Config.MenuLocation are rejected
Config.MaxIssuedPerModel = 4         -- fleet size per model: a new vehicle is only registered while fewer than this exist (a vehicle can override it with fleetSize)
Config.OutsideGraceSeconds = 180     -- a freshly taken-out vehicle is never treated as lost within this many seconds
Config.ReconcileIntervalSeconds = 120 -- how often vehicles that disappeared from the world are returned to the fleet
Config.AbandonedAfterSeconds = 900   -- an unoccupied vehicle whose officer has been offline this long is returned to the fleet
Config.MaxPropsBytes = 60000         -- reject saved vehicle properties larger than this
Config.TakeOutCooldownSeconds = 8    -- minimum time between two successful take-outs by the same officer
Config.ClaimSeconds = 20             -- how long an officer has to spawn a vehicle after the server released it to them
Config.BayClearance = 3.0            -- a spawn point counts as occupied when any vehicle is within this many metres of it
Config.BayHoldMs = 4000              -- a spawn point stays reserved this long after its vehicle spawned, so a second officer cannot be handed the same bay
Config.RateLimitMs = {               -- minimum time between two requests of the same kind from one officer
    fleet = 500,
    take = 1500,
    store = 1000,
    recall = 2000,
}

-- Vehicles are issued to the job named in `department` (default Config.DefaultDepartment). A vehicle can list several
-- jobs with `jobs = { 'lspd', 'fbi' }`. Set EnforceDepartment to false to let every law enforcement job use the garage.
Config.EnforceDepartment = true
Config.DefaultDepartment = 'lspd'

-- Stored units whose model is not in Config.Vehicles have no rank requirement to check. They are hidden and refused
-- unless this is true.
Config.AllowUnlistedStored = false

Config.WorkshopLocation = VBRP.Get('pg_workshop')
Config.WorkshopRadius = 8.0

-- Shared schema, also used by qb-policevehicleshop: { key, label, description }
Config.Categories = {
    { key = 'patrol',      label = 'Patrol',      description = 'Marked patrol units for general enforcement and calls for service.' },
    { key = 'slicktop',    label = 'Slicktop',    description = 'Marked units without a roof lightbar, for traffic enforcement. Issued to experienced officers.' },
    { key = 'supervisor',  label = 'Supervisor',  description = 'Command and field supervisor vehicles.' },
    { key = 'unmarked',    label = 'Unmarked',    description = 'Plainclothes and detective vehicles.' },
    { key = 'motorcycle',  label = 'Motorcycle',  description = 'Motorcycle units for traffic and escort duty.' },
    { key = 'specialized', label = 'Specialized', description = 'SWAT, riot, utility and other support vehicles.' },
}

-- Default extras applied the first time a vehicle with no saved extras is taken out, resolved per vehicle:
--   1. the vehicle's own `defaultExtras` (a table, or false for "leave the model alone"), otherwise
--   2. the entry for its category below.
-- A table turns every extra of the model off and then turns the listed ones on. `false` leaves the model's own extras
-- untouched, which is what the Ultimate Lighting Controller (qb-pd/ulc) models need: ULC drives their lighting extras
-- itself (3 parked, 2/10 and 7/9 cruise stages, 11 stage 1), so forcing a loadout would fight it.
-- Legacy extra legend (Liberty pack): 1 lightbar, 2 pushbar, 7 visor lights (writeup in
-- [qb-vehicles]/[lspd]/lspd_18charger/ulc.lua).
Config.ExtrasByCategory = {
    patrol      = { ['1'] = true, ['2'] = true },
    supervisor  = { ['1'] = true, ['2'] = true, ['7'] = true },
    slicktop    = false,
    unmarked    = false,
    motorcycle  = false,
    specialized = false,
}

-- Vehicle entry:
--   model (spawn name), label, category (a key above), minGrade (qb-core job grade level), price (0 = issued free),
--   seats, description, department (job name, default Config.DefaultDepartment)
-- Optional:
--   jobs = { 'lspd', ... }       jobs allowed instead of the department
--   allowedGrades = { 6, 7, 8 }  exact grade levels allowed, replaces the minGrade check (minGrade is then only a sort hint)
--   fleetSize = 2                units that may exist, default Config.MaxIssuedPerModel
--   defaultExtras = false | {}   see Config.ExtrasByCategory
--   type = 'bike'                CreateVehicleServerSetter vehicle type, default 'automobile' (bikes spawn wrongly as automobiles)
--
-- minGrade: minimum qb-core 'lspd' job grade level required to take the vehicle out.
-- Ladder: 0 Cadet, 1 Recruit, 2-4 Officer I-III, 5 FTO, 6-8 Detective I-III,
-- 9-10 Sergeant I-II, 11-12 Lieutenant I-II, 13-14 Captain I-II, 15 Commander,
-- 16 Deputy Chief, 17 Assistant Chief, 18 Chief of Police.
--
-- Models marked (host) belong to the 2023 Liberty 1 Mega Pack, which is installed on the host and is not in this
-- workspace; their names are kept exactly as they were. Models marked (ULC) are in [qb-vehicles]/[lspd] and were checked
-- against that resource's vehicles.meta (model name, law enforcement flags, layout) and ulc.lua.
-- Fleet: unmarked units (Blue Ghost pack, [qb-vehicles]/[lspd]/blueghostpack), issued lowest rank first, plus the
-- motorcycle and the SWAT/utility units that were here before. Spawn names were checked against that pack's vehicles.meta.
Config.Vehicles = {
    ------------------------------------------------------------------
    -- Unmarked (sorted by rank: grade 0 Cadet up to 9 Sergeant I)
    ------------------------------------------------------------------
    { model = 'vicp',    label = 'Ford Crown Victoria',  category = 'unmarked', minGrade = 0, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Full-size unmarked sedan for plainclothes patrol.' },
    { model = 'taup',    label = 'Ford Taurus',          category = 'unmarked', minGrade = 0, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Taurus sedan.' },
    { model = 'imp',     label = 'Chevrolet Impala #1',  category = 'unmarked', minGrade = 0, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Impala sedan.' },
    { model = 'fusp',    label = 'Ford Fusion #1',       category = 'unmarked', minGrade = 0, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Fusion sedan.' },
    { model = 'camryp',  label = 'Toyota Camry',         category = 'unmarked', minGrade = 0, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Low-profile unmarked Camry sedan.' },
    { model = 'imp2',    label = 'Chevrolet Impala #2',  category = 'unmarked', minGrade = 1, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Impala sedan.' },
    { model = 'fusp2',   label = 'Ford Fusion #2',       category = 'unmarked', minGrade = 1, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Fusion sedan.' },
    { model = 'g8p',     label = 'Pontiac G8',           category = 'unmarked', minGrade = 1, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Pontiac G8 sport sedan.' },
    { model = 'fusp3',   label = 'Ford Fusion #3',       category = 'unmarked', minGrade = 2, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Fusion sedan.' },
    { model = 'explop',  label = 'Ford Explorer',        category = 'unmarked', minGrade = 2, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Explorer SUV.' },
    { model = 'ssp',     label = 'Chevrolet SS',         category = 'unmarked', minGrade = 2, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Chevrolet SS performance sedan.' },
    { model = '300p',    label = 'Chrysler 300',         category = 'unmarked', minGrade = 3, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Chrysler 300 sedan.' },
    { model = 'fordp2',  label = 'Ford Explorer #2',     category = 'unmarked', minGrade = 3, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Explorer SUV.' },
    { model = 'hoep',    label = 'Chevrolet Tahoe #1',   category = 'unmarked', minGrade = 3, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Tahoe SUV with room for gear.' },
    { model = 'fordp3',  label = 'Ford Explorer #3',     category = 'unmarked', minGrade = 4, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Explorer SUV.' },
    { model = 'hoep2',   label = 'Chevrolet Tahoe #2',   category = 'unmarked', minGrade = 4, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Tahoe SUV with room for gear.' },
    { model = 'camp',    label = 'Chevrolet Camaro',     category = 'unmarked', minGrade = 5, price = 0, seats = 2, department = 'lspd', defaultExtras = false, description = 'Unmarked Camaro for traffic enforcement and pursuits.' },
    { model = 'chap',    label = 'Dodge Challenger',     category = 'unmarked', minGrade = 5, price = 0, seats = 2, department = 'lspd', defaultExtras = false, description = 'Unmarked Challenger for traffic enforcement and pursuits.' },
    { model = 'f150p',   label = 'Ford F-150 #1',        category = 'unmarked', minGrade = 5, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked F-150 pickup.' },
    { model = 'mustp',   label = 'Ford Mustang',         category = 'unmarked', minGrade = 6, price = 0, seats = 2, department = 'lspd', defaultExtras = false, description = 'Unmarked Mustang for detectives and pursuits.' },
    { model = 'ctsp',    label = 'Cadillac CTS',         category = 'unmarked', minGrade = 6, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Cadillac CTS sport sedan for detectives.' },
    { model = 'gladp',   label = 'Jeep Gladiator',       category = 'unmarked', minGrade = 6, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Gladiator pickup.' },
    { model = 'trackp',  label = 'Jeep Trackhawk',       category = 'unmarked', minGrade = 6, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked high-performance Trackhawk SUV.' },
    { model = 'f150p2',  label = 'Ford F-150 #2',        category = 'unmarked', minGrade = 7, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked F-150 pickup.' },
    { model = 'sierp',   label = 'GMC Sierra',           category = 'unmarked', minGrade = 7, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Sierra pickup.' },
    { model = 'silvp',   label = 'Chevrolet Silverado',  category = 'unmarked', minGrade = 7, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Silverado pickup.' },
    { model = 'wrxp',    label = 'Subaru WRX',           category = 'unmarked', minGrade = 7, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked WRX rally sedan.' },
    { model = 'subp',    label = 'Chevrolet Suburban',           category = 'unmarked', minGrade = 7, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Suburban SUV with room for gear.' },
    { model = 'firep',   label = 'Pontiac Firebird #1',  category = 'unmarked', minGrade = 7, price = 0, seats = 2, department = 'lspd', defaultExtras = false, description = 'Unmarked Firebird muscle car.' },
    { model = 'f150p3',  label = 'Ford F-150 #3',        category = 'unmarked', minGrade = 8, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked F-150 pickup.' },
    { model = 'ramp',    label = 'Dodge Ram',            category = 'unmarked', minGrade = 8, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Ram pickup.' },
    { model = 'm5p',     label = 'BMW M5',               category = 'unmarked', minGrade = 8, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked BMW M5 for senior detectives.' },
    { model = 'firep2',  label = 'Pontiac Firebird #2',  category = 'unmarked', minGrade = 8, price = 0, seats = 2, department = 'lspd', defaultExtras = false, description = 'Unmarked Firebird muscle car.' },
    { model = 'expedip', label = 'Ford Expedition',      category = 'unmarked', minGrade = 9, price = 0, seats = 4, department = 'lspd', defaultExtras = false, description = 'Unmarked Expedition SUV for supervisors.' },
    { model = 'tranp',   label = 'Pontiac Trans Am',     category = 'unmarked', minGrade = 9, price = 0, seats = 2, department = 'lspd', defaultExtras = false, description = 'Unmarked Trans Am for supervisors.' },

    ------------------------------------------------------------------
    -- Motorcycle
    ------------------------------------------------------------------
    { model = 'policeb',      label = 'Patrol Motorcycle',    category = 'motorcycle', minGrade = 3, price = 0, seats = 2, department = 'lspd', type = 'bike', description = 'Police motorcycle for traffic enforcement and escorts.' },

    ------------------------------------------------------------------
    -- Specialized
    ------------------------------------------------------------------
    { model = 'riot',         label = 'SWAT Riot Van',        category = 'specialized', minGrade = 11, price = 0, seats = 4, department = 'lspd', description = 'Riot van for crowd control and tactical transport.' },
    { model = 'riot2',        label = 'SWAT APC',             category = 'specialized', minGrade = 13, price = 0, seats = 4, department = 'lspd', description = 'Armoured riot control vehicle for high-risk operations.' },
    { model = 'swatvanr2',    label = 'SWAT Team Van',        category = 'specialized', minGrade = 11, price = 0, seats = 7, department = 'lspd', fleetSize = 2, defaultExtras = false, description = 'Tactical team transport van seating seven.' },
    { model = 'gator',        label = 'K9/Utility Gator',     category = 'specialized', minGrade = 9, price = 0, seats = 2, department = 'lspd', defaultExtras = { ['1'] = true, ['2'] = true, ['7'] = true }, description = 'Two-seat utility vehicle for K9 and ground support.' },
}
