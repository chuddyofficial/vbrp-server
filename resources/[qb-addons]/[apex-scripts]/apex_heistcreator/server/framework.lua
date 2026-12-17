--[[
    APEX HEIST CREATOR, server/framework.lua
    The only file that knows what a framework or an inventory is. Everything
    else asks FW and gets a sensible answer with no framework at all
    (standalone): nil player, 'player_<id>' name, no job, zero cops, false
    for money and items, Config.items for labels.

    Frameworks: es_extended, qbx_core, qb-core, or none.
    Inventories: ox_inventory, qb-inventory, qs-inventory, or the framework's
    own. Every call into another resource is wrapped in pcall: a bridge that
    throws would take the heist with it.

    Cross-resource function references arrive as callable TABLES, never as
    type 'function', so nothing here tests type(x) == 'function' on them;
    it calls through pcall and checks the result instead.
]]

FW = FW or {}

local RES = GetCurrentResourceName()

local detectCache, detectAt = nil, 0
local invCache, invAt = nil, 0
local cores = {}          -- [frameworkName] = shared object
local labels = {}         -- [itemName] = label (cache)
local usable = {}         -- [itemName] = fn(src)
local usedItemHooked = false
local warned = {}

local function warnOnce(key, fmt, ...)
    if warned[key] then return end
    warned[key] = true
    HC.Warn(fmt, ...)
end

local function started(res)
    local ok, s = pcall(GetResourceState, res)
    return ok and (s == 'started' or s == 'starting')
end

local function toInt(v)
    v = tonumber(v)
    if not v then return 0 end
    return math.floor(v + 0.5)
end

-- === Detection =============================================================

local FORCED = { esx = 'es_extended', qb = 'qb-core', qbx = 'qbx_core',
                 es_extended = 'es_extended', ['qb-core'] = 'qb-core', qbx_core = 'qbx_core' }

--- 'es_extended' | 'qbx_core' | 'qb-core' | nil. Config.framework wins;
--- 'auto' probes in that order and caches the answer 30 s (resources can
--- start late).
function FW.Detect()
    local forced = Config and Config.framework
    if type(forced) == 'string' then
        local f = forced:lower()
        if f == 'standalone' or f == 'none' then return nil end
        if FORCED[f] then return FORCED[f] end
    end
    local acc = Config and Config.access and Config.access.framework
    if type(acc) == 'string' and acc:lower() ~= 'auto' and acc ~= '' then
        local f = acc:lower()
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

--- The shared object (ESX or QBCore), cached. nil for QBox without a qb-core
--- shim and for standalone; QBox is driven through its exports instead.
function FW.Core()
    local fw = FW.Detect()
    if not fw then return nil end
    if cores[fw] ~= nil then return cores[fw] or nil end
    local core = nil
    if fw == 'es_extended' then
        local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok and type(obj) == 'table' then core = obj end
    elseif fw == 'qb-core' then
        local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if ok and type(obj) == 'table' then core = obj end
    elseif fw == 'qbx_core' then
        if started('qb-core') then
            local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
            if ok and type(obj) == 'table' then core = obj end
        end
    end
    cores[fw] = core or false
    return core
end

-- === Players ===============================================================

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

--- 'license:<hex>' (or license2, or the first identifier), fallback 'src:<n>'.
function FW.Identifier(src)
    local lic = nil
    pcall(function()
        lic = GetPlayerIdentifierByType(src, 'license')
           or GetPlayerIdentifierByType(src, 'license2')
           or GetPlayerIdentifier(src, 0)
    end)
    if type(lic) == 'string' and lic ~= '' then return lic end
    return 'src:' .. tostring(src)
end

--- Character name when the framework has one, else the player name.
function FW.Name(src)
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if p then
        if fw == 'es_extended' then
            local ok, n = pcall(function() return p.getName() end)
            if ok and type(n) == 'string' and HC.Trim(n) ~= '' then return HC.Trim(n) end
            if type(p.name) == 'string' and HC.Trim(p.name) ~= '' then return HC.Trim(p.name) end
        else
            local ok, n = pcall(function()
                local ci = p.PlayerData and p.PlayerData.charinfo
                if ci and (ci.firstname or ci.lastname) then
                    return HC.Trim((ci.firstname or '') .. ' ' .. (ci.lastname or ''))
                end
                return nil
            end)
            if ok and type(n) == 'string' and n ~= '' then return n end
        end
    end
    local ok, n = pcall(GetPlayerName, src)
    if ok and type(n) == 'string' and n ~= '' then return n end
    return 'player_' .. tostring(src)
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

