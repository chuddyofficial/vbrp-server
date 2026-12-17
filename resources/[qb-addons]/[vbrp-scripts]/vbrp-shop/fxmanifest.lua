fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-shop'
author 'VBRP'
description 'Vice Beach Roleplay - official in-game marketplace (/shop)'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'qb-inventory', 'vbrp-economy', 'vbrp-ui' }

shared_script 'config.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/seed.lua',
    'server/main.lua',
}

client_script 'client/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/shop.css',
    'html/shop.js',
    'html/img/*.png',
    'html/img/items/*.png',
}