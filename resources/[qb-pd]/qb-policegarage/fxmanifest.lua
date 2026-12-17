fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'Server'
description 'Categorized police department garage - spawn, store, and track department vehicles'
version '2.0.0'

dependency 'vbrp-placer' -- the garage positions come from the database (/placer)

shared_scripts {
    '@vbrp-placer/shared/lookup.lua',
    '@qb-core/shared/locale.lua',
    'locales/en.lua',
    'config.lua'
}

client_scripts {
    '@PolyZone/client.lua',
    '@PolyZone/BoxZone.lua',
    'client/main.lua',
    'client/workshop.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/badge.png',
    'html/wordmark.png'
}
