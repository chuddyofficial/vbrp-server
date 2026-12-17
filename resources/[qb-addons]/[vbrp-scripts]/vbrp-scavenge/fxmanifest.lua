fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-scavenge'
author 'VBRP'
description 'Bin, dumpster and bin-bag scavenging with loot tables, cooldowns, rare finds and a light skill system'
version '1.0.0'

dependencies {
    'qb-core',
    'ox_target',
    'qb-inventory',
    'progressbar',
}

shared_scripts {
    'config.lua',
    'shared/utils.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    'server/validation.lua',
    'server/loot.lua',
    'server/main.lua',
}
