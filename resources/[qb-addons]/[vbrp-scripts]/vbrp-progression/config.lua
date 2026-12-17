Config = {}

-- ============================================================================================
--  vbrp-progression config. Achievements unlock ONLY from vbrp-economy local events
--  (vbrp:server:statChanged / vbrp:server:levelUp) plus the periodic sweep, via GrantAchievement.
-- ============================================================================================

Config.Locale = {
    currency = 'BC',
}

Config.ToolDurability = 100          -- info.durability given to unique tool items (vouchers/rewards)
Config.PerkDefaultDays = 21          -- shop discount perks expire after this many days
Config.SweepSeconds = 120            -- re-check level/rep/playtime-based achievements for online players
Config.PlaytimeStat = 'playtime_minutes'
Config.PlaytimeTickSeconds = 60      -- +1 playtime minute per tick for each loaded player

-- Track labels (fixed contract list) + UI group
Config.Tracks = {
    { id = 'general',      label = 'General' },
    { id = 'mining',       label = 'Mining' },
    { id = 'refining',     label = 'Refining' },
    { id = 'recycling',    label = 'Recycling' },
    { id = 'lumber',       label = 'Lumber' },
    { id = 'fishing',      label = 'Fishing' },
    { id = 'construction', label = 'Construction' },
    { id = 'scrapyard',    label = 'Scrapyard' },
    { id = 'salvage',      label = 'Salvage' },
    { id = 'landscaping',  label = 'Landscaping' },
    { id = 'trucking',     label = 'Trucking' },
    { id = 'delivery',     label = 'Delivery' },
    { id = 'farming',      label = 'Farming' },
    { id = 'sanitation',   label = 'Sanitation' },
    { id = 'courier',      label = 'Courier' },
    { id = 'towing',       label = 'Towing' },
}

Config.RepTiers = {   -- mirrors vbrp-economy contract
    { min = 0,   name = 'Newcomer' },
    { min = 50,  name = 'Known' },
    { min = 150, name = 'Trusted' },
    { min = 350, name = 'Respected' },
    { min = 700, name = 'Veteran' },
}
Config.MaxRep = 1000

-- Stats shown in /progress (the economy stores any stat name; these are the ones we label).
-- Other resources feed these through IncStat (see PROGRESS.txt / REQUESTS.txt for the vocabulary).
Config.StatLabels = {
    { id = 'playtime_minutes',    label = 'Time played',          kind = 'minutes', group = 'General' },
    { id = 'ore_mined',           label = 'Ore mined',            group = 'Mining' },
    { id = 'nodes_mined',         label = 'Rock nodes broken',    group = 'Mining' },
    { id = 'rare_finds',          label = 'Rare finds',           group = 'Mining' },
    { id = 'legendary_finds',     label = 'Legendary finds',      group = 'Mining' },
    { id = 'bars_smelted',        label = 'Bars smelted/refined', group = 'Refining' },
    { id = 'gems_cut',            label = 'Gems cut',             group = 'Refining' },
    { id = 'diamonds_cut',        label = 'Diamonds cut',         group = 'Refining' },
    { id = 'jewelry_crafted',     label = 'Jewelry crafted',      group = 'Refining' },
    { id = 'gear_crafted',        label = 'Gear crafted',         group = 'Refining' },
    { id = 'goods_sold_value',    label = 'Goods sold',           kind = 'cash', group = 'Trade' },
    { id = 'contracts_completed', label = 'Contracts completed',  group = 'Trade' },
    { id = 'fish_caught',         label = 'Fish caught',          group = 'Jobs' },
    { id = 'logs_cut',            label = 'Logs cut',             group = 'Jobs' },
    { id = 'recycled_items',      label = 'Items recycled',       group = 'Jobs' },
    { id = 'deliveries_completed', label = 'Deliveries made',     group = 'Jobs' },
    { id = 'tows_completed',      label = 'Tows completed',       group = 'Jobs' },
    { id = 'taxi_fares',          label = 'Taxi fares',           group = 'Jobs' },
    { id = 'farming_tasks',       label = 'Farming tasks',        group = 'Jobs' },
    { id = 'referrals_completed', label = 'Referrals completed',  group = 'Social' },
}

