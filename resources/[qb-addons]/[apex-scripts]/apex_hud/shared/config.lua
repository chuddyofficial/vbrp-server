--[[ ═══════════════════════════════════════════════════════════════════════

     █████╗ ██████╗ ███████╗██╗  ██╗    ██╗  ██╗██╗   ██╗██████╗
    ██╔══██╗██╔══██╗██╔════╝╚██╗██╔╝    ██║  ██║██║   ██║██╔══██╗
    ███████║██████╔╝█████╗   ╚███╔╝     ███████║██║   ██║██║  ██║
    ██╔══██║██╔═══╝ ██╔══╝   ██╔██╗     ██╔══██║██║   ██║██║  ██║
    ██║  ██║██║     ███████╗██╔╝ ██╗    ██║  ██║╚██████╔╝██████╔╝
    ╚═╝  ╚═╝╚═╝     ╚══════╝╚═╝  ╚═╝    ╚═╝  ╚═╝ ╚═════╝ ╚═════╝

    APEX HUD — the fully buildable HUD creator
    Every player designs their own HUD in-game: /hudcreator (Y)

    ▸ 1. Core             framework · locale · profile pictures
    ▸ 2. Access           who opens the creator · who is admin
    ▸ 3. Commands & keys  creator · vehicle control · showcase
    ▸ 4. Seatbelt         ejection · vehicle classes
    ▸ 5. Player info      which identity fields exist at all
    ▸ 6. Custom content   custom stats · custom info fields · logo
    ▸ 7. Speed limits     zones shown on road vehicles
    ▸ 8. Stress           optional stress system
    ▸ 9. Defaults & locks server-forced creator values
    ▸ 10. Minimap         native calibration (rarely needs touching)

═══════════════════════════════════════════════════════════════════════ ]]

Config = {}

-- ═══ 1. CORE ═══════════════════════════════════════════════════════════════

Config.Debug = false

-- 'esx' (ESX Legacy) · 'qb' (QBCore) · 'qbx' (QBox)
-- VBRP: QBCore.
Config.Framework = 'qb'

-- 'en' or 'pt' (shared/locales.lua — add your own language there)
Config.Locale = 'en'

-- Profile picture source for the identity avatar. The character MUGSHOT is
-- always used automatically as fallback and needs zero configuration.
-- 'discord' / 'steam' need API keys in server/sv_customize.lua.
-- VBRP: 'mugshot' = neither of the two, so no Discord/Steam key is ever needed
-- or requested; the HUD shows the in-game character mugshot (identity widget).
Config.Profile = 'mugshot'

-- ═══ 2. ACCESS ═════════════════════════════════════════════════════════════
-- Five additive methods per level, always checked server-side. A player
-- passes as soon as the FIRST enabled method says yes.
--   creator → who can open the HUD Creator (default: everyone)
--   admin   → who sees "Apply to all" and can use the showcase

Config.Access = {
    creator = {
        everyone = { enabled = true },
        ace = { enabled = false, permissions = { 'apex.hud.creator' }, acceptOwnerAces = true,
                ownerAces = { 'command', 'txadmin.everything', 'group.admin' } },
        groups = { enabled = false, list = { 'owner', 'god', 'superadmin', 'admin' } },
        jobs = { enabled = false, list = {} },          -- e.g. { police = 0 }
        identifiers = { enabled = false, list = {} },   -- e.g. { 'license:...' }
    },
    admin = {
        everyone = { enabled = false },
        -- VBRP: staff are ACE groups in server.cfg. Only 'apex.hud.admin' (granted to
        -- group.admin + group.god, see SERVER_CFG_LINES.txt) opens Apply to all and
        -- /hudshowcase. acceptOwnerAces is OFF on purpose: the stock owner list contains
        -- 'command', which EVERY staff rank (moderators included) holds on this server.
        ace = { enabled = true, permissions = { 'apex.hud.admin' }, acceptOwnerAces = false,
                ownerAces = { 'command', 'txadmin.everything', 'group.admin' } },
        groups = { enabled = false, list = { 'owner', 'god', 'superadmin', 'admin' } },
        jobs = { enabled = false, list = {} },
        identifiers = { enabled = false, list = {} },
    },
}

-- ═══ 3. COMMANDS & KEYBINDS ════════════════════════════════════════════════

Config.Creator = {
    command = 'hudcreator',       -- opens the APEX HUD Creator
    keyBind = 'Y',                -- false to disable the keybind
    aliasCommand = 'hudsettings', -- legacy alias, false to disable
}

Config.VehicleControl = {
    enable = true,
    command = 'vehiclecontrol',   -- draggable doors/windows/seats panel
    keyBind = 'Z',                -- false to disable
}

