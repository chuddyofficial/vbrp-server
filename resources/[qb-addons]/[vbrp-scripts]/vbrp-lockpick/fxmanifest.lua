fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-lockpick'
author 'Vice Beach Roleplay'
description 'Pin tumbler lockpicking minigame with server-validated attempts'
version '1.0.0'

shared_script 'config.lua'
client_script 'client.lua'
server_script 'server.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}
