fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Internal'
description 'Realistic hit-location reactions for NPCs (event driven: headshot kill, limb scaling, limp, shaky aim, big-calibre stagger). Damage multipliers live in realistic-weapons, player wounds in qb-ambulancejob.'
version '1.1.0'

shared_scripts {
    'config.lua'
}

client_scripts {
    'client/main.lua'
}
