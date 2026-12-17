--[[
    APEX SPY, config.lua
    Everything a server owner may want to change lives here. This file stays
    open and editable on the escrowed build.
]]

Config = {}

-- ─── Language ───────────────────────────────────────────────
-- English is the key: anything a locale has not translated shows in English.
-- One language for the whole server, set here. Shipped: en, pt
Config.locale = 'en'

-- ─── Framework ──────────────────────────────────────────────
-- 'auto' probes es_extended, qbx_core and qb-core in that order. Force one
-- with 'esx', 'qb', 'qbx' or 'standalone'.
-- VBRP: forced to QBCore (qb-core "Kakarot" fork).
Config.framework = 'qb'

-- ─── Inventory ──────────────────────────────────────────────
-- 'auto' uses ox_inventory when it is running, otherwise the framework's own
-- inventory. Items are registered by the resource itself (see INSTALL.md for
-- the ox_inventory / qb-core item definitions and the ESX SQL).
-- VBRP: 'qb' = not ox_inventory, so items go through the qb-core Player
-- functions (wrappers over qb-inventory exports in this qb-core fork).
Config.inventory = 'qb'

Config.items = {
    station  = 'spy_station',    -- the full listening post (laptop + cable + antenna)
    tracker  = 'spy_tracker',    -- GPS tracker, sticks under a vehicle
    mic      = 'spy_mic',        -- hidden room microphone, sticks to any surface
    wire     = 'spy_wire',       -- chest microphone, planted on a person
    camera   = 'spy_camera',     -- spy camera, watched live from the laptop
    repeater = 'spy_repeater',   -- signal repeater, extends the coverage circle
    earpiece = 'spy_earpiece',   -- keeps the audio feed in your ear away from the station
    detector = 'spy_detector',   -- handheld bug detector
    battery  = 'spy_battery',    -- spare battery for any device
}

-- ─── Interaction ────────────────────────────────────────────
-- 'auto' uses ox_target when it is running (eye on the laptop / device:
-- open, pack up, swap the battery) and falls back to TextUI + keys
-- otherwise. Force 'ox_target' or 'textui'.
-- VBRP: ox_target is installed, so the eye is used on the laptop and devices.
Config.interaction = 'ox_target'

-- ─── Notifications ──────────────────────────────────────────
-- 'ox_lib' | 'esx' | 'qb' | 'custom'. With 'custom', edit client/bridge.lua.
Config.notify = {
    system   = 'qb',   -- VBRP: QBCore:Notify (same look as the rest of the server)
    position = 'top-right',
    duration = 4000,
}

-- ─── Animations (the progress bars) ────────────────────────
-- Played while the progress circle runs: planting, packing, swapping a
-- battery, pulling a device. STANDING, with the hands working the device
-- (no kneeling). Any dict / clip from the game works. flag 49 = upper body
-- only + loop, so the legs stay standing and only the arms move.
Config.anims = {
    place   = { dict = 'amb@prop_human_parking_meter@male@base', clip = 'base', flag = 49 },
    pack    = { dict = 'amb@prop_human_parking_meter@male@base', clip = 'base', flag = 49 },
    battery = { dict = 'amb@prop_human_parking_meter@male@base', clip = 'base', flag = 49 },
    pull    = { dict = 'amb@prop_human_parking_meter@male@base', clip = 'base', flag = 49 },
}

-- ─── Progress bar ───────────────────────────────────────────
-- Where the ox_lib progress circle shows (planting, packing, swapping a
-- battery, pulling a device): 'middle' (centre of the screen) or 'bottom'.
Config.progress = {
    position = 'middle',
}

-- ─── Networks (who sees what) ───────────────────────────────
-- Every device belongs to a NETWORK. A player's network is:
--   1. their JOB, when the job is listed in `jobNetworks` (police share one
--      network across the whole department),
--   2. otherwise the crew they joined with a pairing code at a station,
--   3. otherwise their own private network.
Config.networks = {
    jobNetworks = {
        -- VBRP job names (qb-core shared/jobs.lua): lspd and fbi are the leo jobs.
        lspd = { label = 'LSPD Intelligence' },
        fbi  = { label = 'FBI Intelligence' },
    },
    -- Crews: a player can create a pairing code at their station; anyone who
    -- enters it at their own station joins that crew (their devices merge).
    pairing = {
        enabled = true,
        codeLifetimeMin = 10,
        maxMembers = 8,
    },
}