Config.VehicleKeybinds = {
    indicatorLeft  = { enable = true, command = 'indicator_left',  keyBind = 'LEFT' },
    indicatorRight = { enable = true, command = 'indicator_right', keyBind = 'RIGHT' },
    hazard         = { enable = true, command = 'hazard_lights',   keyBind = 'DOWN' },
    cruiseControl  = { enable = true, command = 'cruise_control',  keyBind = 'CAPITAL' },
    seatbelt       = { enable = true, command = 'seatbelt',        keyBind = 'B' },
}

-- VBRP: PEEK. Hold this key in game to reveal every widget that is set to
-- "When needed" (HUD Creator > Visibility). It fades out ~1.4 s after release.
-- Registered in client/cl_bridge.lua (an open file) as +<command> / -<command>;
-- players can rebind it in the FiveM key settings. F9 was free on this server
-- (LALT is taken by ox_target / tackle / qb-menu). false = no default key.
-- /<command> alone (no key) peeks for 6 seconds.
Config.Peek = {
    enable = true,
    command = 'hudpeek',
    keyBind = 'F9',
}

-- VBRP: visual skin. 'vbrp' = dark-glass chips, pulsing low vitals, readable vehicle
-- cluster (web/css/vbrp-skin.css). 'classic' = stock Apex look. Sent to the NUI by
-- client/cl_bridge.lua. Purely visual.
Config.HudStyle = 'vbrp'

-- Content-creation mode: every model of every widget at once, centred on a
-- magenta chroma background (UltraKey-ready). /hudshowcase · ←/→ · ESC
Config.Showcase = {
    enable = true,
    command = 'hudshowcase',
    adminOnly = true,
}

-- Also available: /togglehud (hide/show the whole HUD) and /minimapfix
-- (in-game radar alignment mode that prints values to F8).

-- ═══ 4. SEATBELT ═══════════════════════════════════════════════════════════

Config.Seatbelt = {
    Enable = true,
    Eject = true,                 -- false = belt reminder/exit blocking only, never throws anyone out
    EjectCheckSpeed = 45,         -- mph: crashes above this can eject an unbelted occupant
    EjectGraceMs = 1500,          -- no ejection this soon after getting into a vehicle
    EjectMaxSpeed = 22.0,         -- m/s cap on the fly-out (about 80 km/h): across the road, not the map
    RagdollTime = 3,              -- seconds of ragdoll after ejection
    VehicleClasses = {0, 1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12, 17, 18, 19, 20},
}

-- ═══ 5. PLAYER INFO ════════════════════════════════════════════════════════
-- Set any to false to remove that element for everyone (players toggle their
-- own visibility per widget inside the Creator).

Config.PlayerInfo = {
    voice = true,
    jobTime = true,
    bankCash = true,
    playerId = true,
    radio = true,
    weapon = true,
}

-- ═══ 6. CUSTOM CONTENT ═════════════════════════════════════════════════════

-- Server logo widget. Replace web/assets/Logo.png with your own.
Config.ServerLogo = {
    enabled = true,
    width = 60,
    height = 60,
}

-- Custom status bars: appear in the vitals cluster, inherit its style, and
-- are fully colorable by each player in the Creator.
-- Update from any resource: exports['apex_hud']:SetCustomStat('hygiene', 80)
Config.CustomStats = {
    -- {
    --     id = 'hygiene',
    --     label = 'Hygiene',
    --     icon = 'droplet',            -- icon name (web/js/icons.js) or raw SVG path
    --     defaultValue = 100,
    --     color = '#4E9CE5',
    --     stateBag = 'hygiene',        -- optional: auto-listen to this player state bag
    -- },
}

-- Custom identity fields.
-- Update from any resource: exports['apex_hud']:UpdatePlayerInfoField('gang', 'Ballas')
Config.CustomInfoFields = {
    -- {
    --     id = 'gang',
    --     label = 'Gang',
    --     icon = 'users',
    --     dataPath = 'gang.label',     -- optional: dot-notation path in PlayerData
    --     defaultValue = 'None',
    --     stateBag = nil,
    -- },
}

-- ═══ 7. SPEED LIMIT ZONES ══════════════════════════════════════════════════
-- Shown on road vehicles only (cars/motorcycles) — never on boats, aircraft,
-- bicycles or trains. Other resources can also push a limit at any time:
--   exports['apex_hud']:SetSpeedLimit(80) / :ClearSpeedLimit()

