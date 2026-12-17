Config = {}

------------------------------------------------------------
-- Location
------------------------------------------------------------

Config.Dealer = {
    ped = 'cs_siemonyetarian',
    coords = vector4(101.5997, -1508.7837, 29.2558, 77.5780),
    blip = { enabled = true, sprite = 326, colour = 3, scale = 0.8, label = 'Vehicle Dealership' },
}

-- the car being previewed stands here; the camera is placed relative to it
Config.Showroom = {
    spot = vector4(105.9997, -1508.7837, 29.2558, 77.5780),
    cameraDistance = 6.5,  -- metres in front of the vehicle
    cameraHeight = 1.6,    -- metres above the spot
    cameraSide = 2.5,      -- metres to the side, for a three-quarter view
    -- vehicle types that get a 3D preview; aircraft and boats are too large for the showroom and show specs only
    previewTypes = { automobile = true, bike = true },
}

Config.MaxShopDistance = 20.0 -- the server rejects shop actions from players further than this from Config.Dealer.coords

------------------------------------------------------------
-- Delivery (what happens after a purchase)
------------------------------------------------------------

Config.Delivery = {
    -- true: the vehicle is delivered outside the showroom (recorded as 'out', with keys). false: it goes straight into the garage.
    spawn = true,
    -- Cash purchases and financed purchases are delivered the same way. The first free point is used, so the main
    -- delivery spot comes first; the others are only used while a car is still standing on it.
    spawnPoints = {
        vector4(128.1806, -1501.3180, 29.2558, 313.7393), -- main delivery spot
        vector4(105.9997, -1508.7837, 29.2558, 77.5780),
        vector4(110.9, -1512.4, 29.2, 77.5),
        vector4(112.4, -1505.0, 29.2, 77.5),
    },
    -- a map blip marks the delivered car until the buyer gets in (or this many seconds pass)
    blip = { enabled = true, sprite = 225, colour = 5, scale = 0.9, label = 'Your new vehicle', seconds = 120 },
    -- the buyer is put in the driver's seat only if they are within this distance of the car; otherwise they follow the blip
    warpDistance = 45.0,
    -- garage (key of qb-garages Config.Garages) the vehicle is registered to
    garage = 'centralgarage',
    -- vehicle types that cannot be driven off the showroom lot are registered straight into a matching garage
    garageByType = { plane = 'intairport', heli = 'higginsheli', boat = 'lsymc' },
    spawnTypes = { automobile = true, bike = true },
    fuelResource = 'cdn-fuel',
}

Config.MaxOwnedVehicles = 0 -- 0 = unlimited

------------------------------------------------------------
-- Payment
------------------------------------------------------------

Config.PayAccounts = { cash = true, bank = true } -- accounts a player may pay in full / put the down payment from

Config.Finance = {
    Enabled = true,
    MinPrice = 25000,                    -- vehicles cheaper than this cannot be financed
    MaxActiveLoans = 3,                  -- per player
    DownPaymentOptions = { 10, 20, 30, 40, 50 }, -- percent of the price, due at purchase
    -- interest is a flat rate on the amount financed (price minus down payment)
    Terms = {
        { payments = 7,  interest = 0.05 },
        { payments = 14, interest = 0.09 },
        { payments = 28, interest = 0.15 },
    },
    PaymentIntervalHours = 24,           -- real hours between payments
    RetryHours = 6,                      -- after a failed payment, try again this many hours later
    MaxMissedPayments = 3,               -- consecutive failed payments before the vehicle is repossessed
    PaymentAccount = 'bank',             -- account recurring payments are taken from
    CheckIntervalSeconds = 60,           -- how often the server looks for due payments
}

------------------------------------------------------------
-- Test drive
------------------------------------------------------------

Config.TestDrive = {
    enabled = true,
    time = 60,                           -- seconds
    cooldown = 120,                      -- seconds between test drives per player
    coords = vector4(138.4725, -1506.7195, 29.1416, 120.0539),
    returnCoords = vector3(101.5997, -1504.0, 29.2558), -- where the player is put back afterwards
}

------------------------------------------------------------
-- Catalog
------------------------------------------------------------

