fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-careers'
author 'VBRP'
description 'Career progression core (XP, levels, pay multipliers, auto-promotion) plus Sanitation and Courier & Freight careers'
version '1.0.0'

dependencies {
    'qb-core',
    'ox_target',
    'qb-inventory',
    'qb-menu',
    'progressbar',
    'oxmysql',
}

shared_scripts {
    'config.lua',
    'config_sanitation.lua',
    'config_courier.lua',
}

client_scripts {
    'client/main.lua',
    'client/jobs.lua',
    'client/sanitation.lua',
    'client/courier.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/progression.lua',
    'server/jobcore.lua',
    'server/sanitation.lua',
    'server/courier.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}
