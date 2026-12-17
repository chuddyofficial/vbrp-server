fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'txAdmin'
description 'Basic gang gameplay: turf capture with territory income, drug running/selling loop'
version '1.0.0'

shared_scripts {
    'config.lua',
}

client_scripts {
    '@PolyZone/client.lua',
    '@PolyZone/CircleZone.lua',
    'client/turf.lua',
    'client/drugs.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}
