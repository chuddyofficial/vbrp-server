fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp_lspd_apply'
author 'VBRP'
description 'Civilian-facing LSPD job application ped/form'
version '1.0.0'

dependency 'qb-core'
dependency 'oxmysql'

shared_scripts {
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js'
}
