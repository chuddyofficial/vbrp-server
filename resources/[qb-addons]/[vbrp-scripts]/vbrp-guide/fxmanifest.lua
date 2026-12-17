fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-guide'
author 'Vice Beach Roleplay'
description 'New-player guide and help menu: /help, /guide, first-join popup, self-ticking checklist, jobs, controls, commands, rules'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql' }

shared_script 'config.lua'
client_script 'client.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

ui_page 'html/index.html'
files { 'html/index.html', 'html/style.css', 'html/app.js', 'html/badge.png' }
