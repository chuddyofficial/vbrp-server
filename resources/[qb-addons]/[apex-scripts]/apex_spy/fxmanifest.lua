--[[
    Apex Scripts, apex_spy  ·  v1.0.0 "Blacksite"

    Multi device surveillance kit: a placeable listening post (laptop, cable
    and antenna) that runs a full laptop interface, GPS trackers on vehicles,
    hidden room microphones, chest wires on people, live spy cameras, a signal
    repeater, two way operator comms, an earpiece that keeps the feed with you,
    and a handheld detector to find and pull other people's devices. One way
    live audio over pma-voice, real voice activity, smart batteries, networks
    per job or crew.

    Works on ESX Legacy, QBCore, QBox and standalone.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author      'Apex Scripts'
description 'Surveillance kit: listening post laptop, GPS trackers, hidden mics, wires, spy cameras, repeater, bug detector'
version     '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'locales/_engine.lua',
    'locales/pt.lua',
}

client_scripts {
    'client/bridge.lua',
    'client/props.lua',
    'client/repeater_prop.lua',
    'client/camera_prop.lua',
    'client/target.lua',
    'client/world.lua',
    'client/placement.lua',
    'client/audio.lua',
    'client/fit.lua',
    'client/detector.lua',
    'client/camera.lua',
    'client/comms.lua',
    'client/laptop.lua',
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/framework.lua',
    'server/access.lua',
    'server/db.lua',
    'server/devices.lua',
    'server/audio.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/tokens.css',
    'html/css/app.css',
    'html/js/theme.js',
    'html/js/map.js',
    'html/js/scope.js',
    'html/js/app.js',
    'html/fonts/geist-latin.woff2',
    'html/fonts/geist-mono-latin.woff2',
    'html/img/map.jpg',
    'inventory_images/*.png',
    'stream/apxspy6_props.ytyp',
    'stream/apxspy7_repeater.ytyp',
}

data_file 'DLC_ITYP_REQUEST' 'stream/apxspy6_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apxspy7_repeater.ytyp'

dependencies {
    '/server:5104',
    'ox_lib',
}

-- ─── ESCROWED BUILD ─────────────────────────────────────────
-- Everything a server owner needs to OWN stays readable after Keymaster
-- protection: the config, the languages, the framework bridges on both
-- sides, the access rules, the page and stylesheets of the NUI, the readme,
-- the install snippets and the images. The game logic and the NUI scripts
-- (html/js/*.js) are protected. Locales are listed ONE BY ONE, and the SQL
-- is listed in both its plain form and a bracket-safe glob so it is never
-- silently protected.
escrow_ignore {
    'README.md',
    'INSTALL.md',
    'config.lua',
    'locales/_engine.lua',
    'locales/pt.lua',
    'client/bridge.lua',
    'server/access.lua',
    'server/framework.lua',
    'html/index.html',
    'html/css/tokens.css',
    'html/css/app.css',
    'html/img/map.jpg',
    'html/fonts/geist-latin.woff2',
    'html/fonts/geist-mono-latin.woff2',
    'inventory_images/*.png',
    'install/items_ox_inventory.lua',
    'install/items_qb.lua',
    'install/items_esx.sql',
    'install/*',
    '**/*.sql',
    'data/.keep',
}

dependency '/assetpacks'