fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-hunting'
author 'VBRP'
description 'Hunting: licence, wild animals in zones, field dressing by hit location, butcher/fur trader, poaching fines + dispatch, XP perks'
version '1.0.0'

dependencies {
    'qb-core',
    'ox_lib',
    'ox_target',
    'oxmysql',
    'qb-inventory',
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
