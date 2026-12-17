fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-cooking'
author 'Vice Beach Roleplay'
description 'Cooking: staff register any stove/grill/oven/fryer/prep table/sink in game, the script builds prompts, animations, recipes and skill'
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
    'client/place.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/cook.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