-- Dealership categories. `sources` are qb-core shared vehicle categories.
-- includeNoShop: also sell vehicles that qb-core marks shop = 'none' (emergency vehicles are all marked that way).
-- restrict.jobTypes: only players whose job type is listed see and can buy the category.
-- hidden: category is not sold at all.
Config.Categories = {
    { id = 'sedans',         label = 'Sedans',           sources = { 'sedans' } },
    { id = 'compacts',       label = 'Compacts',         sources = { 'compacts' } },
    { id = 'coupes',         label = 'Coupes',           sources = { 'coupes' } },
    { id = 'suvs',           label = 'SUVs',             sources = { 'suvs' } },
    { id = 'sports',         label = 'Sports',           sources = { 'sports' } },
    { id = 'sportsclassics', label = 'Sports Classics',  sources = { 'sportsclassics' } },
    { id = 'super',          label = 'Super',            sources = { 'super' } },
    { id = 'muscle',         label = 'Muscle',           sources = { 'muscle' } },
    { id = 'offroad',        label = 'Off-Road',         sources = { 'offroad' } },
    { id = 'vans',           label = 'Vans',             sources = { 'vans' } },
    { id = 'trucks',         label = 'Trucks & Utility', sources = { 'utility', 'commercial', 'industrial' } },
    { id = 'motorcycles',    label = 'Motorcycles',      sources = { 'motorcycles' } },
    { id = 'cycles',         label = 'Bicycles',         sources = { 'cycles' } },
    { id = 'emergency',      label = 'Emergency',        sources = { 'emergency' }, includeNoShop = true, restrict = { jobTypes = { 'leo', 'ems', 'fire' } } },
    { id = 'openwheel',      label = 'Open Wheel',       sources = { 'openwheel' }, includeNoShop = true },
    { id = 'air',            label = 'Aircraft',         sources = { 'planes', 'helicopters' } },
    { id = 'boats',          label = 'Boats',            sources = { 'boats' } },
    { id = 'service',        label = 'Service',          sources = { 'service' }, hidden = true },
    { id = 'military',       label = 'Military',         sources = { 'military' }, hidden = true },
}

-- true: the dealership sells ONLY the addon cars from [qb-vehicles]\[Autos] (the entries in qb-core shared/vehicles_addon.lua,
-- flagged addon = true) and none of the base GTA V cars. false: sell everything again.
Config.AddonOnly = true

Config.HiddenModels = {}  -- [model] = true, never sold
Config.ForceInclude = {}  -- [model] = true, sold even if qb-core marks it shop = 'none'

------------------------------------------------------------
-- Pricing
--
-- A vehicle's price is worked out in this order:
--   1. a price set in game with /setvehicleprice (stored in the database, always wins)
--   2. Config.PriceOverrides[model] in config_prices.lua (used as-is)
--   3. the qb-core shared price x class multiplier x rarity multiplier, kept inside the class bounds
------------------------------------------------------------

Config.ClassMultiplier = {
    -- [category id] = multiplier, default 1.0
}

Config.RarityMultiplier = {
    common = 1.0,
    uncommon = 1.1,
    rare = 1.25,
    exotic = 1.5,
}

-- inclusive limits applied to calculated prices (step 3 only); [category id] = { min, max }
Config.ClassBounds = {
    sedans         = { 2500, 500000 },
    compacts       = { 2500, 150000 },
    coupes         = { 8000, 450000 },
    suvs           = { 8000, 600000 },
    sports         = { 9000, 800000 },
    sportsclassics = { 6000, 450000 },
    super          = { 70000, 2500000 },
    muscle         = { 4500, 650000 },
    offroad        = { 6000, 450000 },
    vans           = { 3500, 250000 },
    trucks         = { 15000, 300000 },
    motorcycles    = { 1500, 400000 },
    cycles         = { 100, 5000 },
}

Config.PriceRounding = 50 -- calculated prices are rounded to the nearest multiple of this
Config.MaxPrice = 100000000 -- upper limit for /setvehicleprice

------------------------------------------------------------
-- Appearance
------------------------------------------------------------

-- primary colour choices shown in the shop (GTA colour index, label, swatch)
Config.Colors = {
    { id = 0,   label = 'Black',    hex = '#0b0b0c' },
    { id = 1,   label = 'Graphite', hex = '#2b2e33' },
    { id = 4,   label = 'Silver',   hex = '#a8adb3' },
    { id = 111, label = 'White',    hex = '#ecedef' },
    { id = 27,  label = 'Red',      hex = '#b3211f' },
    { id = 38,  label = 'Orange',   hex = '#d9742b' },
    { id = 88,  label = 'Yellow',   hex = '#d8b92f' },
    { id = 50,  label = 'Green',    hex = '#1f6b3c' },
    { id = 70,  label = 'Blue',     hex = '#2a58a8' },
}

-- reference values used to turn the game's handling numbers into 0-100 bars in the UI
Config.StatRefs = { speed = 90.0, acceleration = 0.45, braking = 1.2, traction = 3.0 }
