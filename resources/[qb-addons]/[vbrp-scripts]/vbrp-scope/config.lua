Config = {}

-- Weapons that get the CUSTOM scope (zoom camera + reticle overlay). The hunting rifle is an addon weapon without a scope
-- component, so the game gives it no scope view of its own.
Config.Custom = {
    weapon_huntingrifle = { zooms = { 4.0, 8.0, 12.0 }, start = 1, label = 'HUNTING SCOPE 4-12x' },
    -- weapon_marksmanrifle = { zooms = { 4.0, 8.0 }, start = 1, label = 'MARKSMAN SCOPE 4-8x' },
}

Config.BaseFov = 50.0          -- field of view at 1x; the scope divides it by the zoom
Config.LookSens = 2.2          -- turning speed (lower = steadier), divided by the zoom level
Config.Sway = 0.10             -- crosshair drift in degrees at 4x zoom (it grows a little with the zoom)
Config.BreathSeconds = 9.0     -- how long SHIFT holds your breath steady
Config.BreathRecharge = 3.0    -- seconds to refill after letting go
Config.HoldSway = 0.0       -- drift left while holding your breath (0 = perfectly still)
Config.SettleSeconds = 1.2    -- stay still this long and the drift fades by Config.SettleAmount
Config.SettleAmount = 0.7
Config.CrouchFactor = 0.5     -- drift multiplier while crouched
Config.MoveFactor = 2.0       -- drift multiplier while walking
Config.HeadBone = 31086        -- SKEL_Head

-- Vanilla sniper rifles: make sure the default scope component is on them (given through the inventory they can lose it).
Config.EnsureVanillaScopes = true
Config.VanillaScopes = {
    weapon_sniperrifle        = 'COMPONENT_AT_SCOPE_LARGE_FIXED_ZOOM',
    weapon_heavysniper        = 'COMPONENT_AT_SCOPE_MAX',
    weapon_marksmanrifle      = 'COMPONENT_AT_SCOPE_LARGE_FIXED_ZOOM',
    weapon_marksmanrifle_mk2  = 'COMPONENT_AT_SCOPE_MEDIUM_MK2',
    weapon_heavysniper_mk2    = 'COMPONENT_AT_SCOPE_MAX',
}