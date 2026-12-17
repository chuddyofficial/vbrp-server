fx_version 'cerulean'
game 'gta5'

name 'vbrp_discordaceperms'
author 'Vice Beach Roleplay'
description 'Syncs VBRP Discord roles to FiveM ACE groups (all matching roles), re-checks online players, adds /acecheck and gives staff their luxu_admin groups'
version '2.1.0'

dependencies {
    'vbrp_discordapi',
    'oxmysql',
}

server_scripts {
    'config/ranks.lua',
    'config/luxu.lua',
    'server/luxu.lua',
    'server/sync.lua',
    'server/acecheck.lua',
}

server_export 'RefreshPlayerAce'
server_export 'GetManagedGroups'
server_export 'GetGroupLabel'
