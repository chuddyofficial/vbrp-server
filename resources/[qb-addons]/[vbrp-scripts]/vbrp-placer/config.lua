Config = {}

Config.Command = 'placer'        -- /placer turns the tool on and off
Config.Permission = 'admin'      -- qb-core permission needed for the command and for every save (the server checks it again)

-- The N key flies the camera here (a rough centre of the new LSPD HQ MLO). Change it if your building is elsewhere.
Config.NewHQ = vector4(84.0, -392.0, 46.0, 0.0)

-- Your character is hidden and frozen while the tool is on. With this on it is moved along with the camera every
-- quarter second so the MLO's own scripts (props, interior streaming) load as if you were really standing there.
-- It is put back where it was when you leave. Turn it off if you only place things outside.
Config.MovePedWithCamera = true

-- Heights written to the config. Existing police coordinates are "standing" coordinates (what your character reports),
-- which is about 1.0 above the floor. Vehicle bays are written a little above the floor so the car settles on it.
Config.StandingZ = 1.0
Config.VehicleZ = 0.3

Config.FreePedModel = 'a_m_y_business_01'   -- model of the preview ped for the "Free ped" entry
Config.FreeVehicleModel = 'police'          -- model of the preview car for vehicle entries without their own model

Config.Speed = { base = 6.0, fast = 4.0, slow = 0.2 }  -- metres per second, and the SHIFT / ALT multipliers
Config.LookSensitivity = 7.0
Config.MarkerRange = 160.0                  -- existing config positions are drawn up to this far from the camera
Config.RayDistance = 80.0                   -- how far the crosshair reaches

-- Positions are saved in the database (table vbrp_placements) and published to every script. These two files only hold a copy:
Config.CacheFile = 'saved/cache.json'          -- mirror of the database so the values exist at boot before the database answers
Config.SaveFile = 'saved/placements.log'      -- history of every save (who, what)
Config.MaxSaveBytes = 200000

-- Leaving the tool restarts the scripts whose positions changed (the resources list of each entry in entries.lua), so they use the new positions at once.
Config.AutoApply = true

-- Control ids (https://docs.fivem.net/docs/game-references/controls/). Change one here if it clashes with another script.
Config.Keys = {
    forward = 32,        -- W
    back = 33,           -- S
    left = 34,           -- A
    right = 35,          -- D
    up = 22,             -- SPACE
    down = 36,           -- LEFT CTRL
    fast = 21,           -- LEFT SHIFT
    slow = 19,           -- LEFT ALT
    place = 24,          -- LEFT MOUSE
    undo = 178,          -- DELETE
    save = 191,          -- ENTER
    saveAlt = 18,        -- ENTER (some keyboards report this id)
    exit = 177,          -- BACKSPACE
    nextEntry = 37,      -- TAB (SHIFT + TAB = previous)
    rotateUp = 241,      -- mouse wheel up
    rotateDown = 242,    -- mouse wheel down
    lengthUp = 172,      -- ARROW UP
    lengthDown = 173,    -- ARROW DOWN
    widthLeft = 174,     -- ARROW LEFT
    widthRight = 175,    -- ARROW RIGHT
    heightUp = 10,       -- PAGE UP
    heightDown = 11,     -- PAGE DOWN
    loadExisting = 45,   -- R
    toggleExisting = 74, -- H
    copy = 26,           -- C
    jumpExisting = 311,  -- K
    jumpNewHQ = 249,     -- N
    teleportHere = 246,  -- Y
    reset = 73,          -- X  forget the saved position of the selected entry (back to the default)
    apply = 199,         -- P  restart the changed scripts now
}
