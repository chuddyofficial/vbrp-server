fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-salvage'
author 'VBRP'
description 'Salvage: dive wreck sites, break down finds, dockside buyer (server-authoritative)'
version '1.0.0'

dependencies { 'qb-core', 'ox_target', 'qb-inventory', 'qb-menu', 'progressbar', 'vbrp-economy' }

shared_script 'config.lua'
client_script 'client/main.lua'
server_script 'server/main.lua'