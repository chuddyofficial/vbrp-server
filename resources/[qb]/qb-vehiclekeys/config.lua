Config = {}

-- Key System Settings
Config.PersistentKeys = true -- Whether keys received should be saved after server restart, or not

-- Vehicle lock settings
Config.LockToggleAnimation = {
    AnimDict = 'anim@mp_player_intmenu@key_fob@',
    Anim = 'fob_click',
    Prop = 'prop_cuff_keys_01',
    PropBone = 57005,
    WaitTime = 500,
}
Config.LockAnimSound = 'keys'
Config.LockToggleSound = 'lock'
Config.LockToggleDist = 8.0
Config.RemoteKeyDist = 30.0 -- max range for the remote fob lock/unlock (U key) when not standing near the vehicle

-- NPC Vehicle Lock States
Config.LockNPCDrivingCars = true       -- Lock state for NPC cars being driven by NPCs [true = locked, false = unlocked]
Config.LockNPCParkedCars = true        -- Lock state for NPC parked cars [true = locked, false = unlocked]
Config.UseKeyfob = false               -- you can set this true if you dont need ui
-- Lockpick Settings (minigame: vbrp-lockpick)
Config.RemoveLockpickNormal = 0.85     -- Chance the lockpick is destroyed when the pick SNAPS in the minigame
Config.RemoveLockpickAdvanced = 0.45   -- Chance the advanced lockpick is destroyed when the pick SNAPS
Config.WearLockpickNormal = 0.12       -- Chance the lockpick is used up even after a SUCCESSFUL pick
Config.WearLockpickAdvanced = 0.04     -- Same for the advanced lockpick
Config.LockpickDistance = 3.0          -- How close you must stand to the vehicle
Config.LockpickCooldown = 2500         -- ms between two lockpick attempts (server enforced)
Config.AdvancedTierShift = -1          -- Advanced lockpick makes the minigame this many tiers easier
Config.AdvancedDurability = 1.4        -- Advanced lockpick pick durability multiplier in the minigame
Config.DefaultVehicleTier = 'medium'
Config.ClassTiers = {                  -- GTA vehicle class -> minigame tier (easy / medium / hard / expert)
    [0] = 'medium',  -- compacts
    [1] = 'medium',  -- sedans
    [2] = 'medium',  -- SUVs
    [3] = 'medium',  -- coupes
    [4] = 'medium',  -- muscle
    [5] = 'hard',    -- sports classics
    [6] = 'hard',    -- sports
    [7] = 'expert',  -- super
    [8] = 'easy',    -- motorcycles
    [9] = 'medium',  -- off-road
    [10] = 'hard',   -- industrial
    [11] = 'medium', -- utility
    [12] = 'easy',   -- vans
    [13] = 'easy',   -- cycles
    [17] = 'hard',   -- service
    [18] = 'expert', -- emergency
    [19] = 'expert', -- military
    [20] = 'hard',   -- commercial
}
Config.LockpickAlertSuccessMult = 0.5  -- Police alert chance multiplier after a successful pick (fail = 1.0)
Config.LockpickAlarmChance = 0.5       -- Chance the car alarm goes off when the attempt fails
Config.LockpickAnim = { Dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', Clip = 'machinic_loop_mechandplayer' }
-- Carjack Settings
Config.CarJackEnable = true            -- True allows for the ability to car jack peds.
Config.CarjackingTime = 7500           -- How long it takes to carjack
Config.DelayBetweenCarjackings = 10000 -- Time before you can carjack again
Config.CarjackChance = {
    ['2685387236'] = 0.0,              -- melee
    ['416676503'] = 0.5,               -- handguns
    ['-957766203'] = 0.75,             -- SMG
    ['860033945'] = 0.90,              -- shotgun
    ['970310034'] = 0.90,              -- assault
    ['1159398588'] = 0.99,             -- LMG
    ['3082541095'] = 0.99,             -- sniper
    ['2725924767'] = 0.99,             -- heavy
    ['1548507267'] = 0.0,              -- throwable
    ['4257178988'] = 0.0,              -- misc
}

-- Hotwire Settings
Config.HotwireChance = 0.5        -- Chance for successful hotwire or not
Config.TimeBetweenHotwires = 5000 -- Time in ms between hotwire attempts
Config.minHotwireTime = 20000     -- Minimum hotwire time in ms
Config.maxHotwireTime = 40000     --  Maximum hotwire time in ms
Config.HotwireMinigame = true     -- Play the vbrp-lockpick minigame before hotwiring (pass = guaranteed keys after the shorter wiring time)
Config.HotwireTierShift = -1      -- Hotwire minigame is this many tiers easier than the lockpick tier of the vehicle class
Config.minHotwireTimeMinigame = 6000  -- Wiring time in ms after passing the minigame
Config.maxHotwireTimeMinigame = 11000

-- Police Alert Settings
Config.AlertCooldown = 10000         -- 10 seconds
Config.PoliceAlertChance = 0.75      -- Chance of alerting police during the day
Config.PoliceNightAlertChance = 0.50 -- Chance of alerting police at night (times:01-06)

-- Job Settings
Config.SharedKeys = { -- Share keys amongst employees. Employees can lock/unlock any job-listed vehicle
    ['lspd'] = {    -- Job name
        requireOnduty = false,
        vehicles = {
            'police', -- Vehicle model
            'police2', -- Vehicle model
        }
    },

    ['mechanic'] = {
        requireOnduty = false,
        vehicles = {
            'towtruck',
        }
    }
}

-- These vehicles cannot be jacked
Config.ImmuneVehicles = {
    'stockade'
}

-- These vehicles will never lock
Config.NoLockVehicles = {}

-- These weapons cannot be used for carjacking
Config.NoCarjackWeapons = {
    'WEAPON_UNARMED',
    'WEAPON_Knife',
    'WEAPON_Nightstick',
    'WEAPON_HAMMER',
    'WEAPON_Bat',
    'WEAPON_Crowbar',
    'WEAPON_Golfclub',
    'WEAPON_Bottle',
    'WEAPON_Dagger',
    'WEAPON_Hatchet',
    'WEAPON_KnuckleDuster',
    'WEAPON_Machete',
    'WEAPON_Flashlight',
    'WEAPON_SwitchBlade',
    'WEAPON_Poolcue',
    'WEAPON_Wrench',
    'WEAPON_Battleaxe',
    'WEAPON_Grenade',
    'WEAPON_StickyBomb',
    'WEAPON_ProximityMine',
    'WEAPON_BZGas',
    'WEAPON_Molotov',
    'WEAPON_FireExtinguisher',
    'WEAPON_PetrolCan',
    'WEAPON_Flare',
    'WEAPON_Ball',
    'WEAPON_Snowball',
    'WEAPON_SmokeGrenade',
}
