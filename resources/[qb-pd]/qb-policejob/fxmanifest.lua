fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'Kakarot'
description 'Provides police tools, evidence, job and more functionality for players to use as a cop'
version '1.3.5'

dependency 'vbrp-placer' -- the positions below come from the database (/placer)

shared_scripts {
	'@vbrp-placer/shared/lookup.lua',
	'config.lua',
	'@qb-core/shared/locale.lua',
	'locales/en.lua',
	'locales/*.lua'
}

client_scripts {
	'@PolyZone/client.lua',
	'@PolyZone/BoxZone.lua',
	'@PolyZone/ComboZone.lua',
	'client/main.lua',
	'client/camera.lua',
	'client/interactions.lua',
	'client/job.lua',
	'client/facilities.lua',
	'client/forensics.lua',
	'client/scanner.lua',
	'client/tools.lua',
	'client/citation.lua',
	'client/pursuit.lua',
	'client/radiochatter.lua',
	'client/forcelog.lua',
	'client/swat.lua',
	'client/promotion.lua',
	'client/briefing.lua',
	'client/heli.lua',
	'client/anpr.lua',
	'client/evidence.lua',
	'client/objects.lua',
	'client/tracker.lua'
}

server_scripts {
	'@oxmysql/lib/MySQL.lua',
	'server/main.lua',
	'server/dutykit.lua',
	'server/gsr.lua',
	'server/facilities.lua',
	'server/badge.lua',
	'server/forensics.lua',
	'server/tools.lua',
	'server/citation.lua',
	'server/radiochatter.lua',
	'server/forcelog.lua',
	'server/swat.lua',
	'server/promotion.lua',
	'server/briefing.lua',
	'server/commands.lua',
	'server/interactions.lua',
	'server/evidence.lua',
	'server/objects.lua',
	'server/vehicle.lua',
}

ui_page 'html/index.html'

files {
	'html/index.html',
	'html/vue.min.js',
	'html/script.js',
	'html/tablet-frame.png',
	'html/fingerprint.png',
	'html/main.css',
	'html/vcr-ocd.ttf'
}
