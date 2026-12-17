--[[
    APEX EMERGENCY CREATOR, config.lua
    Everything a server owner may want to change lives here. This file stays
    open and editable on the escrowed build.

    QUICK START
    1. Put the resource in your resources folder and add `ensure apex_emergencycreator`.
    2. Run `refresh` once so the streamed models are registered.
    3. In game, stand next to a vehicle (or sit in it) and type /emergencycreator.
    4. Drop pieces from the catalogue on the vehicle, drag them with the gizmo, set
       the lights and press Save. The build is stored by plate and every player
       sees it.
    5. Drive the vehicle like a GTA emergency vehicle: tap the horn (E) for
       lights and siren, double tap it for the siren only, hold it for the
       horn. H cycles the light stages, J changes the siren tone, K opens the
       control head (stages, flash pattern, tones, air horn, arrow board,
       scene lights, spotlight aim, message boards) with the mouse.
]]

Config = {}

-- ─── Language ───────────────────────────────────────────────
-- Server default. Players may pick their own with /emergencycreator_lang <code>
-- and go back to this one with /emergencycreator_lang auto. English is the key:
-- anything a locale has not translated shows in English.
-- Shipped: en, pt, es, fr, de
Config.locale = 'en'

-- ─── Framework ──────────────────────────────────────────────
-- 'auto' probes es_extended, qbx_core and qb-core in that order. Force one with
-- 'esx', 'qb', 'qbx' or 'standalone'. Only consulted for the job and group
-- rules below; the resource itself has no framework dependency.
-- VBRP: forced to QBCore (qb-core "Kakarot" fork).
Config.framework = 'qb'

-- ─── Commands and keys ──────────────────────────────────────
Config.commands = {
    editor = 'emergencycreator',        -- opens the creator (access rules below)
    access = 'emergencycreator_access', -- prints the access report for the caller
    lang   = 'emergencycreator_lang',   -- personal language: /emergencycreator_lang pt | auto
}

-- The SIREN follows the horn of the game, like the emergency vehicles of GTA
-- (E on keyboard, L3 on a pad, whatever the player bound the horn to):
--   tap         siren on (and the lights, if they are off) / everything off
--               while the siren sounds
--   double tap  siren on / off, the lights stay as they are (silent run)
--   hold        horn; while the siren is on it is the air horn of the build
-- Set hornControls = false to leave the horn of the game untouched.
--
-- The LIGHTS key and the TONE key are FiveM key bindings: players rebind them
-- in Settings > Key Bindings > FiveM. Inside a vehicle that carries lights, the
-- lights key replaces the headlight switch of the game (also H) so the two
-- never fight for the same press.
Config.keys = {
    hornControls = true,
    doubleTapMs  = 280,   -- second tap within this time = double tap
    hornHoldMs   = 260,   -- pressed longer than this = hold (horn)
    lights = 'H',         -- tap: next light stage. Hold: lights off.
    holdMs = 550,         -- how long the lights key must be held to switch them off
    tone   = 'J',         -- next siren tone while the siren is on
    panel  = 'K',         -- opens the control head with the mouse (you keep driving)
}

-- Native sound played while the horn is held with the siren on.
-- SIRENS_AIRHORN is the air horn of the game's emergency vehicles.
Config.airhorn = 'SIRENS_AIRHORN'

-- The siren and the air horn sound from the vehicle itself, like the siren of
-- a GTA police car, so every player hears them. With needSpeaker = false any
-- vehicle with warning lights has a siren; true keeps the siren for vehicles
-- that carry a siren speaker piece (Sirens and audio in the catalogue).
Config.sirenNeedsSpeaker = false

-- ─── Who may operate the lights and the siren ──────────────
-- seats: 'driver' | 'front' | 'any'
-- jobs: {} lets anyone in the seat use them. { police = 0, ambulance = 2 }
-- limits it to those jobs (name = minimum grade). Checked on the server.
Config.operate = {
    seats = 'driver',
    jobs  = {},
}

-- ─── Control head (the siren controller on screen) ──────────
-- The panel key (K) opens it with the mouse: light stages, flash pattern,
-- siren tones, air horn, traffic arrow, scene lights, spotlight aim and the
-- message boards. You keep driving while it is open; K, Esc or the close
-- button give the mouse back.
--
-- Without the mouse it can stay on screen as a small status display:
-- mode: 'never' (default: only while open, or when the player pins it),
-- 'auto' (for a few seconds after a key press), 'always' (while you sit in
-- an equipped vehicle). Players move it by dragging its top bar.
Config.hud = {
    mode     = 'never',
    seconds  = 4.0,
    position = 'bottom-right',  -- bottom-right | bottom-left | top-right | top-left (until a player moves it)
    scale    = 1.0,
    -- Messages offered for the message boards (two lines of up to 24
    -- characters; the board text is the same for every language).
    boards = {
        { 'SLOW DOWN', 'POLICE AHEAD' },
        { 'KEEP BACK', 'EMERGENCY' },
        { 'ACCIDENT', 'AHEAD' },
        { 'ROAD', 'CLOSED' },
        { 'MERGE', 'LEFT' },
        { 'MERGE', 'RIGHT' },
        { 'FOLLOW', 'ME' },
        { 'STOP', 'POLICE' },
    },
}

