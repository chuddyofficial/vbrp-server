fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-economy'
author 'VBRP'
description 'VBRP economy core: database, XP/rep/levels, Beach Coins, stats, settings, boosters, logging and security helpers (server-only)'
version '1.0.0'

dependency 'qb-core'
dependency 'oxmysql'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config.lua',
    'server/levels.lua',
    'server/util.lua',
    'server/db.lua',
    'server/settings.lua',
    'server/log.lua',
    'server/security.lua',
    'server/progress.lua',
    'server/wallet.lua',
    'server/main.lua',
}