-- VBRP: limits are in MPH (the HUD converts them when a player uses km/h).
-- The shipped list was odd: a 10 mph 'Highway' covering 2000 m around Chumash
-- and 600-800 m city circles that swallowed the freeways. Zones are circles, so
-- they are kept to dense town centres only (35 mph, the posted limit on city
-- streets); freeways and open country get NO sign (defaultLimit = 0) instead of
-- a wrong one. Keep zones from overlapping. Add more with
-- { name, coords = vector3(x, y, z), radius, speedLimit }.
Config.SpeedLimits = {
    enabled = true,
    checkInterval = 1000,
    defaultLimit = 0,             -- 0 = no limit shown outside zones

    zones = {
        { name = 'Downtown / Legion Square', coords = vector3(195.0, -933.0, 30.0),    radius = 380.0, speedLimit = 35 },
        { name = 'Vinewood',                 coords = vector3(320.0, 180.0, 103.0),    radius = 330.0, speedLimit = 35 },
        { name = 'LSIA Airport',             coords = vector3(-1037.0, -2737.0, 20.0), radius = 450.0, speedLimit = 35 },
        { name = 'Vespucci Beach',           coords = vector3(-1190.0, -1560.0, 4.0),  radius = 280.0, speedLimit = 25 },
        { name = 'Del Perro Pier',           coords = vector3(-1850.0, -1230.0, 13.0), radius = 230.0, speedLimit = 25 },
        { name = 'Sandy Shores',             coords = vector3(1860.0, 3680.0, 33.0),   radius = 330.0, speedLimit = 35 },
        { name = 'Paleto Bay',               coords = vector3(-140.0, 6240.0, 31.0),   radius = 360.0, speedLimit = 35 },
    },
}

-- ═══ 8. STRESS SYSTEM ══════════════════════════════════════════════════════

-- VBRP: ENABLED. qb-core already stores metadata.stress (qb-core/config.lua) and
-- qb-vehiclekeys / qb-ambulancejob / qb-smallresources already send the classic
-- hud:server:GainStress / RelieveStress events: server/sv_customize.lua forwards
-- those to this system. Ragdoll at 100% stress is OFF (a random face-plant in the
-- middle of a roleplay scene is more annoying than fun); the screen blur stays.
Config.Stress = {
    Enabled = true,
    MinimumStress = 50,
    MinimumSpeed = 100,           -- mph threshold for gaining stress while driving
    ShootingChance = 0.1,
    EnableRagdoll = false,        -- VBRP: was true
    RagdollChance = 0.5,
    EatingRelief = 12,
    DrinkingRelief = 8,
}

Config.StressEffects = {
    BlurIntensity = {
        [1] = { min = 50, max = 60,  intensity = 1500 },
        [2] = { min = 60, max = 70,  intensity = 2000 },
        [3] = { min = 70, max = 80,  intensity = 2500 },
        [4] = { min = 80, max = 90,  intensity = 2700 },
        [5] = { min = 90, max = 100, intensity = 3000 },
    },
    EffectInterval = {
        [1] = { min = 50, max = 60,  timeout = math.random(50000, 60000) },
        [2] = { min = 60, max = 70,  timeout = math.random(40000, 50000) },
        [3] = { min = 70, max = 80,  timeout = math.random(30000, 40000) },
        [4] = { min = 80, max = 90,  timeout = math.random(20000, 30000) },
        [5] = { min = 90, max = 100, timeout = math.random(15000, 20000) },
    },
}

-- ═══ 9. SERVER DEFAULTS & LOCKS ════════════════════════════════════════════

-- Force parts of the creator state. Any path listed in LockedSettings shows
-- as locked in the Creator and always uses the value from Config.Defaults.
-- Examples: 'theme.accent', 'widgets.speedo.archetype', 'general.speedUnit'
-- VBRP: nothing is locked, players are free to build their own HUD.
Config.LockedSettings = {}

-- Overrides merged over the built-in default state (same paths as above).
-- Example: Config.Defaults = { ['theme.accent'] = '#C8FF00' }
-- VBRP: leave EMPTY. These are re-applied over a player's saved HUD on every
-- load (see web/js/store.js init), so they behave like soft locks, not like
-- 'new player' defaults. The Vice Beach look (pink accent, round minimap, mph,
-- Balanced visibility) is the built-in default in web/js/store.js instead.
Config.Defaults = {}

-- ═══ 10. MINIMAP CALIBRATION ═══════════════════════════════════════════════
-- Native minimap component offsets (screen fractions), calibrated in-game.
-- If your setup ever differs, players can fine-tune live with /minimapfix
-- (arrows move · SHIFT+arrows resize · ENTER saves · prints values to F8).

-- Both styles baked from in-game /minimapfix runs at 1920x1080, safezone 0.970
-- (2026-08-19). Square came in at dx=-2 dy=11 dw=2% dh=1%, circle at dx=-1
-- dy=-98 dw=1% dh=1%; those deltas are folded into the numbers below, so the
-- fix now starts from zero on both.
Config.MinimapCalibration = {
    square = { map = {x = -0.00614, y = -0.02213, w = 0.13056, h = 0.14443},
               mask = {x = -0.00614, y = 0.01019, w = 0.10200, h = 0.15756},
               blur = {x = -0.01328, y = 0.03039, w = 0.20910, h = 0.23735} },
    circle = { map = {x = -0.01990, y = -0.05098, w = 0.16226, h = 0.22417},
               mask = {x = 0.16880, y = -0.02542, w = 0.05769, h = 0.17422},
               blur = {x = -0.01149, y = -0.01265, w = 0.22596, h = 0.29386} },
}
