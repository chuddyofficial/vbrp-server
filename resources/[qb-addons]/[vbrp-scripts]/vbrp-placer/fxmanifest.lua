fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-placer'
author 'Vice Beach Roleplay'
description 'Staff placement tool: fly a free camera, aim and click; positions for peds, third-eye zones, spawn bays and polygons are saved to the database and used by the police scripts'
version '2.0.0'

shared_scripts {
    'config.lua',
    'entries.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/badge.png',
    'shared/lookup.lua',
}

dependencies {
    'qb-core',
    'oxmysql',
}