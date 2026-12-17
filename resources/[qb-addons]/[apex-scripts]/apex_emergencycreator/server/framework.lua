--[[
    APEX EMERGENCY CREATOR, server/framework.lua
    The only server file that knows what a framework is. Everything else
    asks FW and gets a sensible answer with no framework at all (standalone).
    Every call into another resource is wrapped in pcall: a bridge that throws
    must never take the resource with it.

    Cross-resource function references arrive as callable TABLES, never as
    type 'function', so nothing here tests type(x) == 'function' on them.
]]

FW = FW or {}
ECS = ECS or {}

-- ─── Console helpers (shared by every server file) ──────────
local function fmtSafe(fmt, ...)
    if select('#', ...) == 0 then return tostring(fmt) end
    local ok, s = pcall(string.format, tostring(fmt), ...)
    return ok and s or tostring(fmt)
end
function ECS.Info(fmt, ...)  print('^5[apex_emergencycreator]^7 ' .. fmtSafe(fmt, ...)) end
function ECS.Warn(fmt, ...)  print('^3[apex_emergencycreator]^7 ' .. fmtSafe(fmt, ...)) end
function ECS.Fail(fmt, ...)  print('^1[apex_emergencycreator]^7 ' .. fmtSafe(fmt, ...)) end
function ECS.Debug(fmt, ...) if Config and Config.debug then print('^8[apex_emergencycreator]^7 ' .. fmtSafe(fmt, ...)) end end

local detectCache, detectAt = nil, 0
local cores = {}

local function started(res)
    local ok, s = pcall(GetResourceState, res)
    return ok and (s == 'started' or s == 'starting')
end

local function toInt(v)
    v = tonumber(v)
    if not v then return 0 end
    return math.floor(v + 0.5)
end

-- ─── Detection ──────────────────────────────────────────────
local FORCED = { esx = 'es_extended', qb = 'qb-core', qbx = 'qbx_core',
                 es_extended = 'es_extended', ['qb-core'] = 'qb-core', qbx_core = 'qbx_core' }

--- 'es_extended' | 'qbx_core' | 'qb-core' | nil. Config.framework wins;
--- 'auto' probes in that order and caches the answer 30 s.
function FW.Detect()
    local forced = Config and Config.framework
    if type(forced) == 'string' then
        local f = forced:lower()
        if f == 'standalone' or f == 'none' then return nil end
        if FORCED[f] then return FORCED[f] end
    end
    local now = os.time()
    if detectCache ~= nil and (now - detectAt) < 30 then
        if detectCache == false then return nil end
        return detectCache
    end
    local found = nil
    for _, r in ipairs({ 'es_extended', 'qbx_core', 'qb-core' }) do
        if started(r) then found = r break end
    end
    detectCache, detectAt = found or false, now
    return found
end

function FW.Core()
    local fw = FW.Detect()
    if not fw then return nil end
    if cores[fw] ~= nil then return cores[fw] or nil end
    local core = nil
    if fw == 'es_extended' then
        local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok and type(obj) == 'table' then core = obj end
    elseif fw == 'qb-core' or (fw == 'qbx_core' and started('qb-core')) then
        local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if ok and type(obj) == 'table' then core = obj end
    end
    cores[fw] = core or false
    return core
end

-- ─── Players ────────────────────────────────────────────────
function FW.GetPlayer(src)
    src = tonumber(src)
    if not src or src <= 0 then return nil end
    local fw = FW.Detect()
    if fw == 'es_extended' then
        local core = FW.Core()
        if not core then return nil end
        local ok, xp = pcall(function() return core.GetPlayerFromId(src) end)
        if ok and xp then return xp end
    elseif fw == 'qbx_core' then
        local ok, p = pcall(function() return exports.qbx_core:GetPlayer(src) end)
        if ok and p then return p end
        local core = FW.Core()
        if core then
            local ok2, p2 = pcall(function() return core.Functions.GetPlayer(src) end)
            if ok2 and p2 then return p2 end
        end
    elseif fw == 'qb-core' then
        local core = FW.Core()
        if not core then return nil end
        local ok, p = pcall(function() return core.Functions.GetPlayer(src) end)
        if ok and p then return p end
    end
    return nil
end

--- Job name and grade (numbers). nil, 0 without a framework.
function FW.Job(src)
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return nil, 0 end
    if fw == 'es_extended' then
        local ok, name, grade = pcall(function()
            local j = p.job or (p.getJob and p.getJob())
            if type(j) ~= 'table' then return nil, 0 end
            return j.name, toInt(j.grade)
        end)
        if ok and name then return name, grade or 0 end
        return nil, 0
    end
    local ok, name, grade = pcall(function()
        local j = p.PlayerData and p.PlayerData.job
        if type(j) ~= 'table' then return nil, 0 end
        local g = j.grade
        if type(g) == 'table' then g = g.level end
        return j.name, toInt(g)
    end)
    if ok and name then return name, grade or 0 end
    return nil, 0
end

--- ESX group string, QB/QBox highest known permission, nil without a framework.
function FW.Group(src)
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return nil end
    if fw == 'es_extended' then
        local ok, g = pcall(function()
            if p.getGroup then return p.getGroup() end
            return p.group
        end)
        if ok and type(g) == 'string' then return g end
        return nil
    end
    for _, g in ipairs({ 'god', 'admin', 'mod' }) do
        if FW.HasPermission(src, g) then return g end
    end
    return nil
end

--- QB / QBox permission check; ESX compares the group; else the ace.
function FW.HasPermission(src, group)
    group = tostring(group or ''):lower()
    if group == '' then return false end
    local fw = FW.Detect()
    if fw == 'qbx_core' then
        local ok, res = pcall(function() return exports.qbx_core:HasPermission(src, group) end)
        if ok and res == true then return true end
    elseif fw == 'qb-core' then
        local core = FW.Core()
        if core then
            local ok, res = pcall(function() return core.Functions.HasPermission(src, group) end)
            if ok and res == true then return true end
        end
    elseif fw == 'es_extended' then
        local g = FW.Group(src)
        if g and tostring(g):lower() == group then return true end
    end
    local ok, res = pcall(IsPlayerAceAllowed, src, 'group.' .. group)
    return ok and res == true
end

-- ─── Notifications ──────────────────────────────────────────
--- English message; the client translates it.
function ECS.Notify(src, msg, kind)
    if not src or src == 0 then print(('[apex_emergencycreator] %s'):format(tostring(msg))) return end
    TriggerClientEvent('apex_emergencycreator:notify', src, tostring(msg or ''), kind or 'inform')
end
FW.Notify = ECS.Notify
