--[[
    Apex Weapon Lab: Configuration
    ────────────────────────────────────────────────────────────
    Everything an installer is expected to touch lives here.
    The resource is plug-and-play and self-contained: drop it in
    resources/, add `ensure apex_weapons` to server.cfg and you are
    done. For automatic meta hot-load add one more line:
        add_ace resource.apex_weapons command.restart allow
]]

Config = {}

-- ─── Language ───────────────────────────────────────────────
-- Ships with: en (English), pt (Português), es (Español),
--             fr (Français), de (Deutsch), it (Italiano)
--
-- One setting drives everything: notifications AND the entire
-- studio interface. Each language is a single file in locales/.
-- To add your own: copy locales/en.lua, translate the values,
-- rename the table (Locales.xx) and set Config.locale = 'xx'.
-- Anything untranslated falls back to English key by key.
-- (The 140+ CWeaponInfo field names stay in English on purpose:
-- they are the real weapons.meta terminology.)
Config.locale = 'en'

-- ─── Opening the lab ────────────────────────────────────────
Config.command = 'weapons'   -- /weapons toggles the studio
Config.keybind = ''          -- e.g. 'F6': empty = command only

-- ─── Access control ─────────────────────────────────────────
-- A player gets access when ANY of these matches:
--   · the ace permission below
--   · a framework group listed in groups
--   · a job name listed in jobs
--
-- GRANTING THE ACE PERMISSION, per framework. The prefix differs:
--   ESX / QBox / txAdmin / manual:
--       add_ace group.admin apex.weapons allow
--   QBCore (its admins live under the qbcore.* principal tree):
--       add_ace qbcore.admin apex.weapons allow
--       add_ace qbcore.god   apex.weapons allow
Config.access = {
    acePermission = 'apex.weapons',
    -- VBRP: the lab changes damage and recoil for EVERY player and saves it, so the group list is the owner only (QBCore 'god').
    -- Developers get in through the ACE apex.weapons (permissions.cfg). Admins and moderators are not listed.
    groups        = { 'god' },
    jobs          = {},         -- e.g. { 'developer' }
    everyone      = false,      -- true = anyone may open the lab (dev servers)
}

-- ─── Live sync ──────────────────────────────────────────────
-- Values applied in the lab that have a runtime native (damage
-- modifier, recoil shake amplitude, ...) are broadcast so EVERY
-- client simulates the same numbers, remembered by the server
-- (data/overrides.json) and re-applied to players who join later.
Config.sync = {
    broadcast    = true,   -- push live values to all clients
    persist      = true,   -- survive server restarts (data/overrides.json)
    applyOnJoin  = true,   -- push the stored overrides to fresh clients
}

-- ─── AI assistant ───────────────────────────────────────────
-- The assistant needs an API key. It NEVER leaves the server:
-- the client only ever sees the answers.
--
-- Recommended free tier: Google AI Studio (aistudio.google.com)
-- for Gemini, or console.groq.com for Groq's OpenAI-compatible
-- endpoint (set provider = 'custom' with the groq url below).
Config.ai = {
    enabled  = true,
    provider = 'gemini',            -- 'gemini' | 'openai' | 'custom'
    -- The key belongs in server.cfg as a convar, never in this file
    -- (this file ships open inside every zip):
    --   set apex_weapons_ai_key "AIza..."
    -- A value here would take precedence over the convar.
    apiKey   = '',
    gemini   = { model = 'gemini-flash-latest' },
    openai   = { model = 'gpt-4o-mini' },
    custom   = {
        url        = 'https://api.groq.com/openai/v1/chat/completions',
        model      = 'llama-3.3-70b-versatile',
        authHeader = 'Authorization',
        authPrefix = 'Bearer ',
    },
    cooldownSeconds = 3,            -- per-player pause between questions
    maxPerHour      = 120,          -- per-player hourly cap
    historyTurns    = 6,            -- conversation turns the model remembers
    timeoutMs       = 45000,
    maxChanges      = 24,           -- most field changes one answer may propose
}

