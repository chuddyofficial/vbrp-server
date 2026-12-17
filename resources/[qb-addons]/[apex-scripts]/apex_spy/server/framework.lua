--[[
    APEX SPY, server/framework.lua
    The only server file that knows what a framework or an inventory is.
    Everything else asks FW and gets a sensible answer with no framework at
    all (standalone). Every call into another resource is wrapped in pcall:
    a bridge that throws must never take the resource with it.

    Cross-resource function references arrive as callable TABLES, never as
    type 'function', so nothing here tests type(x) == 'function' on them.
]]

FW = FW or {}
SPY = SPY or {}

-- ─── Console helpers (shared by every server file) ──────────
local function fmtSafe(fmt, ...)
    if select('#', ...) == 0 then return tostring(fmt) end
    local ok, s = pcall(string.format, tostring(fmt), ...)
    return ok and s or tostring(fmt)
end
function SPY.Info(fmt, ...)  print('^5[apex_spy]^7 ' .. fmtSafe(fmt, ...)) end
function SPY.Warn(fmt, ...)  print('^3[apex_spy]^7 ' .. fmtSafe(fmt, ...)) end
function SPY.Fail(fmt, ...)  print('^1[apex_spy]^7 ' .. fmtSafe(fmt, ...)) end
function SPY.Debug(fmt, ...) if Config and Config.debug then print('^8[apex_spy]^7 ' .. fmtSafe(fmt, ...)) end end

local detectCache, detectAt = nil, 0
local cores = {}

local function started(res)
    local ok, s = pcall(GetResourceState, res)
    return ok and (s == 'started' or s == 'starting')
end
FW.Started = started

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

--- The character's name (first + last) with the account name as a fallback.
function FW.CharacterName(src)
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if p then
        if fw == 'es_extended' then
            local ok, n = pcall(function() return (p.getName and p.getName()) or p.name end)
            if ok and type(n) == 'string' and n ~= '' then return n end
        else
            local ok, n = pcall(function()
                local ci = p.PlayerData and p.PlayerData.charinfo
                if type(ci) ~= 'table' then return nil end
                local full = (tostring(ci.firstname or '') .. ' ' .. tostring(ci.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
                return full ~= '' and full or nil
            end)
            if ok and n then return n end
        end
    end
    local ok, n = pcall(GetPlayerName, src)
    if ok and type(n) == 'string' and n ~= '' then return n end
    return 'Player ' .. tostring(src)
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

--- The identity a network is keyed on. license: preferred, then the
--- framework's own id, then any identifier at all.
function FW.License(src)
    local ok, lic = pcall(GetPlayerIdentifierByType, src, 'license')
    if ok and type(lic) == 'string' and lic ~= '' then return (lic:gsub('^license2?:', '')) end
    ok, lic = pcall(GetPlayerIdentifierByType, src, 'license2')
    if ok and type(lic) == 'string' and lic ~= '' then return (lic:gsub('^license2?:', '')) end
    local n = tonumber(GetNumPlayerIdentifiers(src)) or 0
    for i = 0, n - 1 do
        local id = GetPlayerIdentifier(src, i)
        if id and not id:find('^ip:') then return id end
    end
    return 'src:' .. tostring(src)
end

-- ─── Inventory ──────────────────────────────────────────────
local function usingOx()
    local inv = tostring((Config and Config.inventory) or 'auto'):lower()
    if inv == 'ox' or inv == 'ox_inventory' then return true end
    if inv ~= 'auto' then return false end
    return started('ox_inventory')
end
FW.UsingOx = usingOx

function FW.CountItem(src, name)
    if usingOx() then
        local ok, n = pcall(function() return exports.ox_inventory:Search(src, 'count', name) end)
        return (ok and tonumber(n)) or 0
    end
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return 0 end
    if fw == 'es_extended' then
        local ok, item = pcall(function() return p.getInventoryItem(name) end)
        return (ok and item and tonumber(item.count)) or 0
    end
    local ok, item = pcall(function() return p.Functions.GetItemByName(name) end)
    return (ok and item and tonumber(item.amount)) or 0
end

function FW.RemoveItem(src, name, count)
    count = count or 1
    if usingOx() then
        local ok, r = pcall(function() return exports.ox_inventory:RemoveItem(src, name, count) end)
        return (ok and r) and true or false
    end
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return false end
    if fw == 'es_extended' then
        if FW.CountItem(src, name) < count then return false end
        local ok = pcall(function() p.removeInventoryItem(name, count) end)
        return ok
    end
    local ok, r = pcall(function() return p.Functions.RemoveItem(name, count) end)
    return (ok and r) and true or false
end

function FW.AddItem(src, name, count)
    count = count or 1
    if usingOx() then
        local ok, can = pcall(function() return exports.ox_inventory:CanCarryItem(src, name, count) end)
        if ok and can == false then return false end
        local ok2, r = pcall(function() return exports.ox_inventory:AddItem(src, name, count) end)
        return (ok2 and r) and true or false
    end
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return false end
    if fw == 'es_extended' then
        local okC, can = pcall(function() return p.canCarryItem(name, count) end)
        if okC and can == false then return false end
        local ok = pcall(function() p.addInventoryItem(name, count) end)
        return ok
    end
    local ok, r = pcall(function() return p.Functions.AddItem(name, count) end)
    return (ok and r) and true or false
end

--- Registers a usable item on frameworks that need it. ox_inventory calls
--- the client exports from data/items.lua on its own, so nothing to do there.
function FW.RegisterUsable(item, handler)
    if usingOx() then return end
    local fw = FW.Detect()
    if fw == 'es_extended' then
        local core = FW.Core()
        if core and core.RegisterUsableItem then
            pcall(function() core.RegisterUsableItem(item, function(src) handler(src) end) end)
        end
    elseif fw == 'qbx_core' then
        pcall(function() exports.qbx_core:CreateUseableItem(item, function(src) handler(src) end) end)
    elseif fw == 'qb-core' then
        local core = FW.Core()
        if core and core.Functions and core.Functions.CreateUseableItem then
            pcall(function() core.Functions.CreateUseableItem(item, function(src) handler(src) end) end)
        end
    end
end

-- ─── Voice ──────────────────────────────────────────────────
--- The Mumble channel a player's voice is in. pma-voice keeps it in the
--- replicated state bag `assignedChannel`; mumble-voip uses the server id.
function FW.VoiceChannel(src)
    local ok, ch = pcall(function() return Player(src).state.assignedChannel end)
    if ok and tonumber(ch) then return tonumber(ch) end
    return tonumber(src)
end

function FW.VoiceResource()
    local want = tostring((Config.audio and Config.audio.voiceResource) or 'auto'):lower()
    if want == 'none' then return nil end
    if want ~= 'auto' then return started(want) and want or nil end
    for _, r in ipairs({ 'pma-voice', 'mumble-voip' }) do
        if started(r) then return r end
    end
    return nil
end

-- ─── Notifications ──────────────────────────────────────────
--- English message; the client translates it.
function FW.Notify(src, msg, kind)
    if not src or src == 0 then print(('[apex_spy] %s'):format(tostring(msg))) return end
    TriggerClientEvent('apex_spy:notify', src, tostring(msg or ''), kind or 'inform')
end
