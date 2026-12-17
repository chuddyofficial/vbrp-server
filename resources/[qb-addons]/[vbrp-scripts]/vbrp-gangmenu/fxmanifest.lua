fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-gangmenu'
author 'VBRP'
description 'Gang management: members, ranks and permissions, funds, stash, vehicles, territories, reputation'
version '1.0.0'

dependency 'qb-core'
dependency 'oxmysql'
dependency 'qb-inventory'
dependency 'qb-management'

shared_scripts {
    'config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/core.lua',
    'server/members.lua',
    'server/funds.lua',
    'server/stash.lua',
    'server/vehicles.lua',
    'server/territory.lua',
    'server/ui.lua',
}

client_scripts {
    'client/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}