--- Duty flag when the framework has one, else true.
function FW.OnDuty(src)
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return true end
    if fw == 'es_extended' then
        local ok, d = pcall(function()
            local j = p.job
            if type(j) == 'table' and type(j.onDuty) == 'boolean' then return j.onDuty end
            return true
        end)
        if ok and d == false then return false end
        return true
    end
    local ok, d = pcall(function()
        local j = p.PlayerData and p.PlayerData.job
        if type(j) == 'table' and type(j.onduty) == 'boolean' then return j.onduty end
        return true
    end)
    if ok and d == false then return false end
    return true
end

--- ESX group string ('user', 'admin' ...), QB/QBox highest known permission
--- (via HasPermission on a short ladder), nil without a framework.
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

--- Every connected server id as numbers.
function FW.Players()
    local out = {}
    local ok, list = pcall(GetPlayers)
    if ok and type(list) == 'table' then
        for _, id in ipairs(list) do
            local n = tonumber(id)
            if n then out[#out + 1] = n end
        end
    end
    return out
end

local function policeSet()
    local set = {}
    local jobs = (Config and Config.police and Config.police.jobs) or {}
    for _, j in ipairs(jobs) do set[tostring(j):lower()] = true end
    return set
end

function FW.IsPolice(src)
    local job = FW.Job(src)
    if not job then return false end
    return policeSet()[tostring(job):lower()] == true
end

--- Server ids with a police job (on duty when the framework tracks duty).
function FW.PoliceSources()
    local out = {}
    local set = policeSet()
    for _, src in ipairs(FW.Players()) do
        local job = FW.Job(src)
        if job and set[tostring(job):lower()] and FW.OnDuty(src) then
            out[#out + 1] = src
        end
    end
    return out
end

function FW.CopsOnline()
    return #FW.PoliceSources()
end

-- === Inventory detection ===================================================

--- 'ox_inventory' | 'qb-inventory' | 'qs-inventory' | 'framework'.
function FW.Inventory()
    local now = os.time()
    if invCache ~= nil and (now - invAt) < 30 then return invCache end
    local want = tostring((Config and Config.inventory) or 'auto'):lower()
    local found = nil
    if want == 'auto' then
        for _, r in ipairs({ 'ox_inventory', 'qb-inventory', 'qs-inventory' }) do
            if started(r) then found = r break end
        end
        found = found or 'framework'
    elseif want == 'framework' then
        found = 'framework'
    else
        if started(want) then
            found = want
        else
            warnOnce('inv_' .. want, 'Config.inventory = %s but that resource is not started, using the framework inventory.', want)
            found = 'framework'
        end
    end
    invCache, invAt = found, now
    return found
end

local function isOx() return FW.Inventory() == 'ox_inventory' end

-- === Money =================================================================

local function esxAccount(account)
    if account == 'cash' or account == 'money' then return 'money' end
    if account == 'bank' then return 'bank' end
    return 'black_money'
end

--- QB and QBox ship cash / bank / crypto. Servers that added a dirty money
--- account keep it: the player's own money table decides, and only when it
--- is not there does dirty money fall back to cash.
local function qbAccount(account, p)
    if account == 'bank' then return 'bank' end
    if account == 'black_money' then
        local money = p and type(p.PlayerData) == 'table' and p.PlayerData.money
        if type(money) == 'table' and money.black_money ~= nil then return 'black_money' end
        return 'cash'
    end
    return 'cash'
end

--- QBox deprecated Player.Functions.AddMoney in favour of the export, and
--- newer builds drop it entirely. Try the export first, fall back after.
local function qbxMoney(op, src, account, amount)
    if not started('qbx_core') then return nil end
    local ok, res = pcall(function()
        return exports.qbx_core[op](exports.qbx_core, src, account, amount, 'apex_heistcreator')
    end)
    if ok and res ~= nil then return res ~= false end
    return nil
end

--- Adds money. account: 'cash' | 'bank' | 'black_money'. Returns true when
--- the framework accepted it.
function FW.AddMoney(src, account, amount)
    amount = toInt(amount)
    if amount <= 0 then return false end
    account = tostring(account or 'cash')
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)

    if fw == 'es_extended' and p then
        local acc = esxAccount(account)
        local ok, res = pcall(function()
            if p.getAccount and p.getAccount(acc) == nil then return false end
            p.addAccountMoney(acc, amount, 'apex_heistcreator')
            return true
        end)
        return ok and res == true
    end

    if (fw == 'qb-core' or fw == 'qbx_core') and p then
        if account == 'black_money' and FW.ItemExists('markedbills') then
            local ok, res = pcall(function()
                local inv = FW.Inventory()
                if inv == 'ox_inventory' then
                    return exports.ox_inventory:AddItem(src, 'markedbills', 1, { worth = amount }) and true or false
                end
                if inv == 'qb-inventory' then
                    local r = exports['qb-inventory']:AddItem(src, 'markedbills', 1, false, { worth = amount }, 'apex_heistcreator')
                    if r == true then return true end
                end
                if inv == 'qs-inventory' then
                    local r = exports['qs-inventory']:AddItem(src, 'markedbills', 1, false, { worth = amount })
                    if r == true then return true end
                end
                return p.Functions.AddItem('markedbills', 1, false, { worth = amount }) and true or false
            end)
            if ok and res then return true end
        end
        local acc = qbAccount(account, p)
        if fw == 'qbx_core' then
            local viaExport = qbxMoney('AddMoney', src, acc, amount)
            if viaExport ~= nil then return viaExport end
        end
        local ok, res = pcall(function()
            return p.Functions.AddMoney(acc, amount, 'apex_heistcreator')
        end)
        return ok and res ~= false
    end

    if isOx() then
        local item = (account == 'black_money' and FW.ItemExists('black_money')) and 'black_money' or 'money'
        local ok, res = pcall(function() return exports.ox_inventory:AddItem(src, item, amount) end)
        return ok and res and true or false
    end

    warnOnce('money_' .. tostring(fw), 'no framework or inventory can pay money, rewards are not paid.')
    return false
end

--- Removes money when the balance covers it. Returns true on success.
function FW.RemoveMoney(src, account, amount)
    amount = toInt(amount)
    if amount <= 0 then return false end
    account = tostring(account or 'cash')
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)

    if fw == 'es_extended' and p then
        local acc = esxAccount(account)
        local ok, res = pcall(function()
            local a = p.getAccount and p.getAccount(acc)
            if not a or toInt(a.money) < amount then return false end
            p.removeAccountMoney(acc, amount, 'apex_heistcreator')
            return true
        end)
        return ok and res == true
    end

    if (fw == 'qb-core' or fw == 'qbx_core') and p then
        local acc = qbAccount(account, p)
        if fw == 'qbx_core' then
            local viaExport = qbxMoney('RemoveMoney', src, acc, amount)
            if viaExport ~= nil then return viaExport end
        end
        local ok, res = pcall(function()
            return p.Functions.RemoveMoney(acc, amount, 'apex_heistcreator')
        end)
        return ok and res == true
    end

    if isOx() then
        local item = (account == 'black_money' and FW.ItemExists('black_money')) and 'black_money' or 'money'
        if FW.ItemCount(src, item) < amount then return false end
        local ok, res = pcall(function() return exports.ox_inventory:RemoveItem(src, item, amount) end)
        return ok and res and true or false
    end
    return false
