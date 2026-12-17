fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-delivery'
author 'VBRP'
description 'Parcel delivery: rent a van, take a server-generated route, deliver door to door (server-authoritative)'
version '1.0.0'

dependencies { 'qb-core', 'ox_target', 'qb-inventory', 'qb-menu', 'progressbar', 'vbrp-economy' }

shared_script 'config.lua'
client_script 'client/main.lua'
server_script 'server/main.lua'