-- ============================================================================================
--  Cosmetic titles (shown in /progress, selectable; the active title is exported via GetTitle)
-- ============================================================================================
Config.Titles = {
    -- id = { label, rarity }
    rock_breaker     = { 'Rock Breaker', 'common' },
    mountain_mover   = { 'Mountain Mover', 'rare' },
    treasure_hunter  = { 'Treasure Hunter', 'rare' },
    lucky_strike     = { 'Lucky Strike', 'legendary' },
    mother_lode      = { 'Mother Lode', 'legendary' },
    master_smelter   = { 'Master Smelter', 'rare' },
    diamond_cutter   = { 'Diamond Cutter', 'rare' },
    master_jeweler   = { 'Master Jeweler', 'rare' },
    tycoon           = { 'Tycoon', 'legendary' },
    contract_king    = { 'Contract King', 'rare' },
    well_known       = { 'Well Known', 'uncommon' },
    respected        = { 'Respected', 'rare' },
    beach_veteran    = { 'Beach Veteran', 'legendary' },
    scout            = { 'Talent Scout', 'rare' },
    builder          = { 'Community Builder', 'legendary' },
    local_legend     = { 'Local', 'uncommon' },
    resident         = { 'Resident', 'rare' },
    furniture        = { 'Part of the Furniture', 'legendary' },
    jack_of_trades   = { 'Jack of All Trades', 'rare' },
    renaissance      = { 'Renaissance Worker', 'legendary' },
    collector        = { 'Collector', 'rare' },
    completionist    = { 'Completionist', 'legendary' },
    newcomer         = { 'Newcomer', 'common' },
    -- per-track masters are generated below (master_<track>, seasoned_<track>)
}

-- ============================================================================================
--  Reward shape (used by achievements and level rewards):
--    coins   = <int BC>
--    items   = { { name='pickaxe', count=1 }, ... }   -- unique tools automatically get durability info
--    booster = { kind='xp'|'rep'|'mining_luck', mult=1.25, minutes=30 }
--    title   = '<title id>'
--    discount = { pct = 10, days = 21 }               -- one-use shop discount perk (vbrp-shop calls ConsumePerk)
--    voucher = { item='jackhammer', label='Jackhammer voucher' }  -- redeemable tool in /progress
--  Items that do not fit the inventory are stashed and can be claimed later in /progress.
-- ============================================================================================