end

-- === Items =================================================================

function FW.ItemCount(src, name)
    name = tostring(name or '')
    if name == '' then return 0 end
    local inv = FW.Inventory()

    if inv == 'ox_inventory' then
        local ok, n = pcall(function() return exports.ox_inventory:GetItemCount(src, name) end)
        if ok and tonumber(n) then return toInt(n) end
        local ok2, n2 = pcall(function() return exports.ox_inventory:Search(src, 'count', name) end)
        if ok2 and tonumber(n2) then return toInt(n2) end
        return 0
    end

    if inv == 'qs-inventory' then
        local ok, n = pcall(function() return exports['qs-inventory']:GetItemTotalAmount(src, name) end)
        if ok and tonumber(n) then return toInt(n) end
        return 0
    end

    if inv == 'qb-inventory' then
        local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, name) end)
        if ok and tonumber(n) then return toInt(n) end
    end

    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return 0 end
    if fw == 'es_extended' then
        local ok, n = pcall(function()
            local it = p.getInventoryItem(name)
            return it and it.count or 0
        end)
        return ok and toInt(n) or 0
    end
    local ok, n = pcall(function()
        local total = 0
        local rows = p.Functions.GetItemsByName and p.Functions.GetItemsByName(name)
        if type(rows) == 'table' then
            for _, r in pairs(rows) do total = total + toInt(r.amount or r.count) end
            return total
        end
        local it = p.Functions.GetItemByName(name)
        return it and toInt(it.amount or it.count) or 0
    end)
    return ok and toInt(n) or 0
