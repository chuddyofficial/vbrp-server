fx_version 'cerulean'
game 'gta5'
lua54 'yes'
author 'VBRP'
description 'Vice Beach News: news camera, microphones, live broadcasts with a news bar, a media team menu and a phone app feed'
version '1.0.0'

dependencies { 'qb-core', 'oxmysql', 'ox_lib' }

shared_scripts {
    '@ox_lib/init.lua',
    'shared/config.lua',          -- owner: news-core agent
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',            -- owner: news-core agent (broadcast state, exports, cameras sync)
    'server/menu.lua',            -- owner: news-menu agent (media team menu callbacks, archive, breaking news)
}

client_scripts {
    'client/camera.lua',          -- owner: news-core agent (news camera, microphone, props, animations, broadcaster overlay)
    'client/viewer.lua',          -- owner: news-core agent (watching a live broadcast, news bar for viewers)
    'client/menu.lua',            -- owner: news-menu agent (opens/drives the media team menu NUI)
}

ui_page 'html/index.html'
files {
    'html/index.html',            -- owner: news-core agent: ONE page that loads both overlays below
    'html/camera/*',              -- owner: news-core agent (broadcaster overlay + news bar)
    'html/menu/*',                -- owner: news-menu agent (media team menu)
    'html/badge.png',
}