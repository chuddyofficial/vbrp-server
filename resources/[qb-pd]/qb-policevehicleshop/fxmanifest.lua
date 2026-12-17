fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'Server'
description 'Modern free-cam police vehicle purchasing shop for on-duty leo'
version '1.0.0'

dependency 'vbrp-placer' -- positions come from the database (/placer)

shared_scripts {
    '@vbrp-placer/shared/lookup.lua',
    '@qb-core/shared/locale.lua',
    'locales/en.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js'
}

