Config = {}

-- Doors themselves live in the `vbrp_doors` table and are made in game with /doors.
-- This file only tunes behaviour.

Config.AdminCommand = 'doors'          -- opens the staff panel (permission 'admin')
Config.UseKey = 'E'                    -- default key for the "use door" key mapping; players can rebind it
Config.WorldPrompt = true              -- a small "[E] Unlock door" card floating at the door you are in reach of
Config.UseTarget = true               -- also add an ox_target option on door models when ox_target is running

Config.DefaultMaxDistance = 2.0        -- metres from a door part where the prompt shows
Config.DistanceMargin = 2.0            -- extra metres the server tolerates (latency, ped position drift)
Config.DefaultKeypadRelock = 10        -- seconds; keypad doors relock by themselves after this
Config.ScanRadius = 30.0               -- doors further than this are ignored by the 250 ms prompt check

Config.MaxWrongCodes = 5               -- wrong keypad codes before that player is locked out of that door
Config.LockoutSeconds = 30
Config.ActionCooldownMs = 600          -- per player, between lock/unlock/keypad requests

Config.SoundDistance = 8.0             -- players within this many metres hear the lock sound
