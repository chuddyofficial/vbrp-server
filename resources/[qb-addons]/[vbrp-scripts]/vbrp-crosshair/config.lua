Config = {}

Config.Command = 'crosshair'          -- /crosshair opens the editor, /crosshair on|off toggles it
Config.DefaultKey = ''                -- optional key to open the editor ('' = none; players can bind one in Settings > Key Bindings)

-- When the crosshair is shown: 'aim' = only while aiming with a gun, 'armed' = whenever a gun is in hand, 'always'
Config.DefaultShow = 'aim'

-- No custom crosshair while one of these is in hand (scoped weapons have their own reticle, melee has none)
Config.HideForGroups = {
    [-1212426201] = true,   -- sniper rifles (scope view)
    [-728555052]  = true,   -- melee
    [-1569615261] = true,   -- unarmed
    [1566990507]  = true,   -- throwables? (kept off: they use the throw arc)
}
Config.HideForWeapons = { 'weapon_huntingrifle', 'weapon_stungun' }   -- the stun gun keeps its own laser dot

-- What a new player starts with
Config.Default = {
    enabled = true, style = 'cross', color = '#2fd8ee', size = 12, thickness = 2, gap = 5,
    opacity = 100, outline = true, outlineThickness = 1, dot = false, show = 'aim',
}