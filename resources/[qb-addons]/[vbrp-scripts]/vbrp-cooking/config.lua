Config = {}

Config.Debug = false

-- ---------------------------------------------------------------------------
--  Staff
-- ---------------------------------------------------------------------------
Config.Permission = 'admin'             -- QBCore permission needed for /cookstation and /cookstations
Config.Commands = {
    place = 'cookstation',              -- aim at a stove/grill/oven/... and register it
    manage = 'cookstations',            -- list / teleport / edit / remove
    skill = 'cookingskill',             -- players: show own cooking level
    giveitems = 'cookitems',            -- staff: /cookitems [amount] [player id] gives every cooking ingredient and dish
}
Config.PlaceMaxAimDistance = 8.0        -- how far staff can aim at a prop
Config.PlaceMaxStandDistance = 3.5      -- staff must stand within this of the prop when confirming (that spot becomes the cooking spot)

-- ---------------------------------------------------------------------------
--  Using a station
-- ---------------------------------------------------------------------------
Config.TargetRadius = 1.4               -- ox_target sphere radius around the registered prop
Config.TargetDistance = 2.2             -- ox_target interaction distance
Config.UseDistance = 4.0                -- server side: max horizontal distance player <-> station stand spot
Config.UseZTolerance = 3.0
Config.MaxQuantity = 10                 -- max dishes per cook order
Config.StartGapMs = 1500                -- minimum gap between two cook orders per player
Config.RateWindowSec = 60
Config.RateMax = 30                     -- max server calls per player per window (menu/start/finish)
Config.MinElapsedFactor = 0.80          -- a finished unit must have taken at least this share of its duration (server clock)
Config.StaleExtraSec = 45               -- an order with no progress for duration + this many seconds is dropped

-- ---------------------------------------------------------------------------
--  Quality / burning
-- ---------------------------------------------------------------------------
Config.BurntItem = 'burnt_food'
Config.Quality = {
    pass = { 70, 100 },                 -- skill check passed: random quality in this range
    fail = { 25, 55 },                  -- failed but not burnt
    noCheck = { 60, 90 },               -- recipes without a skill check
    perLevel = 1.5,                     -- bonus quality points per cooking level
}
Config.GlobalBurnChance = 1.0           -- multiplier on every recipe burnChance when a skill check is failed

