fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-multijob'
author 'VBRP'
description 'Multi-job: saved job list with slots, switching, duty, favourite, time on duty and guard rails'
version '4.0.0'

dependency 'qb-core'
dependency 'oxmysql'

shared_scripts {
    'config.lua',
}

client_scripts {
    'client/client.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/server.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}
