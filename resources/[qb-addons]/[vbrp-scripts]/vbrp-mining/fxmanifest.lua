fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-mining'
author 'VBRP'
description 'Mining: server-managed rock nodes, pickaxe/jackhammer, drop tables, Miner job (foreman, haul truck, ore buyer)'
version '1.0.0'

dependencies {
    'qb-core',
    'ox_target',
    'qb-inventory',
    'qb-menu',
    'progressbar',
    'vbrp-economy',
}

shared_scripts {
    'config.lua',
    'shared.lua',
}

client_scripts {
    'client/main.lua',
    'client/mining.lua',
    'client/job.lua',
}

server_scripts {
    'server/main.lua',
    'server/mining.lua',
    'server/job.lua',
    'server/shop.lua',
}
