fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cs-business-manager'
author 'chuddyofficial'
description 'Advanced Business Management System — QBCore / Qbox / ESX'
version '1.0.0'

shared_scripts {
    'config.lua',
    'bridge/auto.lua',
    'bridge/qb.lua',
    'bridge/qbox.lua',
    'bridge/esx.lua',
    'shared/utils.lua',
}

client_scripts {
    'bridge/target.lua',
    'client/main.lua',
    'client/zones.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/database.lua',
    'server/discord.lua',
    'server/business.lua',
    'server/main.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
}

dependencies {
    -- Uncomment/adjust based on which framework you actually run:
    -- 'qb-core',
    -- 'qbx_core',
    -- 'es_extended',
    'oxmysql',
}

escrow_ignore {
    'config.lua',
}
