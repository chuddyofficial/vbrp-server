fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'rep-tablet'
author 'Rep Dev, reworked for Vice Beach Roleplay'
description 'VBRP Tablet: Job Center, My Jobs, Career, Places, Pulse, Crews'
version '2.0.0'

shared_script 'config.lua'

client_scripts { 'client/*.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/*.lua' }

ui_page 'Ui/ui.html'
files {
    'Ui/ui.html',
    'Ui/tablet.css',
    'Ui/tablet.js',
    'Ui/sounds/*.ogg',
}

dependencies { 'qb-core', 'oxmysql' }
