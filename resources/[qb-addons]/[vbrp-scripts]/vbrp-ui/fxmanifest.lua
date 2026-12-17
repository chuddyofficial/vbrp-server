fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vbrp-ui'
author 'Vice Beach Roleplay'
description 'VBRP shared NUI design kit (vbrp.css / vbrp.js) and always-on toast notifications'
version '1.0.0'

ui_page 'html/toast.html'

client_scripts {
    'client.lua',
}

files {
    'html/toast.html',
    'html/kit-demo.html',
    'html/vbrp.css',
    'html/vbrp.js',
    'html/img/*.png',
}

exports {
    'Toast',
}
