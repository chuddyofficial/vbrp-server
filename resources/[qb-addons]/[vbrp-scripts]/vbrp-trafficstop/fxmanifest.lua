fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-trafficstop'
author 'VBRP'
description 'Traffic stop panel, citations and stop log for police'
version '1.0.0'

dependency 'qb-core'
dependency 'oxmysql'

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

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/badge.png',
}
