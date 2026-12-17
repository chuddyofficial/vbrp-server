fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Vice Beach Development'
description 'VBRP free bike rental: a bike guy outside every starting apartment'
version '1.0.0'

shared_scripts { 'config.lua' }
client_scripts { 'client/main.lua' }
server_scripts { 'server/main.lua' }

dependencies { 'qb-core', 'ox_target' }
-- vbrp-picker draws the rental menu; qb-menu is only the fallback if it is not running
