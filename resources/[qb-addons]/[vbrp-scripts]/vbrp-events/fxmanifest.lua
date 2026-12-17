fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'VBRP'
description 'VBRP staff event system: schedule events, announcements, I am going list, giveaways, attendance and reward helper'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'ox_lib' }

shared_scripts { '@ox_lib/init.lua', 'config.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/main.lua' }
client_scripts { 'client/main.lua' }

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
