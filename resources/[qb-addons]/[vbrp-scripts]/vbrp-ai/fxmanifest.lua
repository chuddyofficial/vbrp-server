fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-ai'
author 'VBRP'
description 'In-game help assistant and chat moderation helper (server-side only)'
version '1.0.0'

dependency 'qb-core'
dependency 'oxmysql'

shared_scripts {
    'config.lua',
    'knowledge.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}
