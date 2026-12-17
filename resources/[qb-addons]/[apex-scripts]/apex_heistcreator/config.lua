--[[
    APEX HEIST CREATOR v1. Configuration
    Open-source in every build. Edit freely, restart the resource.

    Everything the creator and the heists read at runtime lives here. The UI
    receives a copy of the relevant parts in the `open` message, so a value
    changed below shows up in the panels without touching any other file.

    Heists themselves are NOT configured here: they are designed in game with
    /heistcreator and stored as JSON in data/. This file only decides how the
    system behaves around them.
]]

Config = {}

-- Chat command that opens the creator ("/heistcreator").
Config.command = 'heistcreator'

-- Admin console: active heists, cooldowns, heat, stats, force stop.
-- Same access gate as the creator.
Config.adminCommand = 'heistadmin'

-- Optional default keybind for the creator (RegisterKeyMapping; players can
-- rebind it in the GTA settings). Input mapper key name like 'F7'. '' = none.
Config.keybind = ''

-- Heist HUD menu for PLAYERS: hands the mouse to the HUD so ABORT, INVITE and
-- the crew picker can be clicked (ESC gives it back). Command + default key
-- (players can rebind it in the GTA settings).
Config.hudCommand = 'heistmenu'
Config.hudKey = 'F6'
-- Hides the heist panel (the step list on the right) and brings it back.
-- The eye button on the panel does the same once F6 gave you the mouse.
-- Players can rebind the key in the game settings (FiveM key bindings).
Config.hudHideCommand = 'heisthud'
Config.hudHideKey = 'F7'

-- ─── Language ───────────────────────────────────────────────
-- The server default. Each user can pick their own in Settings, which is
-- remembered on their machine and wins over this. Shipped: 'en' 'pt' 'pt-br'
-- 'es' 'fr' 'de' 'it' 'ro' 'pl' 'tr'.
-- English is the default AND the fallback: the strings in the code are the
-- English, so anything a translation has not covered appears in English.
Config.locale = 'en'

-- ─── Access control (the CREATOR and the ADMIN console) ─────
-- Checked SERVER-SIDE on open and on every save / delete / publish, never
-- trusted from the client. Players never need any of this to PLAY a heist.
--
-- FIVE METHODS, EACH WITH ITS OWN SWITCH. Turn on as many as you like.
-- A creator gets in as soon as the FIRST ENABLED one says yes, so the methods
-- STACK rather than compete: switching one on can never take access away from
-- someone who already had it. Out of the box only `ace` is on.
--
-- ⚠ Stuck outside? Run  /heistcreator_access  in game. The server console
-- then prints every check, the verdict for each one, and all of your
-- identifiers, ready to paste below.
Config.access = {
    -- 1 ─ NO RESTRICTION. Development boxes only.
    everyone = {
        enabled = false,
    },

    -- 2 ─ ACE PERMISSION (the default)
    -- server.cfg:  add_ace group.admin apex.heistcreator allow
    -- ⚠ An add_ace typed into server.cfg only takes effect when the cfg is
    -- exec'd, i.e. at server START. Restarting the resource is not enough.
    ace = {
        enabled = true,
        permissions = { 'apex.heistcreator' },
        -- Aces every framework and txAdmin template already grants the owner.
        acceptOwnerAces = true,
        -- VBRP: 'command' stripped on purpose, moderators hold the broad `command` ACE.
        ownerAces = { 'txadmin.everything', 'group.god', 'group.admin' },
    },

    -- 3 ─ FRAMEWORK GROUP / ADMIN RANK
    -- ESX reads users.group; QBCore/QBox use HasPermission; the aces
    -- <name>, group.<name>, qbcore.<name>, qbx.<name> are also tried, which
    -- makes this work with no framework at all.
    groups = {
        enabled = false,
        list = { 'owner', 'god', 'superadmin', 'admin' },
    },

    -- 4 ─ JOB, WITH A MINIMUM GRADE. job name = lowest grade allowed.
    jobs = {
        enabled = false,
        list = {
            -- heistdesigner = 0,
        },
    },

    -- 5 ─ A HAND-PICKED LIST OF PEOPLE. Matched against every identifier the
    -- player carries. Needs no framework and no ace: the way back in when a
    -- server's permission setup is broken.
    identifiers = {
        enabled = false,
        list = {
            -- 'license:0123456789abcdef0123456789abcdef01234567',
        },
    },

    -- Framework used for the group and job lookups. 'auto' probes
    -- es_extended, qbx_core and qb-core in that order.
    framework = 'auto',
}

