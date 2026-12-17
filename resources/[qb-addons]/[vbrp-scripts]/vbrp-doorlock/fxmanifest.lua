fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-doorlock'
author 'Vice Beach Roleplay'
description 'Database doorlocks with standard and keypad doors, built and edited in game with /doors'
version '1.0.0'

shared_scripts {
    'config.lua',
    'shared/access.lua',
}

client_scripts {
    'client/main.lua',
    'client/admin.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/admin.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/badge.png',
}

dependencies {
    'qb-core',
    'oxmysql',
}