-- ─── Testing range ──────────────────────────────────────────
-- A flat, remote spot. The lab teleports you there (remembering
-- where you were), gives clear weather, optional infinite ammo,
-- and hands control to the target manager + debug HUD.
Config.range = {
    location   = vec4(1580.16, 3181.62, 40.51, 106.0),  -- Sandy Shores airfield apron
    clearArea  = 60.0,       -- radius wiped of ambient peds/vehicles
    weather    = 'EXTRASUNNY',
    timeOfDay  = 12,          -- hour forced while on the range (-1 = leave alone)
    infiniteAmmoDefault = true,
    hudDefault          = true,   -- debug HUD on when entering the range
    numbersDefault      = true,   -- floating damage numbers on when entering
}

-- Dummy targets. All targets are LOCAL peds (never networked):
-- other players cannot see them and the server never spawns a thing.
Config.targets = {
    model      = 'a_m_y_business_01',   -- default target ped
    armoredModel = 's_m_y_swat_01',     -- used by the ARMORED behavior
    combatWeapon = 'WEAPON_PISTOL',     -- what COMBAT targets shoot back with
    combatAccuracy = 10,                -- 0-100: keep low, you are here to test, not die
    maxCount   = 12,
    respawnSeconds = 3,                 -- auto-respawn delay after a kill
}

-- ─── Cinematic recoil ───────────────────────────────────────
-- The recoil DESIGNER writes per-class profiles (data/recoil.json).
-- applyToEveryone pushes enabled profiles to every player on the
-- server, so designed recoil becomes a gameplay feature rather
-- than an editor preview.
Config.recoil = {
    applyToEveryone = false,
    -- Timecycle used for the layered fire blur (soft, cheap, reversible).
    blurTimecycle   = 'hud_def_blur',
}

-- ─── Floating damage numbers ────────────────────────────────
Config.damageNumbers = {
    scope    = 'range',      -- 'range' (only on the testing range) | 'always' | 'off'
    duration = 850,          -- ms a number lives
    stackOffset = 0.14,      -- vertical spread between rapid hits
}

-- ─── Meta output ────────────────────────────────────────────
-- "Write & hot-load" is self-contained. The patch file lives INSIDE
-- this resource (meta/weapons_custom.meta, mounted by fxmanifest.lua
-- as WEAPONINFO_FILE_PATCH) and holds, per weapon, only the fields
-- that were edited. To mount a new version the lab restarts itself;
-- nobody is kicked, players just re-equip and the lab reopens on the
-- same bench with the edits intact.
--
-- Restarting itself needs ONE line in server.cfg:
--     add_ace resource.apex_weapons command.restart allow
-- Without it the file is still written and an admin mounts it with
-- `restart apex_weapons` in the server console (the lab says so).
Config.metaOutput = {
    file        = 'meta/weapons_custom.meta',  -- must match the fxmanifest data_file
    autoRestart = true,      -- restart this resource after every write / revert
}

-- ─── Notifications ──────────────────────────────────────────
-- ALL feedback (equip, save, export, errors...) goes through one
-- system, picked here:
--   'oxlib'     ox_lib notifications (default; falls back down the
--               chain automatically if ox_lib is not running)
--   'framework' ESX / QBCore native notifications
--   'chat'      chat message
--   'native'    GTA feed ticker
--   'custom'    calls Config.notify.custom(message, type, title):
--               plug YOUR notify resource here, nothing else changes
Config.notify = {
    provider = 'framework',   -- VBRP: QBCore:Notify, which is routed to apex_notify

    -- true (default): the system above is used even while the studio
    -- is open. false: while the studio is open its built-in toasts
    -- are used instead, and the provider only handles messages that
    -- arrive with the studio closed.
    inStudio = true,

    -- custom = function(message, msgType, title)
    --     exports['my_notify']:Show(title, message, msgType)
    -- end,
}

-- ─── Presets ────────────────────────────────────────────────
Config.presets = {
    maxPerPlayer = 80,
    maxNameLen   = 48,
}

-- ─── Misc ───────────────────────────────────────────────────
Config.debug = false
