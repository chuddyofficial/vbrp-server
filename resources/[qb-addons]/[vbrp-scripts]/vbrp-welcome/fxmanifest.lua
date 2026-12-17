fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-welcome'
author 'Vice Beach Roleplay'
description 'Welcome screen shown after a character is chosen and has spawned: pages, a countdown, new-player version'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql' }

shared_script 'config.lua'

client_script 'client/main.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/img/*.png',
}