end

function FW.HasItem(src, name, count)
    count = math.max(1, toInt(count or 1))
    return FW.ItemCount(src, name) >= count
end

--- Removes `count` of the item. Returns true when the inventory took them.
function FW.RemoveItem(src, name, count)
    name = tostring(name or '')
    count = math.max(1, toInt(count or 1))
    if name == '' then return false end
    if FW.ItemCount(src, name) < count then return false end
    local inv = FW.Inventory()

    if inv == 'ox_inventory' then
        local ok, res = pcall(function() return exports.ox_inventory:RemoveItem(src, name, count) end)
        return ok and res and true or false
    end
    if inv == 'qs-inventory' then
        local ok, res = pcall(function() return exports['qs-inventory']:RemoveItem(src, name, count) end)
        if ok and res == true then return true end
        return ok and FW.ItemCount(src, name) < count or false
    end
    if inv == 'qb-inventory' then
        local ok, res = pcall(function() return exports['qb-inventory']:RemoveItem(src, name, count, false, 'apex_heistcreator') end)
        if ok and res == true then return true end
    end

    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return false end
    local before = FW.ItemCount(src, name)
    if fw == 'es_extended' then
        local ok = pcall(function() p.removeInventoryItem(name, count) end)
        if not ok then return false end
        return FW.ItemCount(src, name) <= before - count
    end
    local ok, res = pcall(function() return p.Functions.RemoveItem(name, count, false, 'apex_heistcreator') end)
    if ok and res == true then return true end
    return ok and FW.ItemCount(src, name) <= before - count or false
end

--- Gives `count` of the item. Returns false when it cannot be carried.
function FW.AddItem(src, name, count)
    name = tostring(name or '')
    count = math.max(1, toInt(count or 1))
    if name == '' then return false end
    local inv = FW.Inventory()

    if inv == 'ox_inventory' then
        local ok, res = pcall(function() return exports.ox_inventory:AddItem(src, name, count) end)
        return ok and res and true or false
    end
    if inv == 'qs-inventory' then
        local ok, res = pcall(function() return exports['qs-inventory']:AddItem(src, name, count) end)
        if ok and res == true then return true end
        return false
    end
    if inv == 'qb-inventory' then
        local ok, res = pcall(function() return exports['qb-inventory']:AddItem(src, name, count, false, false, 'apex_heistcreator') end)
        if ok and res == true then return true end
    end

    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if not p then return false end
    local before = FW.ItemCount(src, name)
    if fw == 'es_extended' then
        local ok, res = pcall(function()
            if p.canCarryItem and not p.canCarryItem(name, count) then return false end
            p.addInventoryItem(name, count)
            return true
        end)
        if not ok or res == false then return false end
        return FW.ItemCount(src, name) >= before + count
    end
    local ok, res = pcall(function() return p.Functions.AddItem(name, count, false, false, 'apex_heistcreator') end)
    if ok and res == true then return true end
    return ok and FW.ItemCount(src, name) >= before + count or false
end

