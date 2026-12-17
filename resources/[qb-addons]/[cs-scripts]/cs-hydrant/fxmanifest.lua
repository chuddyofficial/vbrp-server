fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cs-hydrant'
author 'chuddyofficial'
description 'Advanced fire hydrant interaction system — QBCore, districts, water quality, bursts, skill checks'
version '2.1.0'

shared_scripts {
    '@ox_lib/init.lua',
    'shared/config.lua',
    'shared/districts.lua',
    'shared/utils.lua',
    'locales/*.lua',
    'bridge/target.lua',
}

client_scripts {
    'bridge/notify.lua',
    'bridge/progress.lua',
    'bridge/minigame.lua',
    'client/effects.lua',
    'client/interactions.lua',
    'client/admin.lua',
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/inventory.lua',
    'bridge/dispatch.lua',
    'server/state.lua',
    'server/validation.lua',
    'server/persistence.lua',
    'server/logging.lua',
    'server/jobs.lua',
    'server/burst.lua',
    'server/weather.lua',
    'server/admin.lua',
    'server/hose.lua',
    'server/main.lua',
}

dependencies {
    'qb-core',
    'oxmysql',
    'ox_lib',
}

escrow_ignore {
    'shared/config.lua',
    'shared/districts.lua',
}