-- ─── Framework / inventory / notifications ──────────────────
-- VBRP: QBCore fork + APCode qb-inventory. 'qb' notify is routed through apex_notify by qb-core.
Config.framework = 'qb'            -- 'auto' | 'esx' | 'qb' | 'qbx' | 'standalone'
Config.inventory = 'qb-inventory'  -- 'auto' | 'ox_inventory' | 'qb-inventory' | 'qs-inventory' | 'framework'
Config.notify    = 'qb'            -- 'auto' | 'ox_lib' | 'esx' | 'qb' | 'nui'
Config.interaction = 'ox_target'    -- 'auto' | 'ox_target' | 'marker'
-- Marker used when no target resource is present (or interaction = 'marker').
-- It is a badge drawn by the interface over the world point (the apex_banking
-- look), not a cone on the floor: `iconDistance` is how far away it shows,
-- `lift` how high above the point it sits, and the key only works once the
-- player is inside the point's own radius.
Config.marker = { iconDistance = 6.0, lift = 0.75, key = 38, keyLabel = 'E' }  -- key 38 = E
-- Target zones (ox_target): `distance` is how close the player
-- has to be for the eye to show the option (ox_target's own default is 7 m,
-- which lights a keypad from across the lobby; the reference pack uses
-- 1.5 m), `sphere` the size of the zone around the point.
Config.target = { distance = 2.0, sphere = 0.9 }
-- World props (OVERVIEW > World props) stand for every player all the time,
-- published heist or not, unless the heist is switched off. Each client
-- stands them up within `distance` metres and puts back any that vanish.
Config.worldProps = { distance = 150.0 }

-- ─── Ready-made heists ──────────────────────────────────────
-- The catalog ships finished robberies. On the first boot each one that is
-- switched on below is written into data/ as a normal heist, so a fresh
-- install already has something to play. After that they belong to you: open
-- them in the creator, move the points, change the rewards, delete them.
--
-- The switch here only decides whether a heist is in the world. Turning one
-- off hides it and keeps the file (and your edits) untouched; turning it back
-- on brings the same heist back. Nothing is ever overwritten after seeding.
Config.presets = {
    enabled = true,     -- false = seed nothing and hide every seeded heist
    live    = true,     -- seeded heists go live straight away
    default = true,     -- what an id missing from the list below does

    -- Improvements to the shipped heists reach a server that already seeded
    -- them, but ONLY while nobody has edited that heist: the moment you
    -- change anything in it, it is yours and updates stop for it. Set false
    -- to freeze every seeded heist exactly as it is.
    autoUpdate = true,

    -- false = not in the world. Delete a line to fall back to `default`.
    list = {
        -- Banks and vaults
        fleeca_classic    = true,   -- Fleeca, Legion Square
        fleeca_ocean      = true,   -- Fleeca, Great Ocean Highway
        paleto_bank       = true,   -- Blaine County Savings, Paleto Bay
        pacific_standard  = true,   -- the big score
        bobcat_security   = true,   -- Bobcat Security depot

        -- Shops and small jobs
        store_quick       = true,   -- 24/7
        gas_station       = true,   -- petrol station till
        pharmacy_night    = true,   -- pharmacy, night shift
        pawn_shop         = true,

        -- ATMs, three ways in
        atm_thermite      = true,
        atm_rope          = true,   -- tow it out with a rope
        atm_drill         = true,

        -- Jewellery and art
        vangelico         = true,
        art_gallery       = true,

        -- Vehicles and transport
        armoured_truck    = true,
        money_truck       = true,   -- security van, two routes
        truck_hijack      = true,   -- trailer on the highway
        train_freight     = true,   -- freight train containers
        vehicle_theft     = true,   -- stolen to order

        -- Buildings and sites
        house_burglary    = true,
        warehouse_raid    = true,
        ammunation_depot  = true,   -- weapon containers, docks
        cargo_ship        = true,   -- container ship
        lab_humane        = true,
        casino_vault      = true,
        yacht_party       = true,

        -- People
        npc_mugging       = true,   -- rob a pedestrian
        npc_dealer        = true,   -- rob a street dealer
        npc_courier       = true,   -- intercept a courier
    },
}

