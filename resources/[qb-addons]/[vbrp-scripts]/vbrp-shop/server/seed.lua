-- Default catalogue. Inserted ONLY when vbrp_shop_products is empty.
-- Pricing guide: a level-up pays ~10-40 BC, a starter pack costs ~150-400 BC.
ShopSeed = {}

local function add(t) ShopSeed[#ShopSeed + 1] = t end
local function I(name, amount) return { name = name, amount = amount or 1 } end

-- ============ PACKAGES ============
add { sku = 'pkg_miner_starter', kind = 'package', name = 'Miner Starter Pack', category = 'packages', rarity = 'common', price = 220, image = 'pickaxe', featured = 1, per_player_limit = 3,
  description = 'Everything a new prospector needs to start swinging: pickaxe, hard hat, gloves and a lantern for the dark tunnels.',
  payload = { tags = { 'mining' }, items = { I('pickaxe'), I('mining_helmet'), I('mining_gloves'), I('mining_lantern') } } }
add { sku = 'pkg_jackhammer_crew', kind = 'package', name = 'Jackhammer Crew Pack', category = 'packages', rarity = 'rare', price = 390, image = 'jackhammer', featured = 1, req_level = 5, req_track = 'mining',
  description = 'Outfit a two-person crew with heavy equipment: two jackhammers, two sets of helmets and gloves, a lantern and a head start in mining XP.',
  payload = { tags = { 'mining' }, items = { I('jackhammer', 2), I('mining_helmet', 2), I('mining_gloves', 2), I('mining_lantern') }, xp = { { track = 'mining', amount = 60 } } } }
add { sku = 'pkg_gem_cutter', kind = 'package', name = 'Gem Cutter Bundle', category = 'packages', rarity = 'rare', price = 340, image = 'gem_cutting_kit', req_level = 3, req_track = 'refining',
  description = 'A cutting kit with a stock of smelting flux and a pair of gloves. Turn rough stones into jewellery-grade gems.',
  payload = { tags = { 'mining' }, items = { I('gem_cutting_kit'), I('smelting_flux', 5), I('mining_gloves') } } }
add { sku = 'pkg_fisher_starter', kind = 'package', name = 'Fisher Starter Pack', category = 'packages', rarity = 'common', price = 180, image = 'fishing_rod', per_player_limit = 3,
  description = 'A rod, a net and a stack of bait. Hit the pier and start filling the cooler.',
  payload = { tags = { 'civilian' }, items = { I('fishing_rod'), I('fishing_net'), I('fishing_bait', 15) } } }
add { sku = 'pkg_lumber_starter', kind = 'package', name = 'Lumberjack Starter Pack', category = 'packages', rarity = 'common', price = 200, image = 'felling_axe', per_player_limit = 3,
  description = 'A felling axe, hard hat and hi-vis vest: the full kit for your first day in the forest.',
  payload = { tags = { 'civilian' }, items = { I('felling_axe'), I('hard_hat'), I('hi_vis_vest') } } }
add { sku = 'pkg_recycler_starter', kind = 'package', name = 'Recycler Starter Pack', category = 'packages', rarity = 'common', price = 150, image = 'recycling_bag', per_player_limit = 3,
  description = 'Bags, a vest and a little recycling XP to kick off your sorting career.',
  payload = { tags = { 'civilian' }, items = { I('recycling_bag', 5), I('hi_vis_vest') }, xp = { { track = 'recycling', amount = 25 } } } }
add { sku = 'pkg_construction_starter', kind = 'package', name = 'Construction Starter Pack', category = 'packages', rarity = 'common', price = 250, image = 'hard_hat', per_player_limit = 3,
  description = 'Hard hat, hi-vis vest, gloves and cement for the first pour.',
  payload = { tags = { 'civilian' }, items = { I('hard_hat'), I('hi_vis_vest'), I('mining_gloves'), I('cement_bag', 2) } } }
add { sku = 'pkg_landscaper', kind = 'package', name = 'Landscaper Pack', category = 'packages', rarity = 'common', price = 220, image = 'hedge_trimmer', per_player_limit = 3,
  description = 'A hedge trimmer, fertilizer and waste bags to keep the neighbourhood tidy.',
  payload = { tags = { 'civilian' }, items = { I('hedge_trimmer'), I('garden_waste_bag', 5), I('fertilizer_bag', 2) } } }
add { sku = 'pkg_salvage_diver', kind = 'package', name = 'Salvage Diver Pack', category = 'packages', rarity = 'rare', price = 300, image = 'diving_salvage_kit', req_level = 4, req_track = 'salvage',
  description = 'A diving salvage kit, vest and a salvage XP bonus for those who work the wrecks.',
  payload = { tags = { 'civilian' }, items = { I('diving_salvage_kit'), I('hi_vis_vest') }, xp = { { track = 'salvage', amount = 30 } } } }
add { sku = 'pkg_career_kickstart', kind = 'package', name = 'Career Kickstart', category = 'packages', rarity = 'uncommon', price = 260, image = 'sandwich', featured = 1, per_player_limit = 1,
  description = 'Fresh in town? Food and water for the road, repair kits for the ride, and a boost of general XP and an XP booster to get rolling.',
  payload = { tags = { 'civilian' }, items = { I('sandwich', 5), I('water_bottle', 5), I('repairkit', 2) }, xp = { { track = 'general', amount = 100 } }, booster = { kind = 'xp', multiplier = 1.5, minutes = 60 } } }
add { sku = 'pkg_vice_pro', kind = 'package', name = 'Vice Beach Pro Pack', category = 'packages', rarity = 'legendary', price = 900, image = 'pickaxe', featured = 1, req_level = 10, req_track = 'general', per_player_limit = 1,
  description = 'The complete professional loadout: pickaxe, felling axe, fishing rod, hard hat, repair kits, 150 general XP and a 3-hour XP booster.',
  payload = { tags = { 'mining', 'civilian' }, items = { I('pickaxe'), I('felling_axe'), I('fishing_rod'), I('hard_hat'), I('repairkit', 5) }, xp = { { track = 'general', amount = 150 } }, booster = { kind = 'xp', multiplier = 1.5, minutes = 180 } } }

-- ============ ITEMS: MINING ============
add { sku = 'item_pickaxe', kind = 'item', name = 'Pickaxe', category = 'mining', rarity = 'common', price = 55, image = 'pickaxe', description = 'A sturdy steel pickaxe for breaking rock at the mine.', payload = { items = { I('pickaxe') } } }
add { sku = 'item_jackhammer', kind = 'item', name = 'Jackhammer', category = 'mining', rarity = 'uncommon', price = 140, image = 'jackhammer', req_level = 3, req_track = 'mining', description = 'Pneumatic power for large deposits. Faster than a pickaxe, hungrier for durability.', payload = { items = { I('jackhammer') } } }
add { sku = 'item_mining_helmet', kind = 'item', name = 'Mining Helmet', category = 'mining', rarity = 'common', price = 30, image = 'mining_helmet', description = 'Hard-shell helmet. Required PPE on any mining site.', payload = { items = { I('mining_helmet') } } }
add { sku = 'item_mining_gloves', kind = 'item', name = 'Mining Gloves', category = 'mining', rarity = 'common', price = 25, image = 'mining_gloves', description = 'Reinforced work gloves that keep your hands in one piece.', payload = { items = { I('mining_gloves') } } }
add { sku = 'item_mining_lantern', kind = 'item', name = 'Mining Lantern', category = 'mining', rarity = 'common', price = 35, image = 'mining_lantern', description = 'A bright lantern for the deep tunnels.', payload = { items = { I('mining_lantern') } } }
add { sku = 'item_gem_cutting_kit', kind = 'item', name = 'Gem Cutting Kit', category = 'mining', rarity = 'uncommon', price = 90, image = 'gem_cutting_kit', req_level = 2, req_track = 'refining', description = 'Precision tools for cutting rough gems at the workshop.', payload = { items = { I('gem_cutting_kit') } } }
add { sku = 'item_smelting_flux', kind = 'item', name = 'Smelting Flux (x10)', category = 'mining', rarity = 'common', price = 40, image = 'smelting_flux', description = 'Ten units of flux for the smelter.', payload = { items = { I('smelting_flux', 10) } } }

-- ============ ITEMS: CIVILIAN ============
add { sku = 'item_felling_axe', kind = 'item', name = 'Felling Axe', category = 'civilian', rarity = 'common', price = 50, image = 'felling_axe', description = 'A balanced axe for felling timber.', payload = { items = { I('felling_axe') } } }
add { sku = 'item_chainsaw', kind = 'item', name = 'Chainsaw', category = 'civilian', rarity = 'uncommon', price = 160, image = 'chainsaw', req_level = 5, req_track = 'lumber', description = 'Cut through trunks in a fraction of the time.', payload = { items = { I('chainsaw') } } }
add { sku = 'item_fishing_rod', kind = 'item', name = 'Fishing Rod', category = 'civilian', rarity = 'common', price = 45, image = 'fishing_rod', description = 'A dependable rod for pier and shore.', payload = { items = { I('fishing_rod') } } }
add { sku = 'item_fishing_bait', kind = 'item', name = 'Fishing Bait (x10)', category = 'civilian', rarity = 'common', price = 15, image = 'fishing_bait', description = 'A tub of bait. Ten casts worth.', payload = { items = { I('fishing_bait', 10) } } }
add { sku = 'item_fishing_net', kind = 'item', name = 'Fishing Net', category = 'civilian', rarity = 'uncommon', price = 70, image = 'fishing_net', req_level = 3, req_track = 'fishing', description = 'Net for bigger hauls near the harbour.', payload = { items = { I('fishing_net') } } }
add { sku = 'item_hard_hat', kind = 'item', name = 'Hard Hat', category = 'civilian', rarity = 'common', price = 25, image = 'hard_hat', description = 'Site-approved head protection.', payload = { items = { I('hard_hat') } } }
add { sku = 'item_hi_vis_vest', kind = 'item', name = 'Hi-Vis Vest', category = 'civilian', rarity = 'common', price = 25, image = 'hi_vis_vest', description = 'Be seen on the job. Fluorescent and reflective.', payload = { items = { I('hi_vis_vest') } } }
add { sku = 'item_hedge_trimmer', kind = 'item', name = 'Hedge Trimmer', category = 'civilian', rarity = 'common', price = 60, image = 'hedge_trimmer', description = 'Petrol hedge trimmer for landscaping contracts.', payload = { items = { I('hedge_trimmer') } } }
add { sku = 'item_recycling_bags', kind = 'item', name = 'Recycling Bags (x5)', category = 'civilian', rarity = 'common', price = 20, image = 'recycling_bag', description = 'Five heavy-duty bags for sorted recycling.', payload = { items = { I('recycling_bag', 5) } } }
add { sku = 'item_repairkit', kind = 'item', name = 'Repair Kit', category = 'items', rarity = 'common', price = 20, price_cash = 450, image = 'repairkit', description = 'Fix your ride on the roadside. Also payable in cash.', payload = { items = { I('repairkit') } } }
add { sku = 'item_firstaid', kind = 'item', name = 'First Aid Kit', category = 'items', rarity = 'common', price = 15, price_cash = 300, image = 'firstaid', description = 'Patch yourself up between jobs. Also payable in cash.', payload = { items = { I('firstaid') } } }
add { sku = 'item_water_pack', kind = 'item', name = 'Water Bottles (x5)', category = 'items', rarity = 'common', price = 8, price_cash = 150, image = 'water_bottle', description = 'Stay hydrated. Five bottles.', payload = { items = { I('water_bottle', 5) } } }
add { sku = 'item_sandwich_pack', kind = 'item', name = 'Sandwiches (x5)', category = 'items', rarity = 'common', price = 8, price_cash = 150, image = 'sandwich', description = 'Five fresh sandwiches for a long shift.', payload = { items = { I('sandwich', 5) } } }

-- ============ XP PACKS ============
local function xp(sku, track, label, amount, price, rarity, lvl)
    add { sku = sku, kind = 'xp', name = label .. ' XP +' .. amount, category = 'xp', rarity = rarity, price = price, image = 'xp', req_level = lvl or 0, req_track = (lvl or 0) > 0 and track or nil,
      description = 'Instantly adds ' .. amount .. ' ' .. label .. ' XP to your profile.', payload = { track = track, amount = amount } }
end
xp('xp_mining_100', 'mining', 'Mining', 100, 40, 'common')
xp('xp_mining_250', 'mining', 'Mining', 250, 90, 'uncommon')
xp('xp_mining_600', 'mining', 'Mining', 600, 190, 'rare', 5)
xp('xp_fishing_150', 'fishing', 'Fishing', 150, 55, 'common')
xp('xp_fishing_500', 'fishing', 'Fishing', 500, 160, 'rare', 4)
xp('xp_lumber_150', 'lumber', 'Lumber', 150, 55, 'common')
xp('xp_recycling_150', 'recycling', 'Recycling', 150, 55, 'common')
xp('xp_construction_150', 'construction', 'Construction', 150, 55, 'common')
xp('xp_general_200', 'general', 'General', 200, 70, 'uncommon')
xp('xp_general_800', 'general', 'General', 800, 240, 'rare', 8)

-- ============ REPUTATION PACKS ============
local function rep(sku, track, label, amount, price, rarity, lvl)
    add { sku = sku, kind = 'rep', name = label .. ' Reputation +' .. amount, category = 'reputation', rarity = rarity, price = price, image = 'rep', req_level = lvl or 0, req_track = (lvl or 0) > 0 and track or nil,
      description = 'Adds ' .. amount .. ' ' .. label .. ' reputation. Reputation tiers unlock better contracts and buyers (0 Newcomer, 50 Known, 150 Trusted, 350 Respected, 700 Veteran).', payload = { track = track, amount = amount } }
end
rep('rep_mining_10', 'mining', 'Mining', 10, 60, 'common')
rep('rep_mining_30', 'mining', 'Mining', 30, 160, 'rare', 5)
rep('rep_fishing_10', 'fishing', 'Fishing', 10, 60, 'common')
rep('rep_lumber_10', 'lumber', 'Lumber', 10, 60, 'common')
rep('rep_general_20', 'general', 'General', 20, 110, 'uncommon', 3)

-- ============ BOOSTERS ============
local function boost(sku, name, kind, mult, minutes, price, rarity, desc, lvl)
    add { sku = sku, kind = 'booster', name = name, category = 'boosters', rarity = rarity, price = price, image = 'booster_' .. kind, req_level = lvl or 0, req_track = (lvl or 0) > 0 and 'general' or nil,
      description = desc, payload = { booster = { kind = kind, multiplier = mult, minutes = minutes } } }
end
boost('boost_xp15_1h', 'XP Booster x1.5 (1 hour)', 'xp', 1.5, 60, 80, 'common', 'Earn 50% more XP from every job for one hour. The highest active booster applies; durations extend.')
boost('boost_xp15_3h', 'XP Booster x1.5 (3 hours)', 'xp', 1.5, 180, 200, 'uncommon', 'Earn 50% more XP from every job for three hours.')
boost('boost_xp2_1h', 'XP Booster x2 (1 hour)', 'xp', 2.0, 60, 140, 'rare', 'Double XP from every job for one hour.', 5)
boost('boost_xp2_3h', 'XP Booster x2 (3 hours)', 'xp', 2.0, 180, 360, 'rare', 'Double XP from every job for three hours.', 5)
boost('boost_rep15_1h', 'Reputation Booster x1.5 (1 hour)', 'rep', 1.5, 60, 90, 'uncommon', 'Earn 50% more reputation for one hour.')
boost('boost_luck15_1h', 'Mining Luck x1.5 (1 hour)', 'mining_luck', 1.5, 60, 120, 'rare', 'Improves your odds of rare finds when mining for one hour.', 3)
boost('boost_luck15_3h', 'Mining Luck x1.5 (3 hours)', 'mining_luck', 1.5, 180, 300, 'legendary', 'Improves your odds of rare finds when mining for three hours.', 3)

-- ============ SPECIAL ============
add { sku = 'special_diving_gear', kind = 'special', name = 'Diving Gear Set', category = 'special', rarity = 'uncommon', price = 120, image = 'diving_gear', description = 'Tank and mask for underwater work.', payload = { items = { I('diving_gear') } } }
add { sku = 'special_parachute', kind = 'special', name = 'Parachute', category = 'special', rarity = 'uncommon', price = 60, image = 'parachute', description = 'Because stairs are boring.', payload = { items = { I('parachute') } } }
add { sku = 'special_silver_necklace', kind = 'special', name = 'Silver Necklace Gift', category = 'special', rarity = 'rare', price = 260, image = 'silver_necklace', req_level = 8, req_track = 'general', description = 'A hand-polished silver necklace, a gift worth giving.', payload = { items = { I('silver_necklace') } } }
add { sku = 'special_diamond_ring', kind = 'special', name = 'Diamond Ring', category = 'special', rarity = 'legendary', price = 500, image = 'diamond_ring', req_level = 15, req_track = 'general', description = 'A flawless diamond ring. Make it count.', payload = { items = { I('diamond_ring') } } }
add { sku = 'special_gem_showcase', kind = 'special', name = 'Gem Showcase Case', category = 'special', rarity = 'legendary', price = 700, image = 'cut_emerald', req_level = 20, req_track = 'mining', stock = 50, per_player_limit = 1, featured = 1, description = 'Limited run of 50. A case holding a cut emerald, ruby and sapphire.', payload = { items = { I('cut_emerald'), I('cut_ruby'), I('cut_sapphire') } } }
add { sku = 'special_founders_crate', kind = 'special', name = 'Founders Crate', category = 'special', rarity = 'legendary', price = 600, image = 'salvage_crate', stock = 100, per_player_limit = 1, req_level = 5, req_track = 'general', description = 'Limited run of 100. A premium salvage crate, a 3-hour mining luck booster and 200 general XP.', payload = { items = { I('salvage_crate') }, xp = { { track = 'general', amount = 200 } }, booster = { kind = 'mining_luck', multiplier = 1.5, minutes = 180 } } }

ShopSeedPromos = {
    { code = nil, title = 'Booster Week: 15% off all boosters', discount_pct = 15, category = 'boosters', days = 14 },
    { code = 'VICEBEACH', title = 'Welcome code: 10% off everything', discount_pct = 10, days = 60 },
}