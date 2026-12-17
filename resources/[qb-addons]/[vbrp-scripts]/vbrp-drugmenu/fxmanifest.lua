fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'CH Services'
description 'VBRP Drug Menu - gang drug operation management (stock, processing, sales, reputation)'
version '1.0.0'

shared_scripts {
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/db.lua',
    'server/util.lua',
    'server/data.lua',
    'server/actions.lua',
    'server/hooks.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

dependencies {
    'qb-core',
    'oxmysql',
    'qb-inventory',
}
