fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'CH Services'
description 'VBRP Drug Creator - staff-managed grow zone / lab drug pipeline'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/placement.lua',
    'client/effects.lua',
    'client/growzone.lua',
    'client/lab.lua',
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/db.lua',
    'server/permissions.lua',
    'server/growzones.lua',
    'server/labs.lua',
    'server/consume.lua',
    'server/recipes.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/style.css',
    'html/js/script.js',
}

dependencies {
    'qb-core',
    'oxmysql',
    'ox_target',
    'ox_lib',
    'qb-inventory',
}