Config.Achievements = {
    -- ---------------------------------------------------------------- mining
    { id = 'first_ore',      group = 'Mining', rarity = 'common',    name = 'First Strike',         desc = 'Mine your first piece of ore.',
      stat = 'ore_mined', goal = 1, reward = { coins = 5 } },
    { id = 'nodes_100',      group = 'Mining', rarity = 'common',    name = 'Rock Breaker',         desc = 'Break 100 rock nodes.',
      stat = 'nodes_mined', goal = 100, reward = { coins = 15, items = { { name = 'smelting_flux', count = 3 } }, title = 'rock_breaker' } },
    { id = 'nodes_1000',     group = 'Mining', rarity = 'rare',      name = 'Mountain Mover',       desc = 'Break 1,000 rock nodes.',
      stat = 'nodes_mined', goal = 1000, reward = { coins = 75, voucher = { item = 'jackhammer', label = 'Jackhammer voucher' }, title = 'mountain_mover' } },
    { id = 'ore_500',        group = 'Mining', rarity = 'uncommon',  name = 'Ore Hauler',           desc = 'Mine 500 pieces of ore.',
      stat = 'ore_mined', goal = 500, reward = { coins = 30, booster = { kind = 'mining_luck', mult = 1.25, minutes = 30 } } },
    { id = 'first_rare',     group = 'Mining', rarity = 'uncommon',  name = 'Glint in the Rock',    desc = 'Find your first rare gem or ore.',
      stat = 'rare_finds', goal = 1, reward = { coins = 10 } },
    { id = 'rare_25',        group = 'Mining', rarity = 'rare',      name = 'Treasure Hunter',      desc = 'Make 25 rare finds.',
      stat = 'rare_finds', goal = 25, reward = { coins = 50, title = 'treasure_hunter' } },
    { id = 'first_legendary', group = 'Mining', rarity = 'legendary', name = 'Legend of the Deep',  desc = 'Find your first legendary item.',
      stat = 'legendary_finds', goal = 1, reward = { coins = 100, title = 'lucky_strike' } },
    { id = 'legendary_5',    group = 'Mining', rarity = 'legendary', name = 'Mother Lode',          desc = 'Find 5 legendary items.',
      stat = 'legendary_finds', goal = 5, reward = { coins = 200, discount = { pct = 15 }, title = 'mother_lode' } },

    -- ---------------------------------------------------------------- refining
    { id = 'first_bar',      group = 'Refining', rarity = 'common',   name = 'Fresh From the Fire', desc = 'Smelt or refine your first bar.',
      stat = 'bars_smelted', goal = 1, reward = { coins = 5 } },
    { id = 'bars_50',        group = 'Refining', rarity = 'uncommon', name = 'Foundryman',          desc = 'Produce 50 bars or ingots.',
      stat = 'bars_smelted', goal = 50, reward = { coins = 25, items = { { name = 'smelting_flux', count = 5 } } } },
    { id = 'bars_500',       group = 'Refining', rarity = 'rare',     name = 'Master Smelter',      desc = 'Produce 500 bars or ingots.',
      stat = 'bars_smelted', goal = 500, reward = { coins = 80, title = 'master_smelter' } },
    { id = 'first_cut',      group = 'Refining', rarity = 'common',   name = 'Facets',              desc = 'Cut or polish your first gem.',
      stat = 'gems_cut', goal = 1, reward = { coins = 10 } },
    { id = 'first_diamond',  group = 'Refining', rarity = 'rare',     name = 'Diamond Cutter',      desc = 'Cut your first diamond.',
      stat = 'diamonds_cut', goal = 1, reward = { coins = 60, title = 'diamond_cutter' } },
    { id = 'diamonds_10',    group = 'Refining', rarity = 'legendary', name = 'Brilliant Cut',      desc = 'Cut 10 diamonds.',
      stat = 'diamonds_cut', goal = 10, reward = { coins = 150, booster = { kind = 'xp', mult = 1.5, minutes = 60 } } },
    { id = 'jewelry_1',      group = 'Refining', rarity = 'common',   name = "Jeweler's Apprentice", desc = 'Craft your first piece of jewelry.',
      stat = 'jewelry_crafted', goal = 1, reward = { coins = 15 } },
    { id = 'jewelry_25',     group = 'Refining', rarity = 'rare',     name = 'Master Jeweler',      desc = 'Craft 25 pieces of jewelry.',
      stat = 'jewelry_crafted', goal = 25, reward = { coins = 75, title = 'master_jeweler' } },
    { id = 'gear_5',         group = 'Refining', rarity = 'uncommon', name = 'Well Equipped',       desc = 'Craft 5 pieces of mining gear.',
      stat = 'gear_crafted', goal = 5, reward = { coins = 20, booster = { kind = 'xp', mult = 1.25, minutes = 30 } } },

    -- ---------------------------------------------------------------- trade & contracts
    { id = 'sold_1k',        group = 'Trade', rarity = 'common',    name = 'Open for Business',    desc = 'Sell $1,000 worth of goods.',
      stat = 'goods_sold_value', goal = 1000, reward = { coins = 10 } },
    { id = 'sold_10k',       group = 'Trade', rarity = 'uncommon',  name = 'Ten Grand',            desc = 'Sell $10,000 worth of goods.',
      stat = 'goods_sold_value', goal = 10000, reward = { coins = 40 } },
    { id = 'sold_100k',      group = 'Trade', rarity = 'rare',      name = 'Six-Figure Seller',    desc = 'Sell $100,000 worth of goods.',
      stat = 'goods_sold_value', goal = 100000, reward = { coins = 120, discount = { pct = 10 } } },
    { id = 'sold_1m',        group = 'Trade', rarity = 'legendary', name = 'Tycoon',               desc = 'Sell $1,000,000 worth of goods.',
      stat = 'goods_sold_value', goal = 1000000, reward = { coins = 250, title = 'tycoon' } },
    { id = 'contract_1',     group = 'Trade', rarity = 'common',    name = 'Signed and Sealed',    desc = 'Complete your first contract.',
      stat = 'contracts_completed', goal = 1, reward = { coins = 20 } },
    { id = 'contract_10',    group = 'Trade', rarity = 'uncommon',  name = 'Reliable Supplier',    desc = 'Complete 10 contracts.',
      stat = 'contracts_completed', goal = 10, reward = { coins = 60 } },
    { id = 'contract_50',    group = 'Trade', rarity = 'rare',      name = 'Contract King',        desc = 'Complete 50 contracts.',
      stat = 'contracts_completed', goal = 50, reward = { coins = 150, title = 'contract_king' } },

    -- ---------------------------------------------------------------- other jobs
    { id = 'tows_25',        group = 'Jobs', rarity = 'uncommon', name = 'Hook It Up',      desc = 'Complete 25 tows.',
      stat = 'tows_completed', goal = 25, reward = { coins = 20 } },
    { id = 'taxi_25',        group = 'Jobs', rarity = 'uncommon', name = 'Fare Enough',     desc = 'Complete 25 taxi fares.',
      stat = 'taxi_fares', goal = 25, reward = { coins = 20 } },
    { id = 'farm_100',       group = 'Jobs', rarity = 'uncommon', name = 'Green Thumb',     desc = 'Complete 100 farming tasks.',
      stat = 'farming_tasks', goal = 100, reward = { coins = 25 } },
    { id = 'fish_100',       group = 'Jobs', rarity = 'uncommon', name = 'The Reel Deal',   desc = 'Catch 100 fish.',
      stat = 'fish_caught', goal = 100, reward = { coins = 25, items = { { name = 'fishing_bait', count = 10 } } } },
    { id = 'logs_100',       group = 'Jobs', rarity = 'uncommon', name = 'Timber!',         desc = 'Cut 100 logs.',
      stat = 'logs_cut', goal = 100, reward = { coins = 25 } },
    { id = 'recycle_250',    group = 'Jobs', rarity = 'uncommon', name = 'Waste Not',       desc = 'Recycle 250 items.',
      stat = 'recycled_items', goal = 250, reward = { coins = 25 } },
    { id = 'deliver_50',     group = 'Jobs', rarity = 'uncommon', name = 'Last Mile',       desc = 'Complete 50 deliveries.',
      stat = 'deliveries_completed', goal = 50, reward = { coins = 25 } },

    -- ---------------------------------------------------------------- reputation
    { id = 'rep_known',      group = 'Reputation', rarity = 'common',   name = 'Known Around Town',  desc = 'Reach Known reputation in any track.',
      rep = { any = true, min = 50 }, reward = { coins = 10, title = 'well_known' } },
    { id = 'rep_trusted',    group = 'Reputation', rarity = 'uncommon', name = 'A Name You Trust',   desc = 'Reach Trusted reputation in any track.',
      rep = { any = true, min = 150 }, reward = { coins = 25 } },
    { id = 'rep_respected',  group = 'Reputation', rarity = 'rare',     name = 'Respected',          desc = 'Reach Respected reputation in any track.',
      rep = { any = true, min = 350 }, reward = { coins = 60, title = 'respected' } },
    { id = 'rep_veteran',    group = 'Reputation', rarity = 'legendary', name = 'Beach Veteran',     desc = 'Reach Veteran reputation in any track.',
      rep = { any = true, min = 700 }, reward = { coins = 150, discount = { pct = 10 }, title = 'beach_veteran' } },
    { id = 'rep_three',      group = 'Reputation', rarity = 'rare',     name = 'Trusted Across Town', desc = 'Be Trusted in 3 different tracks.',
      rep = { tracks = 3, min = 150 }, reward = { coins = 80 } },

    -- ---------------------------------------------------------------- cross-track levels
    { id = 'multi_5x10',     group = 'Levels', rarity = 'rare',      name = 'Jack of All Trades',   desc = 'Reach level 10 in 5 different tracks.',
      levels = { tracks = 5, level = 10 }, reward = { coins = 100, title = 'jack_of_trades' } },
    { id = 'multi_10x10',    group = 'Levels', rarity = 'legendary', name = 'Renaissance Worker',   desc = 'Reach level 10 in 10 different tracks.',
      levels = { tracks = 10, level = 10 }, reward = { coins = 250, title = 'renaissance' } },

    -- ---------------------------------------------------------------- social / referrals
    { id = 'ref_welcome',    group = 'Social', rarity = 'common',   name = 'Welcome Aboard',      desc = 'Join with a friend\'s referral code.',
      stat = 'referral_redeemed', goal = 1, reward = { coins = 10 } },
    { id = 'ref_1',          group = 'Social', rarity = 'uncommon', name = 'Recruiter',           desc = 'Have a referred player reach their first milestone.',
      stat = 'referrals_completed', goal = 1, reward = { coins = 25 } },
    { id = 'ref_5',          group = 'Social', rarity = 'rare',     name = 'Talent Scout',        desc = 'Have 5 referred players reach their first milestone.',
      stat = 'referrals_completed', goal = 5, reward = { coins = 100, title = 'scout' } },
    { id = 'ref_10',         group = 'Social', rarity = 'legendary', name = 'Community Builder',  desc = 'Have 10 referred players reach their first milestone.',
      stat = 'referrals_completed', goal = 10, reward = { coins = 200, discount = { pct = 20 }, title = 'builder' } },

    -- ---------------------------------------------------------------- playtime
    { id = 'play_1h',        group = 'Time', rarity = 'common',   name = 'Settling In',          desc = 'Play for 1 hour.',
      stat = 'playtime_minutes', goal = 60, reward = { coins = 5, title = 'newcomer' } },
    { id = 'play_10h',       group = 'Time', rarity = 'uncommon', name = 'Regular',              desc = 'Play for 10 hours.',
      stat = 'playtime_minutes', goal = 600, reward = { coins = 20 } },
    { id = 'play_50h',       group = 'Time', rarity = 'rare',     name = 'Local',                desc = 'Play for 50 hours.',
      stat = 'playtime_minutes', goal = 3000, reward = { coins = 60, title = 'local_legend' } },
    { id = 'play_200h',      group = 'Time', rarity = 'rare',     name = 'Resident',             desc = 'Play for 200 hours.',
      stat = 'playtime_minutes', goal = 12000, reward = { coins = 150, title = 'resident' } },
    { id = 'play_500h',      group = 'Time', rarity = 'legendary', name = 'Part of the Furniture', desc = 'Play for 500 hours.',
      stat = 'playtime_minutes', goal = 30000, reward = { coins = 300, title = 'furniture' } },

    -- ---------------------------------------------------------------- meta
    { id = 'meta_10',        group = 'Meta', rarity = 'uncommon', name = 'Getting the Hang of It', desc = 'Unlock 10 achievements.',
      meta = 10, reward = { coins = 25 } },
    { id = 'meta_25',        group = 'Meta', rarity = 'rare',     name = 'Collector',            desc = 'Unlock 25 achievements.',
      meta = 25, reward = { coins = 75, title = 'collector' } },
    { id = 'meta_50',        group = 'Meta', rarity = 'legendary', name = 'Completionist',       desc = 'Unlock 50 achievements.',
      meta = 50, reward = { coins = 200, discount = { pct = 15 }, title = 'completionist' } },
}

