-- ============================================================================
--  vbrp-minerefinery  -  shared config (prefix: vbrp-refinery)
--  Everything here is read by the SERVER for decisions; the client only uses coords/labels for targets.
--  Coordinates marked VERIFY are best-known GTA V locations - see PROGRESS.txt.
-- ============================================================================
Config = {}

Config.Debug = false
Config.MaxBatch = 5                 -- crafts per job (inputs/outputs/time scale)
Config.MaxJobSecs = 150            -- hard cap on one job's duration
Config.KitWear = 1                 -- gem_cutting_kit durability used per cut attempt
Config.RefreshSeconds = 300         -- contract board maintenance interval
Config.JobSlackPct = 0.85           -- server requires at least this share of the job duration to have elapsed
Config.StartRateLimit = { window = 4, calls = 4 }
Config.SellRateLimit = { window = 3, calls = 6 }
Config.PayoutSource = 'refinery'
Config.ContractPayoutSource = 'refinery_contract'
Config.BigSaleLog = 2500            -- cash value that gets a Log('mining', ...) line
Config.MaxSellQty = 250

Config.Tiers = {
    common    = { label = 'Common',    firstBC = 2,  expected = 600 },   -- expected = units/day the market absorbs before prices sag
    uncommon  = { label = 'Uncommon',  firstBC = 4,  expected = 250 },
    rare      = { label = 'Rare',      firstBC = 8,  expected = 90 },
    legendary = { label = 'Legendary', firstBC = 25, expected = 12 },
}

-- Price drift: every UTC day each item gets a new multiplier in [driftMin, driftMax] = noise - pressure from yesterday's supply.
Config.Drift = { min = 0.90, max = 1.10, noise = 0.05, pressure = 0.07, recover = 0.02 }

-- Lifetime sold-value milestones -> Beach Coins (claimed once each)
Config.Milestones = {
    { value = 10000,  bc = 10 },
    { value = 50000,  bc = 25 },
    { value = 250000, bc = 60 },
    { value = 1000000, bc = 150 },
}

-- Tool durability given to crafted tools (items are created unique by this resource; harmless if the item is non-unique)
Config.ToolDurability = { gem_cutting_kit = 100, pickaxe = 100, jackhammer = 150, mining_helmet = 100, mining_gloves = 100, mining_lantern = 100 }

-- ---------------------------------------------------------------------------
--  Items: tier + base price (cash). Only items listed here can ever be sold.
-- ---------------------------------------------------------------------------
Config.Items = {
    -- common raw
    stone = { tier = 'common', price = 4 }, coal = { tier = 'common', price = 8 },
    copper_ore = { tier = 'common', price = 14 }, iron_ore = { tier = 'common', price = 14 }, tin_ore = { tier = 'common', price = 16 },
    -- uncommon raw
    lead_ore = { tier = 'uncommon', price = 28 }, nickel_ore = { tier = 'uncommon', price = 32 },
    silver_ore = { tier = 'uncommon', price = 45 }, quartz = { tier = 'uncommon', price = 40 },
    -- rare raw
    gold_ore = { tier = 'rare', price = 110 }, platinum_ore = { tier = 'rare', price = 150 },
    rough_emerald = { tier = 'rare', price = 220 }, rough_ruby = { tier = 'rare', price = 240 }, rough_sapphire = { tier = 'rare', price = 200 },
    -- legendary raw
    rough_diamond = { tier = 'legendary', price = 520 }, meteorite_fragment = { tier = 'legendary', price = 1800 },
    ancient_crystal = { tier = 'legendary', price = 3500 },
    -- bars / ingots
    copper_bar = { tier = 'common', price = 34 }, refined_iron = { tier = 'common', price = 34 }, bronze_bar = { tier = 'uncommon', price = 62 },
    lead_ingot = { tier = 'uncommon', price = 62 }, nickel_ingot = { tier = 'uncommon', price = 72 }, steel = { tier = 'uncommon', price = 80 },
    silver_bar = { tier = 'rare', price = 100 }, goldbar = { tier = 'rare', price = 260 }, platinum_bar = { tier = 'rare', price = 360 },
    polished_quartz = { tier = 'uncommon', price = 88 },
    -- cut gems
    cut_sapphire = { tier = 'rare', price = 480 }, cut_emerald = { tier = 'rare', price = 520 }, cut_ruby = { tier = 'rare', price = 560 },
    cut_diamond = { tier = 'legendary', price = 900 },
    -- jewelry
    silver_necklace = { tier = 'rare', price = 300 }, gold_ring = { tier = 'rare', price = 420 },
    emerald_pendant = { tier = 'legendary', price = 800 }, diamond_ring = { tier = 'legendary', price = 1500 },
}

