fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'Kakarot'
description 'Server-authoritative tow and recovery job'
version '2.0.0'

dependencies {
    'qb-core',
    'ox_target',
    'qb-menu',
    'progressbar',
}

shared_scripts {
    '@qb-core/shared/locale.lua',
    'config.lua',
    'locales/en.lua',
    'locales/*.lua'
}

client_script 'client/main.lua'

server_script 'server/main.lua'
