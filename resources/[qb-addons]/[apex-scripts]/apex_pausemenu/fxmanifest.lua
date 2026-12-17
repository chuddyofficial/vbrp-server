--[[
    Apex Scriptz — apex_pausemenu
    Advanced Pause Menu that REPLACES the default GTA V pause menu with a
    fully featured, framework-agnostic dashboard: player & server info,
    socials, project news/announcements, an in-menu map + game settings
    launcher, server rules, custom pages, a keybinds manager, an admin
    rich-text editor suite (rules / pages / keybinds / announcements with
    drag-reorder + duplicate-key protection), and a client-side UI settings
    panel (theme, accent colour, language, map-holding animation).

    Persistence uses a DATABASE via oxmysql (table apex_pausemenu_data, auto-
    created on boot). Rules / pages / keybinds / announcements are stored
    there and seeded from Config.defaults on first run.

    Compatible with ESX Legacy, QBCore, and QBox.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author      'Apex Scriptz'
description 'Advanced Pause Menu — replaces the default GTA V pause menu (rules, pages, keybinds, news, admin editors)'
version     '1.0.3'

-- ─── Shared (loaded on BOTH sides) ─────────────────────────
-- Load order matters: config defines the globals every other file reads,
-- the framework bridge auto-detects ESX/QB/QBX, then the locale loader
-- registers the language tables (English is the master/fallback and MUST
-- load first so the loader can fill gaps in the other languages).
shared_scripts {
    'shared/config.lua',
    'shared/framework.lua',
    'shared/locales/_loader.lua',
    'shared/locales/en.lua',
    'shared/locales/pt.lua',
    'shared/locales/es.lua',
    'shared/locales/fr.lua',
    'shared/locales/de.lua',
}

-- ─── Client ────────────────────────────────────────────────
-- apex_lib first (NUI bridge + callback bus), then the pause-menu core
-- (main), the NUI callback handlers (ui), and finally the public exports.
client_scripts {
    'client/apex_lib.lua',
    'client/main.lua',
    'client/ui.lua',
    'client/exports.lua',
}

-- ─── Server ────────────────────────────────────────────────
-- oxmysql first (the MySQL object server.lua persists through), then
-- apex_lib (callback bus), server.lua (snapshot, permissions, DB
-- persistence, broadcast), then exports.
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/apex_lib.lua',
    'server/server.lua',
    'server/exports.lua',
}

-- ─── NUI ───────────────────────────────────────────────────
ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/*.css',
    'html/js/*.js',
    'html/*.png',          -- brand logo (Config.brand.logo) + any local images
    'html/img/*',          -- optional image folder for custom pages/announcements
}

-- Persistence backend. oxmysql provides the MySQL object server.lua uses.
dependencies {
    'oxmysql',
}

-- ═══════════════════════════════════════════════════════════
-- ESCROWED BUILD. The script itself (client/main, client/ui, the
-- exports and the whole server) is protected. Everything a server
-- owner customises stays readable: the config, the framework bridge,
-- every translation, the notification routing (client/apex_lib.lua),
-- the whole UI, the SQL and the README.
-- ═══════════════════════════════════════════════════════════
escrow_ignore {
    'shared/config.lua',
    'shared/framework.lua',
    -- One entry per language, never 'shared/locales/*.lua': a globbed
    -- locale can ship ENCRYPTED and the buyer can no longer fix a
    -- translation.
    'shared/locales/_loader.lua',
    'shared/locales/en.lua',
    'shared/locales/pt.lua',
    'shared/locales/es.lua',
    'shared/locales/fr.lua',
    'shared/locales/de.lua',
    -- notification provider routing (apex_notify / ox_lib / okok / ESX / QB)
    'client/apex_lib.lua',
    'html/**/*',
    'install.sql',
    '**/*.sql',
    'README.md',
}

provide 'apex_pausemenu'

dependency '/assetpacks'