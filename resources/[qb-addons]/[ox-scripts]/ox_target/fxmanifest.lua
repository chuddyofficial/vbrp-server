-- FX Information
fx_version 'cerulean'
use_experimental_fxv2_oal 'yes'
nui_callback_strict_mode 'true'
lua54 'yes'
game 'gta5'

-- Resource Information
name 'ox_target'
author 'Overextended · Apex restyle by Apex Scripts'
version '1.18.3'
repository 'https://github.com/overextended/ox_target'
description 'ox_target with the Apex restyle: eye indicator, no backdrop-filter, /oxtarget Target Studio (templates, live preview, server-synced)'

-- Manifest
ui_page 'web/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
    'client/customize.lua',
    'client/qbtarget.lua', -- VBRP: extra exports (AddBoxZone, AddTargetEntity, ...) so scripts can call exports.ox_target:AddBoxZone
}

server_scripts {
    'server/main.lua',
    'server/customize.lua',
}

files {
    'web/**',
    'locales/*.json',
    'client/api.lua',
    'client/utils.lua',
    'client/state.lua',
    'client/debug.lua',
    'client/defaults.lua',
    'client/framework/nd.lua',
    'client/framework/ox.lua',
    'client/framework/esx.lua',
    'client/framework/qbx.lua',
    'client/framework/qb.lua',
    'client/compat/qtarget.lua',
}

provide 'qtarget'

dependency 'ox_lib'

-- ───────────────────────────────────────────────────────────
-- ESCROWED BUILD
-- Readable: config.lua, every locale, the framework bridges
-- (client/framework/*.lua), the qtarget compatibility layer and the
-- modules loaded with require (api, utils, state, debug, defaults):
-- ox_lib's require reads them with LoadResourceFile, which cannot read
-- an encrypted file. Encrypted: client/main.lua, client/customize.lua,
-- server/*.lua and the NUI. Listed file by file on purpose: a glob
-- here has escrowed a file by accident before, and the buyer cannot
-- unescrow it.
-- ───────────────────────────────────────────────────────────
escrow_ignore {
    'LICENSE',
    'README.md',
    'client/api.lua',
    'client/compat/qtarget.lua',
    'client/debug.lua',
    'client/defaults.lua',
    'client/framework/esx.lua',
    'client/framework/nd.lua',
    'client/framework/ox.lua',
    'client/framework/qb.lua',
    'client/framework/qbx.lua',
    'client/qbtarget.lua',
    'client/state.lua',
    'client/utils.lua',
    'config.lua',
    'fxmanifest.lua',
    'locales/cs.json',
    'locales/da.json',
    'locales/de.json',
    'locales/en.json',
    'locales/es.json',
    'locales/et.json',
    'locales/fi.json',
    'locales/fr.json',
    'locales/hr.json',
    'locales/hu.json',
    'locales/id.json',
    'locales/it.json',
    'locales/nl.json',
    'locales/no.json',
    'locales/pl.json',
    'locales/pt-br.json',
    'locales/pt.json',
    'locales/ro.json',
    'locales/sl.json',
    'locales/sv.json',
    'locales/tr.json',
    'locales/zh-cn.json',
    'locales/zh-tw.json',
}

dependency '/assetpacks'

dependency '/assetpacks'