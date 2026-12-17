--[[
    Apex Scripts — apex_carradio
    ⚠ THIS RESOURCE WAS RENAMED IN 2.1.2. The folder name, the events, the
    convars, the commands and the NUI URLs all changed together, so an existing
    install must have the OLD folder deleted and `ensure apex_carradio` put in
    the server config in its place. Nothing else moves; see the README.

    The in-car head unit for FiveM: navigation with a real road-graph route,
    a full music app, a REAL phone (calls with voice, texts, contacts,
    emergency numbers), VERA the voice assistant, car controls, auto park,
    trip computer, compass, weather, wallet and more — ESX Legacy / QBCore /
    QBox, standalone-capable, no database required. English, Português,
    Español, Français and Deutsch, per driver.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'apex_carradio'
author 'Apex Scripts'
description 'Apex Car Radio - in-car head unit for ESX / QBCore / QBox: navigation, music, a real phone (calls + texts), the VERA voice assistant, car controls, auto park and 20 apps, in 5 languages'
version '2.1.2'

shared_scripts {
    'config.lua',
    -- the adapters for the phone scripts a server may already run; one file,
    -- both sides, meant to be edited (see its header)
    'shared/phone_bridge.lua'
}

client_scripts {
    -- ox_lib's callbacks, used ONLY by the apex_phone adapter in
    -- shared/phone_bridge.lua (calls placed through that phone). If ox_lib is
    -- not on the server this line logs a load error and nothing else changes;
    -- remove it to silence that.
    '@ox_lib/init.lua',
    -- the notifications raised from Lua, in the driver's own language. One
    -- line per language, never a glob: a new language is a new line here.
    'client/locale.lua',
    'locales/pt.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'client/main.lua',
    'client/actions.lua',
    'client/music.lua',
    'client/autopark.lua',
    -- the phone BEFORE the assistant: she calls and texts through it
    'client/phone.lua',
    'client/assistant.lua'
}

-- ⚠ music.lua AFTER main.lua on both sides: the server half registers its
-- search handler on the RPC table main.lua creates, and the client half uses
-- ServerCallback / CPSay from there. phone.lua goes after main.lua for the
-- same reason (RPC, CPName…) and before ai.lua, which reads the inbox out.
server_scripts {
    -- the GROQ key: server-only on purpose (config.lua is shared with every
    -- client). Sets Config.AI.ApiKey; see the file.
    'server/ai_key.lua',
    'server/edge_tts.js',
    'server/stt.js',
    'server/main.lua',
    'server/phone.lua',
    'server/music.lua',
    'server/ai.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/fonts.css',
    -- ⚠ BEFORE app.js in the page, and listed here so it ships. It is a
    -- plain script rather than a JSON fetch because CEF blocks XHR between
    -- file:// siblings — see the header of locales.js. English is in
    -- locales.js; each other language is a file of its own, listed one by one.
    'html/locales.js',
    'html/locales/pt.js',
    'html/locales/es.js',
    'html/locales/fr.js',
    'html/locales/de.js',
    'html/app.js',
    'html/music.js',
    -- the games; loaded after app.js because it hangs SCREEN_RENDER.arcade
    -- and startGame/stopGame off the globals that file defines
    'html/arcade.js',
    'html/fonts/*.woff2',
    'html/img/*.png',
    'html/sfx/*.wav',
    'html/music/*.wav',
    'html/voice/*.mp3'
}

dependencies {
    -- a server build new enough for lua54 and the natives used. No framework
    -- and no library is listed on purpose: it runs on ESX Legacy, QBCore,
    -- QBox and standalone, and detects what is there at runtime.
    '/server:5104',
}

escrow_ignore {
    -- ESCROWED BUILD. Everything listed here stays readable so a buyer can
    -- configure, translate, plug their phone in and key the assistant;
    -- everything NOT listed (the Lua logic and the head unit's own NUI) is
    -- protected by Keymaster.
    'config.lua',
    'shared/phone_bridge.lua',
    'html/locales.js',
    'html/locales/pt.js',
    'html/locales/es.js',
    'html/locales/fr.js',
    'html/locales/de.js',
    'locales/pt.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'server/ai_key.lua',
    'data/.keep',
    'README.md',
}

provide 'apex_carradio'

dependency '/assetpacks'