-- ─── Test mode ──────────────────────────────────────────────
-- Play a REAL heist with its requirements waived, to try a build end to end
-- without gathering a crew, the items, or waiting for the cooldown. This is
-- not the creator's TEST button (that one is a private dry run): this changes
-- the live heists for whoever it applies to, so leave it off on a real server.
--
-- /heisttestmode on|off|auto  toggles it without a restart (auto = this file).
Config.testMode = {
    enabled = false,
    -- Only players who pass the creator's access check. Set false to let
    -- everyone through, which is almost never what you want.
    adminsOnly = true,

    -- What gets waived. Each one is independent.
    skipItems    = true,   -- no required items, and none are consumed
    skipPolice   = true,   -- ignore the "police online" minimum
    skipCooldown = true,   -- ignore both the global and the personal cooldown
    skipCrew     = true,   -- solo is enough, whatever the crew size says
    skipJobs     = true,   -- ignore the blacklisted jobs
    skipSchedule = true,   -- ignore the time window and the weekdays
    skipHeat     = true,   -- ignore the city heat lock
    skipLive     = false,  -- true also starts heists that are not live yet
}

-- ─── Police ─────────────────────────────────────────────────
Config.police = {
    -- Jobs that count as police for "minimum cops online" and receive alerts.
    -- VBRP: the only type='leo' jobs in qb-core shared/jobs.lua are lspd and fbi.
    jobs = { 'lspd', 'fbi' },

    -- ── Dispatch ────────────────────────────────────────────
    -- Police alerts have a file of their own: config_dispatch.lua.
    -- Pick the dispatch your server uses (or the standalone one that needs
    -- nothing installed), restyle the alerts, and add any dispatch that is
    -- not listed. In game, /heistdispatch shows what is running and what is
    -- active.

    -- Server heat: every heist adds its `police.heat`; heat decays 1 point
    -- every `decayMinutes`. Above `cooldownMultiplierFrom` every cooldown is
    -- multiplied by `cooldownMultiplier`; above `lockFrom` nobody can start a
    -- heist until it cools ("the city is too hot").
    heat = {
        enabled = true,
        decayMinutes = 15,
        cooldownMultiplierFrom = 4,
        cooldownMultiplier = 2.0,
        lockFrom = 10,
    },
}

-- ─── Runtime rules (what every heist obeys) ─────────────────
Config.runtime = {
    -- A stage cannot be reported done sooner than this after it began.
    minStageSeconds = 1.5,
    -- Distance tolerance added to a stage radius when the server verifies
    -- that the reporting player really stands at the point.
    distanceSlack = 6.0,
    -- Crew invite expires after this many seconds.
    inviteSeconds = 30,
    -- Crew members further than this from the leader when the heist starts
    -- are dropped from the crew (0 = no check).
    crewStartRadius = 60.0,
    -- Leaving the server during a heist: 'continue' lets the crew carry on,
    -- 'fail' ends the heist when the leader drops.
    onLeaderDrop = 'continue',
    -- A heist with no live stage activity for this many seconds is ended
    -- as 'timeout' (0 = never). Keeps abandoned instances from lingering.
    idleTimeout = 1800,
    -- Failing a minigame: how many attempts a stage allows before it fails
    -- (the heist continues with the stage marked failed when optional,
    -- otherwise the heist fails).
    attempts = 3,
    -- Seconds the police blip from `alarm` lasts when the blueprint has 0.
    defaultBlipTime = 120,
    -- Alarm sound (native audio). Set `sound = ''` to mute.
    alarm = { sound = 'Bank_Alarm', set = 'FISHING_ROBBERY_SOUNDS', fallback = 'ALARM', fallbackSet = 'JEWEL_HEIST_SOUNDS' },
    -- Guards: how far they engage, and how close the crew leader has to be
    -- before a guard post is manned (guards put down while the leader is
    -- across the map land where the game has no floor loaded yet).
    guards = { engageRange = 35.0, spawnRange = 150.0, despawnAfter = 600 },
    -- Cameras: how often (ms) the client checks the detection cones.
    cameras = { tickMs = 250 },
    -- Loot props: how far the player must stand to grab.
    grabDistance = 2.2,
    -- Rope jobs: how far from the heist the towed machine may be reported.
    -- A stage that works on a towed object (breaking open the ATM you just
    -- dragged off its slab) is checked against where the object actually is,
    -- and this caps how far that may be from where the heist started.
    towRange = 400.0,
    -- Reward bonuses default when a blueprint has none.
    bonus = { noAlarm = 0.15, fast = 0.10, fastSeconds = 300 },
    -- How far (m) from the start point live heists render their target/marker.
    startDrawDistance = 40.0,
}

