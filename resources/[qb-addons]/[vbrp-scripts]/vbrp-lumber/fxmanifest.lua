fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-lumber'
author 'VBRP'
description 'Lumber job: server-managed trees, axe/chainsaw, sawmill and yard buyer (server-authoritative)'
version '1.0.0'

dependencies { 'qb-core', 'ox_target', 'qb-inventory', 'qb-menu', 'progressbar', 'vbrp-economy' }

shared_scripts { 'config.lua', 'shared.lua' }
client_script 'client/main.lua'
server_script 'server/main.lua'