-- ─── Light stages (what the lights key cycles through) ──────
-- Every stage names a pattern for the warning lights and one for the work
-- lights. Each piece only follows what its hardware can do: a beacon keeps
-- rotating, a floodlight only knows on and off, a traffic arrow keeps its
-- arrow. Stages that produce the same result on a given vehicle are skipped.
Config.lightStages = {
    { label = 'Alternating',            warning = 'alternate', work = 'off' },
    { label = 'Double flash',           warning = 'double',    work = 'off' },
    { label = 'Triple flash',           warning = 'triple',    work = 'off' },
    { label = 'Strobe',                 warning = 'strobe',    work = 'off' },
    { label = 'Warning and work lights', warning = 'alternate', work = 'steady' },
    { label = 'Work lights only',       warning = 'off',       work = 'steady' },
}

-- ─── Siren tones ────────────────────────────────────────────
-- Native audio names, played from the vehicle (see Config.sirenNeedsSpeaker
-- above). Add or remove entries freely.
Config.sirens = {
    { label = 'Wail',      sound = 'VEHICLES_HORNS_SIREN_1' },
    { label = 'Yelp',      sound = 'VEHICLES_HORNS_SIREN_2' },
    { label = 'Priority',  sound = 'VEHICLES_HORNS_POLICE_WARNING' },
    { label = 'Ambulance', sound = 'VEHICLES_HORNS_AMBULANCE_WARNING' },
    { label = 'Fire',      sound = 'VEHICLES_HORNS_FIRETRUCK_WARNING' },
}

-- ─── Lens colours ───────────────────────────────────────────
-- rgb feeds the projected light. The lens models are shipped for all six.
Config.palette = {
    blue   = { label = 'Blue',   rgb = { 28, 85, 255 } },
    red    = { label = 'Red',    rgb = { 255, 28, 20 } },
    amber  = { label = 'Amber',  rgb = { 255, 155, 18 } },
    white  = { label = 'White',  rgb = { 235, 245, 255 } },
    green  = { label = 'Green',  rgb = { 35, 235, 80 } },
    purple = { label = 'Purple', rgb = { 185, 50, 255 } },
}
Config.paletteOrder = { 'blue', 'red', 'amber', 'white', 'green', 'purple' }
-- true: every warning light and beacon takes any colour above (a beacon with
-- lenses of its own only the colours they exist in). false: each piece keeps
-- the colours of the real product it is modelled on (often blue, red, amber
-- and white only). Work lights stay white and traffic arrows amber either way.
Config.anyLensColour = true

-- Patterns a warning piece may use (the catalogue restricts each piece).
Config.modes = {
    { value = 'off',           label = 'Off' },
    { value = 'steady',        label = 'Steady' },
    { value = 'alternate',     label = 'Alternate A / B' },
    { value = 'double',        label = 'Double flash' },
    { value = 'triple',        label = 'Triple flash' },
    { value = 'strobe',        label = 'Strobe' },
    { value = 'traffic_left',  label = 'Traffic: to the left' },
    { value = 'traffic_right', label = 'Traffic: to the right' },
    { value = 'traffic_out',   label = 'Traffic: open both ways' },
    { value = 'beacon',        label = 'Rotating' },
}

-- ─── Limits and performance ─────────────────────────────────
Config.limits = {
    maxItems        = 16,     -- pieces per vehicle
    maxPointLights  = 32,     -- projected warning lights; nearest vehicles first
    maxSpotLights   = 16,     -- work/rotating beams; emissive lenses remain visible beyond this budget
    maxBoardScreens = 3,      -- message boards drawn per frame
    maxBoardGlyphs  = 144,    -- letters drawn per frame
    positionRange   = 8.0,    -- metres from the vehicle origin a piece may be placed
    lightRange      = { min = 0.5, max = 25.0 },   -- warning light projection, metres
    workRange       = { min = 5.0, max = 120.0 },  -- work light projection, metres
}

Config.performance = {
    buildDistance = 180.0,    -- vehicles farther than this carry no props on this client
    lightDistance = 120.0,    -- projected lights stop beyond this distance
    boardDistance = 35.0,     -- message board text stops beyond this distance
    modelTimeout  = 8000,     -- ms to wait for a streamed model
}

-- ─── Persistence ────────────────────────────────────────────
-- Builds are stored on the server by plate (server KVP, no SQL) and follow the
-- vehicle every time it spawns. With persist = false a build lives only while
-- the vehicle exists.
Config.persist = true

