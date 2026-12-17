fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-taxi'
description 'Vice Beach Roleplay - taxi job: server-validated fare meter, player calls, NPC fares, dispatcher, ratings'
author 'VBRP'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'ox_lib', 'ox_target' }

ui_page 'html/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
