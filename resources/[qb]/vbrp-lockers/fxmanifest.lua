fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-lockers'
author 'Vice Beach Roleplay'
description 'Job, department and gang lockers with rank permissions, backed by qb-inventory stashes'
version '1.0.0'

shared_scripts {
    '@vbrp-placer/shared/lookup.lua',
    'config.lua',
    'shared/access.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

dependencies {
    'qb-core',
    'oxmysql',
    'ox_target',
    'qb-inventory',
    'vbrp-placer',
}
