fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-casino'
author 'Vice Beach Roleplay'
description 'Casino: chip cashier, slots, blackjack and roulette, all resolved on the server'
version '1.0.0'

shared_scripts {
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
}

dependencies {
    'qb-core',
    'oxmysql',
    'ox_target',
    'qb-inventory',
}