-- ─── Devices ────────────────────────────────────────────────
Config.devices = {
    -- how many of each a network may have deployed at once
    limits = { station = 3, tracker = 8, mic = 8, wire = 4, camera = 6, repeater = 6 },

    -- Battery: hours from 100% to empty in LIVE mode. ECO mode halves the
    -- drain, STEALTH mode (harder to detect) multiplies it by 1.6.
    battery = {
        hours  = { tracker = 8, mic = 5, wire = 3, camera = 10, repeater = 18 },
        warnAt = { 20, 5 },          -- one alert at each threshold
        modeMultiplier = { live = 1.0, eco = 0.5, stealth = 1.6 },
        tickSeconds = 30,            -- how often the server drains batteries
        swapSeconds = 4,             -- progress bar when swapping a battery
        swapDistance = 2.5,
    },

    tracker = {
        plantSeconds = 5,            -- progress bar
        placeDistance = 4.0,         -- max reach when aiming the tracker onto a vehicle
        updateSeconds = { live = 1, eco = 5, stealth = 2 },
        trailPoints = 90,            -- breadcrumbs kept per tracker
        trailStepMetres = 12,        -- a new breadcrumb every N metres travelled
        speedAlertDefault = nil,     -- km/h, nil = off (set per tracker in the laptop)

        -- ⚠ A tracked car only reports LIVE while a player is near it (FiveM
        -- only keeps a vehicle alive on the server with someone around). When
        -- the car drives off alone, the tracker holds its LAST position and
        -- reads "no signal" until a player is near it again. This is an engine
        -- limit, not a range you can widen from a script.

        -- After the car re-streams (a player gets close again) the server has
        -- to find it once more. It matches by number plate.
        relinkByPlate = true,
        -- ⚠ THE FIX for "the tracker jumps to my next vehicle": only re-link
        -- when EXACTLY ONE vehicle has that plate, and never for a blank plate.
        -- So a tracker can never hop onto another car that shares an empty or
        -- duplicate plate (which is what made it follow you into a new car).
        uniquePlateOnly = true,

        -- Fallback attachment if a tracker was placed before this update (no
        -- stored offset). New trackers stick exactly where you aim them.
        mount = { bone = 'chassis', offset = vector3(0.0, -1.35, 0.12), rotation = vector3(-90.0, 0.0, 0.0) },
    },

    mic = {
        range = 9.0,                 -- metres the room mic picks up
        plantSeconds = 3,
        placeDistance = 4.0,         -- max reach when sticking it to a surface
    },

    wire = {
        range = 6.0,                 -- metres around the person wearing it
        plantSeconds = 6,
        plantDistance = 2.0,
        allowSelf = true,            -- an undercover officer can wear their own wire
        bone = 24818,                -- SKEL_Spine3
        offset = vector3(0.0986, 0.1399, 0.0250),
    },

    -- The spy camera. Placed on any surface, then watched live from the
    -- laptop: the feed is the real game rendered from the camera, framed by
    -- the laptop's own window, so what you see is what is really there.
    camera = {
        range = 60.0,                -- how far it can make out movement, in metres
        plantSeconds = 4,
        placeDistance = 4.0,
        -- ⚠ Degrees between the way the PROP faces and the way the LENS looks.
        -- These models are built facing -Y, while a heading of 0 looks +Y, so
        -- the two are back to back and the lens needs half a turn. Change this
        -- if you swap the prop for one built the other way round.
        lensOffset = 180.0,
        pan = 75.0,                  -- degrees it can swivel either way from where it was fitted
        tilt = { min = -60.0, max = 20.0 },
        fov = { min = 18.0, max = 70.0, default = 55.0 },
        panSpeed = 0.18,             -- degrees per pixel dragged in the viewport
        motionCooldown = 25,         -- seconds between two movement alerts of one camera
        grade = 'CAMERA_secuirity',  -- the game's own security camera look
        gradeStrength = 1.0,
        nightVision = true,          -- the viewer may switch to night vision
    },

    -- Signal repeater. Placed upright on the ground, it EXTENDS the coverage
    -- circle: a device inside a repeater's range has signal even when it is
    -- far from every station. The laptop map draws a circle for each source.
    repeater = {
        range = 600.0,               -- coverage radius it adds, in metres
        plantSeconds = 5,
        placeDistance = 5.0,
        command = 'spyantena',       -- /spyantena places or picks one up
        model = 'apxspy7_repeater',
    },

    station = {
        placeDistance = 5.0,         -- max reach when placing the post
        useDistance = 1.6,           -- E prompt distance from the laptop
        packSeconds = 4,
        -- The coverage circle a station's own antenna makes. A repeater adds
        -- more circles further out. Devices outside every circle read weak.
        antennaRange = 700.0,        -- signal quality falls off beyond this distance from a station
        rotation = { idle = 14.0, active = 40.0 },   -- antenna degrees per second
        streamDistance = 220.0,      -- props spawn for players closer than this
        -- The laptop's model space: laptop front is -Y, the antenna sits to the right.
        assembly = {
            { id = 'laptop',       model = 'apxspy6_laptop',       offset = vector3(0.0, 0.0, 0.0),    heading = 0.0 },
            { id = 'cable',        model = 'apxspy6_cable',        offset = vector3(0.0, 0.0, 0.0),    heading = 0.0 },
            { id = 'antenna_base', model = 'apxspy6_antenna_base', offset = vector3(0.43, 0.075, 0.0), heading = 0.0 },
            { id = 'antenna_head', model = 'apxspy6_antenna_head', offset = vector3(0.43, 0.075, 0.50), heading = 0.0, rotating = true },
        },
    },

    detector = {
        range = 24.0,                -- metres a device can be picked up from
        stealthRangeFactor = 0.5,    -- stealth mode devices are found from half the distance
        sweepMs = 500,               -- how often the detector asks the server
        removeDistance = 1.8,        -- how close you must be to pull a device
        removeSeconds = 4,
        recoverItem = true,          -- a pulled device becomes an item in the finder's pockets
        alertOwner = true,           -- the owning network is told a device went dark
        bone = 57005,                -- SKEL_R_Hand
        -- Starting fit only. Tune it in game with /spydetector (admins): the
        -- result is stored in data/detector_fit.json and wins over these two.
        offset = vector3(0.085, 0.014, -0.047),
        rotation = vector3(0.0, 0.0, 0.0),
        fitCommand = 'spydetector',
        -- Key that switches the detector between "only other people's devices"
        -- and "all devices". Players can rebind it in GTA Settings > Key Bindings > FiveM.
        modeKey = 'H',
        anim = { dict = 'cellphone@', clip = 'cellphone_text_read_base', flags = 49 },
    },

    earpiece = {
        bone = 31086,                -- SKEL_Head
        offset = vector3(0.0414, 0.0064, 0.0733),
    },
}

