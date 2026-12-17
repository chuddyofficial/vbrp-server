fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'VBRP'
description 'Police body camera item: put it on, take it off, turn it on and off. The MDT only lists cameras that are worn and on.'
version '1.0.0'

dependencies { 'qb-core', 'qb-inventory', 'ox_lib' }

shared_scripts { '@ox_lib/init.lua', 'config.lua' }
server_script 'server.lua'
client_script 'client.lua'
