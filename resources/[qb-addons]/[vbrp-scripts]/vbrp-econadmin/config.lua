Config = {}

Config.Command = 'econadmin'

-- Hard per-action ceilings (server-enforced; the UI mirrors them).
Config.Max = {
    coins = 100000,      -- per give/remove
    xp = 20000,          -- per give (delivered in <=500 chunks, economy caps one call at 500)
    rep = 500,           -- per give (delivered in <=25 chunks)
    items = 1000,        -- per give/remove (min is always 1)
    price = 100000000,   -- store / refinery price ceiling
    multiplier = 20.0,   -- xp/rep/mining multipliers
    dropWeight = 100000, -- mining.drop.<item> weight override
    boosterMult = 10.0,  -- economy hard limit is 10
    boosterMinutes = 10080,
}

-- Anti-spam. Every call counts against 'general'; writes also count against 'write'.
Config.RateLimit = {
    general = { window = 10, max = 40 },
    write = { window = 10, max = 8 },
}

Config.PageSize = 50          -- default server page size
Config.MaxPage = 100          -- hard cap on rows per query
Config.ReasonMin = 3
Config.ReasonMax = 120

-- Items that can never be given/removed via the panel (extra safety net on top of the QBCore.Shared.Items whitelist).
Config.BlockedItems = {}

-- Fixed track list (contract).
Config.Tracks = {
    'general', 'mining', 'refining', 'recycling', 'lumber', 'fishing', 'construction', 'scrapyard',
    'salvage', 'landscaping', 'trucking', 'delivery', 'farming', 'sanitation', 'courier', 'towing',
}

-- Settings the panel may write (exact keys or patterns with %w+ for a suffix). Everything else is rejected.
-- kind: 'mult' (0..Max.multiplier), 'int' (0..max), 'bool', 'weight' (0..Max.dropWeight)
Config.SettingRules = {
    { key = 'xp.multiplier', kind = 'mult' },
    { prefix = 'xp.multiplier.', kind = 'mult', suffix = 'track' },
    { key = 'rep.multiplier', kind = 'mult' },
    { key = 'mining.reward_mult', kind = 'mult' },
    { key = 'mining.rare_mult', kind = 'mult' },
    { key = 'mining.legendary_mult', kind = 'mult' },
    { prefix = 'mining.drop.', kind = 'weight', suffix = 'item' },
    { prefix = 'payout.hourly_cap.', kind = 'int', max = 1000000, suffix = 'source' },
    { key = 'shop.enabled', kind = 'bool' },
    { key = 'referral.reward_coins', kind = 'int', max = 100000 },
}

Config.Booster = { kinds = { 'xp', 'rep', 'mining_luck' } }
