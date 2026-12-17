fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-dealership'
author 'Vice Beach Roleplay'
description 'Vehicle dealership: per-vehicle pricing, showroom preview, cash and financing, test drives, loan collection'
version '1.0.0'

shared_scripts {
    'config.lua',
    'config_prices.lua',
    'shared/finance.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

dependencies {
    'qb-core',
    'oxmysql',
    'ox_target',
}