-- ---------------------------------------------------------------- generated per-track level achievements
-- mining / refining / general get 5, 10, 25, 50; the job tracks get 10 and 50.
local trackLabel = {}
for _, t in ipairs(Config.Tracks) do trackLabel[t.id] = t.label end

local LEVEL_REWARD = {
    [5]  = { coins = 5 },
    [10] = { coins = 15 },
    [25] = { coins = 40 },
    [50] = { coins = 120 },
}
local LEVEL_RARITY = { [5] = 'common', [10] = 'uncommon', [25] = 'rare', [50] = 'legendary' }
local LEVEL_NAME = { [5] = 'Apprentice', [10] = 'Journeyman', [25] = 'Expert', [50] = 'Grandmaster' }

for _, t in ipairs(Config.Tracks) do
    local levels = (t.id == 'general' or t.id == 'mining' or t.id == 'refining') and { 5, 10, 25, 50 } or { 10, 50 }
    Config.Titles['seasoned_' .. t.id] = { 'Seasoned ' .. t.label, 'rare' }
    Config.Titles['master_' .. t.id] = { 'Master of ' .. t.label, 'legendary' }
    for _, lv in ipairs(levels) do
        local rw = { coins = LEVEL_REWARD[lv].coins }
        if lv == 25 then rw.title = 'seasoned_' .. t.id end
        if lv == 50 then rw.title = 'master_' .. t.id end
        Config.Achievements[#Config.Achievements + 1] = {
            id = ('lvl_%s_%d'):format(t.id, lv), group = 'Levels', rarity = LEVEL_RARITY[lv], track = t.id,
            name = ('%s %s'):format(t.label, LEVEL_NAME[lv]),
            desc = ('Reach %s level %d.'):format(t.label, lv),
            level = { track = t.id, level = lv }, reward = rw,
        }
    end
