fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-trucking'
author 'VBRP'
description 'Trucking: freight contracts with a company truck + trailer, server-verified route progress, cargo damage and fuel penalties, level-gated cargo classes (job: trucker)'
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
}

client_scripts {
    'client/main.lua',
    'client/trucking.lua',
}

server_scripts {
    'server/main.lua',
    'server/trucking.lua',
}
