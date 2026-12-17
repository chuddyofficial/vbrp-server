--[[
    Apex Scriptz — apex_notify
    Configuration file
]]

Config = {}

-- ============================================================
--  DEBUG
--  Enable console debug messages (disable in production).
-- ============================================================

Config.Debug = false

-- ============================================================
--  LOCALE
--  Language for all UI and notification text.
--  Supported: 'en' | 'pt'
--  Add more locales in build/locales/.
-- ============================================================

Config.Locale = 'en'

-- ============================================================
--  DEFAULT VALUES
--  Applied when no database record exists for a player.
--  All values can be changed at runtime via the settings UI
--  and are persisted per-player (or globally by an admin).
-- ============================================================

Config.Defaults = {
    volume     = 0.4,          -- Sound volume           (0.0 – 1.0)
    maxStack   = 4,            -- Max simultaneous notifications
    minDur     = 3000,         -- Minimum notification duration (ms)
    defaultDur = 5000,         -- Default duration if not specified (ms)
    position   = 'top-right',  -- 'top-right' | 'top-left' | 'top-center' | 'bottom-right' | 'bottom-left' | 'bottom-center'
    animation  = 'slide',      -- 'slide' | 'fade' | 'pop' | 'glide' | 'rise' | 'bounce'
}

-- ============================================================
--  UI COLOURS
--  Visual theme for the settings panel.
--  These values are sent to every client on connect and
--  applied automatically — no player customisation needed.
-- ============================================================

Config.UIColors = {
    brand        = '#ff4f9e',   -- VBRP pink accent (buttons, active sidebar, highlights)
    bg           = '#0c0e14',   -- Main panel background (VBRP dark canvas)
    ['bg-card']  = '#161a24',   -- Card / section background
    border       = '#2a3042',   -- Border / divider colour
    text         = '#eef1f8',   -- Primary text colour
    ['notify-bg']= '#161a24',   -- Notification card background
}

-- ============================================================
--  ADMIN
--  Groups allowed to manage custom types and send broadcasts.
--  ACE permission 'apex_notify.admin' always grants access.
-- ============================================================

-- VBRP: qb-core permission levels are god / admin / mod. Only god + admin may broadcast and edit global types
-- (moderators are intentionally excluded). Staff ranks map onto these through the ACE groups in server.cfg;
-- the explicit ACE lines in _STAGING\apex\coreui\SERVER_CFG_LINES.txt also grant 'apex_notify.admin'.
Config.AdminGroups = { 'god', 'admin' }

-- ============================================================
--  COMMAND & KEYBIND
--  Command to open/close the settings panel.
--  Set Keybind = '' to disable the key mapping.
--  Valid keys: any FiveM key name (e.g. 'F7', 'NUMPAD0')
-- ============================================================

Config.Command = 'notifysettings'
Config.Keybind = 'F7'
