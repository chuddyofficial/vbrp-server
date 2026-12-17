--[[
    Apex Scriptz, apex_mapbuilder  ·  v3 "Forge". Apex Studio redesign

    In-game map editor built as a workstation: tool rail, contextual
    inspector, scene outliner with layers & groups, a command palette
    and a precise 3D gizmo with magnet snapping.

    Tools: Select · Area (mark a region, then drag / copy / turn every
    object inside it as one block) · Place · Array (line/grid/radial/
    path/stair) · Scatter (brush/rect/circle/poly with a weighted prop
    palette) · Light rig (point/spot, animated, attachable) · Prefabs ·
    World prop eraser · Measure.

    Maps persist as JSON files in data/ (no database) and publish as a
    complete plug-and-play resource straight into resources/[apex_maps]/,
    started at once and again after every restart, plus JSON, Lua, YMAP,
    Menyoo, CSV and RESOURCE export, with JSON / Menyoo / YMAP import.

    Works on ESX Legacy, QBCore, QBox and standalone.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author      'Apex Scriptz'
description 'In-game map editor, tool rail, array/scatter/light rigs, layers, prefabs, YMAP export, one-click publish'
version     '3.2.1'

shared_scripts {
    'config.lua',
    -- The translation engine, then one file per language. English is not a
    -- file: the strings in the code are the English, so a locale only lists
    -- what it changes and anything it misses falls back on its own.
    -- Adding a language is a new file here and nothing else.
    -- ⚠ Only list a locale that actually exists and actually translates
    -- something. A missing file here is a load error for the whole resource,
    -- and an EMPTY one is worse than not shipping it at all: the language
    -- shows up in the picker and then changes nothing.
    'locales/_engine.lua',
    'locales/pt.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
}

-- Load order matters: core → state → gizmo/tools registry → feature
-- modules (they register themselves) → nui router (wires everything).
client_scripts {
    'client/core.lua',
    'client/state.lua',
    'client/gizmo.lua',
    'client/tools.lua',
    'client/library.lua',
    'client/exporters.lua',
    'client/tool_place.lua',
    'client/tool_array.lua',
    'client/tool_scatter.lua',
    'client/tool_light.lua',
    'client/tool_region.lua',
    'client/tool_misc.lua',
    'client/ai.lua',
    'client/nui.lua',
}

-- server/fs.js runs on the Node.js runtime and MUST come first: it registers
-- the Fs* exports main.lua calls to create folders and prove writes (the one
-- filesystem path that works on every host, see server/main.lua absMkdir).
server_scripts {
    'server/fs.js',
    'server/main.lua',
    'server/ai.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/*.css',
    'html/js/*.js',
    -- Self-hosted UI faces (Geist + Geist Mono). Without these the CEF falls
    -- back to Segoe UI and Consolas, and every mono label in the product
    -- becomes wide-tracked uppercase Consolas at 11px.
    'html/fonts/*.woff2',
    'html/props.json',
    'html/atlas.json',
    -- The atlas pages are WebP (they carry alpha). The old '*.jpg' line was
    -- left over from the first pack and matched nothing.
    'html/img/atlas/*.webp',
    'html/img/logo.webp',
}

dependencies {
    '/server:5104',
}

-- ⚠ Do NOT start this together with the old elevate_mapbuilder folder: that
-- copy still does `provide 'apex_mapbuilder'` and registers the same
-- /mapbuilder command, keep exactly one of the two in server.cfg.

-- --- ESCROWED BUILD ---------------------------------------------------------
-- Open after Cfx protection: everything a server owner legitimately needs to
-- OWN. The config, every locale (so anyone can translate or add a language),
-- the prop catalogue, the docs, and the tiny Node.js filesystem bridge (it
-- holds no logic worth hiding and must load on every host, so it stays
-- plain). The BUILD ITSELF, client/ and the Lua server/, stays encrypted,
-- which is the whole point of this build.
--
-- NOTE: Locales are listed one by one, never as 'locales/*.lua'. Escrow
-- matches these patterns literally and a directory glob has silently
-- protected files before; a locale that ends up encrypted cannot be fixed by
-- the buyer.
escrow_ignore {
    'config.lua',
    'README.md',
    'html/props.json',
    'server/fs.js',
    'locales/_engine.lua',
    'locales/de.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/pt.lua',
}

dependency '/assetpacks'