end

-- ============================================================================================
--  Level rewards: claim-once per (citizen, track, level). 'default' applies to every track that
--  has no entry of its own. Thematic extras are merged in by Config.TrackExtras.
-- ============================================================================================
Config.LevelRewards = {
    general = {
        [5]  = { coins = 15 },
        [10] = { coins = 30, booster = { kind = 'xp', mult = 1.25, minutes = 30 } },
        [15] = { coins = 40, items = { { name = 'hard_hat', count = 1 } } },
        [20] = { coins = 50, discount = { pct = 10 } },
        [25] = { coins = 80, booster = { kind = 'rep', mult = 1.5, minutes = 60 } },
        [30] = { coins = 100, discount = { pct = 10 } },
        [40] = { coins = 150, booster = { kind = 'xp', mult = 1.5, minutes = 90 } },
        [50] = { coins = 300, title = 'completionist', discount = { pct = 20 } },
    },
    default = {
        [5]  = { coins = 15 },
        [10] = { coins = 30, booster = { kind = 'xp', mult = 1.25, minutes = 30 } },
        [25] = { coins = 75, discount = { pct = 10 } },
        [50] = { coins = 200, discount = { pct = 15 } },   -- title master_<track> added automatically
    },
}

-- Track-specific extras merged into the default rewards (items are plain, tools are vouchers).
Config.TrackExtras = {
    mining = {
        [5]  = { items = { { name = 'mining_gloves', count = 1 }, { name = 'smelting_flux', count = 2 } } },
        [10] = { booster = { kind = 'mining_luck', mult = 1.25, minutes = 30 } },
        [25] = { voucher = { item = 'jackhammer', label = 'Jackhammer voucher' }, title = 'seasoned_mining' },
    },
    refining = {
        [5]  = { items = { { name = 'smelting_flux', count = 5 } } },
        [25] = { voucher = { item = 'gem_cutting_kit', label = 'Gem Cutting Kit voucher' }, title = 'seasoned_refining' },
    },
    recycling    = { [5] = { items = { { name = 'recycling_bag', count = 3 } } } },
    lumber       = { [5] = { voucher = { item = 'felling_axe', label = 'Felling Axe voucher' } } },
    fishing      = { [5] = { items = { { name = 'fishing_bait', count = 15 } } } },
    construction = { [5] = { items = { { name = 'hard_hat', count = 1 }, { name = 'hi_vis_vest', count = 1 } } } },
    landscaping  = { [5] = { voucher = { item = 'hedge_trimmer', label = 'Hedge Trimmer voucher' } } },
    salvage      = { [5] = { items = { { name = 'salvage_crate', count = 1 } } } },
    delivery     = { [5] = { items = { { name = 'parcel_box', count = 2 } } } },
}