-- ---------------------------------------------------------------------------
--  Progression (own skill, optional vbrp-economy mirror)
-- ---------------------------------------------------------------------------
Config.Levels = { 0, 60, 150, 280, 450, 700, 1000, 1400, 1900, 2500, 3300 }   -- cumulative XP for level 1,2,3...
Config.Economy = { enabled = true, resource = 'vbrp-economy', track = 'general', ratio = 0.5 } -- also give ratio*xp to this track (pcall'd)

-- ---------------------------------------------------------------------------
--  Eating
-- ---------------------------------------------------------------------------
Config.EatTime = 5000
Config.DrinkTime = 4500
Config.QualityFoodScale = { min = 0.8, max = 1.2 }  -- hunger multiplier for quality 0 -> min, 100 -> max

-- ---------------------------------------------------------------------------
--  Station types
--  anim: key from Config.Anims used when a recipe does not override it
-- ---------------------------------------------------------------------------
Config.StationTypes = {
    stove  = { label = 'Stove',       action = 'Cook',       icon = 'fa-solid fa-fire-burner',        anim = 'stove',  desc = 'Fry, boil and saute' },
    grill  = { label = 'Grill',       action = 'Grill',      icon = 'fa-solid fa-drumstick-bite',     anim = 'grill',  desc = 'Burgers, steaks and skewers' },
    oven   = { label = 'Oven',        action = 'Bake',       icon = 'fa-solid fa-fire',               anim = 'oven',   desc = 'Baking and roasting' },
    fryer  = { label = 'Deep Fryer',  action = 'Deep fry',   icon = 'fa-solid fa-fire-flame-curved',  anim = 'fryer',  desc = 'Crispy fried food' },
    prep   = { label = 'Prep Table',  action = 'Prep food',  icon = 'fa-solid fa-utensils',           anim = 'chop',   desc = 'Chop, mix and assemble' },
    sink   = { label = 'Sink',        action = 'Wash',       icon = 'fa-solid fa-hands-bubbles',      anim = 'wash',   desc = 'Wash vegetables and hands' },
    -- storage stations: no recipes, they open a shared stash (one per station) for the people allowed to use it
    fridge = { label = 'Fridge',      action = 'Open fridge',  icon = 'fa-solid fa-snowflake',        desc = 'Cold storage for ingredients and meals', storage = true, slots = 40, weight = 80000 },
    pantry = { label = 'Pantry',      action = 'Open pantry',  icon = 'fa-solid fa-box-open',         desc = 'Dry goods and supplies storage',        storage = true, slots = 60, weight = 120000 },
}
Config.StationTypeOrder = { 'stove', 'grill', 'oven', 'fryer', 'prep', 'sink', 'fridge', 'pantry' }
Config.WashHands = { enabled = true, time = 4000, stress = 2 }  -- extra "Wash hands" option on sinks

-- ---------------------------------------------------------------------------
--  Animations (scenario OR dict+clip, optional hand prop). Props are optional: a prop that fails to load is skipped.
--  prop = { model, bone, pos = vec3, rot = vec3 }
-- ---------------------------------------------------------------------------
Config.Anims = {
    stove  = { scenario = 'PROP_HUMAN_BBQ' },
    grill  = { scenario = 'PROP_HUMAN_BBQ' },
    fryer  = { dict = 'amb@prop_human_bbq@male@idle_a', clip = 'idle_b', flag = 1 },
    oven   = { dict = 'amb@prop_human_bbq@male@base', clip = 'base', flag = 1 },
    chop   = { dict = 'anim@amb@business@coc@coc_unpack_cut_left@', clip = 'coke_cut_v5_coccutter', flag = 1,
               prop = { model = 'prop_knife', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) } },
    mix    = { dict = 'anim@amb@business@coc@coc_unpack_cut_left@', clip = 'coke_cut_v1_coccutter', flag = 1 },
    wash   = { dict = 'missheist_agency3aig_23', clip = 'urinal_sink_loop', flag = 1 },
}

-- ---------------------------------------------------------------------------
--  Recipes
--  ing = { item = amount }, result = { item, amount }, time in ms PER dish, level = cooking level required,
--  xp = cooking xp per dish, skill = ox_lib skillCheck difficulties (nil = no minigame, no burn chance),
--  burn = chance (0..1) the dish burns when the skill check is failed.
-- ---------------------------------------------------------------------------
Config.Recipes = {}
local function R(id, label, station, method, ing, resItem, resAmount, seconds, level, xp, skill, burn, anim, desc)
    Config.Recipes[#Config.Recipes + 1] = {
        id = id, label = label, station = station, method = method, ing = ing,
        result = { item = resItem, amount = resAmount }, time = math.floor(seconds * 1000),
        level = level, xp = xp, skill = skill, burn = burn or 0.0, anim = anim, desc = desc,
    }
end

-- PREP TABLE ---------------------------------------------------------------
R('patty',      'Beef Patties',      'prep',  'chop', { ck_beef = 1 },                                         'ck_patty', 2,      4, 0, 3)
R('dough',      'Pizza Dough',       'prep',  'mix',  { ck_flour = 2, water_bottle = 1, ck_salt = 1 },         'ck_dough', 2,      5, 0, 3, nil, nil, 'mix')
R('cutfries',   'Cut Fries',         'prep',  'chop', { ck_potato = 2 },                                       'ck_cut_fries', 2,  4, 0, 3)
R('salad',      'Garden Salad',      'prep',  'mix',  { ck_veg_mix = 1, ck_oil = 1 },                          'ck_salad', 1,      5, 0, 4, nil, nil, 'mix')
R('sandwich',   'Cheese Sandwich',   'prep',  'chop', { vb_bun = 2, vb_cheese = 1, ck_lettuce = 1 },           'sandwich', 1,      5, 0, 4)
R('blt',        'BLT Sandwich',      'prep',  'chop', { vb_bun = 2, ck_bacon = 2, ck_lettuce = 1, ck_tomato = 1 }, 'ck_blt', 1,    6, 1, 7)

