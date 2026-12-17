--[[
    Apex Scriptz — apex_notify
    Advanced notification system
]]

fx_version 'cerulean'
game 'gta5'

author      'Apex Scriptz'
description 'Advanced notification system with customisable types'
version     '1.0.0'

lua54 'yes'

shared_scripts {
    'shared/config.lua',
    'build/locales/en.lua',   -- English must load first (fallback)
    'build/locales/*.lua',    -- Other locales (duplicates are safe)
    'shared/*.lua'
}

client_scripts {
    'build/client/*.lua'
}

server_scripts {
    'build/server/*.lua'
}

-- Optional frameworks: ESX, QBCore or QBox (auto-detected).
-- Requires oxmysql for database persistence.
dependencies {
    '/server:5104',
    'oxmysql'
}

ui_page 'build/html/index.html'

files {
    'build/html/index.html',
    'build/html/css/*.css',
    'build/html/js/*.js',
    'build/html/img/*',
    'build/html/sounds/*.wav'
}

escrow_ignore {
    'shared/config.lua',
    'shared/utils.lua',
    'build/locales/*.lua',
    'build/html/**/*'
}

dependency '/assetpacks'