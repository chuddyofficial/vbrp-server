Config = {}

Config.Command = 'rewards'
Config.AdminCommand = 'rewardadmin'
Config.PopupOnLogin = true          -- notify (and offer to open) when a daily reward is waiting
Config.PopupDelayMs = 25000         -- after character load
Config.DayOffsetHours = 0           -- shifts the daily reset (server UTC + offset). 0 = midnight UTC
Config.GraceDays = 1                -- missed days tolerated before the streak resets (1 = one-day grace)

-- payout-cap source used with vbrp-economy CheckPayoutCap (Beach Coins only)
Config.PayoutSource = 'rewards'

-- ---- playtime accounting (server side) ----
Config.TickSeconds = 60             -- server samples position every tick
Config.MoveMeters = 2.0             -- moved at least this far since last sample = active
Config.AfkSeconds = 300             -- no movement for this long = AFK (unless client reports input, see below)
Config.InputReportSeconds = 120     -- client reports "I used controls" at most this often
Config.StationaryMaxSeconds = 1200  -- max stationary-but-input time credited in a row
Config.FlushSeconds = 300           -- write playtime to DB this often (and on drop)

-- ---- daily streak: 7 cards, cycles after day 7 (streak keeps counting) ----
-- items must exist in qb-core shared items. coins = Beach Coins. xp = { track, amount } (optional)
Config.Daily = {
    [1] = { label = 'Day 1', items = { { 'water_bottle', 2 }, { 'sandwich', 2 } } },
    [2] = { label = 'Day 2', items = { { 'coffee', 2 }, { 'bandage', 2 } } },
    [3] = { label = 'Day 3', items = { { 'lockpick', 1 } }, coins = 5 },
    [4] = { label = 'Day 4', items = { { 'tosti', 3 }, { 'water_bottle', 3 } } },
    [5] = { label = 'Day 5', items = { { 'repairkit', 1 } }, xp = { 'general', 150 } },
    [6] = { label = 'Day 6', items = { { 'advancedlockpick', 1 }, { 'bandage', 3 } }, coins = 10 },
    [7] = { label = 'Day 7', items = { { 'sandwich', 3 }, { 'coffee', 3 } }, coins = 25, xp = { 'general', 300 } },
}

-- ---- playtime milestones (hours of ACTIVE play) ----
Config.Milestones = {
    { hours = 1,   label = 'Getting Started', items = { { 'water_bottle', 2 } }, coins = 5 },
    { hours = 5,   label = 'Regular',         items = { { 'sandwich', 3 }, { 'coffee', 2 } }, coins = 10 },
    { hours = 10,  label = 'Local',           items = { { 'repairkit', 1 }, { 'lockpick', 2 } }, coins = 20, xp = { 'general', 200 } },
    { hours = 25,  label = 'Familiar Face',   items = { { 'advancedlockpick', 1 }, { 'bandage', 5 } }, coins = 40, xp = { 'general', 400 } },
    { hours = 50,  label = 'Veteran',         items = { { 'repairkit', 2 } }, coins = 75, xp = { 'general', 800 } },
    { hours = 100, label = 'Pillar of the City', items = { { 'advancedlockpick', 2 }, { 'repairkit', 2 } }, coins = 150, xp = { 'general', 1500 } },
}