--- Whether the player can carry that many. True when nobody can say.
function FW.CanCarry(src, name, count)
    name = tostring(name or '')
    count = math.max(1, toInt(count or 1))
    if name == '' then return false end
    local inv = FW.Inventory()
    if inv == 'ox_inventory' then
        local ok, res = pcall(function() return exports.ox_inventory:CanCarryItem(src, name, count) end)
        if ok then return res and true or false end
        return true
    end
    if inv == 'qs-inventory' then
        local ok, res = pcall(function() return exports['qs-inventory']:CanCarryItem(src, name, count) end)
        if ok and type(res) == 'boolean' then return res end
        return true
    end
    if inv == 'qb-inventory' then
        local ok, res = pcall(function() return exports['qb-inventory']:CanAddItem(src, name, count) end)
        if ok and type(res) == 'boolean' then return res end
    end
    local fw = FW.Detect()
    local p = FW.GetPlayer(src)
    if fw == 'es_extended' and p then
        local ok, res = pcall(function()
            if p.canCarryItem then return p.canCarryItem(name, count) end
            return true
        end)
        if ok and type(res) == 'boolean' then return res end
    end
    return true
end

--- The inventory's own item table ({ [name] = { label = ... } }) or nil.
local function inventoryItems()
    local inv = FW.Inventory()
    if inv == 'ox_inventory' then
        local ok, t = pcall(function() return exports.ox_inventory:Items() end)
        if ok and type(t) == 'table' then return t end
        return nil
    end
    if inv == 'qs-inventory' then
        local ok, t = pcall(function() return exports['qs-inventory']:GetItemList() end)
        if ok and type(t) == 'table' then return t end
        return nil
    end
    local fw = FW.Detect()
    local core = FW.Core()
    if fw == 'es_extended' and core and type(core.Items) == 'table' then return core.Items end
    if (fw == 'qb-core' or fw == 'qbx_core') and core and core.Shared and type(core.Shared.Items) == 'table' then
        return core.Shared.Items
    end
    if fw == 'qbx_core' then
        local ok, t = pcall(function() return exports.ox_inventory:Items() end)
        if ok and type(t) == 'table' then return t end
    end
    return nil
end

--- Whether the inventory knows the item (Config.items counts as known).
function FW.ItemExists(name)
    name = tostring(name or '')
    if name == '' then return false end
    if Config and Config.items and Config.items[name] then return true end
    local inv = FW.Inventory()
    if inv == 'ox_inventory' then
        local ok, def = pcall(function() return exports.ox_inventory:Items(name) end)
        return ok and type(def) == 'table'
    end
    local items = inventoryItems()
    return items ~= nil and items[name] ~= nil
end

function FW.ItemLabel(name)
    name = tostring(name or '')
    if name == '' then return '' end
    if labels[name] then return labels[name] end
    local label = nil
    local inv = FW.Inventory()
    if inv == 'ox_inventory' then
        local ok, def = pcall(function() return exports.ox_inventory:Items(name) end)
        if ok and type(def) == 'table' and type(def.label) == 'string' then label = def.label end
    end
    if not label then
        local fw = FW.Detect()
        local core = FW.Core()
        if fw == 'es_extended' and core then
            local ok, l = pcall(function()
                if core.GetItemLabel then
                    local r = core.GetItemLabel(name)
                    if type(r) == 'string' and r ~= '' then return r end
                end
                local it = type(core.Items) == 'table' and core.Items[name]
                return it and it.label or nil
            end)
            if ok and type(l) == 'string' and l ~= '' then label = l end
        else
            local items = inventoryItems()
            local it = items and items[name]
            if type(it) == 'table' and type(it.label) == 'string' and it.label ~= '' then label = it.label end
        end
    end
    if not label then
        label = (Config and Config.items and Config.items[name]) or name
    end
    labels[name] = label
    return label
end

