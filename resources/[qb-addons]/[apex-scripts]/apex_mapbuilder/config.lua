--[[
    APEX MAP BUILDER v3. Configuration
    Open-source in every build. Edit freely, restart the resource.

    Everything the editor reads at runtime lives here. The UI receives a
    copy of the relevant parts in the `boot` message, so a value changed
    below shows up in the panels without touching any other file.
]]

Config = {}

-- Chat command that toggles the editor ("/mapbuilder").
Config.command = 'mapbuilder'

-- Optional default keybind (RegisterKeyMapping; players can rebind it in
-- the GTA settings). Input mapper key name like 'F7'. '' = no bind.
Config.keybind = ''

-- ─── Language ───────────────────────────────────────────────
-- The server default. Each builder can pick their own in Settings, which is
-- remembered on their machine and wins over this.
--
-- Shipped: 'en' 'pt' 'es' 'fr' 'de'
--
-- English is the default AND the fallback: the strings in the code are the
-- English, so anything a translation has not covered simply appears in
-- English rather than as a blank or a key name.
--
-- To add a language, copy locales/pt.lua to locales/<code>.lua, translate the
-- right-hand side of each line, and add the file to fxmanifest's
-- shared_scripts. Nothing else needs touching; it shows up in the picker.
-- Ships as 'en' on purpose: English is both the default and the fallback, so
-- it is the only value that is correct for every buyer. Each builder picks
-- their own language in Settings (or with /mapbuilder_lang), and that choice
-- overrides this one for them alone.
Config.locale = 'en'

-- ─── Access control ─────────────────────────────────────────
-- Checked SERVER-SIDE on open and on every save / publish, never trusted
-- from the client.
--
-- FIVE METHODS, EACH WITH ITS OWN SWITCH. Turn on as many as you like.
-- A builder gets in as soon as the FIRST ENABLED one says yes, so the methods
-- STACK rather than compete: switching one on can never take access away from
-- someone who already had it, and the order below is the order they run.
--
-- Out of the box only `ace` is on.
--
-- All five work identically on ESX Legacy, QBCore, QBox and standalone. The
-- framework is only ever consulted for `groups` and `jobs`.
--
-- ⚠ Stuck outside? Run  /mapbuilder_access  in game. The server console then
-- prints every check, the verdict for each one, and all of your identifiers.
Config.access = {
    -- 1 ─ NO RESTRICTION ────────────────────────────────────
    -- Anyone who can type the command gets the editor, including the ability
    -- to publish and to delete other people's maps. Development boxes only;
    -- the console shouts about it at every boot while this is on.
    everyone = {
        enabled = false,
    },

    -- 2 ─ ACE PERMISSION ────────────────────────────────────  (the default)
    -- server.cfg:  add_ace group.admin apex.mapbuilder allow
    -- ⚠ An add_ace typed into server.cfg only takes effect when the cfg is
    -- exec'd, i.e. at server START. Restarting the resource is not enough.
    ace = {
        enabled = true,
        -- Any one of these is enough. Add your own to split access per team.
        permissions = { 'apex.mapbuilder' },

        -- Aces that every framework and txAdmin template already grants the
        -- owner. They are why a fresh install does not answer "no" to the
        -- person who just installed it. Set false to require exactly the
        -- permissions above and nothing else.
        acceptOwnerAces = true,
        -- VBRP: the stock list contains 'command', which this server also grants to
        -- moderators (add_ace group.moderator command allow), so it is dropped.
        ownerAces = { 'txadmin.everything' },
    },

    -- 3 ─ FRAMEWORK GROUP / ADMIN RANK ──────────────────────
    -- ESX    reads users.group (xPlayer.getGroup()).
    -- QBCore and QBox express the same ranks as permissions, and every
    -- template spells the matching ace differently, so `admin` is also tried
    -- as group.admin, qbcore.admin and qbx.admin. That last part means this
    -- works even with NO framework at all.
    -- VBRP: admin+ works even before the add_ace line is added to server.cfg
    -- (group.god = directors, group.admin = administrators/management). Moderators are NOT included.
    groups = {
        enabled = true,
        list = { 'god', 'admin' },
    },

    -- 4 ─ JOB, WITH A MINIMUM GRADE ─────────────────────────
    -- job name = lowest grade that may build. Needs a framework.
    jobs = {
        enabled = false,
        list = {
            -- mapper = 0,
            -- police = 3,
        },
    },

    -- 5 ─ A HAND-PICKED LIST OF PEOPLE ──────────────────────
    -- Matched against every identifier the player carries. Needs no framework
    -- and no ace, which makes it the way back in when a server's permission
    -- setup is broken. Paste what /mapbuilder_access prints.
    identifiers = {
        enabled = false,
        list = {
            -- 'license:c14af569131376631fcc98a32c649cf5cbf5ceeb',
            -- 'fivem:11750483',
            -- 'discord:123456789012345678',
        },
    },

    -- Framework used for the group and job lookups. 'auto' probes es_extended,
    -- qbx_core and qb-core in that order; name one to skip the probe.
    framework = 'qb-core',   -- VBRP: the QBCore server (README: auto | es_extended | qbx_core | qb-core)
}