-- ─── Rope and winch (the tow jobs) ──────────────────────────
-- A tow stage bolts a winch to the back of the vehicle and ties the rope to
-- it. Where the winch sits depends on the vehicle, so it is stored per model
-- and can be nudged in game with /heistrope instead of guessed here. What
-- the tuner saves lands in data/rope.json and wins over this file.
Config.rope = {
    -- The winch prop. It is the vehicle's, never the player's: nothing is
    -- ever put in the robber's hand.
    hook = 'prop_rope_hook_01',
    -- Offsets are in metres from the vehicle centre, in the game's own order:
    -- side (+ right), front (+ forward), up. So a negative middle number
    -- means behind the vehicle. Rotation is pitch, roll, yaw in degrees.
    default = { pos = { 0.0, -2.55, 0.35 }, rot = { 0.0, 0.0, 0.0 } },
    -- Per model, keyed by the same lowercase name a stage uses.
    models = {
        bison = { pos = { 0.0, -2.75, 0.55 }, rot = { 0.0, 0.0, 0.0 } },
    },
    -- Where the rope grips the towed object, measured from its centre.
    anchor = { 0.0, 0.0, 1.0 },
    -- The line. `length` is the shortest rope that is ever tied (metres);
    -- a rope is always cut long enough for the stage's pullDistance to
    -- happen with slack still on it. `reach` is how far the truck may stand
    -- from the machine and still get a rope; further away the driver is
    -- told to come closer. `mass` is what the machine weighs once it is
    -- loose: heavy enough to drag like furniture, not fly like paper.
    length = 10.0,
    reach = 14.0,
    mass = 160.0,
    -- How far the tuner may push the winch, so a typo cannot put it in orbit.
    limit = { pos = 6.0, step = { fine = 0.01, coarse = 0.10 }, turn = { fine = 1.0, coarse = 15.0 } },
}

-- ─── Creator (the editor) ───────────────────────────────────
Config.creator = {
    -- The creator opens straight in the freecam, the same method as the map
    -- builder (the ped rides the camera). false = start on foot.
    openInFreecam = true,

    -- While a stage point is being placed, a see-through copy of the player
    -- stands where it would land, playing that stage's animation on a loop.
    -- The left and right arrows turn it (SHIFT for bigger steps).
    placeGhost = true,

    -- Size of the disc drawn under a placed point, as a share of its radius.
    -- It is a pin, not the interaction radius: that one is the ring that
    -- appears on hover. Lower it for a tidier world, raise it to see more.
    markerScale = 0.55,

    -- How thick that disc is. Low on purpose so it lies on the road instead
    -- of standing up as a column of light.
    markerHeight = 0.05,

    -- Freecam (same feel as the map builder). camSpeed in m/s.
    camSpeed = 8.0,
    camSpeedMin = 0.5,
    camSpeedMax = 120.0,
    camFastMul = 4.0,
    camSlowMul = 0.2,
    camFov = 55.0,
    lookSens = 1.0,
    rayDistance = 300.0,

    -- World drawing.
    drawDistance = 120.0,        -- m, markers further than this are not drawn
    routeLines = true,           -- draw the stage-to-stage route
    showZones = true,            -- alarm / escape radius circles

    -- Test runs from the editor give real rewards? (false = dry run, and the
    -- result screen shows what it WOULD have paid.)
    testRewards = false,

    -- A test run hands over the tools the heist asks for (the required items
    -- and anything a stage needs) and puts its stage vehicles down straight
    -- away, so a build can be driven end to end without fetching a thing.
    testGear = true,

    -- Blueprint limits (also enforced server-side).
    maxStages = 40,
    maxGuardsPerStage = 12,
    maxCamerasPerStage = 8,
    maxLootRows = 12,
    maxHeists = 300,
    -- World props per heist: props that stand in the world all the time,
    -- for every player, heist running or not (OVERVIEW > World props).
    maxWorldProps = 40,

    -- Autosave the draft on the server every N minutes (0 = off).
    autosaveMinutes = 3,

    -- Hide the game HUD + radar while the creator is open.
    hideHud = true,
}

-- ─── Minigames ──────────────────────────────────────────────
-- 'auto' = the built-in Apex minigames (NUI). Name a resource to route the
-- stage's minigame there when it is started (falls back to built-in).
-- Supported bridges: 'ox_lib' (skillCheck), 'ps-ui', 'bl_ui', 'glow_minigames',
-- 'howdy-hackminigame', 'memorygame', 'lockpick'.
Config.minigames = {
    provider = 'auto',
    -- Per-difficulty tuning of the built-in games (1 easiest .. 5 hardest).
    difficulty = {
        [1] = { speed = 0.6, size = 4, time = 40 },
        [2] = { speed = 0.8, size = 4, time = 32 },
        [3] = { speed = 1.0, size = 5, time = 26 },
        [4] = { speed = 1.25, size = 5, time = 20 },
        [5] = { speed = 1.5, size = 6, time = 15 },
    },
}

