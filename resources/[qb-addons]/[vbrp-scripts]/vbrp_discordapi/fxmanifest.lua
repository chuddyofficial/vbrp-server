fx_version 'cerulean'
game 'gta5'

name 'vbrp_discordapi'
author 'Vice Beach Roleplay'
description 'Server-side Discord bot API bridge: guild member/role lookups, webhook relay, and Luxu Admin hook forwarding'
version '1.0.0'

server_scripts {
    'server/config.lua',
    'server/bot.lua',
    'server/webhook.lua',
    'server/luxu_hooks.lua',
}
