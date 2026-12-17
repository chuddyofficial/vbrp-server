Config = {}

Config.Item = 'bodycam'
Config.JobType = 'leo'              -- only this job type may wear it (police)
Config.RateLimitMs = 1200           -- minimum time between two actions per player
Config.CheckItemSeconds = 20        -- a worn camera whose item left the inventory is removed this often
Config.AutoOffWhenOffDuty = true    -- going off duty turns the camera off and takes it off (the item stays in the inventory)
Config.ShowIndicator = true         -- small "REC" light in the corner while the camera is on

-- Frontend sounds, the same family the MDT bodycam viewer uses
Config.Sounds = {
    on     = { name = 'Beep_Green', set = 'DLC_HEIST_HACKING_SNAKE_SOUNDS' },
    off    = { name = 'Beep_Red',   set = 'DLC_HEIST_HACKING_SNAKE_SOUNDS' },
    wear   = { name = 'SELECT',     set = 'HUD_FRONTEND_DEFAULT_SOUNDSET' },
    remove = { name = 'BACK',       set = 'HUD_FRONTEND_DEFAULT_SOUNDSET' },
}

-- Short hand-to-chest animation when clicking the camera
Config.Anim = { dict = 'anim@mp_player_intmenu@key_fob@', clip = 'fob_click', ms = 900 }
