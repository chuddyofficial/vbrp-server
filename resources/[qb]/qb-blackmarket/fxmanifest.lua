fx_version 'cerulean'
game 'gta5'

description 'QB-BlackMarket'
version '1.0.0'

shared_scripts {
    'config.lua'
}

client_scripts {
    '@PolyZone/client.lua',
    'client/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/app.js'
}

lua54 'yes'
