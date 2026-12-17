fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-farming'
author 'VBRP'
description 'Vineyard / winery career and food vendor career'
version '1.0.0'

dependencies {
    'qb-core',
    'ox_target',
    'qb-inventory',
    'qb-menu',
    'qb-input',
    'progressbar',
    'oxmysql',
}

shared_scripts {
    'config.lua',
    'config_vineyard.lua',
    'config_vendor.lua',
}

client_scripts {
    'client/main.lua',
    'client/vineyard.lua',
    'client/vendor.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/core.lua',
    'server/vineyard.lua',
    'server/vendor.lua',
}
