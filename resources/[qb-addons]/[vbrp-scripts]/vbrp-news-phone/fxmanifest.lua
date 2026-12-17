fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'VBRP'
description 'Vice Beach News phone app: registers a News app in apex_phone (live broadcasts + top stories) that reads vbrp-news'
version '1.0.0'

dependencies { 'qb-core' }

server_scripts { 'server.lua' }
client_scripts { 'client.lua' }

-- No ui_page: the phone loads html/index.html inside its own iframe (nui://vbrp-news-phone/html/index.html).
files {
    'html/index.html',
    'html/app.css',
    'html/app.js',
    'html/icon.png',
}
