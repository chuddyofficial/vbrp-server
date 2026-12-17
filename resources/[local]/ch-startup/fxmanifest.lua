fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'CH Services'
description 'CH Server Startup Monitor'
version '4.0.0'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config.lua',
    'server/discord.lua',
    'server/monitor.lua',
    'server.lua',
}
