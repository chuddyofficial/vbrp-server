fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'txAdmin'
description 'Car boosting tablet + keyforger - boost a car for cash via a custom hacking terminal minigame, then forge a real key for it'
version '1.0.0'

shared_scripts {
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/badge.png',
}
