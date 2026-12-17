Config = {}

------------------------------------------------------------
-- Tablet
------------------------------------------------------------
Config.Item = 'tablet'          -- inventory item that opens it (also /tablet and the key below)
Config.Key = 'K'                -- default key ('' = none, players can bind one)
Config.VpnItem = 'vpn'          -- item that shows the hidden (illegal) jobs and hides your name in crews
Config.TabletProp = 'prop_cs_tablet'

------------------------------------------------------------
-- Job Center
--   key        unique id
--   label, blurb, icon (Font Awesome), order (list position)
--   category   'service' | 'trade' | 'logistics' | 'illegal'  (shown as filter chips)
--   pay        'low' | 'mid' | 'high' (the badge) and payText (free text, optional)
--   track      vbrp-economy track whose level is shown against minLevel (optional)
--   minLevel   level needed in that track (optional)
--   jobReq     QBCore job name that must be held (optional)
--   itemReq    inventory item needed (optional), label in itemLabel
--   x, y, z    where the job starts: the "Set GPS" button
--   steps      short how-it-works lines shown in the details
--   vpn        true = only shown to players holding the VPN item
--   crew       true = crews of up to `mem` players can form for this job (needs a job script that listens to
--              rep-tablet:client:readyforjob, see README). Solo jobs leave it false.
--   startEvent client event the tablet triggers when a crew leader starts the job (optional)
-- `count` is kept by the group system (do not set it).
------------------------------------------------------------
Config.JobCenter = {
    ['towing'] = {
        label = 'Towing', category = 'service', icon = 'fas fa-truck-pickup', order = 10, pay = 'mid', payText = 'Per job plus tips',
        blurb = 'Recover broken down and abandoned vehicles for the city.', track = 'towing',
        x = 491.0, y = -1314.7, z = 29.2, jobReq = nil,
        steps = { 'Take a job at the Hayes tow yard.', 'Drive the flatbed to the marked vehicle.', 'Load it and bring it back to be paid.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['taxi'] = {
        label = 'Taxi', category = 'service', icon = 'fas fa-taxi', order = 20, pay = 'mid', payText = 'Fares and tips',
        blurb = 'Pick people up and take them where they are going.',
        x = 909.5, y = -177.4, z = 74.2,
        steps = { 'Get your cab at the Downtown Cab Co.', 'Pick up fares from the street.', 'Drive them there safely for the best tips.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['sanitation'] = {
        label = 'Sanitation', category = 'service', icon = 'fas fa-trash', order = 30, pay = 'low', payText = 'Per bin and per route',
        blurb = 'Run garbage routes across the city.', track = 'sanitation',
        x = -321.7, y = -1545.9, z = 31.0,
        steps = { 'Clock in at the Davis sanitation depot.', 'Take a truck and a route.', 'Empty bins, bonus for litter and hazmat bags.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['recycling'] = {
        label = 'Recycling', category = 'trade', icon = 'fas fa-recycle', order = 40, pay = 'low', payText = 'Per sorted load', track = 'recycling',
        blurb = 'Sort scrap piles and bins and sell the materials.',
        x = -428.0, y = -1728.0, z = 19.8,
        steps = { 'Start at the recycling centre on Elysian Island.', 'Search piles and bins around the city.', 'Sort what you find and sell it to the buyer.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['mining'] = {
        label = 'Mining', category = 'trade', icon = 'fas fa-gem', order = 50, pay = 'mid', payText = 'Ore and gems', track = 'mining',
        blurb = 'Dig ore in the quarries, from the pit to the mineshaft and beyond.',
        x = 2955.0, y = 2790.0, z = 41.0,
        steps = { 'Get a pickaxe and a hard hat.', 'Work the quarry nodes; deeper sites need a higher level and a light.', 'Take the ore to be refined.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['lumber'] = {
        label = 'Lumberjack', category = 'trade', icon = 'fas fa-tree', order = 60, pay = 'mid', payText = 'Per log', track = 'lumber',
        blurb = 'Fell trees and cut logs at the Paleto sawmill.',
        x = -552.0, y = 5348.0, z = 70.5,
        steps = { 'Talk to the foreman at the Paleto sawmill.', 'Fell marked trees, upgrade from the axe to the chainsaw.', 'Sell the logs to the foreman.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['fishing'] = {
        label = 'Fishing', category = 'trade', icon = 'fas fa-fish', order = 70, pay = 'mid', payText = 'Per catch', track = 'fishing',
        blurb = 'Fish from the piers or take a boat out for the big catches.',
        x = -738.9, y = -1329.9, z = 1.6,
        steps = { 'Pick up a rod and bait at the Del Perro fishing shop.', 'Fish the piers or the open water.', 'Sell your catch at the shop.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['construction'] = {
        label = 'Construction', category = 'trade', icon = 'fas fa-helmet-safety', order = 80, pay = 'mid', payText = 'Per build', track = 'construction',
        blurb = 'Gather materials, build, and get paid by the site foreman.',
        x = -146.2, y = -1036.6, z = 27.3,
        steps = { 'Report to the site foreman.', 'Gather and craft materials at the bench.', 'Hand in finished builds for pay.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['scrapyard'] = {
        label = 'Scrapyard', category = 'trade', icon = 'fas fa-car-burst', order = 90, pay = 'mid', payText = 'Per part', track = 'scrapyard',
        blurb = 'Strip wrecks for parts and sell the good stuff.',
        x = 2340.4, y = 3126.2, z = 48.2,
        steps = { 'Talk to the yard boss.', 'Dismantle wrecks at the bench.', 'Sell parts and metals to the buyer.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['salvage'] = {
        label = 'Salvage diving', category = 'trade', icon = 'fas fa-anchor', order = 100, pay = 'high', payText = 'Per wreck', track = 'salvage',
        blurb = 'Dive for wreck salvage and sell it at the Paleto dock.',
        x = -298.0, y = 6628.0, z = 7.5,
        steps = { 'Buy a dive kit from the salvage buyer.', 'Dive on the marked wrecks.', 'Break the haul down at the bench and sell it.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['landscaping'] = {
        label = 'Landscaping', category = 'trade', icon = 'fas fa-seedling', order = 110, pay = 'low', payText = 'Per garden', track = 'landscaping',
        blurb = 'Trim hedges, mow lawns and tidy gardens across town.',
        x = 1070.6, y = -682.4, z = 57.5,
        steps = { 'Get your tools at the garden centre.', 'Work the garden jobs around the city.', 'Sell the garden waste for compost.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['delivery'] = {
        label = 'Parcel delivery', category = 'logistics', icon = 'fas fa-box', order = 120, pay = 'mid', payText = 'Per stop plus route bonus', track = 'delivery',
        blurb = 'Take a van of parcels around the city and drop them at the doors.',
        x = 78.9, y = 112.6, z = 81.2,
        steps = { 'Clock in at the Vinewood postal depot.', 'Load a van and take your route.', 'Deliver every stop for the route bonus.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
    ['trucking'] = {
        label = 'Trucking', category = 'logistics', icon = 'fas fa-truck', order = 130, pay = 'high', payText = 'Per km, by cargo', track = 'trucking',
        blurb = 'Haul freight across the map. Better cargo unlocks with your level.',
        x = 153.7, y = -3213.8, z = 5.9,
        steps = { 'Report to the Elysian Island truck yard.', 'Pick a cargo your level allows and hitch up.', 'Deliver it undamaged for the full rate.' },
        mem = 1, count = 0, vpn = false, crew = false, time = { first = 2500, second = 10000 },
    },
}

-- To add a hidden job (needs the VPN item), copy an entry above, set category = 'illegal' and vpn = true.

------------------------------------------------------------
-- Places: the "Places" app (GPS shortcuts)
------------------------------------------------------------
Config.Places = {
    { label = 'Pillbox Medical Center', cat = 'Emergency', icon = 'fas fa-hospital', x = 298.0, y = -584.0, z = 43.3 },
    { label = 'Mission Row Police', cat = 'Emergency', icon = 'fas fa-shield-halved', x = 441.0, y = -981.0, z = 30.7 },
    { label = 'Davis Fire Station', cat = 'Emergency', icon = 'fas fa-fire-extinguisher', x = 199.0, y = -1643.0, z = 29.8 },
    { label = 'City Hall', cat = 'Services', icon = 'fas fa-landmark', x = -544.0, y = -204.0, z = 38.2 },
    { label = 'Fleeca Bank (Legion Square)', cat = 'Services', icon = 'fas fa-building-columns', x = 149.9, y = -1040.5, z = 29.4 },
    { label = 'Pacific Standard Bank', cat = 'Services', icon = 'fas fa-vault', x = 229.0, y = 214.0, z = 106.3 },
    { label = 'Los Santos Airport', cat = 'Travel', icon = 'fas fa-plane', x = -1037.0, y = -2737.0, z = 20.2 },
    { label = 'Del Perro Pier', cat = 'Leisure', icon = 'fas fa-umbrella-beach', x = -1850.0, y = -1235.0, z = 13.0 },
    { label = 'Vinewood Sign', cat = 'Leisure', icon = 'fas fa-star', x = 711.0, y = 1198.0, z = 348.5 },
    { label = 'Legion Square', cat = 'Leisure', icon = 'fas fa-tree-city', x = 195.0, y = -934.0, z = 30.7 },
}

------------------------------------------------------------
-- Crews: names shown instead of your own when you hold the VPN item
------------------------------------------------------------
Config.FirstName = { 'Adams', 'Harrison', 'Taft', 'Long', 'Lodge', 'Kennedy', 'Bayh', 'Brown', 'Miller', 'Davis', 'Garcia', 'Reed', 'Hayes', 'Cole' }
Config.LastName = { 'James', 'Robert', 'John', 'Michael', 'Chris', 'Dean', 'Cris', 'Owen', 'William', 'Jack', 'Ryan' }

------------------------------------------------------------
-- Pulse (the feed)
------------------------------------------------------------
Config.Feed = { postCooldownMs = 5000, maxCaption = 280, feedSize = 50, imageHosts = { 'i.imgur.com', 'cdn.discordapp.com', 'media.discordapp.net', 'i.ibb.co', 'files.catbox.moe' } }