-- ---------------------------------------------------------------------------
--  Stations (processing). zone = {center, length, width, heading}. radius = server distance limit.
-- ---------------------------------------------------------------------------
Config.Stations = {
    smelter = {
        label = 'Foundry Smelter', icon = 'fas fa-fire-flame-curved', verb = 'Smelting', anim = 'work',
        coords = vector3(1109.9, -2008.3, 31.0), size = vec3(3.0, 3.0, 3.0), heading = 55.0, radius = 6.0, -- VERIFY (Cypress Flats foundry)
    },
    refinery = {
        label = 'Ore Refinery', icon = 'fas fa-industry', verb = 'Refining', anim = 'work',
        coords = vector3(1087.3, -1997.9, 31.0), size = vec3(3.0, 3.0, 3.0), heading = 50.0, radius = 6.0, -- VERIFY
    },
    gemcutter = {
        label = 'Gem Cutting Bench', icon = 'fas fa-gem', verb = 'Cutting', anim = 'bench',
        coords = vector3(-623.4, -228.9, 38.1), size = vec3(2.0, 2.0, 2.5), heading = 305.0, radius = 5.0, -- VERIFY (jeweler workshop near Vangelico)
    },
    jeweler = {
        label = 'Jeweler Workbench', icon = 'fas fa-ring', verb = 'Crafting', anim = 'bench',
        coords = vector3(-621.2, -231.6, 38.1), size = vec3(2.0, 2.0, 2.5), heading = 305.0, radius = 5.0, -- VERIFY
    },
    workshop = {
        label = 'Mining Workshop', icon = 'fas fa-hammer', verb = 'Crafting', anim = 'bench',
        coords = vector3(2954.1, 2744.9, 43.5), size = vec3(2.0, 2.0, 2.5), heading = 10.0, radius = 5.0, -- VERIFY (Davis Quartz area; align with vbrp-mining foreman)
    },
}

-- ---------------------------------------------------------------------------
--  Buyers (selling). accepts = list of item ids. ped = model + coords.
-- ---------------------------------------------------------------------------
Config.Buyers = {
    office = {
        label = 'Mine Office Buyer', icon = 'fas fa-sack-dollar', stats = true, contracts = true,
        coords = vector4(2952.4, 2749.1, 43.5, 190.0), model = 's_m_y_construct_01', radius = 4.0, -- VERIFY
        accepts = { 'stone', 'coal', 'copper_ore', 'iron_ore', 'tin_ore', 'lead_ore', 'nickel_ore', 'silver_ore', 'quartz', 'gold_ore', 'platinum_ore' },
    },
    foundry = {
        label = 'Foundry Metal Buyer', icon = 'fas fa-weight-hanging',
        coords = vector4(1112.7, -2005.1, 31.0, 150.0), model = 's_m_y_construct_02', radius = 4.0, -- VERIFY
        accepts = { 'copper_bar', 'refined_iron', 'bronze_bar', 'lead_ingot', 'nickel_ingot', 'steel', 'silver_bar', 'goldbar', 'platinum_bar' },
    },
    jeweler = {
        label = 'Jeweler (Gems and Jewelry)', icon = 'fas fa-gem',
        coords = vector4(-622.0, -230.5, 38.1, 305.0), model = 's_f_y_shop_mid', radius = 4.0, -- VERIFY
        accepts = { 'polished_quartz', 'rough_emerald', 'rough_ruby', 'rough_sapphire', 'rough_diamond', 'cut_sapphire', 'cut_emerald', 'cut_ruby', 'cut_diamond',
            'silver_necklace', 'gold_ring', 'emerald_pendant', 'diamond_ring' },
    },
    research = {
        label = 'University Research Buyer', icon = 'fas fa-flask',
        coords = vector4(-1634.8, 181.9, 61.8, 300.0), model = 's_m_m_scientist_01', radius = 4.0, -- VERIFY (UL campus, Rockford Hills)
        accepts = { 'meteorite_fragment', 'ancient_crystal' },
    },
}

