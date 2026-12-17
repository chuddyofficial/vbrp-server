fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Apex Scripts'
title 'Apex Backpack'
description 'Tactical backpacks & wallet with PIN / biometric locks (ox_inventory)'
version '2.0.4'

shared_scripts {
  '@ox_lib/init.lua',
  'shared/*.lua',
  'build/locales/en.lua',
  'build/locales/pt.lua',
  'build/locales/es.lua',
  'build/locales/fr.lua',
  'build/locales/de.lua',
  'build/locales/*.lua',
}

client_scripts {
  'build/client/**.lua'
}

server_scripts {
  '@oxmysql/lib/MySQL.lua',
  'build/server/**.lua'
}

ui_page 'build/html/index.html'

files {
  'build/html/index.html',
  'build/html/css/*.css',
  'build/html/js/*.js',
}

-- Hard requirements (framework-agnostic):
--   ox_lib  - UI, callbacks, context menus
--   oxmysql - lock persistence
-- Soft requirements (NOT hard-listed so the resource boots on any setup):
--   an inventory : ox_inventory (default/verified) | qb-inventory | qs-inventory | codem-inventory
--                  | tgiann-inventory | origen_inventory
--                  -> selected by Config.Inventory (see shared/inventory.lua)
--   ox_target    : only needed when a store uses useTarget = true
dependencies {
  'ox_lib',
  'oxmysql',
}

-- ESCROWED BUILD: config, framework/inventory/notify layers, locales, docs,
-- SQL and images stay editable. build/client and build/server are protected.
escrow_ignore {
  'fxmanifest.lua',
  'README.md',
  'installation/items.md',
  '[SQL]/apex_backpack.sql',
  'shared/config.lua',
  'shared/framework.lua',
  'shared/integrations.lua',
  'shared/inventory.lua',
  'shared/logger.lua',
  'build/locales/de.lua',
  'build/locales/en.lua',
  'build/locales/es.lua',
  'build/locales/fr.lua',
  'build/locales/pt.lua',
  '[IMAGES]/apex_backpack_nomad.png',
  '[IMAGES]/apex_backpack_operator.png',
  '[IMAGES]/apex_backpack_raider.png',
  '[IMAGES]/apex_backpack_ranger.png',
  '[IMAGES]/apex_backpack_scout.png',
  '[IMAGES]/apex_fingerprint.png',
  '[IMAGES]/apex_padlock.png',
  '[IMAGES]/wallet.png',
}

-- Identifies the resource for Tebex / Keymaster escrow uploads.
-- (Must be present, otherwise the upload reports "script does not exist".)
provide 'apex_backpack'

dependency '/assetpacks'

dependency '/assetpacks'