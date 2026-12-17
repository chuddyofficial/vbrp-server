fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-grocery'
author 'Vice Beach Roleplay'
description 'Grocery shops: supermarkets, butcher, bakery and farmers markets selling cooking ingredients'
version '1.0.0'

dependencies {
    'qb-core',
    'qb-inventory',
    'ox_target',
    'ox_lib',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts { 'client/main.lua' }
server_scripts { 'server/main.lua' }

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
