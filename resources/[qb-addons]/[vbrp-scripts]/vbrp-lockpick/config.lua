Config = {}

Config.Debug = false
Config.Volume = 0.5 -- 0.0 to 1.0, minigame sound volume

-- Tier tuning. All lift values are on a 0..1 scale of how far a pin travels.
--   pins        number of pins in the lock
--   sweet       width of the hidden sweet spot (smaller = harder)
--   hold        seconds the pin must be held inside the sweet spot to set
--   rise        how fast a pin lifts while you push (per second)
--   catch       speed multiplier inside the sweet spot (smaller = pin barely moves, you must feather the key)
--   zone        how far before the sweet spot the pin starts to resist and shake
--   over        how far past the sweet spot you can go before the pick bends
--   fall        how fast an un-pushed pin drops (per second)
--   wrongCost   durability lost each time the pick bends (durability is 100)
--   time        time limit in seconds (0 = unlimited)
--   hint        true = the pin glows while it is in the sweet spot (beginner help)
--   showBinding true = a marker shows which pin is binding right now
Config.Tiers = {
    easy   = { pins = 3, sweet = 0.24, hold = 0.40, rise = 0.75, catch = 0.55, zone = 0.18, over = 0.05,  fall = 0.90, wrongCost = 20, time = 90, hint = true,  showBinding = true  },
    medium = { pins = 4, sweet = 0.16, hold = 0.46, rise = 0.80, catch = 0.42, zone = 0.15, over = 0.04,  fall = 0.95, wrongCost = 25, time = 80, hint = false, showBinding = true  },
    hard   = { pins = 5, sweet = 0.10, hold = 0.55, rise = 0.85, catch = 0.34, zone = 0.13, over = 0.03,  fall = 1.00, wrongCost = 30, time = 70, hint = false, showBinding = false },
    expert = { pins = 6, sweet = 0.07, hold = 0.65, rise = 0.90, catch = 0.30, zone = 0.12, over = 0.025, fall = 1.05, wrongCost = 34, time = 60, hint = false, showBinding = false },
}

Config.DefaultTier = 'medium'

-- Server side: an attempt that reports SUCCESS faster than this (seconds) is rejected and logged.
Config.MinSeconds = { easy = 2.5, medium = 3.5, hard = 4.5, expert = 6.0 }

-- Server side: a token expires after this many seconds beyond the tier time limit (and for unlimited tiers after 180s).
Config.TokenGraceSeconds = 20

-- Server side: how long a validated success can be claimed with ConsumeSuccess (milliseconds).
Config.ResultClaimMs = 20000

-- Minimum delay between two BeginAttempt calls for the same player (milliseconds).
Config.BeginCooldownMs = 600

Config.LogRejected = true