-- ---------------------------------------------------------------------------
--  Recipes. station -> list. inputs/outputs are {item=n}. level = refining level gate. xp = refining XP per craft.
--  flaw = true on gem cuts (chance of a flawed stone). bonus = yield bonus (extra output, chance = level * perLevel, capped).
-- ---------------------------------------------------------------------------
Config.Recipes = {
    -- SMELTING
    smelt_copper   = { station = 'smelter', label = 'Copper Bar', inputs = { copper_ore = 2 }, outputs = { copper_bar = 1 }, secs = 8, level = 0, xp = 8, bar = true, bonus = true },
    smelt_bronze   = { station = 'smelter', label = 'Bronze Bar', inputs = { tin_ore = 1, copper_bar = 1 }, outputs = { bronze_bar = 1 }, secs = 10, level = 3, xp = 12, bar = true, bonus = true },
    smelt_silver   = { station = 'smelter', label = 'Silver Bar', inputs = { silver_ore = 2 }, outputs = { silver_bar = 1 }, secs = 12, level = 8, xp = 18, bar = true, bonus = true },
    smelt_gold     = { station = 'smelter', label = 'Gold Bar', inputs = { gold_ore = 2 }, outputs = { goldbar = 1 }, secs = 14, level = 9, xp = 26, bar = true, bonus = true },
    smelt_platinum = { station = 'smelter', label = 'Platinum Bar', inputs = { platinum_ore = 2, smelting_flux = 1 }, outputs = { platinum_bar = 1 }, secs = 18, level = 10, xp = 38, bar = true, bonus = true },
    -- ORE REFINING
    refine_iron    = { station = 'refinery', label = 'Refined Iron', inputs = { iron_ore = 2 }, outputs = { refined_iron = 1 }, secs = 8, level = 0, xp = 8, bar = true, bonus = true },
    refine_lead    = { station = 'refinery', label = 'Lead Ingot', inputs = { lead_ore = 2 }, outputs = { lead_ingot = 1 }, secs = 10, level = 5, xp = 14, bar = true, bonus = true },
    refine_nickel  = { station = 'refinery', label = 'Nickel Ingot', inputs = { nickel_ore = 2 }, outputs = { nickel_ingot = 1 }, secs = 11, level = 6, xp = 16, bar = true, bonus = true },
    refine_steel   = { station = 'refinery', label = 'Steel', inputs = { coal = 2, iron_ore = 2, smelting_flux = 1 }, outputs = { steel = 1 }, secs = 14, level = 7, xp = 22, bar = true, bonus = true },
    refine_flux    = { station = 'refinery', label = 'Smelting Flux', inputs = { stone = 2, coal = 1 }, outputs = { smelting_flux = 1 }, secs = 6, level = 0, xp = 4 },
    -- GEM CUTTING (gem_cutting_kit required, not consumed)
    cut_quartz     = { station = 'gemcutter', label = 'Polish Quartz', inputs = { quartz = 1 }, outputs = { polished_quartz = 1 }, secs = 7, level = 0, xp = 8, tool = 'gem_cutting_kit', gem = true, bonus = true, flaw = 0.10 },
    cut_sapphire   = { station = 'gemcutter', label = 'Cut Sapphire', inputs = { rough_sapphire = 1 }, outputs = { cut_sapphire = 1 }, secs = 14, level = 8, xp = 30, tool = 'gem_cutting_kit', gem = true, flaw = 0.22 },
    cut_ruby       = { station = 'gemcutter', label = 'Cut Ruby', inputs = { rough_ruby = 1 }, outputs = { cut_ruby = 1 }, secs = 15, level = 12, xp = 34, tool = 'gem_cutting_kit', gem = true, flaw = 0.24 },
    cut_emerald    = { station = 'gemcutter', label = 'Cut Emerald', inputs = { rough_emerald = 1 }, outputs = { cut_emerald = 1 }, secs = 15, level = 15, xp = 36, tool = 'gem_cutting_kit', gem = true, flaw = 0.26 },
    cut_diamond    = { station = 'gemcutter', label = 'Cut Diamond', inputs = { rough_diamond = 1 }, outputs = { cut_diamond = 1 }, secs = 20, level = 20, xp = 60, tool = 'gem_cutting_kit', gem = true, flaw = 0.30 },
    -- JEWELRY (crafted at the jeweler bench)
    craft_necklace = { station = 'jeweler', label = 'Silver Necklace', inputs = { silver_bar = 2 }, outputs = { silver_necklace = 1 }, secs = 14, level = 5, xp = 28 },
    craft_goldring = { station = 'jeweler', label = 'Gold Ring', inputs = { goldbar = 1 }, outputs = { gold_ring = 1 }, secs = 14, level = 8, xp = 34 },
    craft_pendant  = { station = 'jeweler', label = 'Emerald Pendant', inputs = { silver_bar = 1, cut_emerald = 1 }, outputs = { emerald_pendant = 1 }, secs = 18, level = 12, xp = 48 },
    craft_diamondring = { station = 'jeweler', label = 'Diamond Ring', inputs = { goldbar = 1, cut_diamond = 1 }, outputs = { diamond_ring = 1 }, secs = 22, level = 22, xp = 80 },
    craft_gemkit   = { station = 'jeweler', label = 'Gem Cutting Kit', inputs = { steel = 1, copper_bar = 2, glass = 1 }, outputs = { gem_cutting_kit = 1 }, secs = 14, level = 2, xp = 16, gear = true },
    -- MINING GEAR
    craft_pickaxe  = { station = 'workshop', label = 'Pickaxe', inputs = { refined_iron = 3, wood_plank = 1 }, outputs = { pickaxe = 1 }, secs = 12, level = 0, xp = 10, tool = nil, gear = true },
    craft_gloves   = { station = 'workshop', label = 'Mining Gloves', inputs = { rubber = 3, plastic = 1 }, outputs = { mining_gloves = 1 }, secs = 10, level = 2, xp = 10, gear = true },
    craft_helmet   = { station = 'workshop', label = 'Mining Helmet', inputs = { refined_iron = 2, plastic = 1, glass = 1 }, outputs = { mining_helmet = 1 }, secs = 12, level = 3, xp = 12, gear = true },
    craft_lantern  = { station = 'workshop', label = 'Mining Lantern', inputs = { bronze_bar = 1, glass = 2, coal = 1 }, outputs = { mining_lantern = 1 }, secs = 12, level = 4, xp = 14, gear = true },
    craft_jackhammer = { station = 'workshop', label = 'Jackhammer', inputs = { steel = 4, copper_bar = 2, rubber = 2 }, outputs = { jackhammer = 1 }, secs = 20, level = 10, xp = 36, gear = true },
}

