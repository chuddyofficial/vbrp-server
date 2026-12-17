--[[
    APEX SPY, client/bridge.lua
    The only client file that knows what a framework or a notification
    system is. Open and editable on the escrowed build.
]]

SPY = SPY or {}

local RES = GetCurrentResourceName()
local core = nil
local fwName = nil
local fwAt = 0

local function started(res)
    local ok, s = pcall(GetResourceState, res)
    return ok and (s == 'started' or s == 'starting')
end

local FORCED = { esx = 'es_extended', qb = 'qb-core', qbx = 'qbx_core',
                 es_extended = 'es_extended', ['qb-core'] = 'qb-core', qbx_core = 'qbx_core' }

function SPY.Framework()
    local forced = type(Config.framework) == 'string' and Config.framework:lower() or 'auto'
    if forced == 'standalone' or forced == 'none' then return nil end
    if FORCED[forced] then return FORCED[forced] end
    local now = GetGameTimer()
    if fwName ~= nil and (now - fwAt) < 30000 then return fwName or nil end
    local found = nil
    for _, r in ipairs({ 'es_extended', 'qbx_core', 'qb-core' }) do
        if started(r) then found = r break end
    end
    fwName, fwAt = found or false, now
    return found
end

local function getCore()
    local fw = SPY.Framework()
    if not fw then return nil end
    if core then return core end
    if fw == 'es_extended' then
        local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok and type(obj) == 'table' then core = obj end
    elseif fw == 'qb-core' or (fw == 'qbx_core' and started('qb-core')) then
        local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if ok and type(obj) == 'table' then core = obj end
    end
    return core
end

-- ─── Notifications ──────────────────────────────────────────
--- message arrives already translated. kind: success | error | inform | warning
function SPY.Notify(message, kind)
    local n = Config.notify or {}
    local system = tostring(n.system or 'ox_lib'):lower()
    kind = kind or 'inform'
    if kind == 'warning' then kind = 'warning' end

    if system == 'esx' then
        local c = getCore()
        if c and c.ShowNotification then c.ShowNotification(message) return end
    elseif system == 'qb' then
        local c = getCore()
        local qbKind = kind == 'inform' and 'primary' or kind
        if c and c.Functions and c.Functions.Notify then c.Functions.Notify(message, qbKind, n.duration or 4000) return end
    elseif system == 'custom' then
        -- Put your own notification here.
        -- exports['my_notify']:Show('SPY OS', message, kind)
        -- return
    end

    if lib and lib.notify then
        lib.notify({
            title = 'SPY OS',
            description = message,
            type = kind,
            position = n.position or 'top-right',
            duration = n.duration or 4000,
        })
    else
        print(('[%s] %s'):format(RES, message))
    end
end

-- ─── Interaction prompt / progress ──────────────────────────
function SPY.ShowPrompt(text)
    if lib and lib.showTextUI then lib.showTextUI(text, { position = 'right-center' }) end
end

function SPY.HidePrompt()
    if lib and lib.hideTextUI then lib.hideTextUI() end
end

--- The standing, hands-working animation for a progress bar, from Config.anims.
function SPY.Anim(name)
    local a = (Config.anims or {})[name]
    if type(a) == 'table' and a.dict and a.clip then
        return { dict = a.dict, clip = a.clip, flag = a.flag or 49 }
    end
    return { dict = 'amb@prop_human_parking_meter@male@base', clip = 'base', flag = 49 }
end

--- Blocking progress bar. Returns true when it completed.
function SPY.Progress(label, seconds, anim)
    if lib and lib.progressCircle then
        return lib.progressCircle({
            duration = math.floor(seconds * 1000),
            label = label,
            -- ox_lib accepts 'middle' or 'bottom'
            position = (Config.progress and Config.progress.position) or 'middle',
            useWhileDead = false,
            canCancel = true,
            disable = { move = true, car = true, combat = true },
            anim = anim,
        })
    end
    Wait(math.floor(seconds * 1000))
    return true
end

RegisterNetEvent('apex_spy:notify', function(msg, kind)
    SPY.Notify(L(msg), kind)
end)