-- SINK ---------------------------------------------------------------------
R('washveg',    'Wash Vegetables',   'sink',  'wash', { ck_tomato = 2, ck_lettuce = 1, ck_onion = 1 },         'ck_veg_mix', 1,    4, 0, 2)

-- STOVE --------------------------------------------------------------------
R('omelette',   'Cheese Omelette',   'stove', 'fry',    { ck_egg = 3, vb_cheese = 1, ck_butter = 1 },          'ck_omelette', 1,   7, 0, 6, { 'easy', 'easy' }, 0.30)
R('pancakes',   'Pancakes',          'stove', 'fry',    { ck_flour = 2, ck_egg = 2, ck_milk = 1 },             'ck_pancakes', 1,   8, 0, 6, { 'easy', 'easy' }, 0.30)
R('breakfast',  'Bacon and Eggs',    'stove', 'fry',    { ck_bacon = 2, ck_egg = 2 },                          'ck_breakfast', 1,  8, 1, 8, { 'easy', 'medium' }, 0.35)
R('tosti',      'Grilled Cheese',    'stove', 'fry',    { vb_bun = 2, vb_cheese = 2, ck_butter = 1 },          'tosti', 1,         6, 0, 5, { 'easy' }, 0.30)
R('sauce',      'Tomato Sauce',      'stove', 'saute',  { ck_tomato = 3, ck_onion = 1 },                       'ck_sauce', 2,      7, 0, 5, { 'easy' }, 0.25)
R('pasta',      'Pasta Marinara',    'stove', 'boil',   { ck_pasta = 2, ck_sauce = 1 },                        'ck_pasta_dish', 1, 8, 1, 8, { 'easy' }, 0.25)
R('mac',        'Mac and Cheese',    'stove', 'boil',   { ck_pasta = 2, vb_cheese = 2, ck_milk = 1 },          'ck_mac', 1,        8, 1, 9, { 'easy' }, 0.25)
R('soup',       'Chicken Soup',      'stove', 'boil',   { ck_chicken = 1, ck_veg_mix = 1, ck_salt = 1 },       'ck_soup', 2,       9, 1, 9, { 'easy' }, 0.20)
R('ricebowl',   'Chicken Rice Bowl', 'stove', 'saute',  { ck_rice = 2, ck_chicken = 1, ck_oil = 1 },           'ck_rice_bowl', 1,  8, 2, 11, { 'easy', 'medium' }, 0.35)
R('stirfry',    'Beef Stir Fry',     'stove', 'saute',  { ck_beef = 1, ck_rice = 1, ck_veg_mix = 1, ck_oil = 1 }, 'ck_stirfry', 1,  9, 2, 13, { 'medium', 'medium' }, 0.40)
R('tacos',      'Beef Tacos',        'stove', 'saute',  { ck_tortilla = 2, ck_beef = 1, ck_onion = 1, vb_cheese = 1 }, 'ck_tacos', 2, 9, 2, 12, { 'easy', 'medium' }, 0.35)
R('coffee',     'Brew Coffee',       'stove', 'boil',   { ck_coffee_grounds = 1, water_bottle = 1 },           'coffee', 2,        6, 0, 3)

