fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-restaurant'
author 'Vice Beach Roleplay'
description 'Player-run restaurant: customer orders, kitchen ticket screen, pass + delivery, manager menu, tips'
version '1.0.0'

dependencies {
    'qb-core',
    'qb-inventory',
    'ox_target',
    'ox_lib',
    'oxmysql',
}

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

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
