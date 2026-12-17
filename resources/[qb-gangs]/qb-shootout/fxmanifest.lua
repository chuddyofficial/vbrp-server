fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Internal'
description 'Solo Ballas shootout wave minigame at Grove Street, instanced via routing bucket'
version '1.0.0'

shared_scripts {
    '@qb-core/shared/locale.lua',
    'locales/en.lua',
    'locales/*.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'server/main.lua'
}

dependencies {
    'qb-core'
}
