--[[
    Apex Scriptz, apex_heistcreator  ·  v1 "Blueprint"

    In-game heist creator: design robberies of any kind (banks, stores,
    ATMs, jewellers, houses, armoured trucks, vaults, warehouses, casinos,
    labs, pawn shops, yachts, trains, or anything custom) as a chain of
    stages placed directly in the world, each with its own minigame,
    required item, animation, loot, alarm chance and police alert.

    Built-in: 31 stage types, 16 Apex-styled minigames, crew system,
    cooldowns, server heat, escape phase, guards, CCTV cameras, doors, loot
    props, world props, carry-and-deliver, getaway vehicles, rewards with
    bonuses, an admin console, JSON import/export, 28 ready-made heists and
    10 languages.

    Police alerts reach whichever dispatch the server already owns: nine
    systems are wired in by name (ps-dispatch, cd_dispatch, qs-dispatch,
    core_dispatch, rcore_dispatch, tk_dispatch, origen_police, Pluto
    Department Creator, and the built-in alert), and any other one is five
    lines in config.lua with no code change. /heistdispatch shows what is
    running, what is active, and what is not wired up yet.

    The AI tab designs a complete heist from a sentence, or from nothing at
    all: it reads the surroundings (ATMs, tills, safes, vault doors, doors)
    and proposes a heist that fits the place you are standing in. Every
    proposal is validated against the schema and the catalogs before it
    reaches the editor, and nothing is saved until you press SAVE.

    Works on ESX Legacy, QBCore, QBox and standalone.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author      'Apex Scriptz'
description 'In-game heist creator: stages, minigames, crews, police, rewards, templates and an AI designer'
version     '1.0.3'

shared_scripts {
    'config.lua',
    -- Everything about police alerts: which dispatch the server uses, and
    -- one editable entry per dispatch system. server/dispatch.lua only
    -- reads this file, so a new dispatch never means touching the script.
    'config_dispatch.lua',
    -- The translation engine, then one file per language. English is not a
    -- file: the strings in the code are the English, so a locale only lists
    -- what it changes and anything it misses falls back on its own.
    -- Adding a language is a new file here and nothing else.
    'locales/_engine.lua',
    'locales/pt.lua',
    'locales/pt-br.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'locales/it.lua',
    'locales/ro.lua',
    'locales/pl.lua',
    'locales/tr.lua',
    'shared/utils.lua',
    'shared/schema.lua',
    'shared/catalog.lua',
}

-- Load order matters: core helpers -> minigames -> player runtime -> creator
-- -> AI plumbing -> nui router (wires everything).
client_scripts {
    'client/core.lua',
    'client/minigames.lua',
    'client/runtime.lua',
    'client/creator.lua',
    'client/ai.lua',
    'client/nui.lua',
}

server_scripts {
    'server/store.lua',
    'server/access.lua',
    'server/framework.lua',
    'server/dispatch.lua',
    'server/runtime.lua',
    'server/main.lua',
    'server/ai.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/*.css',
    'html/js/*.js',
    -- Self-hosted UI faces (Geist + Geist Mono + Space Grotesk). Without
    -- these the CEF falls back to Segoe UI and Consolas and every mono
    -- label in the product becomes wide-tracked uppercase Consolas.
    'html/fonts/*.woff2',
    'html/img/logo.webp',
}

dependencies {
    '/server:5104',
}

-- ─── ESCROWED BUILD ──────────────────────────────────────────
-- Config, dispatch config, locales, the heist catalog (templates, door
-- and prop lists), the framework/inventory bridge, the install folder
-- and the runtime folders stay editable. Everything else is protected.
escrow_ignore {
    'fxmanifest.lua',
    'README.md',
    'config.lua',
    'config_dispatch.lua',
    'shared/catalog.lua',
    'server/framework.lua',
    'locales/pt.lua',
    'locales/pt-br.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'locales/it.lua',
    'locales/ro.lua',
    'locales/pl.lua',
    'locales/tr.lua',
    'data/.keep',
    'exports/.keep',
    'html/img/logo.webp',
    'install/esx_items.sql',
    'install/images/advancedlockpick.png',
    'install/images/ammo.png',
    'install/images/boltcutter.png',
    'install/images/c4.png',
    'install/images/diamond.png',
    'install/images/drill.png',
    'install/images/electronickit.png',
    'install/images/goldbar.png',
    'install/images/goldchain.png',
    'install/images/hackerdevice.png',
    'install/images/heist_bag.png',
    'install/images/jewels.png',
    'install/images/laptop.png',
    'install/images/markedbills.png',
    'install/images/medkit.png',
    'install/images/painting.png',
    'install/images/rolex.png',
    'install/images/rope.png',
    'install/images/security_card_01.png',
    'install/images/security_card_02.png',
    'install/images/thermite.png',
    'install/images/trojan_usb.png',
    'install/ITEMS.md',
    'install/ox_inventory_items.lua',
    'install/README_INSTALL.md',
}

dependency '/assetpacks'

dependency '/assetpacks'