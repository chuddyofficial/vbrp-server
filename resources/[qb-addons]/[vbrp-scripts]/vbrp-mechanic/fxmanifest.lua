fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-mechanic'
description 'Vice Beach Roleplay - mechanic job: customer quotes, parts and crafting, live condition and wear, tuning, customisation studio, shop economy'
author 'VBRP'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'ox_lib', 'ox_target', 'qb-inventory', 'qb-management', 'vbrp-ui' }

ui_page 'html/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
    'client/work.lua',
    'client/condition.lua',
    'client/field.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/core.lua',
    'server/vehicles.lua',
    'server/stations.lua',
    'server/orders.lua',
    'server/shop.lua',
}

files {
    'html/index.html',
    'html/mechanic.css',
    'html/mechanic.js',
}
