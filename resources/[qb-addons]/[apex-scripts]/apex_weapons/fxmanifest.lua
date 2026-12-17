--[[
    Apex Scriptz: apex_weapons
    Apex Weapon Lab: the most complete in-game weapons.meta
    editor for FiveM.

      · 140+ CWeaponInfo properties in a categorised studio:
        damage, accuracy, recoil, fire rate, range & falloff,
        ammo, camera, HUD, audio/FX, flags, attachments
      · Real-time live preview: damage, recoil shake and more
        apply instantly through runtime natives, no restart
      · AI assistant: ask for a change in plain language
        ("make this take 4 headshots"), review the exact field
        diff it proposes, click Apply
      · Built-in testing range: dummy targets (stationary,
        patrol, armored, fleeing, combat) in arena / firing-line
        / staggered layouts, 10-50m, health presets, and a debug
        HUD with live RPM, DPS, STK, TTK, headshot % and the
        recoil pattern you are actually producing
      · Cinematic recoil designer: per-class camera kick with
        interpolation, layered blur, muzzle ring, climb curves,
        plus a recorder that captures your real per-shot aim
        deviation as a spray pattern
      · Presets with share codes, floating damage numbers,
        live XML viewer, export to exports/<weapon>.meta and
        hot-load: the lab writes meta/weapons_custom.meta INSIDE
        this resource and restarts itself to mount it. No
        companion resource, nothing else to install.
      · Addon weapons: add any weapon by name, and import its
        weapons.meta (paste it, or drop it in imports/) so every
        field opens on the real values

    Compatible with ESX Legacy, QBCore and QBox (standalone
    fallback included). 6 languages. Zero database. Plug and play.
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author      'Apex Scriptz'
description 'Apex Weapon Lab: in-game weapons.meta editor (live preview, AI assistant, testing range, recoil designer, presets, XML, self-contained hot-load, addon weapon import)'
version     '1.1.2'

-- Load order matters: utils.lua defines Utils.Log, which framework.lua
-- calls while detecting; fields.lua needs Config for defaults.
-- ⚠ locales listed ONE BY ONE on purpose (both here and in
-- escrow_ignore): directory globs have silently escrowed files.
shared_scripts {
    'shared/config.lua',
    'shared/utils.lua',
    'shared/framework.lua',
    'shared/weapons.lua',
    'shared/fields.lua',
    'shared/flags.lua',
    'locales/en.lua',
    'locales/pt.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'locales/it.lua',
}

client_scripts {
    'client/apex_lib.lua',
    'client/meta.lua',
    'client/sync.lua',
    'client/stats.lua',
    'client/targets.lua',
    'client/range.lua',
    'client/recoil.lua',
    'client/damagenumbers.lua',
    'client/main.lua',
}

server_scripts {
    'server/apex_lib.lua',
    'server/store.lua',
    'server/ai.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/css/*.css',
    'html/js/*.js',
    'meta/weapons_custom.meta',
}

-- Self-contained hot-load. The lab rewrites meta/weapons_custom.meta
-- and restarts THIS resource, which re-mounts the file for every
-- client (they re-equip automatically). PATCH, not WEAPONINFO_FILE:
-- every item in that file targets a weapon that already exists and
-- carries only the fields the tuner changed, so the game applies them
-- on top of the vanilla CWeaponInfo instead of replacing a weapon with
-- a half-empty one (no model, no slot, no anims).
-- Restarting itself needs one line in server.cfg:
--     add_ace resource.apex_weapons command.restart allow
data_file 'WEAPONINFO_FILE_PATCH' 'meta/weapons_custom.meta'

provide 'apex_weapons'

-- ===========================================================================
-- ESCROW BUILD
-- Open after Keymaster protection: the files the owner edits, the data tables
-- they tune, every language, and anything this resource WRITES at runtime.
-- A file that is written while the server runs cannot be encrypted, so those
-- paths are not optional.
--
-- Everything else is encrypted: client/, server/ and the NUI. That is the
-- build itself.
-- ===========================================================================
escrow_ignore {
    'shared/config.lua',
    'shared/utils.lua',
    'shared/framework.lua',
    'shared/weapons.lua',
    'shared/fields.lua',
    'shared/flags.lua',
    'locales/en.lua',
    'locales/pt.lua',
    'locales/es.lua',
    'locales/fr.lua',
    'locales/de.lua',
    'locales/it.lua',
    'meta/*',
    'meta/**/*',
    'data/*',
    'data/**/*',
    'exports/*',
    'exports/**/*',
    'imports/*',
    'imports/**/*',
    'README.md',
    'LICENSE',
}

dependency '/assetpacks'