-- ─── Items ──────────────────────────────────────────────────
-- Items the creator offers in its pickers. The server ALSO lists whatever the
-- inventory knows (ox_inventory items, ESX items table), so anything you add
-- there shows up too; this list is the guaranteed minimum and the labels
-- used when the inventory cannot be asked.
Config.items = {
    lockpick        = 'Lockpick',
    advancedlockpick = 'Advanced Lockpick',
    drill           = 'Drill',
    thermite        = 'Thermite',
    laptop          = 'Laptop',
    hackerdevice    = 'Hacking Device',
    trojan_usb      = 'Trojan USB',
    boltcutter      = 'Bolt Cutter',
    c4              = 'C4 Charge',
    electronickit   = 'Electronic Kit',
    security_card_01 = 'Security Card A',
    security_card_02 = 'Security Card B',
    money           = 'Cash',
    black_money     = 'Dirty Money',
    goldbar         = 'Gold Bar',
    diamond         = 'Diamond',
    rolex           = 'Rolex',
    goldchain       = 'Gold Chain',
    markedbills     = 'Marked Bills',
    painting        = 'Painting',
    jewels          = 'Jewels',
    heist_bag       = 'Duffel Bag',
}

-- ─── Theme defaults ─────────────────────────────────────────
Config.theme = {
    accent  = '#1F5EFF',      -- Apex blue; accent-filled elements ink to white
    surface = '#0A0A0B',
    radius  = 8,
    alpha   = 0.97,
}

-- ─── AI designer ────────────────────────────────────────────
-- Four things the AI does inside the creator:
--   ASK      answers questions about this creator and about designing heists
--   DESIGN   turns a sentence into a complete blueprint placed around you
--   AUTO     no sentence at all: reads the surroundings (ATMs, tills, safes,
--            vault doors, doors) and proposes the heist that fits the place
--   BALANCE  reviews a draft: rewards vs. stages vs. difficulty vs. cooldowns
-- Every proposal is validated against the schema and the catalogs (stage
-- types, minigames, anims, peds, props, items) BEFORE it reaches the editor,
-- and nothing is saved until you press SAVE.
Config.ai = {
    enabled = true,
    provider = 'gemini',            -- 'gemini' | 'openai' | 'custom'

    -- ⚠ SHIPS EMPTY ON PURPOSE. config.lua is in `escrow_ignore`, so it stays
    -- OPEN and readable in every build: any key written below travels inside
    -- every copy of this resource. Prefer the convar in server.cfg, which is
    -- not part of the resource:
    --      set apex_heistcreator_ai_key "your-key-here"
    -- `gemini_api_key` and `apex_mapbuilder_ai_key` are also accepted.
    -- Get a free Gemini key: https://aistudio.google.com/apikey
    apiKey = '',

    timeoutMs = 60000,
    cooldownSeconds = 4,
    maxPerHour = 90,
    historyTurns = 6,

    -- Radius (m) of the surroundings scan sent with DESIGN/AUTO.
    scanRadius = 60.0,
    -- Caps on what the AI may propose (server-enforced).
    maxStages = 12,
    maxCash = 250000,
    maxItemCount = 25,
    -- The AI may only place points within this distance of you (m).
    maxPlaceDistance = 120.0,

    -- 'gemini-flash-latest' is a moving alias; a pinned name eventually
    -- answers 404 "no longer available to new users".
    -- thinkingBudget > 0 buys better layouts on 2.5-class models.
    gemini = { model = 'gemini-flash-latest', thinkingBudget = 1024 },
    openai = { model = 'gpt-4o-mini' },
    custom = {
        url = '',
        model = 'llama-3.3-70b-versatile',
        authHeader = 'Authorization',
        authPrefix = 'Bearer ',
    },
}

-- ─── Discord webhook (optional) ─────────────────────────────
-- Posts an embed when a heist starts, ends, or is saved in the creator.
-- Leave url empty to disable. The same moments are also raised as server
-- events for your own scripts (see README, "Exports and hooks").
Config.webhook = {
    url = '',
    name = 'Apex Heist Creator',
    events = { started = true, ended = true, saved = true },
    -- Skip dry test runs from the creator.
    ignoreTests = true,
}

-- ─── Debug ──────────────────────────────────────────────────
-- Prints HC.Log() lines to the consoles.
Config.debug = false