-- ─── Livery (stickers: text, emblems, patterns, images) ─────
-- Stickers are drawn on the body of the vehicle, bent to its shape, and are
-- part of the build (saved by plate, seen by every player). They are drawn,
-- not spawned: no props, no texture replacement, every vehicle its own.
Config.livery = {
    maxPerVehicle   = 16,     -- stickers per vehicle
    drawDistance    = 80.0,   -- metres; farther stickers are not drawn
    conformDistance = 30.0,   -- metres; farther stickers are drawn flat (cheaper)
    maxTriangles    = 700,    -- sticker triangles drawn per frame, all vehicles together (4 per grid cell:
                              -- both windings; a full police livery is about 300). The game crashes
                              -- somewhere past 3500 per frame, so keep it well below that.
    atlasSize       = 2048,   -- pixels of the sticker texture atlas (32 slots of 512 x 256)
    nightBrightness = 0.45,   -- a normal sticker at night; reflective ones stay bright
    allowImages     = true,   -- custom images: from an https link or uploaded from the PC
    imageHosts      = {},     -- {} = any https host, or e.g. { 'i.imgur.com', 'i.ibb.co' } (links only)
    -- Uploaded images are shrunk to the sticker texture (512 x 256 at most),
    -- kept on the server (KVP) and sent to every player who sees them.
    maxUploadKB     = 256,    -- largest uploaded image after compression
}

-- Vehicles the creator refuses to equip (model names, lower case).
Config.blockedModels = {}

-- ─── Editor ─────────────────────────────────────────────────
Config.editor = {
    selectionDistance = 6.0,  -- metres to the nearest vehicle when not sitting in one
    freezeVehicle     = true, -- hold the vehicle still while editing
    hideHud           = true, -- hide the game HUD and radar while editing
    snap              = false, -- snapping when the editor opens (S toggles it); off = free movement
    snapPosition      = 0.01, -- metres, when snapping is on
    snapRotation      = 5.0,  -- degrees, when snapping is on
    camera = {
        fov = 50.0, minDistance = 1.5, maxDistance = 14.0, startDistance = 5.5,
        orbitSpeed = 0.22, panSpeed = 0.0017, zoomSpeed = 0.55,
    },
}

-- ─── Notifications ──────────────────────────────────────────
-- 'builtin' uses the toasts of this resource. 'ox_lib', 'esx', 'qb' or
-- 'custom' (edit client/bridge.lua).
Config.notify = {
    system   = 'builtin',
    duration = 3500,
}

-- ─── Access control (the CREATOR only) ──────────────────────
-- Who may open /emergencycreator and save, clear or manage kits. Checked
-- SERVER-SIDE on open and on every write, never trusted from the client.
-- Operating the lights of a finished vehicle is ruled by Config.operate above.
--
-- FIVE METHODS, EACH WITH ITS OWN SWITCH. Turn on as many as you like.
-- Access is granted as soon as the FIRST ENABLED method says yes, so they
-- STACK rather than compete. Out of the box only `ace` is on.
--
-- Stuck outside? Run /emergencycreator_access in game. The server console
-- prints every check, the verdict for each one, and all of your identifiers.
Config.access = {
    -- 1 ─ NO RESTRICTION. Development servers only.
    everyone = {
        enabled = false,
    },

    -- 2 ─ ACE PERMISSION (the default)
    -- server.cfg:  add_ace group.admin apex.emergencycreator allow
    -- An add_ace in server.cfg only takes effect at server START.
    ace = {
        enabled = true,
        permissions = { 'apex.emergencycreator' },
        acceptOwnerAces = true,
        -- VBRP: the stock list contains 'command', which this server also grants to
        -- moderators (add_ace group.moderator command allow), so it is dropped.
        ownerAces = { 'txadmin.everything' },
    },

    -- 3 ─ FRAMEWORK GROUP / ADMIN RANK
    -- ESX reads users.group; QBCore/QBox use HasPermission; the aces
    -- <name>, group.<name>, qbcore.<name>, qbx.<name> are tried too.
    -- VBRP: admin+ works even before the add_ace line is added to server.cfg
    -- (group.god = directors, group.admin = administrators/management). Moderators are NOT included.
    groups = {
        enabled = true,
        list = { 'god', 'admin' },
    },

    -- 4 ─ JOB, WITH A MINIMUM GRADE. job name = lowest grade allowed.
    jobs = {
        enabled = false,
        list = {
            -- mechanic = 3,
            -- police = 4,
        },
    },

    -- 5 ─ A HAND-PICKED LIST OF PEOPLE, matched against every identifier.
    identifiers = {
        enabled = false,
        list = {
            -- 'license:0123456789abcdef0123456789abcdef01234567',
        },
    },
}

-- ─── Theme ──────────────────────────────────────────────────
-- Brand accent and base tone of the NUI. The whole palette is derived.
Config.theme = {
    brand = '#1F5EFF',
    bg    = '#131314',
}

-- Prints extra information to the console.
Config.debug = false
