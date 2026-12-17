--[[
    Apex Scripts, apex_emergencycreator  ·  v1.1.2

    Turn any vehicle into an emergency unit: 93 streamed pieces (lightbars,
    beacons, grille and surface lights, sirens, push bars, message boards,
    spotlights, recovery gear) and a sticker livery, placed in game with a
    gizmo editor, saved by plate or for every vehicle of a model and synced
    to every player through state bags. Lights, sirens and message boards
    run on every client in phase with the network clock.

    Standalone. Works on ESX Legacy, QBCore, QBox and without a framework.
    No SQL: builds and kits live in the server KVP store.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author      'Apex Scripts'
description 'Emergency vehicle creator: 93 pieces, gizmo editor, synced lights, sirens and message boards'
version     '1.1.2'

shared_scripts {
    'config.lua',
    -- The translation engine, then one file per language. English is not a
    -- file: the strings in the code are the English, so a locale only lists
    -- what it changes and anything it misses falls back on its own.
    'locales/_engine.lua',
    'locales/pt.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'shared/livery.lua',
    'shared/catalog.lua',
    'shared/control.lua',
}

client_scripts {
    'client/bridge.lua',
    'client/math.lua',
    'client/board.lua',
    'client/rig.lua',
    'client/livery.lua',
    'client/sync.lua',
    'client/controller.lua',
    'client/panel.lua',
    'client/editor.lua',
    'client/main.lua',
}

server_scripts {
    'server/framework.lua',
    'server/access.lua',
    'server/store.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'data/catalog.json',
    'data/kits.json',
    'data/board_font.png',
    'html/index.html',
    'html/livery.html',
    'html/css/tokens.css',
    'html/css/app.css',
    'html/css/livery-fonts.css',
    'html/js/theme.js',
    'html/js/app.js',
    'html/js/panel.js',
    'html/js/livery.js',
    'html/js/livery-dui.js',
    'html/fonts/geist-latin.woff2',
    'html/fonts/geist-mono-latin.woff2',
    'html/fonts/archivo-800.woff2',
    'html/fonts/archivo-800-ext.woff2',
    'html/fonts/archivo-900.woff2',
    'html/fonts/archivo-900-ext.woff2',
    'html/fonts/OFL.txt',
    'html/img/pieces/*.png',
    'stream/apex_emergencycreator.ytyp',
    'stream/apex_emergencycreator_leds.ytyp',
    'stream/apex_emergencycreator_v4.ytyp',
    'stream/apex_emergencycreator_beacons_v5.ytyp',
}

-- Both archetype dictionaries must be registered explicitly: the game does
-- not pick up a .ytyp from the stream folder on its own.
data_file 'DLC_ITYP_REQUEST' 'stream/apex_emergencycreator.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_emergencycreator_leds.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_emergencycreator_v4.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_emergencycreator_beacons_v5.ytyp'

dependencies {
    '/server:5104',
    '/onesync',
}

-- ─── ESCROW ─────────────────────────────────────────────────
-- ESCROWED build: everything a server owner needs to OWN stays readable
-- after Keymaster protection: the config, every language, the framework
-- bridges on both sides (notifications and job lookup live there), the
-- access rules, the page and stylesheets of the NUI, the catalogue and kit
-- data, the README and the data folder. The client and server game logic,
-- the shared rules, the translation engine, the NUI scripts and the
-- streamed models are the build and stay protected.
--
-- Files are listed one by one, never as a directory glob: escrow matches the
-- patterns literally and a glob has silently encrypted a locale before.
escrow_ignore {
    'fxmanifest.lua',
    'README.md',
    'config.lua',
    'locales/pt.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'client/bridge.lua',
    'server/framework.lua',
    'server/access.lua',
    'html/index.html',
    'html/livery.html',
    'html/css/tokens.css',
    'html/css/app.css',
    'html/css/livery-fonts.css',
    'html/fonts/OFL.txt',
    'data/.keep',
    'data/catalog.json',
    'data/kits.json',
    'data/board_font.png',
}

dependency '/assetpacks'

dependency '/assetpacks'