-- ============================================================================================
--  REFERRALS
-- ============================================================================================
Config.Referral = {
    CodePrefix = 'VB-',
    CodeLength = 6,
    CodeAlphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ',   -- no 0/O/1/I/L

    -- who may redeem
    WindowHours = 72,              -- must redeem within this many hours of first being seen by this resource
    MaxPlaytimeMinutes = 600,      -- ...and have played no more than this
    FirstCharacterOnly = true,     -- the license must own exactly one character
    RejectSameIP = true,           -- same salted IP hash as the referrer
    RejectSameIdentifier = true,   -- same license / discord / steam / fivem hash

    -- limits per referrer
    MaxPerDay = 3,
    MaxTotal = 25,

    -- anti-abuse
    BurstWindowMinutes = 30,       -- this many redeems for one code inside the window -> Flag
    BurstCount = 3,
    BadCodeLimit = 5,              -- invalid-code attempts in 10 min -> Flag

    RateLimit = { window = 60, max = 5 },

    -- Referrer is paid in stages as the REFERRED player progresses. A stage pays when ALL its
    -- conditions are met: minutes = total played minutes, anyLevel = highest level over all tracks.
    -- Setting 'referral.reward_coins' (vbrp-economy) overrides the coins of stage 1 when numeric.
    Stages = {
        { id = 1, label = 'Settles in',   minutes = 120, anyLevel = 3,  coins = 50 },
        { id = 2, label = 'Gets going',   minutes = 600, anyLevel = 10, coins = 100 },
        { id = 3, label = 'Finds a trade', minutes = 1800, anyLevel = 20, coins = 150 },
    },

    -- referred player's welcome pack (granted once on redeem)
    Welcome = {
        coins = 25,
        items = {
            { name = 'pickaxe', count = 1 },
            { name = 'mining_gloves', count = 1 },
            { name = 'fishing_bait', count = 5 },
        },
        booster = { kind = 'xp', mult = 1.25, minutes = 60 },
    },
}