-- GRILL --------------------------------------------------------------------
R('hotdog',     'Grilled Hot Dog',   'grill', 'grill', { vb_sausage = 1, vb_bun = 1 },                         'vb_hotdog', 1,     6, 0, 5, { 'easy' }, 0.30)
R('burger',     'Cheeseburger',      'grill', 'grill', { ck_patty = 1, vb_bun = 1, vb_cheese = 1, ck_lettuce = 1, ck_tomato = 1 }, 'ck_burger', 1, 8, 1, 9, { 'easy', 'medium' }, 0.35)
R('steak',      'Grilled Steak',     'grill', 'grill', { ck_beef = 2, ck_salt = 1, ck_butter = 1 },            'ck_steak', 1,      10, 2, 13, { 'medium', 'medium' }, 0.40)
R('gchicken',   'Grilled Chicken',   'grill', 'grill', { ck_chicken = 1, ck_salt = 1 },                        'ck_grilled_chicken', 1, 9, 1, 9, { 'easy', 'medium' }, 0.35)
R('gfish',      'Grilled Fish',      'grill', 'grill', { fish_fillet = 1, ck_butter = 1, ck_salt = 1 },        'ck_grilled_fish', 1, 8, 2, 12, { 'easy', 'medium' }, 0.35)
R('kebab',      'Chicken Kebab',     'grill', 'grill', { ck_chicken = 1, ck_veg_mix = 1 },                     'ck_kebab', 1,      9, 2, 12, { 'easy', 'medium' }, 0.35)

-- OVEN ---------------------------------------------------------------------
R('pizza',      'Cheese Pizza',      'oven',  'bake', { ck_dough = 1, ck_sauce = 1, vb_cheese = 2 },           'ck_pizza', 2,      12, 1, 12, { 'easy', 'medium' }, 0.35)
R('bakedpot',   'Baked Potato',      'oven',  'bake', { ck_potato = 2, ck_butter = 1 },                        'ck_baked_potato', 2, 10, 0, 6, { 'easy' }, 0.25)
R('cookies',    'Butter Cookies',    'oven',  'bake', { ck_flour = 1, ck_sugar = 1, ck_butter = 1, ck_egg = 1 }, 'ck_cookies', 4,   9, 1, 9, { 'easy' }, 0.30)
R('roast',      'Roast Chicken',     'oven',  'bake', { ck_chicken = 2, ck_potato = 2, ck_salt = 1 },          'ck_roast_chicken', 2, 14, 2, 15, { 'easy', 'medium' }, 0.35)
R('lasagna',    'Beef Lasagna',      'oven',  'bake', { ck_pasta = 2, ck_sauce = 1, vb_cheese = 2, ck_beef = 1 }, 'ck_lasagna', 2,  14, 3, 18, { 'medium', 'medium' }, 0.40)
R('cake',       'Sponge Cake',       'oven',  'bake', { ck_flour = 2, ck_sugar = 2, ck_egg = 2, ck_butter = 1, ck_milk = 1 }, 'ck_cake', 4, 16, 3, 20, { 'medium', 'medium', 'hard' }, 0.45)

-- DEEP FRYER ---------------------------------------------------------------
R('fries',      'French Fries',      'fryer', 'fry', { ck_cut_fries = 2, ck_oil = 1 },                         'ck_fries', 2,      7, 0, 6, { 'easy' }, 0.30)
R('rings',      'Onion Rings',       'fryer', 'fry', { ck_onion = 2, ck_flour = 1, ck_oil = 1 },               'ck_onion_rings', 2, 7, 1, 8, { 'easy' }, 0.30)
R('fchicken',   'Fried Chicken',     'fryer', 'fry', { ck_chicken = 1, ck_flour = 1, ck_oil = 1 },             'ck_fried_chicken', 2, 9, 1, 10, { 'easy', 'medium' }, 0.35)
R('donuts',     'Sugar Donuts',      'fryer', 'fry', { ck_dough = 1, ck_sugar = 1, ck_oil = 1 },               'ck_donuts', 3,     8, 2, 11, { 'easy', 'medium' }, 0.35)
R('fishchips',  'Fish and Chips',    'fryer', 'fry', { fish_fillet = 1, ck_cut_fries = 1, ck_flour = 1, ck_oil = 1 }, 'ck_fish_chips', 1, 10, 2, 14, { 'medium', 'medium' }, 0.40)

