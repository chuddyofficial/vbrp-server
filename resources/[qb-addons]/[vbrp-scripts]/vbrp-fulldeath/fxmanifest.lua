fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'VBRP'
description 'Full death: a character that fully dies is taken off duty, sent back to the character menu and locked for a while (directors can lift it with /bypass)'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql' }

shared_script 'config.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

client_script 'client.lua'
