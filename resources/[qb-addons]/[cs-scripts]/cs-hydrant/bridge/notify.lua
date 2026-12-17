-- ═══════════════════════════════════════════
--  NOTIFY BRIDGE (client-only)
-- ═══════════════════════════════════════════
if IsDuplicityVersion() then return end

Notify = {}

local function resolveNotify()
    if Config.Notify == "ox" or (Config.Notify == "auto" and GetResourceState("ox_lib") == "started" and lib) then
        return "ox"
    end
    return "qb"
end

Notify.System = resolveNotify()

function Notify.Send(message, notifyType)
    notifyType = notifyType or "primary"

    if Notify.System == "ox" then
        local oxType = notifyType
        if notifyType == "primary" then oxType = "inform" end
        lib.notify({ description = message, type = oxType })
    else
        local QBCore = exports['qb-core']:GetCoreObject()
        QBCore.Functions.Notify(message, notifyType)
    end
end
