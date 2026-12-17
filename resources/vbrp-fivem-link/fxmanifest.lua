fx_version 'cerulean'
game 'gta5'

name 'vbrp-fivem-link'
description 'Vice Beach Roleplay - links a QBCore character to a Discord account through Account Manager and the Link Portal'
author 'Vice Beach Roleplay'
version '2.0.0'

-- config.lua is SERVER ONLY on purpose (never a shared_script).
server_scripts {
    'config.lua',
    'server/main.lua',
}

client_script 'client/main.lua'

dependencies {
    'qb-core',
}
