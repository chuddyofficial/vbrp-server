-- ═══════════════════════════════════════════
--  FRAMEWORK AUTO-DETECTION
-- ═══════════════════════════════════════════
-- Populates the global `Framework` table. Every other file in this resource
-- only ever talks to Framework.* — never QBCore/ESX/Qbox directly.
--
-- bridge/qb.lua, bridge/qbox.lua and bridge/esx.lua are all loaded by
-- fxmanifest.lua on every startup, but each one checks Framework.Name
-- before registering itself, so only the detected framework's functions
-- actually attach to Framework.

Framework = {}
Framework.Name = nil

local function resolveFramework()
    if Config.Framework ~= "auto" then
        return Config.Framework
    end

    if GetResourceState("qbx_core") == "started" then
        return "qbox"
    elseif GetResourceState("qb-core") == "started" then
        return "qb"
    elseif GetResourceState("es_extended") == "started" then
        return "esx"
    end

    return nil
end

Framework.Name = resolveFramework()

if not Framework.Name then
    print("^1[cs-business-manager] Could not detect a supported framework (QBCore, Qbox, ESX). Set Config.Framework manually in config.lua.^0")
end

-- Called by each bridge/<name>.lua file with its table of implementations.
-- Only attaches if this bridge matches the detected/forced framework.
function RegisterBridge(name, funcs)
    if Framework.Name ~= name then return end
    for fnName, fn in pairs(funcs) do
        Framework[fnName] = fn
    end
    if IsDuplicityVersion() then
        print(("^2[cs-business-manager] Framework bridge loaded: %s^0"):format(name))
    end
end
