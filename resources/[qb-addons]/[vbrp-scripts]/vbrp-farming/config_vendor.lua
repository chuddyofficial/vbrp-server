-- ============================================================================
--  vbrp-farming  -  Food vendor career (job `hotdog`, already in qb-core shared jobs)
--  Flow: buy a vendor permit + ingredients (supplier) -> cook at the grill -> load the cart (stock, goes stale)
--        -> serve customers at the stand (server computed price, hourly cap).
--  NO COORDINATES ARE CONFIGURED FOR THIS CAREER: the owner must fill the three `coords` below
--  (see OWNER_COORDINATES.txt). A station without coords is simply not created and the server prints one warning.
--  Money numbers are CASH dollars.
-- ============================================================================
Config.Vendor = {}
local F = Config.Vendor

F.job = 'hotdog'

-- radius = target zone radius (m); the server accepts the player within radius + Config.Anti.distSlack (2D)
F.stations = {
    supplier = { label = 'Food supplier', coords = nil, radius = 2.5, ped = { model = 's_m_m_linecook', heading = 0.0 } },  -- OWNER: set coords = vector3(x, y, z)
    grill    = { label = 'Cooking grill', coords = nil, radius = 2.0 },                                                      -- OWNER: set coords = vector3(x, y, z)
    stand    = { label = 'Vendor stand',  coords = nil, radius = 2.5 },                                                      -- OWNER: set coords = vector3(x, y, z)
}
F.blip = { sprite = 480, colour = 47, scale = 0.8, label = 'Food vendor', station = 'stand' }  -- placed on the stand coords

F.items = { hotdog = 'vb_hotdog', sausage = 'vb_sausage', bun = 'vb_bun', cheese = 'vb_cheese' }

-- Vendor permit: required for the supplier, grill and stand. Bought at the supplier (money sink).
F.permit = { price = 250, hours = 12, maxStackHours = 24 }

-- Supplier stock (price = cash per unit, max = most units per purchase). Resale goods are sold on at the stand.
F.supplies = {
    { item = 'vb_sausage',  label = 'Sausages',          price = 6, max = 20 },
    { item = 'vb_bun',      label = 'Bread buns',        price = 3, max = 20 },
    { item = 'vb_cheese',   label = 'Cheese slices',     price = 4, max = 20 },
    { item = 'water_bottle', label = 'Bottle of Water',  price = 3, max = 10 },
    { item = 'kurkakola',   label = 'Cola',              price = 4, max = 10 },
}

-- Recipes at the grill. inputs = items consumed, output = item + count produced, durationMs = progress bar.
F.recipes = {
    hotdog   = { label = 'Hot dog',        inputs = { vb_sausage = 1, vb_bun = 1 },  output = { item = 'vb_hotdog', count = 1 }, durationMs = 6000 },
    tosti    = { label = 'Grilled cheese', inputs = { vb_bun = 1, vb_cheese = 1 },   output = { item = 'tosti',     count = 1 }, durationMs = 6000 },
    sandwich = { label = 'Sandwich',       inputs = { vb_bun = 2, vb_cheese = 1 },   output = { item = 'sandwich',  count = 1 }, durationMs = 7000 },
}
F.cookCooldownMs = 2500

-- Cart stock. Loaded food stays fresh this long, then it is thrown away (the stock lives in the database).
-- price = base sale price per unit, weight = how often customers ask for it, freshMinutes = shelf life.
F.products = {
    { item = 'vb_hotdog',    label = 'Hot dog',        price = 22, weight = 5, freshMinutes = 45 },
    { item = 'tosti',        label = 'Grilled cheese', price = 18, weight = 3, freshMinutes = 45 },
    { item = 'sandwich',     label = 'Sandwich',       price = 24, weight = 3, freshMinutes = 45 },
    { item = 'water_bottle', label = 'Bottle of Water', price = 7, weight = 2, freshMinutes = 240 },
    { item = 'kurkakola',    label = 'Cola',           price = 9,  weight = 2, freshMinutes = 240 },
}
F.cartCapacity = 30        -- total units on the cart per player
F.loadMs       = 3000      -- progress bar for loading the cart (takes everything loadable up to the capacity)

-- Customers
F.serve = {
    durationMs  = 3500,      -- progress bar per customer
    cooldownMs  = 7000,      -- minimum time between two customers of one player (server clock)
    priceVar    = { min = 0.90, max = 1.15 },   -- random price factor per sale (server side)
    tipChance   = 0.15,
    tipMult     = { min = 0.10, max = 0.30 },   -- tip = price x this
    hourlyCap   = 700,       -- max cash per rolling hour from serving customers
}

F.rateMs = 350
