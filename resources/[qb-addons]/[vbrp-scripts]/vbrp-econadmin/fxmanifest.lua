fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-econadmin'
description 'Vice Beach Roleplay - store and economy admin panel (/econadmin)'
author 'VBRP'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'qb-inventory', 'vbrp-economy', 'vbrp-ui' }

ui_page 'html/index.html'

shared_script 'config.lua'
client_script 'client/main.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

files {
    'html/index.html',
    'html/admin.css',
    'html/admin.js',
}
