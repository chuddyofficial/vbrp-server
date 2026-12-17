fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'VBRP'
description 'Standalone VBRP HUD: health, armor, food, water, stress, speedometer, fuel, seatbelt, voice. Replaces apex_hud (no dependencies on any apex resource).'
version '1.0.0'

shared_script 'config.lua'
client_script 'client.lua'

ui_page 'html/index.html'
files { 'html/index.html', 'html/style.css', 'html/app.js' }
