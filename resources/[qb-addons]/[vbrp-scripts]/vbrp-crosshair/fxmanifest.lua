fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'VBRP'
description 'Custom crosshair: /crosshair opens a live editor (style, colour, size, gap, thickness, outline, opacity); saved per player'
version '1.0.0'

shared_script 'config.lua'
client_script 'client.lua'

ui_page 'html/index.html'
files { 'html/index.html', 'html/style.css', 'html/app.js', 'html/badge.png' }