-- ─── Editor ─────────────────────────────────────────────────
Config.editor = {
    -- Freecam. camSpeed is the BASE speed in m/s; the mouse wheel (with
    -- no tool claiming it) multiplies it by camScrollStep and clamps it
    -- between camSpeedMin and camSpeedMax. Fast/slow keys are multipliers
    -- of whatever base speed you scrolled to.
    camSpeed = 8.0,
    camSpeedMin = 0.25,
    camSpeedMax = 140.0,
    camScrollStep = 1.18,
    camFastMul = 4.0,
    camSlowMul = 0.18,

    -- Seconds for the camera to reach ~63% of the target velocity.
    -- 0 = instant/snappy, 0.25 = heavy cinematic drift.
    camSmooth = 0.10,

    -- Freecam field of view (deg) and RMB look sensitivity multiplier.
    camFov = 55.0,
    lookSens = 1.0,
    invertLook = false,

    -- Seconds a scripted camera move (focus / bookmark / top-down) takes.
    camTween = 0.45,
    -- Jumps longer than this are instant instead of tweened (m).
    camTweenMaxDist = 220.0,
    -- Camera bookmark slots (keys 1..9).
    bookmarks = 9,

    -- Max raycast distance for placing / selecting / measuring (m).
    rayDistance = 400.0,

    -- The transparent placement preview: while the Place tool is armed, the
    -- real model follows the cursor at this alpha (0 = invisible, 255 =
    -- solid) so you see exactly where and how the prop will land before
    -- clicking. 150 reads clearly as "not placed yet" without hiding the
    -- model; clamped to 40..220 so it can never be mistaken for a real prop.
    ghostAlpha = 150,

    -- Grid-snap steps offered in the UI (m). 0 = off.
    gridSteps = { 0, 0.05, 0.1, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0 },

    -- Default option values, mirrored into MB.opt at boot and
    -- overridden by whatever the user last saved in Settings.
    grid = 0.0,                 -- active grid step (m), 0 = off
    gridOrigin = 'world',       -- 'world' | 'selection'
    angleStep = 15.0,           -- rotation snap (deg)
    snapSurface = true,         -- drop placements onto the surface under the cursor
    snapAngle = true,           -- apply angleStep while rotating
    alignNormal = false,        -- lay placements flat on the surface normal
    magnet = false,             -- bounding-box face snap while dragging the gizmo
    gizmoMode = 'move',         -- 'move' | 'rotate'
    gizmoSpace = 'world',       -- 'world' | 'local'
    showGrid = false,           -- draw a blue world grid under the cursor
    outlines = true,            -- silhouette outlines on hover / selection
    hideHud = true,             -- hide the game HUD + radar while editing

    -- Created objects are networked so everyone on the server sees the
    -- map WHILE you build it. false = only you see it until it is published.
    networked = true,

    -- Undo history depth (per session). Each entry is a closure pair.
    undoDepth = 200,

    -- Default lodDist written to YMAP entities and to the inspector.
    ymapLodDist = 500,

    -- Object-pool guard. GTA's CObject pool is ~2300 slots for the WHOLE
    -- GAME, the world's own props, every other resource's objects and this
    -- editor all draw from it, and a full pool takes the game down. These
    -- numbers are therefore a budget, not a scene size: they are spent by
    -- placed objects AND by every preview ghost (scatter/array/prefab/place
    -- and the library preview), which is what Scene.PoolUsed() counts and
    -- what Scene.GhostBudget() hands out. The cap sits far below 2300 so the
    -- game keeps real headroom to stream the world while you build.
    poolWarn = 800,             -- first warning (toast, counter turns warn)
    poolWarnHard = 1200,        -- second warning (counter turns danger)
    poolCap = 1500,             -- hard stop, Scene.Spawn returns nil

    -- Minutes between automatic recovery saves to the server.
    -- 0 disables autosave.
    autosaveMinutes = 5,
}