--- { name -> label }: Config.items merged with what the inventory knows,
--- capped to 800 entries.
function FW.KnownItems()
    local out, n = {}, 0
    local CAP = 800
    if Config and type(Config.items) == 'table' then
        for name, label in pairs(Config.items) do
            if type(name) == 'string' and name ~= '' then
                out[name] = type(label) == 'string' and label or name
                n = n + 1
            end
        end
    end
    local items = inventoryItems()
    if items then
        local names = {}
        for name, def in pairs(items) do
            if type(name) == 'string' and name ~= '' and out[name] == nil then names[#names + 1] = name end
        end
        table.sort(names)
        for _, name in ipairs(names) do
            if n >= CAP then break end
            local def = items[name]
            local label = (type(def) == 'table' and type(def.label) == 'string' and def.label ~= '') and def.label or name
            out[name] = label
            n = n + 1
        end
    end
    return out
end

-- === Usable items ==========================================================

local function fireUsable(name, src)
    local fn = usable[name]
    if not fn then return false end
    local ok, err = pcall(fn, src)
    if not ok then HC.Fail('usable item %s handler failed: %s', tostring(name), tostring(err)) end
    return true
end

--- Registers fn(src) to run when the player uses the item. ox_inventory:
--- the usedItem event (plus the usableItem export below for items whose
--- items.lua entry points at it); ESX / QB / QBox: the framework hook.
function FW.RegisterUsableItem(name, fn)
    name = tostring(name or '')
    if name == '' or type(fn) ~= 'function' then return false end
    usable[name] = fn

    if isOx() then
        if not usedItemHooked then
            usedItemHooked = true
            AddEventHandler('ox_inventory:usedItem', function(playerId, itemName)
                local src = tonumber(playerId)
                if src and usable[tostring(itemName)] then fireUsable(tostring(itemName), src) end
            end)
        end
        return true
    end

    local fw = FW.Detect()
    if fw == 'es_extended' then
        local core = FW.Core()
        if core then
            local ok = pcall(function()
                core.RegisterUsableItem(name, function(src) fireUsable(name, src) end)
            end)
            if ok then return true end
        end
    elseif fw == 'qbx_core' then
        local ok = pcall(function()
            exports.qbx_core:CreateUseableItem(name, function(src) fireUsable(name, src) end)
        end)
        if ok then return true end
        local core = FW.Core()
        if core then
            local ok2 = pcall(function()
                core.Functions.CreateUseableItem(name, function(src) fireUsable(name, src) end)
            end)
            if ok2 then return true end
        end
    elseif fw == 'qb-core' then
        local core = FW.Core()
        if core then
            local ok = pcall(function()
                core.Functions.CreateUseableItem(name, function(src) fireUsable(name, src) end)
            end)
            if ok then return true end
        end
    end
    warnOnce('usable_' .. name, 'item %s cannot be made usable without a framework or ox_inventory.', name)
    return false
end

--- ox_inventory server export target: items.lua entries with
--- server = { export = 'apex_heistcreator.usableItem' } call this on use.
--- Returning false on 'usingItem' cancels the default flow (no consume, no
--- usedItem event), so a registered item fires its handler exactly once.
exports('usableItem', function(event, item, inventory)
    if event ~= 'usingItem' then return end
    local name = type(item) == 'table' and tostring(item.name or '') or tostring(item or '')
    if not usable[name] then return end
    local src = type(inventory) == 'table' and tonumber(inventory.id) or tonumber(inventory)
    if not src then return end
    fireUsable(name, src)
    return false
end)

-- === Notifications =========================================================

--- The client picks the notify system (ox_lib / esx / qb / NUI toast).
function FW.Notify(src, msg, kind)
    if not src or src == 0 then
        HC.Info('%s', tostring(msg))
        return
    end
    TriggerClientEvent('apex_heistcreator:notify', src, tostring(msg or ''), kind or 'info')
end

-- === Banner ================================================================

function FW.Banner()
    local fw = FW.Detect()
    local inv = FW.Inventory()
    local invLabel = inv
    if inv == 'framework' then invLabel = fw and (fw .. ' inventory') or 'none' end
    HC.Info('framework: ^5%s^7, inventory: ^5%s^7, police jobs: %s',
        fw or 'standalone', invLabel,
        table.concat((Config and Config.police and Config.police.jobs) or {}, ', '))
    if not fw and inv == 'framework' then
        HC.Warn('standalone with no inventory: rewards, required items and start items are disabled until a framework or ox_inventory is started before this resource.')
    end
end
