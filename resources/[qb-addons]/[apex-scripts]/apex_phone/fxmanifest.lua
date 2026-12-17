-- Apex Phone by Apex Scripts
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Apex Scripts'
description 'Apex Phone: PearOS (iOS style) and Nova UI (Android style) smartphone with foldables, earbuds, eSIM, phone shop and admin panel (ESX / QBCore / QBox / standalone)'
version '1.0.0'

shared_scripts {
    'config.lua',
    'config_recado.lua',
    'shared/admin_schema.lua',
}

client_scripts {
    -- client/i18n.lua and the locales load BEFORE everything that prints in-game text
    'client/i18n.lua',
    'locales/en.lua',
    'locales/es.lua',
    'locales/zh-Hans.lua',
    'locales/zh-Hant.lua',
    'locales/ja.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'locales/ru.lua',
    'locales/it.lua',
    'locales/ko.lua',
    'locales/nl.lua',
    'locales/tr.lua',
    'locales/pl.lua',
    'locales/sv.lua',
    'client/framework.lua',
    'client/main.lua',
    'client/voice.lua',
    'client/calls.lua',
    'client/recado_calls.lua',
    'client/camera.lua',
    'client/sim.lua',
    'client/gps.lua',
    'client/garage.lua',
    'client/airpods.lua',
    'client/exports.lua',
    'client/overlay.lua',
    'client/shop.lua',
    'client/admin.lua',
    'client/capps.lua',
    'client/showcase.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/framework.lua',
    'server/main.lua',
    'server/music.lua',
    'server/voice.lua',
    'server/media.lua',
    'server/groups.lua',
    'server/messages.lua',
    'server/calls.lua',
    'server/photos.lua',
    'server/airdrop.lua',
    'server/mail.lua',
    'server/billing.lua',
    'server/userdata.lua',
    'server/house.lua',
    'server/appstore.lua',
    'server/findmy.lua',
    'server/social.lua',
    'server/services.lua',
    'server/marketplace.lua',
    'server/onion.lua',
    'server/eats.lua',
    'server/garage.lua',
    'server/match.lua',
    'server/recado.lua',
    'server/recado_people.lua',
    'server/recado_extras.lua',
    'server/recado_social.lua',
    'server/recado_calls.lua',
    'server/exports.lua',
    'server/ai_key.lua',
    'server/ai.lua',
    'server/sim.lua',
    'server/overlay.lua',
    'server/shop_bridge.lua',
    'server/shop.lua',
    'server/capps.lua',
    'server/admin.lua',
    'server/wipe.lua',
    'server/showcase.lua',
    'server/showcase_social.lua',
    'server/showcase_comms.lua',
    'server/showcase_life.lua',
    'server/showcase_jobs.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/*.css',
    'html/js/*.js',
    'html/js/shell/*.js',
    'html/js/apps/*.js',
    'html/img/*.png',
    'html/img/*.jpg',
    'html/img/wallpapers/*.jpg',
    'html/img/wallpapers/*.png',
    'html/fonts/*.woff2',
    'html/vendor/three/*.js',
    'html/models/*.glb',
    'stream/apex_pear18.ytyp',
    'stream/apex_airpods.ytyp',
    'stream/apex_s26_devices.ytyp',
    'stream/apex_slate_buds.ytyp',
    'stream/apex_fold_apple.ytyp',
    'stream/apex_fold_samsung.ytyp',
    'stream/apex_esim_card.ytyp',
    'inventory_images/*.png',
}

-- The .ydr models in stream/ load on their own; each .ytyp needs this request.
data_file 'DLC_ITYP_REQUEST' 'stream/apex_pear18.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_airpods.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_s26_devices.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_slate_buds.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_fold_apple.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_fold_samsung.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/apex_esim_card.ytyp'

-- No hard framework dependency: qbx_core, qb-core or es_extended are detected at start.
dependencies {
    'oxmysql',
}

-- ESCROWED BUILD
-- Readable and editable after Keymaster encryption: the configs, the admin panel schema,
-- every locale (one entry per file on purpose, a globbed locale can silently ship encrypted),
-- the Gemini key file, the framework and shop (money / inventory) bridges, the ox_inventory
-- item snippet and the docs. Everything else (the build itself) stays protected.
-- The NUI (html/js/css) is never encrypted by escrow.
escrow_ignore {
    'config.lua',
    'config_recado.lua',
    'shared/admin_schema.lua',
    'locales/en.lua',
    'locales/es.lua',
    'locales/zh-Hans.lua',
    'locales/zh-Hant.lua',
    'locales/ja.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'locales/ru.lua',
    'locales/it.lua',
    'locales/ko.lua',
    'locales/nl.lua',
    'locales/tr.lua',
    'locales/pl.lua',
    'locales/sv.lua',
    'server/ai_key.lua',
    'client/framework.lua',
    'server/framework.lua',
    'server/shop_bridge.lua',
    'inventory_items.lua',
    'README.md',
    'ITENS_OX_INVENTORY.md',
}

dependency '/assetpacks'