-- ─── Prop validation sweep (OPT-IN, it spawns things) ──────
-- READ THIS BEFORE TURNING IT ON.
-- This is NOT a filter: it CreateObject-tests every single archetype in
-- the catalog (~12,700 models), one after another, far below the map, to
-- learn which ones this game build can really instantiate. A handful of
-- GTA archetypes HARD-CRASH the game the moment they are instantiated
-- (bad frags, cloth, particle-bound pieces…), so running the sweep means
-- accepting that the game may die once per crasher.
-- The crash armor makes that survivable but not free: each test stamps a
-- KVP marker before the spawn and clears it after, so if the game dies
-- mid-test the next session turns that marker into a permanent blacklist
-- entry and the same prop can never take the game down twice. Objects are
-- created STATIC-only (no physics) and the sweep pauses regularly for
-- streaming.
-- That is why it is OFF by default. The browsable catalog does not need
-- it: it is built from html/props.json + IsModelValid + the atlas map
-- (see Config.propImages) without touching the engine at all.
-- Verdicts persist in KVP, so a sweep only ever has work to do once per
-- game build. Run it deliberately with  /mapbuilder_validate  (editor
-- open) or from the command palette; enabled = true additionally starts
-- it by itself a few seconds after the editor opens, dev boxes only.
Config.validation = {
    enabled = false,
    loadTimeout = 800,   -- ms to wait for each model to stream in
    pause = 40,          -- ms between tests (higher = gentler on FPS)
}

