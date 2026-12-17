Config = {}

-- Fixed track list (contract). Do not rename.
Config.Tracks = {
    'general', 'mining', 'refining', 'recycling', 'lumber', 'fishing', 'construction', 'scrapyard',
    'salvage', 'landscaping', 'trucking', 'delivery', 'farming', 'sanitation', 'courier', 'towing',
}

Config.MaxLevel = 50
Config.LevelBase = 120      -- xp to reach level L (cumulative) = floor(LevelBase * L ^ LevelExp)
Config.LevelExp = 1.7

Config.MaxRep = 1000
Config.RepTiers = {         -- ascending by min
    { min = 0,   name = 'Newcomer' },
    { min = 50,  name = 'Known' },
    { min = 150, name = 'Trusted' },
    { min = 350, name = 'Respected' },
    { min = 700, name = 'Veteran' },
}

-- Per-call sanity caps. A single call above these is rejected AND flagged.
Config.MaxXPPerCall = 500
Config.MaxRepPerCall = 25
Config.MaxCoinsPerCall = 1000000
Config.MaxStatIncrement = 1000000000

-- Persistence
Config.FlushSeconds = 45            -- write-behind interval for XP/rep/stats/payout buckets
Config.SettingsRefreshSeconds = 120 -- re-read vbrp_settings (picks up manual DB edits)
Config.TransactionKeepDays = 0      -- 0 = keep forever; >0 prunes vbrp_transactions older than N days on start
Config.AuditKeepDays = 0            -- same for vbrp_audit
Config.PayoutKeepHours = 72         -- vbrp_payouts rows older than this are pruned

-- Client toasts (always via vbrp:client:toast)
Config.ToastXP = true
Config.ToastRep = false
Config.ToastCoins = true

-- Payout cap (per citizen, per payout source, per hour). Override per source with setting payout.hourly_cap.<source>
Config.DefaultHourlyCap = 6000

-- Booster limits
Config.BoosterKinds = { xp = true, rep = true, mining_luck = true }
Config.MaxBoosterMultiplier = 10.0
Config.MaxBoosterMinutes = 10080    -- 7 days per activation

-- Security
Config.StrikeWindowSeconds = 600
Config.StrikeLimit = 3              -- severity>=2 flags in the window before the optional kick
Config.FlagLogCooldownSeconds = 20  -- identical (src+code) flags are logged to Discord at most this often
Config.SpamDenyThreshold = 25       -- RateLimit denials per key within 60s that count as event spam
Config.IdempotencyMaxEntries = 20000

-- Discord
Config.Channels = { 'economy', 'store', 'admin', 'referral', 'mining', 'security' }
Config.ChannelColors = {
    economy = 3066993, store = 15844367, admin = 10181046,
    referral = 3447003, mining = 12370112, security = 15158332,
}
Config.WebhookUsername = 'VBRP Economy'
Config.FooterText = 'VBRP DEV'
Config.QueueMax = 300               -- per channel; oldest dropped beyond this
Config.AggregateSeconds = 300       -- LogAggregate / batched XP summary interval
Config.LogCoins = true              -- every coin change is logged (contract). Do not disable on a live server.
Config.LogXPLarge = 200             -- a single XP award at or above this (after multipliers) is logged immediately
Config.LogLevelUpMin = 10           -- level-ups at or above this level are logged immediately, others are batched
