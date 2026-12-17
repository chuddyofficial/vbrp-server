fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-robbery'
author 'VBRP'
description 'Store robberies: registers + safes, clerk hold-up, police gate, cooldowns, dispatch (server-authoritative)'
version '1.0.0'

dependencies { 'qb-core', 'ox_lib', 'ox_target', 'oxmysql', 'qb-inventory', 'ps-dispatch' }

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_script 'client/main.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}