-- ─── Prop thumbnails ────────────────────────────────────────
-- Real pictures of every prop, shipped WITH the resource as sprite
-- atlases (html/img/atlas/*.jpg + html/atlas.json), so the browser
-- scrolls thousands of cards with a handful of HTTP requests and never
-- depends on the internet. atlas.json carries the cell size, the grid
-- and a model → [atlas, index] map.
-- Placeholders in `sheet`: {n} → atlas number, zero-padded to 2.
-- Set enabled = false to fall back to the flat category tiles.
-- The atlas is also the quality signal: a model with a cell in
-- atlas.json is a real, photographable archetype, so `onlyWithImage`
-- gives the browser a trustworthy catalog without spawn-testing
-- anything. It is a UI filter, the user can switch it off in the
-- library to see every valid model, picture or not.
-- `hoverPreview` shows a BIG picture of the hovered prop in the drawer,
-- straight from the same atlas cell: no engine call, no object created.
Config.propImages = {
    enabled = true,
    index = 'atlas.json',
    sheet = 'img/atlas/a{n}.webp',   -- transparent WebP pages (no baked sky)
    onlyWithImage = true,   -- default state of the "with picture only" filter
    hoverPreview = true,    -- big atlas image in the drawer while hovering a card
}

-- ─── Live 3D prop preview (OPT-IN, it spawns things) ───────
-- Spawns the REAL prop in front of the camera while you browse:
-- accurate, the world itself is the thumbnail, but it creates and
-- deletes an object PER HOVER, at browse speed, on whatever archetype
-- the mouse happens to cross. The atlas image preview in the drawer
-- shows the same prop with zero engine calls, so this is off by default
-- and the browser never touches the engine while you are only looking.
-- With live = false the UI does not even offer the 3D-preview toggle
-- (the boot payload carries this table).
Config.propPreview = {
    live = false,        -- master switch for the in-world hover preview
    spin = 45.0,         -- rotation speed of the floating prop (deg/s)
    fill = 0.22,         -- framed size: fraction of the view height every prop fills
    minDistance = 4.5,   -- never park the preview closer than this (m)
}

-- ─── Placed lights ──────────────────────────────────────────
Config.lights = {
    -- Colour presets offered in the light panel.
    presets = {
        { id = 'warm',    label = 'Warm',    rgb = { 255, 190, 120 } },
        { id = 'white',   label = 'White',   rgb = { 255, 255, 255 } },
        { id = 'cool',    label = 'Cool',    rgb = { 190, 220, 255 } },
        { id = 'apex',    label = 'Apex',    rgb = {  31,  94, 255 } },
        { id = 'red',     label = 'Red',     rgb = { 255,  60,  60 } },
        { id = 'amber',   label = 'Amber',   rgb = { 255, 176,  32 } },
        { id = 'green',   label = 'Green',   rgb = {  80, 255, 120 } },
        { id = 'blue',    label = 'Blue',    rgb = {  90, 160, 255 } },
        { id = 'cyan',    label = 'Cyan',    rgb = {  87, 198, 255 } },
        { id = 'purple',  label = 'Purple',  rgb = { 190,  90, 255 } },
        { id = 'magenta', label = 'Magenta', rgb = { 255,  80, 200 } },
    },

    -- Temperature stops for the kelvin slider in the colour picker.
    kelvins = { 1700, 2000, 2400, 2700, 3000, 3500, 4000, 4500,
                5000, 5600, 6500, 7500, 9000, 12000 },

    -- Values a freshly added light starts with.
    defaults = {
        type = 'point',         -- 'point' | 'spot'
        rgb = { 255, 190, 120 },
        range = 12.0,
        intensity = 4.0,
        falloff = 1.0,
        inner = 20.0,           -- spot inner cone (deg)
        outer = 45.0,           -- spot outer cone (deg)
        shadow = false,
        anim = 'none',          -- none | flicker | pulse | strobe | candle
        animSpeed = 1.0,
        animAmount = 0.35,
        enabled = true,
    },

    -- Lights further away than this are not drawn (m). Keeps big rigs cheap.
    drawDistance = 150.0,
    -- Safety cap on placed lights per map.
    max = 300,
}
-- v1 name kept as an alias so external snippets keep working.
Config.lightPresets = Config.lights.presets

-- ─── Time & weather ─────────────────────────────────────────
-- The editor overrides the clock/weather while open and restores the
-- server's values on close.
Config.env = {
    -- Weather types offered in the environment popover.
    weathers = { 'EXTRASUNNY', 'CLEAR', 'CLOUDS', 'OVERCAST', 'SMOG',
                 'FOGGY', 'RAIN', 'THUNDER', 'CLEARING', 'NEUTRAL',
                 'SNOW', 'BLIZZARD', 'SNOWLIGHT', 'XMAS', 'HALLOWEEN' },
    -- One-click night preview used by the light tool.
    nightPreview = { hour = 23, minute = 10, weather = 'CLEAR' },
    -- Clock the editor starts with when you first touch the controls.
    defaultHour = 12,
    defaultMinute = 0,
}

-- ─── Scatter tool ───────────────────────────────────────────
Config.scatter = {
    area = 'brush',          -- brush | rect | circle | poly
    brushRadius = 8.0,       -- m, SHIFT+wheel resizes it
    density = 6.0,           -- props per 100 m²
    spacingMode = 'density', -- 'density' = props per 100 m², 'spacing' = exact grid
    spacing = 3.0,           -- m, used when spacingMode = 'spacing'
    minDist = 1.5,           -- blue-noise minimum distance between props (m)
    slopeMax = 35.0,         -- reject spots steeper than this (deg)
    alignNormal = true,      -- lay props on the terrain normal
    avoidWater = true,
    zOffset = 0.0,
    zJitter = 0.0,
    rotMode = 'random',      -- random | aligned | radial
    rotJitter = 180.0,       -- ± deg around the chosen rotation mode
    seed = 1337,             -- deterministic: same seed = same layout
    maxPerApply = 800,       -- ghosts/props one Apply may create
}

-- ─── Array tool ─────────────────────────────────────────────
Config.array = {
    mode = 'line',           -- line | grid | radial | path | stair
    count = 8,
    spacing = 2.5,
    gapMode = 'bounds',      -- 'bounds' = spacing from the selection's
                             -- bounding box + padding (seamless fences),
                             -- 'fixed'  = use `spacing` verbatim
    padding = 0.0,
    countX = 4,
    countY = 4,
    spacingY = 2.5,
    stagger = 0.0,           -- row offset 0..1 of one spacing
    radius = 6.0,
    arcStart = 0.0,
    arcEnd = 360.0,
    faceCenter = true,
    rise = 0.2,              -- stair: height per step (m)
    run = 0.35,              -- stair: depth per step (m)
    twist = 0.0,             -- stair: heading added per step (deg)
    alignPath = true,        -- path: rotate each copy along the spline
    deltaRot = { 0.0, 0.0, 0.0 },
    deltaOffset = { 0.0, 0.0, 0.0 },
    jitterPos = 0.0,
    jitterRot = 0.0,
    seed = 1337,
    groundSnap = false,
    alignNormal = false,
    maxPerApply = 500,
}

-- ─── Prefabs ────────────────────────────────────────────────
-- Named clusters saved on the server (data/prefabs.json), shared by
-- every builder on the box.
Config.prefabs = {
    enabled = true,
    max = 200,               -- prefabs kept in the shared file
    maxObjects = 400,        -- objects one prefab may contain
}

-- ─── Publish ────────────────────────────────────────────────
-- "Publish" writes a complete plug-and-play resource and, by default, puts
-- it straight into your server's resources/ tree and STARTS it:
--
--     resources/[apex_maps]/<slug>/     ← a normal resource, live at once
--
-- The editor starts it again after every server restart, so nothing has to
-- be copied and server.cfg needs no edit. (Add `ensure <slug>` there only if
-- you want the map to run even while apex_mapbuilder itself is stopped.)
--
-- The folder is created through the Node.js bridge in server/fs.js (plain
-- fs.mkdir, no CitizenFX VFS, no child process — the only method that works
-- on every host), and every file is proven by reading it back.
--
-- ⚠ ONE server.cfg line MAY be needed on some servers: to see a folder that
-- appeared after boot, the editor runs the console command `refresh`, and
-- FXServer only lets a resource run console commands it has an ace for.
-- Without it the publish still lands and the map starts at the NEXT server
-- restart; with it the map goes live the moment you publish:
--
--     add_ace resource.apex_mapbuilder command.refresh allow
--
-- The publish panel and the console both print that line when it is needed.
Config.publish = {
    -- 'resources' (default): resources/[<category>]/<slug>/, live at once.
    -- 'exports'            : exports/<slug>/ inside this resource (the
    --                        pre-3.2.0 layout, one copy-and-ensure away).
    -- resources/ not writable on this host → falls back to 'exports' by
    -- itself and says so.
    dest = 'resources',

    -- Category folder under resources/ (brackets are added for you).
    -- '' = straight under resources/. The category is what lets you keep the
    -- published maps apart from everything else, and `ensure [apex_maps]` in
    -- server.cfg starts all of them at boot without the editor's help.
    category = 'apex_maps',

    -- Start the published resource right away (and every published map at
    -- boot). false = the map is written and left stopped; start it yourself
    -- with `ensure <slug>` or from server.cfg.
    autoStart = true,

    -- A LIVE publish is a hand-over: the running resource becomes the only
    -- copy in the world, so the editor stores the working copy in Maps
    -- (under the map's id, or as a new map) and clears its scene. Load the
    -- map from Maps to edit it again; its live copy steps aside for everyone
    -- while it is open. false = do not store it (the scene is still cleared).
    saveOnPublish = true,

    folder = 'exports',      -- 'exports' mode only: folder inside this resource
    prefix = '',             -- e.g. 'map_' → map_myslug

    -- ⚠ LEAVE THIS OFF. It opts into the LEGACY in-process `os.createdir`
    -- path, which SIGSEGVs FXServer on Linux whenever the folder is not
    -- already there (full autopsy above makeDirs in server/main.lua). Nothing
    -- needs it any more: folders are made through the Node.js bridge.
    createFolder = false,

    author = 'Apex Map Builder',
    includeYmap = true,      -- also drop <slug>.ymap.xml for CodeWalker
    includeLights = true,    -- spawn placed lights in the generated client
    includeHides = true,     -- re-apply world-prop removals
    lodDist = 500,
}

-- ─── Custom props ───────────────────────────────────────────
-- The shipped catalog covers the 22k base-game props. Anything YOUR server
-- streams (addon .ydr/.yft models) can be registered in the drawer's CUSTOM
-- tab — by pasting model names, or by scanning a resource's stream/ folder —
-- and then behaves like any other prop: searchable, placeable, exportable.
-- The list is shared by every builder and lives in data/custom_props.json.
Config.customProps = {
    enabled = true,

    -- The "IMPORT FROM A RESOURCE" scan lists <resource>/stream/ with a
    -- shell command on the SERVER machine (dir /b /s on Windows, find on
    -- Linux). Some game-panel hosts block child processes; the scan then
    -- reports it cleanly and pasting names still works. Turn this off if
    -- you would rather nobody triggers shell listings at all.
    -- VBRP: OFF. The scan shells out on the game server (dir/find) and the code that does it is
    -- escrowed, so it cannot be audited; builders (admins) can still paste model names by hand.
    allowScan = false,

    -- Ceiling for the shared list. A registered name costs nothing at
    -- runtime (it is only a candidate the client validates), the cap only
    -- keeps the file and the sync payload sane.
    max = 500,
}

-- ─── Theme defaults ─────────────────────────────────────────
-- Starting point for the in-app theme customiser. The user's tweaks are
-- persisted client-side in KVP ('mb3_settings') and override these.
Config.theme = {
    accent = '#1F5EFF',      -- Apex blue; accent-filled elements ink to white
    surface = '#0A0A0B',     -- darkest surface; the UI derives the rest
    radius = 8,              -- corner radius in px (0..14)
    alpha = 0.97,            -- panel opacity 0.70..1.00
}

-- ─── AI assistant ("ASK") ───────────────────────────────────
-- A support assistant that lives inside the editor: how do I do X,
-- which props suit Y, what am I doing wrong. It answers about THIS
-- editor and about building maps, and refuses everything else.
--
-- It is deliberately not a chatbot with a map-editor skin. Two things
-- make it worth having:
--   · every prop it suggests is checked against the real 22k catalog
--     before you see it, so it cannot invent a model that will not
--     spawn, and each one is a button that arms Place with it
--   · it is told what you are doing right now (tool, selection, map,
--     counts), so "why is nothing happening" is answerable
Config.ai = {
    -- Master switch. false hides the ASK button and rejects requests
    -- server-side.
    enabled = true,

    -- 'gemini' → Google Gemini (default, free tier is plenty for chat)
    -- 'openai' → OpenAI chat completions
    -- 'custom' → any OpenAI-compatible /chat/completions endpoint
    provider = 'gemini',

    -- Get a free Gemini key here: https://aistudio.google.com/apikey
    --
    -- ⚠ SHIPS EMPTY ON PURPOSE. config.lua is in `escrow_ignore`, so it stays
    -- OPEN and readable in every build, protected or not: any key written on
    -- the line below travels inside every copy of this resource that is ever
    -- handed out, and can be lifted and reused by anyone who opens the file.
    -- A v3.0.0 build shipped with a key here, which is exactly why it now
    -- does not. Prefer the convar: it is read first when this is empty, and
    -- server.cfg is not part of the resource, so nothing you distribute
    -- carries it.
    --      set apex_mapbuilder_ai_key "your-key-here"
    -- apex_clothing's key (apex_clothing_ai_key) is also accepted, so a
    -- server already running that resource needs nothing new.
    apiKey = '',

    -- Chat is fast; this is the ceiling before the request is abandoned.
    timeoutMs = 45000,

    -- Anti-spam / anti-cost. Per player.
    cooldownSeconds = 3,
    maxPerHour = 120,

    -- How many turns of the conversation travel with each question.
    -- Higher = better follow-ups, more tokens per request.
    historyTurns = 6,

    -- Cap on how many props one answer may suggest (after the ones
    -- that do not exist in the catalog have been dropped).
    maxProps = 8,

    -- 'gemini-flash-latest' is an alias Google keeps pointed at the current
    -- fast model, so this does not rot. A pinned name eventually answers
    -- 404 "no longer available to new users", which is exactly what
    -- gemini-2.5-flash did during testing.
    gemini = { model = 'gemini-flash-latest' },
    openai = { model = 'gpt-4o-mini' },

    -- OpenAI-compatible third party (Groq, OpenRouter, a local llama…).
    custom = {
        url = '',                       -- e.g. https://api.groq.com/openai/v1/chat/completions
        model = 'llama-3.3-70b-versatile',
        authHeader = 'Authorization',   -- header the key rides in
        authPrefix = 'Bearer ',
    },
}

-- ─── Filesystem bridge ──────────────────────────────────────
-- server/fs.js runs on the server's Node.js runtime (the one txAdmin lives
-- on) and is how folders get created and files get written when the Lua
-- natives cannot: no CitizenFX VFS, no child process, no os.createdir. Leave
-- it on. false = Lua-only fallbacks (os.createdir on Windows, shell mkdir),
-- which is how the pre-3.2.0 builds behaved.
Config.fsBridge = true

-- ─── Debug ──────────────────────────────────────────────────
-- Prints MB.Log() lines to the F8 console.
Config.debug = false
