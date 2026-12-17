fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-minerefinery'
author 'VBRP'
description 'Mining refinery: smelting, gem cutting, jewelry and gear crafting, buyers, contracts, mining statistics'
version '1.0.0'

dependencies {
    'qb-core',
    'ox_target',
    'qb-inventory',
    'progressbar',
    'oxmysql',
    'vbrp-economy',
    'vbrp-ui',
}

shared_scripts {
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/jobs.lua',
    'server/sell.lua',
    'server/contracts.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

exports {
    'GetPrices',
    'SetPrice',
    'ListContracts',
}