-- ---------------------------------------------------------------------------
--  Food effects when eaten. hunger/thirst/stress are points (0..100 scale), scaled by dish quality.
--  Existing items (sandwich, tosti, vb_hotdog, coffee) keep their qb-smallresources behaviour and are NOT listed here.
-- ---------------------------------------------------------------------------
Config.Foods = {
    ck_burger         = { hunger = 45, thirst = 0,  stress = 4, label = 'Eating burger...' },
    ck_steak          = { hunger = 55, thirst = 0,  stress = 5, label = 'Eating steak...' },
    ck_grilled_chicken = { hunger = 45, thirst = 0, stress = 3, label = 'Eating chicken...' },
    ck_grilled_fish   = { hunger = 42, thirst = 2,  stress = 4, label = 'Eating fish...' },
    ck_kebab          = { hunger = 42, thirst = 0,  stress = 3, label = 'Eating kebab...' },
    ck_pizza          = { hunger = 40, thirst = 0,  stress = 5, label = 'Eating pizza...' },
    ck_baked_potato   = { hunger = 30, thirst = 0,  stress = 2, label = 'Eating potato...' },
    ck_roast_chicken  = { hunger = 55, thirst = 0,  stress = 5, label = 'Eating roast chicken...' },
    ck_lasagna        = { hunger = 55, thirst = 0,  stress = 6, label = 'Eating lasagna...' },
    ck_cake           = { hunger = 22, thirst = 0,  stress = 8, label = 'Eating cake...' },
    ck_cookies        = { hunger = 12, thirst = 0,  stress = 4, label = 'Eating cookies...' },
    ck_fries          = { hunger = 25, thirst = -2, stress = 3, label = 'Eating fries...' },
    ck_fried_chicken  = { hunger = 42, thirst = -2, stress = 4, label = 'Eating fried chicken...' },
    ck_onion_rings    = { hunger = 22, thirst = -2, stress = 3, label = 'Eating onion rings...' },
    ck_donuts         = { hunger = 15, thirst = 0,  stress = 6, label = 'Eating donut...' },
    ck_fish_chips     = { hunger = 55, thirst = -2, stress = 5, label = 'Eating fish and chips...' },
    ck_omelette       = { hunger = 35, thirst = 0,  stress = 3, label = 'Eating omelette...' },
    ck_pancakes       = { hunger = 35, thirst = 0,  stress = 5, label = 'Eating pancakes...' },
    ck_pasta_dish     = { hunger = 45, thirst = 0,  stress = 4, label = 'Eating pasta...' },
    ck_mac            = { hunger = 42, thirst = 0,  stress = 5, label = 'Eating mac and cheese...' },
    ck_soup           = { hunger = 30, thirst = 12, stress = 6, label = 'Eating soup...', drink = true },
    ck_rice_bowl      = { hunger = 48, thirst = 0,  stress = 4, label = 'Eating rice bowl...' },
    ck_stirfry        = { hunger = 52, thirst = 0,  stress = 5, label = 'Eating stir fry...' },
    ck_breakfast      = { hunger = 45, thirst = 0,  stress = 4, label = 'Eating breakfast...' },
    ck_tacos          = { hunger = 45, thirst = 0,  stress = 5, label = 'Eating tacos...' },
    ck_salad          = { hunger = 22, thirst = 6,  stress = 4, label = 'Eating salad...' },
    ck_blt            = { hunger = 40, thirst = 0,  stress = 3, label = 'Eating sandwich...' },
}
