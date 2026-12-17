fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'VBRP'
description 'Officer panic button: an AI voice announces it to every on-duty officer, [U] sets a waypoint and attaches you to the call'
version '1.0.0'

dependencies { 'qb-core' }

shared_script 'config.lua'
server_script 'server.lua'
client_script 'client.lua'

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
