fx_version 'cerulean'
game 'gta5'

author 'Pulse Scripts'
description 'Loading Screen V1'
version '1.0.2'

lua54 'yes'

loadscreen 'web/index.html'

shared_script 'config.lua'
server_script 'server.lua'
client_scripts { 'client.lua', 'shutdown.lua' }

files {
    'web/index.html',
    'web/style.css',
    'web/script.js',
    'web/config.js',
    'web/updates.js',
    'web/assets/logo/*.png',
    'web/assets/staff/*.png',
    'web/assets/staff/*.jpg',
    'web/assets/staff/*.jpeg',
    'web/assets/staff/*.webp',
    'web/assets/background.jpg',
    'web/assets/video/background.mp4',
    'web/assets/music/*.mp3'
}

loadscreen_manual_shutdown 'yes'

loadscreen_cursor 'yes'

escrow_ignore {
    'web/config.js',
    'web/updates.js',
    'web/index.html',
    'web/style.css',
    'web/script.js',
    'web/assets/logo/*.png',
    'web/assets/staff/*',
    'web/assets/music/*.mp3',
    'web/assets/background.jpg',
    'web/assets/video/background.mp4',
    'config.lua',
    'server.lua'
}



dependency '/assetpacks'