-- yield bonus: chance of +1 output per craft = min(cap, refiningLevel * perLevel)
Config.YieldBonus = { perLevel = 0.004, cap = 0.15 }
-- flawed stone chance = max(floor, base - level * perLevel); a flawed stone is lost, the kit survives, half XP is still awarded
Config.Flaw = { perLevel = 0.004, floor = 0.04 }

-- ---------------------------------------------------------------------------
--  Contracts
-- ---------------------------------------------------------------------------
Config.Contracts = {
    boardSize = 8,                  -- open contracts kept on the board
    lifetimeHours = { 4, 10 },      -- random between
    maxActivePerPlayer = 3,
    rewardMult = 1.22,              -- cash = qty * current price * this
    tierWeights = { common = 50, uncommon = 28, rare = 17, legendary = 5 },
    tierGate = {                    -- refining level / mining rep needed to accept
        common = { level = 0, rep = 0 }, uncommon = { level = 5, rep = 0 },
        rare = { level = 12, rep = 50 }, legendary = { level = 22, rep = 150 },
    },
    slots = { common = { 4, 8 }, uncommon = { 3, 6 }, rare = { 2, 4 }, legendary = { 1, 2 } },
    xp = { common = 25, uncommon = 45, rare = 80, legendary = 150 },
    rep = { common = 2, uncommon = 3, rare = 5, legendary = 8 },
    coins = { common = 1, uncommon = 2, rare = 6, legendary = 20 },
    coinChance = { common = 0.15, uncommon = 0.35, rare = 1.0, legendary = 1.0 }, -- common/uncommon sometimes give BC
    pool = {
        common = { { 'stone', 40, 90 }, { 'coal', 25, 60 }, { 'copper_ore', 20, 50 }, { 'iron_ore', 20, 50 }, { 'tin_ore', 15, 40 }, { 'copper_bar', 6, 16 }, { 'refined_iron', 6, 16 } },
        uncommon = { { 'lead_ore', 14, 30 }, { 'nickel_ore', 12, 28 }, { 'silver_ore', 10, 24 }, { 'quartz', 10, 24 }, { 'bronze_bar', 5, 12 }, { 'lead_ingot', 4, 10 }, { 'nickel_ingot', 4, 10 }, { 'steel', 4, 10 }, { 'polished_quartz', 4, 10 } },
        rare = { { 'gold_ore', 6, 14 }, { 'platinum_ore', 4, 10 }, { 'silver_bar', 4, 9 }, { 'goldbar', 2, 5 }, { 'cut_sapphire', 1, 3 }, { 'cut_emerald', 1, 2 }, { 'cut_ruby', 1, 2 }, { 'platinum_bar', 1, 3 } },
        legendary = { { 'cut_diamond', 1, 2 }, { 'diamond_ring', 1, 1 }, { 'emerald_pendant', 1, 2 }, { 'meteorite_fragment', 1, 1 }, { 'rough_diamond', 1, 2 } },
    },
}