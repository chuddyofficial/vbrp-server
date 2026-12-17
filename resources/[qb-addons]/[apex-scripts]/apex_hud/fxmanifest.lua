--[[
    Apex Scripts: apex_hud "APEX HUD"   ·   ESCROWED BUILD

    A HUD that every player builds themselves, in game. The Creator
    (/hudcreator, key Y) is a real editor: drag every widget anywhere on
    the screen, pick a different MODEL for each one (8 vitals styles, 5
    compasses, 4 locations, 3 clocks, 4 identities, 4 voice indicators,
    4 weapon readouts, 5 minimap frames, 3 speed-limit signs), recolour
    every element, scale it, and save. 18 speedometers are built per
    VEHICLE CLASS: cars, bikes, boats, aircraft and trains each offer
    only the designs that make sense for them.

    Also included: native square/round minimap masking that follows the
    widget, seatbelt with ejection, vehicle control panel, cruise control,
    indicators, speed-limit zones, an optional stress system, custom
    vitals and identity fields for your own resources, real character
    mugshots, layout + theme presets, an admin "apply to all" push, and
    /hudshowcase, a chroma-key content-creation mode.

    ESX Legacy · QBCore · QBox. No database: every player's HUD is stored
    client-side (KVP).

    ── This is the ESCROWED manifest ──────────────────────────────────
    The config, the locales (script AND creator interface), the framework
    bridge, the stress module and the access-control module stay OPEN
    after Keymaster protection, so servers can configure, translate,
    adapt the bridge to a custom framework and change who gets access
    without asking us for anything. The HUD logic and the NUI are
    protected. The open-source build uses _fxmanifest_opensource.lua and
    ships the SAME file list: the escrow_ignore block below is the only
    difference between the two zips.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'apex_hud'
author      'Apex Scripts'
description 'APEX HUD - a HUD creator every player builds in game, for ESX / QBCore / QBox'
version     '1.0.2'

ui_page 'web/index.html'

-- Listed one by one on purpose: a directory glob has silently protected
-- files before, and a file that ends up encrypted cannot be corrected by
-- the person who bought the script.
shared_scripts {
    'shared/config.lua',
    'shared/locales.lua',
}

client_scripts {
    'client/cl_bridge.lua',
    'client/cl_minimap.lua',
    'client/cl_main.lua',
    'client/cl_vehicle.lua',
    'client/cl_seatbelt.lua',
    'client/cl_stress.lua',
    'client/cl_nui.lua',
}

server_scripts {
    'server/sv_customize.lua',
    'server/sv_access.lua',
    'server/sv_main.lua',
}

files {
    'web/index.html',
    'web/css/hud.css',
    'web/css/creator.css',
    'web/css/vbrp-skin.css',   -- VBRP: HUD skin
    'web/js/icons.js',
    'web/js/theme.js',
    'web/js/store.js',
    'web/js/mock.js',
    'web/js/widgets.js',
    'web/js/speedo.js',
    'web/js/vpanel.js',
    'web/js/vbrp.js',   -- VBRP: when-needed visibility engine + peek
    'web/js/hud.js',
    'web/js/vbrp-skin.js',   -- VBRP: HUD skin driver
    'web/js/showcase.js',
    'web/js/creator.js',
    'web/fonts/geist-latin.woff2',
    'web/fonts/geist-mono-latin.woff2',
    'web/assets/Logo.png',
    'web/assets/showcase_map.png',
    'web/sounds/SeatbeltAlertSound.mp3',
    'web/sounds/bell-ring.mp3',
    'web/sounds/carbuckle_left.wav',
    'web/sounds/carunbuckle_left.wav',
}

-- Everything below stays OPEN even in a protected build.
-- ONE BY ONE, never shared/*.lua (see the warning above).
escrow_ignore {
    'shared/config.lua',
    'shared/locales.lua',
    'client/cl_bridge.lua',
    'client/cl_stress.lua',
    'server/sv_access.lua',
    'server/sv_customize.lua',
    'README.md',
}

dependency '/assetpacks'

dependency '/assetpacks'