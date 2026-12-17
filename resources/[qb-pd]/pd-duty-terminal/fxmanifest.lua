fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'txAdmin'
description 'LAPD duty workstation - duty, MDT launcher, roster, bulletin, shift log, reports, panic button'
version '2.0.0'

dependency 'vbrp-placer' -- the computer's position comes from the database (/placer)
dependency 'oxmysql'

shared_scripts {
    '@vbrp-placer/shared/lookup.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
    'client/panic.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/badge.png',
}
