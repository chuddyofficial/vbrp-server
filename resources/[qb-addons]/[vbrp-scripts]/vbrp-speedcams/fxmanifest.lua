fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-speedcams'
author 'VBRP'
description 'Fixed speed cameras with automatic, server-validated traffic fines, police hit review/waive, staff camera placement'
version '1.0.0'

dependency 'qb-core'
dependency 'oxmysql'
dependency 'ox_lib'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
}