-- ─── Audio ──────────────────────────────────────────────────
-- Live audio rides on the voice resource's Mumble channels: the listener is
-- added as a LISTENER of the channels of everyone inside a mic's range, and
-- never as a speaker, so nothing goes back the other way. Needs pma-voice
-- (or mumble-voip). Voice ACTIVITY (who is talking, the scope) works on any
-- voice setup.
Config.audio = {
    voiceResource = 'auto',        -- 'auto' | 'pma-voice' | 'mumble-voip' | 'none'
    tickMs = 600,                  -- how often listeners are recomputed
    fade = true,                   -- quieter the further from the mic
    minVolume = 0.25,
    identify = true,               -- false = "Voice A/B/C" in the scope instead of character names

    -- ── COMMS: two way voice between operators ────────────────
    -- Everyone on the same network shares a private radio channel while their
    -- laptop is open (or an earpiece is in), so an operator can TALK to you
    -- and you can talk back. Needs pma-voice. Talk on your pma-voice radio
    -- key (set in pma-voice, default is a key you rebind in GTA settings).
    comms = {
        enabled = true,
        requireEarpiece = false,   -- true = only operators with an earpiece in get comms
        channelBase = 770000,      -- radio channels this script uses start here (avoid clashing with your radio script)
    },
    maxListeners = 12,             -- players relayed per mic at once
}

-- ─── Laptop ─────────────────────────────────────────────────
Config.laptop = {
    key = 38,                      -- E, at the laptop
    packKey = 47,                  -- G, pack up / pick up (own network only)
    tickMs = 1000,                 -- live refresh while a laptop is open
    units = 'kmh',                 -- 'kmh' | 'mph'
    -- ── MAIN COLOUR ───────────────────────────────────────────
    -- One hex re-tints the WHOLE interface: the laptop, the detector, the
    -- placement hints, the fit editor, the map blips and coverage. The ramp
    -- (hover, text, glow) and the readable ink on top are derived from it, so
    -- any colour stays legible. Change `brand` and everything follows.
    --   Default: signal amber, neutral between a badge and the street.
    --   Apex blue is '#1F5EFF' if you want the house colour instead.
    -- `bg` is the base tone of the dark surfaces.
    theme = {
        brand = '#FFB020',
        bg    = '#0B0E13',
    },
    allowPlayerAccent = true,      -- each player may pick their own accent in System (stored in their browser only)
}

-- ─── Access control (ADMIN only) ────────────────────────────
-- Admins may open ANY station, run /spykit and /spy_devices. Using your own
-- devices never needs this. Same five stackable methods as every Apex script.
Config.access = {
    everyone = { enabled = false },
    ace = {
        enabled = true,
        permissions = { 'apex.spy' },
        acceptOwnerAces = true,
        -- VBRP: the stock list contains 'command', which this server also grants to
        -- moderators (add_ace group.moderator command allow), so it is dropped.
        ownerAces = { 'txadmin.everything' },
    },
    -- VBRP: admin+ even if the add_ace line was not added yet (group.god = directors,
    -- group.admin = administrators and management). Moderators are NOT included.
    groups = { enabled = true, list = { 'god', 'admin' } },
    jobs = { enabled = false, list = {} },
    identifiers = { enabled = false, list = {} },
}

-- Prints extra information to the console.
Config.debug = false
