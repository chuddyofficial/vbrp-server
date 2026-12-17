--[[
    APEX EMERGENCY CREATOR, client/bridge.lua
    The only client file that knows what a framework or a notification system
    is. Open and editable on the escrowed build: change notifications or the
    job lookup here.
]]

EC = EC or {}

local RES = GetCurrentResourceName()
local core = nil
local fwName = nil
local fwAt = 0

local function started(res)
    local ok, s = pcall(GetResourceState, res)
    return ok and (s == 'started' or s == 'starting')
end

-- ─── Framework ──────────────────────────────────────────────
local FORCED = { esx = 'es_extended', qb = 'qb-core', qbx = 'qbx_core',
                 es_extended = 'es_extended', ['qb-core'] = 'qb-core', qbx_core = 'qbx_core' }

--- 'es_extended' | 'qbx_core' | 'qb-core' | nil (standalone)
function EC.Framework()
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
    local fw = EC.Framework()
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

--- Job name and grade of the local player. nil, 0 without a framework.
function EC.Job()
    local fw = EC.Framework()
    if fw == 'es_extended' then
        local c = getCore()
        local ok, name, grade = pcall(function()
            local pd = c and c.GetPlayerData()
            local j = pd and pd.job
            if type(j) ~= 'table' then return nil, 0 end
            local g = j.grade
            if type(g) == 'table' then g = g.level end
            return j.name, tonumber(g) or 0
        end)
        if ok and name then return name, grade end
        return nil, 0
    elseif fw == 'qbx_core' then
        local ok, name, grade = pcall(function()
            local pd = exports.qbx_core:GetPlayerData()
            local j = pd and pd.job
            if type(j) ~= 'table' then return nil, 0 end
            local g = j.grade
            if type(g) == 'table' then g = g.level end
            return j.name, tonumber(g) or 0
        end)
        if ok and name then return name, grade end
    end
    if fw == 'qb-core' or fw == 'qbx_core' then
        local c = getCore()
        local ok, name, grade = pcall(function()
            local pd = c and c.Functions.GetPlayerData()
            local j = pd and pd.job
            if type(j) ~= 'table' then return nil, 0 end
            local g = j.grade
            if type(g) == 'table' then g = g.level end
            return j.name, tonumber(g) or 0
        end)
        if ok and name then return name, grade end
    end
    return nil, 0
end

-- ─── Notifications ──────────────────────────────────────────
--- message arrives in English and is translated here. kind: success | error | inform | warning
function EC.Notify(message, kind)
    local n = Config.notify or {}
    local system = tostring(n.system or 'builtin'):lower()
    kind = kind or 'inform'
    local text = ECLocale.T(message)

    if system == 'esx' then
        local c = getCore()
        if c and c.ShowNotification then c.ShowNotification(text) return end
    elseif system == 'qb' then
        local c = getCore()
        local qbKind = kind == 'inform' and 'primary' or kind
        if c and c.Functions and c.Functions.Notify then c.Functions.Notify(text, qbKind, n.duration or 3500) return end
    elseif system == 'ox_lib' then
        if lib and lib.notify then
            lib.notify({ title = 'Emergency Creator', description = text, type = kind == 'warning' and 'warning' or kind, duration = n.duration or 3500 })
            return
        end
    elseif system == 'custom' then
        -- Put your own notification here.
        -- exports['my_notify']:Show('Emergency Creator', text, kind)
        -- return
    end

    SendNUIMessage({ action = 'toast', text = text, kind = kind, duration = n.duration or 3500 })
end

RegisterNetEvent('apex_emergencycreator:notify', function(message, kind)
    EC.Notify(message, kind)
end)
