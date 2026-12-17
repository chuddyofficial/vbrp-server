fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-fishing'
author 'VBRP'
description 'Fishing: shore rod fishing with a reel mini-game, boat net fishing, fillet station, fish market, Fisher job'
version '1.0.0'

dependencies {
    'qb-core',
    'ox_target',
    'qb-inventory',
    'qb-menu',
    'progressbar',
    'vbrp-economy',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

shared_scripts {
    'config.lua',
}

client_scripts {
    'client/main.lua',
    'client/fishing.lua',
    'client/job.lua',
}

server_scripts {
    'server/main.lua',
    'server/fishing.lua',
    'server/job.lua',
    'server/market.lua',
}
