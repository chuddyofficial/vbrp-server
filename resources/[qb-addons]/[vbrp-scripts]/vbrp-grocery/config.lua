Config = {}

Config.Permission = 'admin'         -- /grocery staff command
Config.Command = 'grocery'

Config.InteractDistance = 2.5       -- ox_target distance
Config.ServerMaxDistance = 6.0      -- server check: player <-> clerk
Config.SpawnDistance = 90.0         -- clerk ped spawns inside this range
Config.MaxPerItem = 20              -- max units of one product per purchase
Config.MaxLines = 24                -- max different products per purchase
Config.BuyGapMs = 800               -- min time between purchases per player
Config.Account = { 'cash', 'bank' } -- allowed payment accounts
Config.Log = true                   -- print + qb-log (pcall'd)

-- Restock: every N minutes each product gains `restock` units up to `max`
Config.RestockEveryMin = 10

-- ---------------------------------------------------------------------------
--  Prices (dollars per unit, before the shop-type multiplier). Cheap but not free:
--  a full dish (e.g. cheeseburger) costs roughly 30-40 in ingredients.
-- ---------------------------------------------------------------------------
Config.Prices = {
    ck_salt = 6, ck_sugar = 9, ck_flour = 12, ck_oil = 14, ck_pasta = 10, ck_rice = 11,
    ck_coffee_grounds = 15, water_bottle = 5,
    ck_milk = 8, ck_butter = 9, ck_egg = 5, vb_cheese = 10,
    ck_potato = 5, ck_tomato = 5, ck_lettuce = 6, ck_onion = 4,
    ck_beef = 28, ck_chicken = 22, ck_bacon = 16, vb_sausage = 12, fish_fillet = 20,
    vb_bun = 6, ck_tortilla = 7,
}

Config.Categories = {
    dry = 'Dry goods', dairy = 'Dairy', veg = 'Vegetables', meat = 'Meat and fish', bakery = 'Bakery', drink = 'Drinks',
}

-- item = { cat, max stock, restock per tick }
local function P(cat, max, restock) return { cat = cat, max = max, restock = restock } end

-- ---------------------------------------------------------------------------
--  Shop types
--  mult = price multiplier, blip = { sprite, color }
-- ---------------------------------------------------------------------------
Config.ShopTypes = {
    supermarket = {
        label = 'Supermarket', mult = 1.0, blip = { sprite = 52, color = 2 }, icon = 'fa-solid fa-cart-shopping',
        items = {
            ck_salt = P('dry', 60, 12), ck_sugar = P('dry', 60, 12), ck_flour = P('dry', 60, 12), ck_oil = P('dry', 50, 10),
            ck_pasta = P('dry', 60, 12), ck_rice = P('dry', 60, 12), ck_coffee_grounds = P('dry', 40, 8),
            water_bottle = P('drink', 100, 20),
            ck_milk = P('dairy', 50, 10), ck_butter = P('dairy', 50, 10), ck_egg = P('dairy', 80, 16), vb_cheese = P('dairy', 50, 10),
            ck_potato = P('veg', 60, 12), ck_tomato = P('veg', 60, 12), ck_lettuce = P('veg', 50, 10), ck_onion = P('veg', 60, 12),
        },
    },
    butcher = {
        label = 'Butcher', mult = 1.0, blip = { sprite = 52, color = 1 }, icon = 'fa-solid fa-drumstick-bite',
        items = {
            ck_beef = P('meat', 40, 6), ck_chicken = P('meat', 40, 6), ck_bacon = P('meat', 40, 6),
            vb_sausage = P('meat', 40, 6), fish_fillet = P('meat', 30, 5),
        },
    },
    bakery = {
        label = 'Bakery', mult = 0.95, blip = { sprite = 52, color = 5 }, icon = 'fa-solid fa-bread-slice',
        items = {
            ck_flour = P('dry', 50, 10), ck_sugar = P('dry', 40, 8), ck_butter = P('dairy', 30, 6), ck_egg = P('dairy', 40, 8),
            vb_bun = P('bakery', 60, 12), ck_tortilla = P('bakery', 50, 10),
        },
    },
    farmers = {
        label = 'Farmers Market', mult = 0.85, blip = { sprite = 52, color = 25 }, icon = 'fa-solid fa-carrot',
        items = {
            ck_potato = P('veg', 30, 4), ck_tomato = P('veg', 30, 4), ck_lettuce = P('veg', 25, 3), ck_onion = P('veg', 30, 4),
            ck_egg = P('dairy', 30, 4), ck_milk = P('dairy', 20, 3),
        },
    },
}

-- ---------------------------------------------------------------------------
--  Shops. coords = vec4 (x, y, z, heading) where the clerk stands. Positions are
--  approximate for the standard map: fix any that are off with /grocery (teleport) and edit here.
-- ---------------------------------------------------------------------------
Config.ClerkModels = { supermarket = 'mp_m_shopkeep_01', butcher = 's_m_y_chef_01', bakery = 's_f_m_fembarber', farmers = 'a_m_m_farmer_01' }

Config.Shops = {
    { id = 'strawberry', type = 'supermarket', label = 'Strawberry Supermarket', coords = vec4(24.4, -1347.3, 29.5, 270.0) },
    { id = 'davis',      type = 'supermarket', label = 'Davis Supermarket',      coords = vec4(-47.0, -1758.7, 29.4, 50.0) },
    { id = 'grove',      type = 'supermarket', label = 'Grove Street Market',    coords = vec4(-706.1, -914.5, 19.2, 90.0) },
    { id = 'richman',    type = 'supermarket', label = 'Richman Glen Market',    coords = vec4(-1820.5, 794.0, 138.1, 135.0) },
    { id = 'mirror',     type = 'supermarket', label = 'Mirror Park Market',     coords = vec4(1164.8, -322.6, 69.2, 100.0) },
    { id = 'chumash',    type = 'supermarket', label = 'Chumash Market',         coords = vec4(-3039.5, 584.4, 7.9, 15.0) },
    { id = 'grapeseed',  type = 'supermarket', label = 'Grapeseed Market',       coords = vec4(1728.9, 6414.9, 35.0, 245.0) },
    { id = 'butcher1',   type = 'butcher',     label = 'Prime Cuts Butcher',     coords = vec4(-1196.0, -1177.9, 7.7, 20.0) },
    { id = 'bakery1',    type = 'bakery',      label = 'Sweet Crust Bakery',     coords = vec4(-1233.5, -1086.7, 8.1, 280.0) },
    { id = 'farm1',      type = 'farmers',     label = 'Sandy Farmers Market',   coords = vec4(1961.3, 3740.6, 32.3, 300.0) },
    { id = 'farm2',      type = 'farmers',     label = 'Paleto Farmers Market',  coords = vec4(-276.0, 6226.5, 31.5, 45.0) },
}
