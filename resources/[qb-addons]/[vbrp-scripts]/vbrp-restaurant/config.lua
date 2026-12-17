Config = {}

Config.AdminPermission = 'admin'        -- /restaurantset and /restaurantlist
Config.SetCommand = 'restaurantset'     -- /restaurantset <restaurantId> <menu|kitchen|pass|deliver|manager>  (saves your position, no restart)
Config.ListCommand = 'restaurantlist'

-- ---------------------------------------------------------------------------
--  Restaurants. Add more entries to this list (unique id). The positions below are PLACEHOLDERS:
--  stand where you want a point and run /restaurantset <id> <field> in game, or edit the vec3 here.
--  menu    = menu board (customers order here and receive their food here)
--  kitchen = kitchen order screen (staff)
--  pass    = the pass: staff put finished dishes in this stash
--  deliver = "Deliver order" counter (staff hand the order to the waiting customer)
--  manager = manager office (boss grade)
--  Place the real cooking stations with the vbrp-cooking /cookstation command.
-- ---------------------------------------------------------------------------
Config.Restaurants = {
    {
        id = 'vicebistro',
        label = 'Vice Bistro',
        job = 'restaurant',             -- job name in qb-core shared/jobs.lua (staff must be on duty); boss grade = manager
        blip = { sprite = 106, color = 1, scale = 0.8 },
        points = {
            menu    = vec3(-1198.55, -1160.40, 7.70),
            kitchen = vec3(-1195.30, -1166.20, 7.70),
            pass    = vec3(-1196.90, -1163.30, 7.70),
            deliver = vec3(-1198.00, -1162.80, 7.70),
            manager = vec3(-1192.70, -1170.00, 7.70),
        },
        pass = { slots = 30, weight = 60000 },
    },
}

-- ---------------------------------------------------------------------------
--  Ordering
-- ---------------------------------------------------------------------------
Config.TargetRadius = 1.2
Config.TargetDistance = 2.2
Config.OrderDistance = 4.0              -- server: max distance to the menu board when ordering
Config.StaffDistance = 4.5              -- server: max distance to kitchen / pass / deliver / manager points
Config.CustomerDeliverDistance = 8.0    -- customer must stand this close to the deliver point to receive food
Config.MaxPerDish = 5
Config.MaxItems = 12                    -- dishes per order
Config.MaxOpenPerCustomer = 2
Config.OrderCooldownSec = 4
Config.RequireStaffOnDuty = true        -- refuse orders when nobody is on duty
Config.RateWindowSec = 30
Config.RateMax = 40
Config.DefaultQuality = 70              -- quality assumed for dishes without quality metadata (drinks etc.)

-- ---------------------------------------------------------------------------
--  Money
-- ---------------------------------------------------------------------------
Config.UseLedger = true                 -- qb-management ledger (org type 'job', ledger 'checking'); falls back to an own balance
Config.Commission = { cook = 0.05, server = 0.05 }  -- share of the order subtotal paid from the business account to the cook / the person who delivers
Config.CommissionMax = 150              -- per person per order

-- ---------------------------------------------------------------------------
--  Customer satisfaction -> tip
--  satisfaction = timeWeight * speed + qualityWeight * quality (each 0..1)
--  speed = 1 at or below fastSec, 0 at or above slowSec (seconds from order to delivery)
--  tip = subtotal * maxPct * satisfaction (only if satisfaction >= minSat). Customers opt in at checkout; the tip is
--  taken from the same payment method at delivery and goes to the staff member who hands over the order.
-- ---------------------------------------------------------------------------
Config.Tip = { maxPct = 0.25, minSat = 0.35, timeWeight = 0.5, qualityWeight = 0.5, fastSec = 180, slowSec = 900 }

-- ---------------------------------------------------------------------------
--  Manager rules
-- ---------------------------------------------------------------------------
Config.HireDistance = 8.0
Config.AllowBossPromotion = false       -- true = the manager menu may also assign boss grades

-- ---------------------------------------------------------------------------
--  Dish catalogue. item must exist in qb-core shared items (dishes of vbrp-cooking). Managers enable dishes and set a
--  price between min and max. price/on = defaults until a manager changes them.
-- ---------------------------------------------------------------------------
Config.Dishes = {
    { item = 'ck_burger',         price = 45,  min = 20, max = 120, on = true },
    { item = 'ck_fries',          price = 22,  min = 10, max = 60,  on = true },
    { item = 'ck_pizza',          price = 65,  min = 30, max = 160, on = true },
    { item = 'ck_pasta_dish',     price = 55,  min = 25, max = 140, on = true },
    { item = 'ck_lasagna',        price = 80,  min = 40, max = 200, on = false },
    { item = 'ck_mac',            price = 45,  min = 20, max = 110, on = false },
    { item = 'ck_steak',          price = 95,  min = 45, max = 240, on = true },
    { item = 'ck_grilled_chicken', price = 60, min = 30, max = 150, on = false },
    { item = 'ck_grilled_fish',   price = 85,  min = 40, max = 210, on = false },
    { item = 'ck_roast_chicken',  price = 90,  min = 45, max = 220, on = false },
    { item = 'ck_fried_chicken',  price = 50,  min = 25, max = 130, on = false },
    { item = 'ck_fish_chips',     price = 75,  min = 35, max = 190, on = false },
    { item = 'ck_kebab',          price = 60,  min = 30, max = 150, on = false },
    { item = 'ck_tacos',          price = 55,  min = 25, max = 140, on = false },
    { item = 'ck_rice_bowl',      price = 55,  min = 25, max = 140, on = false },
    { item = 'ck_stirfry',        price = 70,  min = 35, max = 175, on = false },
    { item = 'ck_soup',           price = 35,  min = 15, max = 90,  on = false },
    { item = 'ck_salad',          price = 32,  min = 15, max = 80,  on = true },
    { item = 'ck_omelette',       price = 40,  min = 18, max = 100, on = false },
    { item = 'ck_pancakes',       price = 40,  min = 18, max = 100, on = false },
    { item = 'ck_breakfast',      price = 50,  min = 25, max = 125, on = false },
    { item = 'ck_blt',            price = 42,  min = 20, max = 105, on = false },
    { item = 'ck_onion_rings',    price = 28,  min = 12, max = 70,  on = false },
    { item = 'ck_baked_potato',   price = 25,  min = 10, max = 65,  on = false },
    { item = 'ck_cake',           price = 38,  min = 15, max = 95,  on = true },
    { item = 'ck_cookies',        price = 18,  min = 8,  max = 45,  on = false },
    { item = 'ck_donuts',         price = 20,  min = 8,  max = 50,  on = false },
    { item = 'coffee',            price = 12,  min = 5,  max = 35,  on = true },
}
