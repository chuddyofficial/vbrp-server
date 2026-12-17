fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-racing'
author 'VBRP'
description 'Organized street racing: track creator, hosted races with buy-in pot, HUD, leaderboards, police ping'
version '1.0.0'

dependency 'qb-core'
dependency 'ox_lib'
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
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
