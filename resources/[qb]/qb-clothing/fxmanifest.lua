fx_version 'cerulean'
game 'gta5'

description 'QB-Clothing'

ui_page 'html/index.html'

dependency 'vbrp-placer' -- the police clothing room position comes from the database (/placer)

shared_scripts {
	'@vbrp-placer/shared/lookup.lua',
	'@qb-core/shared/locale.lua',
	'locales/en.lua',
	'config.lua'
}

server_scripts {
	'@oxmysql/lib/MySQL.lua',
	'server/main.lua'
}

client_scripts {
	'@PolyZone/client.lua',
	'@PolyZone/BoxZone.lua',
	'@PolyZone/ComboZone.lua',
	'client/main.lua'
}

files {
	'html/index.html',
	'html/style.css',
	'html/script.js'
}

lua54 'yes'
