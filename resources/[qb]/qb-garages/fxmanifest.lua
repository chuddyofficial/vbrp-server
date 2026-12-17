fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'Kakarot'
description 'Allows players to store their vehicles in garages and withdraw job vehicles'
version '2.0.0'

dependency 'vbrp-placer' -- the old police garages read their positions from the database (/placer)

shared_scripts {
    '@vbrp-placer/shared/lookup.lua',
    'config.lua',
    '@qb-core/shared/locale.lua',
    'locales/en.lua',
    'locales/*.lua'
}

client_scripts {
    '@PolyZone/client.lua',
    '@PolyZone/CircleZone.lua',
    '@PolyZone/ComboZone.lua',
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

ui_page 'html/index.html'
files {
	'html/index.html',
	'html/style.css',
	'html/index.js',
	'html/badge.png',
	'html/wordmark.png',
	'html/brand.js',
	'html/logos/*.svg',
	'html/logos/*.png',
    'html/files/*.png',
    'html/files/*.webp',
    'html/files/*.jpg',
	'html/fonts/*.ttf'
}
