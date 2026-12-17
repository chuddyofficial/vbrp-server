fx_version 'cerulean'
game 'gta5'

name        'apex_fpsboost'
description 'Advanced FPS Boost & Performance Optimizer — Apex Series'
version     '1.0.0'
author      'RecordKit'

shared_scripts {
    'shared/config.lua',
    'shared/vbrp_overrides.lua',   -- VBRP: plain-text overrides for the encrypted config (see file header)
    'shared/utils.lua',
}

client_scripts {
    'build/locales/*.lua',
    'build/client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'build/locales/*.lua',
    'build/server/main.lua',
}

ui_page 'build/html/index.html'

files {
    'build/html/index.html',
    'build/html/css/style.css',
    'build/html/js/app.js',
}

lua54 'yes'

dependency '/assetpacks'