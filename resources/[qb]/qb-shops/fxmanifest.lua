fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'Kakarot'
description 'Allows players to purchase items from various shops around the map'
version '1.5.0'

dependency 'vbrp-placer' -- the police shop position comes from the database (/placer)

shared_scripts {
    '@vbrp-placer/shared/lookup.lua',
    '@PolyZone/client.lua',
    '@PolyZone/BoxZone.lua',
    '@PolyZone/EntityZone.lua',
    '@PolyZone/CircleZone.lua',
    '@PolyZone/ComboZone.lua',
    '@qb-core/shared/locale.lua',
    'locale/en.lua',
    'locale/*.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua',
    'client/deliveries.lua',
}

server_script 'server/main.lua'

file 'json/shops-inventory.json'
