fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-gangadmin'
description 'Vice Beach Roleplay - gang admin menu for gang coordinators (/gangadmin)'
author 'VBRP'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'vbrp-ui', 'vbrp-gangmenu', 'qb-gangs', 'qb-management' }

ui_page 'html/index.html'

shared_script 'config.lua'
client_script 'client/main.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/gangs.lua',
}

files {
    'html/index.html',
    'html/gangadmin.css',
    'html/gangadmin.js',
}
