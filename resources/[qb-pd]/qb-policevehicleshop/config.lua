Config = {}

-- These positions are saved in the database: move them in game with /placer (resource vbrp-placer).
Config.Ped = { coords = VBRP.Get('pvs_ped'), model = 'cs_siemonyetarian' }
Config.PreviewCoords = VBRP.Get('pvs_preview') -- where the free-cam preview vehicle spawns
Config.SpawnLocations = {
    { label = 'Main Bay',   coords = VBRP.Get('pvs_bay_main') },
    { label = 'North Bay',  coords = VBRP.Get('pvs_bay_north') },
    { label = 'South Bay',  coords = VBRP.Get('pvs_bay_south') },
}

------------------------------------------------------------
-- Server-side rules. Every one of these is enforced in server/main.lua; the client never decides any of them.
------------------------------------------------------------

Config.GarageKey = 'policegarage'     -- player_vehicles.garage value of the fleet (must match qb-policegarage's Config.GarageKey)
Config.PaymentAccount = 'cash'        -- account charged when a vehicle has a price above 0
Config.MaxDistance = 12.0             -- officers further than this from Config.Ped.coords are refused by the server
Config.RequestCooldownMs = 750        -- minimum time between two requests of the same kind from one officer
Config.PurchaseCooldownSeconds = 15   -- minimum time between two issue attempts that reached the database
Config.ClaimSeconds = 30              -- how long an issued vehicle may wait to be spawned before it is returned to the fleet
Config.SpawnClearRadius = 3.0         -- a spawn bay with any vehicle closer than this is treated as occupied
Config.MaxFleetPerModel = 4           -- fleet units of one model in Config.GarageKey; no new unit is issued at or above this
Config.MaxOutPerOfficer = 1           -- units registered to one officer that may be out (state 0) at the same time
Config.MaxLivery = 60                 -- highest livery index the server accepts
Config.MaxExtraId = 14                -- highest extra id the server accepts (ids 0..MaxExtraId, so at most MaxExtraId + 1 entries)
Config.FleetCacheSeconds = 30         -- how long the fleet read from qb-policegarage is reused
Config.FuelResource = 'cdn-fuel'      -- fuel resource used to fill an issued vehicle; skipped when it is not started

------------------------------------------------------------
-- Fleet definition
--
-- qb-policegarage owns the fleet: the server reads exports['qb-policegarage']:GetFleetConfig(), which returns
-- { categories, vehicles } in the shared schema below. Config.Categories and Config.Vehicles here are the fallback used
-- when that export is missing or returns nothing, and the only place the shop-only fields below are read from:
--   price      a value above 0 here replaces the garage's price (the shop is the one that charges)
--   vehType    entity type handed to CreateVehicleServerSetter, defaults to Config.VehicleTypes[model] then 'automobile'
--   ulc        true when the model's lighting extras are driven by the Ultimate Lighting Controller; only the
--              'factory' extras preset is offered so the shop never switches a ULC-managed extra on or off
------------------------------------------------------------

-- Shared schema: { key, label, description }
Config.Categories = {
    { key = 'patrol',      label = 'Patrol',      description = 'Marked patrol sedans and utilities for general duty.' },
    { key = 'slicktop',    label = 'Slicktop',    description = 'Marked units without a roof lightbar, for experienced officers and FTOs.' },
    { key = 'supervisor',  label = 'Supervisor',   description = 'Field supervisor and command vehicles.' },
    { key = 'unmarked',    label = 'Unmarked',    description = 'Plainclothes and detective vehicles.' },
    { key = 'motorcycle',  label = 'Motorcycle',  description = 'Traffic and escort motorcycles.' },
    { key = 'specialized', label = 'Specialized', description = 'SWAT and tactical support vehicles.' },
}

Config.VehicleTypes = {
    policeb = 'bike',
}

-- price = 0 means "issued", not sold - department vehicles are typically free to authorized ranks,
-- but price is supported for departments who want ranks to "buy" upgraded units.
-- minGrade lines up with qb-core's 'lspd' ladder: 0 Cadet, 1 Recruit, 2-4 Officer I-III,
-- 5 FTO, 6-8 Detective I-III, 9-10 Sergeant I-II, 11-12 Lieutenant I-II, 13-14 Captain I-II,
-- 15 Commander, 16 Deputy Chief, 17 Assistant Chief, 18 Chief of Police.
-- Shared schema per entry: { model, label, category, minGrade, price, seats, description, department }.
Config.Vehicles = {
    -- --- Unmarked (Blue Ghost pack), lowest rank first ---
    { model = 'vicp',    label = 'Ford Crown Victoria',  category = 'unmarked', department = 'lspd', minGrade = 0, price = 0, seats = 4, description = 'Full-size unmarked sedan for plainclothes patrol.' },
    { model = 'taup',    label = 'Ford Taurus',          category = 'unmarked', department = 'lspd', minGrade = 0, price = 0, seats = 4, description = 'Unmarked Taurus sedan.' },
    { model = 'imp',     label = 'Chevrolet Impala #1',  category = 'unmarked', department = 'lspd', minGrade = 0, price = 0, seats = 4, description = 'Unmarked Impala sedan.' },
    { model = 'fusp',    label = 'Ford Fusion #1',       category = 'unmarked', department = 'lspd', minGrade = 0, price = 0, seats = 4, description = 'Unmarked Fusion sedan.' },
    { model = 'camryp',  label = 'Toyota Camry',         category = 'unmarked', department = 'lspd', minGrade = 0, price = 0, seats = 4, description = 'Low-profile unmarked Camry sedan.' },
    { model = 'imp2',    label = 'Chevrolet Impala #2',  category = 'unmarked', department = 'lspd', minGrade = 1, price = 0, seats = 4, description = 'Unmarked Impala sedan.' },
    { model = 'fusp2',   label = 'Ford Fusion #2',       category = 'unmarked', department = 'lspd', minGrade = 1, price = 0, seats = 4, description = 'Unmarked Fusion sedan.' },
    { model = 'g8p',     label = 'Pontiac G8',           category = 'unmarked', department = 'lspd', minGrade = 1, price = 0, seats = 4, description = 'Unmarked Pontiac G8 sport sedan.' },
    { model = 'fusp3',   label = 'Ford Fusion #3',       category = 'unmarked', department = 'lspd', minGrade = 2, price = 0, seats = 4, description = 'Unmarked Fusion sedan.' },
    { model = 'explop',  label = 'Ford Explorer',        category = 'unmarked', department = 'lspd', minGrade = 2, price = 0, seats = 4, description = 'Unmarked Explorer SUV.' },
    { model = 'ssp',     label = 'Chevrolet SS',         category = 'unmarked', department = 'lspd', minGrade = 2, price = 0, seats = 4, description = 'Unmarked Chevrolet SS performance sedan.' },
    { model = '300p',    label = 'Chrysler 300',         category = 'unmarked', department = 'lspd', minGrade = 3, price = 0, seats = 4, description = 'Unmarked Chrysler 300 sedan.' },
    { model = 'fordp2',  label = 'Ford Explorer #2',     category = 'unmarked', department = 'lspd', minGrade = 3, price = 0, seats = 4, description = 'Unmarked Explorer SUV.' },
    { model = 'hoep',    label = 'Chevrolet Tahoe #1',   category = 'unmarked', department = 'lspd', minGrade = 3, price = 0, seats = 4, description = 'Unmarked Tahoe SUV with room for gear.' },
    { model = 'fordp3',  label = 'Ford Explorer #3',     category = 'unmarked', department = 'lspd', minGrade = 4, price = 0, seats = 4, description = 'Unmarked Explorer SUV.' },
    { model = 'hoep2',   label = 'Chevrolet Tahoe #2',   category = 'unmarked', department = 'lspd', minGrade = 4, price = 0, seats = 4, description = 'Unmarked Tahoe SUV with room for gear.' },
    { model = 'camp',    label = 'Chevrolet Camaro',     category = 'unmarked', department = 'lspd', minGrade = 5, price = 0, seats = 2, description = 'Unmarked Camaro for traffic enforcement and pursuits.' },
    { model = 'chap',    label = 'Dodge Challenger',     category = 'unmarked', department = 'lspd', minGrade = 5, price = 0, seats = 2, description = 'Unmarked Challenger for traffic enforcement and pursuits.' },
    { model = 'f150p',   label = 'Ford F-150 #1',        category = 'unmarked', department = 'lspd', minGrade = 5, price = 0, seats = 4, description = 'Unmarked F-150 pickup.' },
    { model = 'mustp',   label = 'Ford Mustang',         category = 'unmarked', department = 'lspd', minGrade = 6, price = 0, seats = 2, description = 'Unmarked Mustang for detectives and pursuits.' },
    { model = 'ctsp',    label = 'Cadillac CTS',         category = 'unmarked', department = 'lspd', minGrade = 6, price = 0, seats = 4, description = 'Unmarked Cadillac CTS sport sedan for detectives.' },
    { model = 'gladp',   label = 'Jeep Gladiator',       category = 'unmarked', department = 'lspd', minGrade = 6, price = 0, seats = 4, description = 'Unmarked Gladiator pickup.' },
    { model = 'trackp',  label = 'Jeep Trackhawk',       category = 'unmarked', department = 'lspd', minGrade = 6, price = 0, seats = 4, description = 'Unmarked high-performance Trackhawk SUV.' },
    { model = 'f150p2',  label = 'Ford F-150 #2',        category = 'unmarked', department = 'lspd', minGrade = 7, price = 0, seats = 4, description = 'Unmarked F-150 pickup.' },
    { model = 'sierp',   label = 'GMC Sierra',           category = 'unmarked', department = 'lspd', minGrade = 7, price = 0, seats = 4, description = 'Unmarked Sierra pickup.' },
    { model = 'silvp',   label = 'Chevrolet Silverado',  category = 'unmarked', department = 'lspd', minGrade = 7, price = 0, seats = 4, description = 'Unmarked Silverado pickup.' },
    { model = 'wrxp',    label = 'Subaru WRX',           category = 'unmarked', department = 'lspd', minGrade = 7, price = 0, seats = 4, description = 'Unmarked WRX rally sedan.' },
    { model = 'subp',    label = 'Chevrolet Suburban',           category = 'unmarked', department = 'lspd', minGrade = 7, price = 0, seats = 4, description = 'Unmarked Suburban SUV with room for gear.' },
    { model = 'firep',   label = 'Pontiac Firebird #1',  category = 'unmarked', department = 'lspd', minGrade = 7, price = 0, seats = 2, description = 'Unmarked Firebird muscle car.' },
    { model = 'f150p3',  label = 'Ford F-150 #3',        category = 'unmarked', department = 'lspd', minGrade = 8, price = 0, seats = 4, description = 'Unmarked F-150 pickup.' },
    { model = 'ramp',    label = 'Dodge Ram',            category = 'unmarked', department = 'lspd', minGrade = 8, price = 0, seats = 4, description = 'Unmarked Ram pickup.' },
    { model = 'm5p',     label = 'BMW M5',               category = 'unmarked', department = 'lspd', minGrade = 8, price = 0, seats = 4, description = 'Unmarked BMW M5 for senior detectives.' },
    { model = 'firep2',  label = 'Pontiac Firebird #2',  category = 'unmarked', department = 'lspd', minGrade = 8, price = 0, seats = 2, description = 'Unmarked Firebird muscle car.' },
    { model = 'expedip', label = 'Ford Expedition',      category = 'unmarked', department = 'lspd', minGrade = 9, price = 0, seats = 4, description = 'Unmarked Expedition SUV for supervisors.' },
    { model = 'tranp',   label = 'Pontiac Trans Am',     category = 'unmarked', department = 'lspd', minGrade = 9, price = 0, seats = 2, description = 'Unmarked Trans Am for supervisors.' },

    -- --- Vanilla stock ---
    { model = 'policeb',     label = 'Patrol Motorcycle',     category = 'motorcycle',  department = 'lspd', minGrade = 3,  price = 0, description = 'Motorcycle for traffic and escort duty.' },
    { model = 'riot',        label = 'SWAT Riot Van',         category = 'specialized', department = 'lspd', minGrade = 11, price = 0, description = 'Riot van for tactical deployments.' },
    { model = 'riot2',       label = 'SWAT APC',              category = 'specialized', department = 'lspd', minGrade = 13, price = 0, description = 'Armored personnel carrier for high-risk operations.' },
    { model = 'swatvanr2',   label = 'SWAT Van',              category = 'specialized', department = 'lspd', minGrade = 11, price = 0, seats = 7, description = 'SWAT van that seats a full entry team.' },
    { model = 'gator',       label = 'K9/Utility Gator',      category = 'specialized', department = 'lspd', minGrade = 9, price = 0, seats = 2, description = 'Utility vehicle for K9 and event work.' },
}

------------------------------------------------------------
-- Extras presets
--
-- The officer picks a preset by key; the server turns that key into the extras table below, so a preset is never
-- raw client data. A preset with an `extras` table is exclusive: every extra not listed is switched off. A preset
-- without one ('factory') leaves every extra exactly as the model ships.
-- Extra legend: 1 lightbar, 2 pushbar, 4 cruise lights, 7 visor lights (see qb-policejob/config.lua's
-- Config.VehicleSettings for the same profiles used by the legacy takeout menu).
------------------------------------------------------------

Config.ExtrasPresets = {
    factory    = { label = 'Model default', description = 'Leaves every extra exactly as the model ships.' },
    standard   = { label = 'Standard',      description = 'Lightbar and pushbar.',                        extras = { ['1'] = true, ['2'] = true } },
    traffic    = { label = 'Traffic',       description = 'Lightbar and cruise lights, no pushbar.',      extras = { ['1'] = true, ['4'] = true } },
    supervisor = { label = 'Supervisor',    description = 'Lightbar, pushbar and visor lights.',          extras = { ['1'] = true, ['2'] = true, ['7'] = true } },
}

-- Presets offered per category: `default` is selected when a vehicle is opened, `options` is everything the
-- officer may choose from (the server rejects any other key).
Config.ExtrasByCategory = {
    patrol      = { default = 'standard',   options = { 'standard', 'traffic', 'factory' } },
    slicktop    = { default = 'factory',    options = { 'factory', 'traffic' } },
    supervisor  = { default = 'supervisor', options = { 'supervisor', 'standard', 'factory' } },
    unmarked    = { default = 'factory',    options = { 'factory' } },
    motorcycle  = { default = 'factory',    options = { 'factory' } },
    specialized = { default = 'standard',   options = { 'standard', 'factory' } },
}

-- Used for a category that is not listed above, and for every vehicle flagged `ulc`.
Config.FactoryExtras = { default = 'factory', options = { 'factory' } }

--- The full extras table a preset stands for: ids "0".."MaxExtraId" -> boolean, or an empty table for a preset that
--- leaves extras alone. Returns nil for an unknown key. Shared so the client previews exactly what the server stores.
function Config.ResolvePresetExtras(key)
    local preset = type(key) == 'string' and Config.ExtrasPresets[key] or nil
    if not preset then return nil end

    local out = {}
    if not preset.extras then return out end

    for id = 0, Config.MaxExtraId do
        out[tostring(id)] = false
    end
    for id, enabled in pairs(preset.extras) do
        out[tostring(id)] = enabled and true or false
    end
    return out
end
