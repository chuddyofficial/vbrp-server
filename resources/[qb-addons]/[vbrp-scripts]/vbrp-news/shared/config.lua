Config = {}

Config.ChannelName   = 'VICE BEACH NEWS'
Config.Job           = 'reporter'
Config.AllowedJobs   = { 'reporter' }
Config.AllowAdmin    = true            -- QBCore permission 'admin' (or 'god') can use everything
Config.RequireOnDuty = false

-- Items (these already exist in qb-core items.lua with images in qb-inventory)
Config.Items = { camera = 'newscam', mic = 'newsmic', boom = 'newsbmic' }

-- Props / animations
Config.Props = {
    camera = { model = 'prop_v_cam_01',        bone = 28422, pos = vec3(0.0, 0.0, 0.0),    rot = vec3(0.0, 0.0, 0.0) },
    -- the mic pose raises the LEFT arm, so the mic is on the left hand (60309 = left hand, 28422 = right hand). Tune it live with /micprop.
    mic    = { model = 'p_ing_microphonel_01', bone = 60309, pos = vec3(0.055, 0.05, 0.0), rot = vec3(240.0, 60.0, 0.0) },
    boom   = { model = 'prop_v_bmike_01',      bone = 28422, pos = vec3(-0.08, 0.0, 0.0),  rot = vec3(-90.0, 0.0, 0.0) },
}
Config.Anims = {
    camera = { dict = 'missfinale_c2mcs_1', clip = 'fin_c2_mcs_1_camman', flag = 49 },
    mic    = { dict = 'anim@random@shop_clothes@watches', clip = 'idle_c', flag = 49 },
    boom   = { dict = 'missfra1', clip = 'mcs2_crew_idle_m_boom', flag = 49 },
}

-- Camera
Config.Cam = {
    fovMin = 12.0, fovMax = 70.0, fovDefault = 50.0, fovStep = 3.0, fovSmooth = 0.15,
    shake = 0.12,               -- handheld shake amplitude (0 = off)
    streamHz = 8,               -- transform updates per second while live
    batteryMinutes = 60,        -- fake battery drains over this many minutes of camera use
}

-- Broadcast
Config.Broadcast = {
    maxConcurrent = 4,
    titleMax = 60, tickerMax = 180, nameMax = 40, subtitleMax = 50, breakingMax = 80, alertBodyMax = 240,
    startCooldown = 5,           -- seconds between start attempts per player
    relayMinInterval = 80,       -- ms; faster relay events are dropped
    viewerCooldown = 1,          -- seconds between viewer join/leave events
    viewerMaxDistance = 0.0,     -- 0 = unlimited
    micRange = 12.0,             -- reporter with mic within this range of a live cameraman is "on air"
}
Config.Alert = { cooldown = 120, duration = 9000 }
Config.DefaultTicker = 'Welcome to Vice Beach News - live and uncut'

-- Fixed TVs where players can watch the live broadcast (ox_target sphere zones). Edit coords to taste.
Config.Screens = {
    -- { coords = vec3(-1010.0, -1120.0, 2.1), radius = 2.0, label = 'Watch VICE BEACH NEWS' },
}

Config.Keys = {   -- control IDs
    toggleOverlay = 74,   -- H
    zoomIn = 241, zoomOut = 242,  -- scroll
    zoomInKey = 44, zoomOutKey = 38, -- Q / E
    exit1 = 177, exit2 = 194,    -- Backspace / ESC(pause menu is 200)
    golive = 47,                 -- G
}

Config.Debug = false
