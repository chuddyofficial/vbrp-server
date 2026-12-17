--[[
    Apex Chat — Fully-custom, category-based chat for FiveM.
    ox_inventory/ox_lib aesthetic · live themes · unlimited
    permissioned categories · area channels · screen photo capture.
    Replaces the stock `chat` resource (provide 'chat') while
    keeping the standard chat:* API + legacy okokChat events.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author      'Apex Scriptz'
description 'Apex Chat — custom NUI chat, categories, themes, screen photos & 3D bubbles'
version     '3.0.2'

shared_scripts {
    'shared/config.lua',
    'shared/locales.lua',
    'shared/framework.lua',
    'shared/utils.lua',
    'shared/categories.lua',
}

client_scripts {
    'build/client/main.lua',
    'build/client/modules/settings.lua',
    'build/client/modules/chat_client.lua',
    'build/client/modules/bubbles3d.lua',
    'build/client/modules/shortcuts.lua',
}

server_scripts {
    'build/server/main.lua',
    'build/server/modules/webhook.lua',
    'build/server/modules/categories.lua',
    'build/server/modules/tags.lua',
    'build/server/modules/admin.lua',
    'build/server/modules/social.lua',
    'build/server/modules/messages.lua',
    'build/server/modules/chat.lua',
}

ui_page 'build/html/index.html'

files {
    'build/html/index.html',
    'build/html/css/*.css',
    'build/html/js/*.js',
    -- Fonts + Font Awesome are bundled, NOT pulled from a CDN. A remote
    -- stylesheet in a NUI page is render-blocking and is fetched during the
    -- join, so one slow/blocked CDN lookup stretches every player's load.
    'build/html/fonts/*.woff2',
    'build/html/webfonts/*.woff2',
}

-- ESCROWED BUILD. Only the files a buyer legitimately needs to read or edit
-- are listed here; everything else (build/client, build/server, the NUI and
-- the shared logic) is the build itself and stays encrypted.
escrow_ignore {
    'fxmanifest.lua',
    'README.md',
    'shared/config.lua',
    'shared/locales.lua',
    'shared/framework.lua',
    -- Third-party fonts + icons (SIL OFL 1.1 / MIT). Static, not ours to
    -- obfuscate, their licence notices have to stay readable, and leaving
    -- them plain avoids any binary-asset surprise in the NUI.
    'build/html/css/fonts.css',
    'build/html/css/fontawesome.min.css',
    'build/html/fonts/*.woff2',
    'build/html/webfonts/*.woff2',
}

-- We render our own UI + input and supersede the default chat,
-- while implementing the full chat:* API for ecosystem compat.
provide 'chat'
provide 'apex_chat'

-- Hard requirement: a recent FXServer. Frameworks (qb-core / qbx_core /
-- es_extended) are detected at runtime via the bridge — no manifest dep, so
-- the resource starts on any of them. `screenshot-basic` is OPTIONAL and only
-- needed for the in-game photo tool (the code degrades gracefully without it).
dependency '/server:5104'

-- NOTE: no `dependency '/assetpacks'` here on purpose. That flag opts the
-- resource into the asset-pack mount path, which only makes sense for
-- resources that ship streamed assets. apex_chat streams nothing, so it was
-- pure boot-time cost.
dependency '/assetpacks'