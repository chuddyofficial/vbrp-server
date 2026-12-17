--[[
    Vice Beach Roleplay - apex_fpsboost overrides
    -----------------------------------------------------------------
    WHY THIS FILE EXISTS: apex_fpsboost ships shared/config.lua ENCRYPTED (the manifest has no escrow_ignore),
    so the config cannot be edited in place even though the README describes it as editable. This plain file is
    loaded by fxmanifest.lua right AFTER the encrypted shared/config.lua and BEFORE shared/utils.lua and the
    client/server scripts, so everything below overrides the pack's own defaults.

    Only keys documented in the pack README (and the setting names its NUI uses) are touched. Unknown keys are
    harmless. If the author later ships an editable config.lua, move these values there and delete this file
    (and its line in fxmanifest.lua; the original manifest is in _BACKUP_originals\apex\apex_fpsboost).
]]

Config = Config or {}

-- Language: English (the pack default is Portuguese).
Config.Locale = 'en'

-- Notification bridge: apex_notify (also the pack default; falls back to qb-core notify / native help text).
Config.NotifyResource = 'apex_notify'

-- Per-player persistence in oxmysql (table apex_fpsboost_settings, created by the pack on start).
Config.SaveToDB = true

-- Admin groups (qb-core permission levels). ACE 'apex_fpsboost.admin' is granted by the server.cfg lines.
Config.AdminGroups = { 'god', 'admin' }

-- Panel theme: VBRP pink accent on the VBRP dark canvas.
Config.UIColors = type(Config.UIColors) == 'table' and Config.UIColors or {}
Config.UIColors['brand']     = '#ff4f9e'
Config.UIColors['bg']        = '#0c0e14'
Config.UIColors['bg-card']   = '#161a24'
Config.UIColors['border']    = '#2a3042'
Config.UIColors['text']      = '#eef1f8'
Config.UIColors['notify-bg'] = '#161a24'

-- "Balanced" defaults for players that have no saved profile yet. Merged key by key (the pack's table is kept,
-- so any key not listed here keeps the pack's value). Visually conservative: only the heavy, easily-missed
-- effects are off (motion blur, depth of field, long shadows); shadow distance is moderate.
-- Densities match qb-smallresources Config.Density (0.8), so the per-frame multipliers of this pack do not
-- fight the server's own density setting.
local balanced = {
    profileName      = 'Balanced',
    shadows          = true,
    reflections      = true,
    particles        = true,
    grass            = true,
    postFX           = true,
    ambientOcclusion = true,
    motionBlur       = false,
    depthOfField     = false,
    tessellation     = true,
    longShadows      = false,
    lodMultiplier    = 1.0,
    shadowDistance   = 1000,
    renderDistance   = 1500,
    distanceScaling  = 1.0,
    pedDensity       = 0.8,
    vehicleDensity   = 0.8,
    ambientPeds      = true,
    ambientVehicles  = true,
    parkedVehicles   = true,
    rain             = true,
    wind             = true,
    volumetricFog    = true,
    distantLights    = true,
}

if type(Config.Defaults) ~= 'table' then Config.Defaults = {} end
for k, v in pairs(balanced) do
    Config.Defaults[k] = v
end