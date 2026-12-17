fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-rewards'
author 'VBRP'
description 'Daily login streak + playtime milestones (small, bounded rewards)'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'vbrp-economy' }

shared_script 'config.lua'
server_script '@oxmysql/lib/MySQL.lua'
server_script 'server.lua'
client_script 'client.lua'

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
