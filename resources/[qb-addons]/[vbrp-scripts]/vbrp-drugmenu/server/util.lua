DM = DM or {}

local QBCore = exports['qb-core']:GetCoreObject()
DM.QBCore = QBCore

local allowedGangs = {}
for _, g in ipairs(Config.AllowedGangs) do allowedGangs[g] = true end

function DM.waitDb()
    while not DM.dbReady do Wait(100) end
end

------------------------------------------------------------
-- Read-only access to other resources' config files (no changes to them)
------------------------------------------------------------
function DM.loadForeignConfig(resource, file)
    if GetResourceState(resource) == 'missing' then return nil end
    local code = LoadResourceFile(resource, file)
    if not code then return nil end
    local env = {
        vector2 = vector2, vector3 = vector3, vector4 = vector4,
        ipairs = ipairs, pairs = pairs, math = math, string = string, table = table,
        tostring = tostring, tonumber = tonumber, type = type,
    }
    local fn = load(code, '@' .. resource .. '/' .. file, 't', env)
    if not fn then return nil end
    local ok = pcall(fn)
    if not ok then return nil end
    return type(env.Config) == 'table' and env.Config or nil
end

local foreignCache = {}
function DM.foreign(name)
    local now = os.time()
    local c = foreignCache[name]
    if c and (now - c.at) < Config.Integration.foreignCacheSec then return c.cfg end
    local def = Config.Integration[name]
    local cfg = def and DM.loadForeignConfig(def.resource, def.file) or nil
    foreignCache[name] = { at = now, cfg = cfg }
    return cfg
end

------------------------------------------------------------
-- Catalogue: products, supplies, recipes
------------------------------------------------------------
DM.dynamicProducts = {}
DM.supplyByItem = {}
DM.recipeByKey = {}
DM.recipeItems = {}

for _, s in ipairs(Config.Supplies) do DM.supplyByItem[s.item] = s end
for _, r in ipairs(Config.Recipes) do
    DM.recipeByKey[r.key] = r
    for item in pairs(r.inputs) do DM.recipeItems[item] = true end
    DM.recipeItems[r.output.item] = true
end

function DM.product(item)
    return Config.Products[item] or DM.dynamicProducts[item]
end

function DM.isStockable(item)
    if type(item) ~= 'string' then return false end
    return DM.product(item) ~= nil or DM.supplyByItem[item] ~= nil or DM.recipeItems[item] == true
end

function DM.itemMeta(item)
    local info = QBCore.Shared.Items[item]
    if not info then return item, 'placeholder.png' end
    return info.label or item, info.image or 'placeholder.png'
end

function DM.refreshDrugCreatorProducts()
    local ok, rows = pcall(function()
        return MySQL.query.await('SELECT r.item_name, l.drug_type FROM drugcreator_recipes r JOIN drugcreator_labs l ON l.id = r.lab_id')
    end)
    if not ok or not rows then return end
    local d = Config.DrugCreatorDefaults
    local out = {}
    for _, row in ipairs(rows) do
        if QBCore.Shared.Items[row.item_name] and not Config.Products[row.item_name] then
            out[row.item_name] = {
                category = 'Lab: ' .. tostring(row.drug_type),
                price = Config.DrugCreatorPrices[row.drug_type] or d.fallbackPrice,
                depth = d.depth, minLevel = d.minLevel, heat = d.heat, dynamic = true,
            }
        end
    end
    DM.dynamicProducts = out
end

CreateThread(function()
    DM.waitDb()
    for item in pairs(Config.Products) do
        if not QBCore.Shared.Items[item] then print(('[vbrp-drugmenu] WARNING: product "%s" is not in items.lua'):format(item)) end
    end
    for _, s in ipairs(Config.Supplies) do
        if not QBCore.Shared.Items[s.item] then print(('[vbrp-drugmenu] WARNING: supply "%s" is not in items.lua (see items_to_add.lua)'):format(s.item)) end
    end
    for _, r in ipairs(Config.Recipes) do
        for item in pairs(r.inputs) do
            if not QBCore.Shared.Items[item] then print(('[vbrp-drugmenu] WARNING: recipe %s input "%s" is not in items.lua'):format(r.key, item)) end
        end
        if not QBCore.Shared.Items[r.output.item] then print(('[vbrp-drugmenu] WARNING: recipe %s output "%s" is not in items.lua'):format(r.key, r.output.item)) end
    end
    while true do
        DM.refreshDrugCreatorProducts()
        Wait(60000)
    end
end)

------------------------------------------------------------
-- Authorisation (server only)
------------------------------------------------------------
function DM.getOrg(Player)
    local pd = Player.PlayerData
    local g = pd.gang
    if g and g.name and g.name ~= 'none' and allowedGangs[g.name] then
        local grade = g.grade or {}
        return {
            key = g.name, type = 'gang', label = g.label or g.name,
            grade = tonumber(grade.level) or 0, gradeName = grade.name or '',
            isboss = (g.isboss == true) or (grade.isboss == true),
        }
    end
    local j = pd.job
    if j and j.name and Config.AllowedJobs[j.name] ~= nil then
        local grade = j.grade or {}
        local level = tonumber(grade.level) or 0
        local boss = (j.isboss == true) or (grade.isboss == true)
        if boss or level >= (tonumber(Config.AllowedJobs[j.name]) or 0) then
            return {
                key = 'job:' .. j.name, type = 'job', label = j.label or j.name,
                grade = level, gradeName = grade.name or '', isboss = boss,
            }
        end
    end
    return nil
end

local permDefs = {}
for _, p in ipairs(Config.Permissions) do permDefs[p.key] = p end
DM.permDefs = permDefs

local permCache = {}
function DM.permMap(orgKey)
    local m = permCache[orgKey]
    if m then return m end
    m = {}
    for k, d in pairs(permDefs) do m[k] = d.default end
    local rows = MySQL.query.await('SELECT perm, min_grade FROM vbrp_drug_perms WHERE gang = ?', { orgKey }) or {}
    for _, r in ipairs(rows) do
        if permDefs[r.perm] then m[r.perm] = tonumber(r.min_grade) or permDefs[r.perm].default end
    end
    permCache[orgKey] = m
    return m
end

function DM.invalidatePerms(orgKey) permCache[orgKey] = nil end

function DM.hasPerm(org, perm)
    if perm == 'manage_perms' then return org.isboss == true end
    if org.isboss then return true end
    local need = DM.permMap(org.key)[perm]
    if need == nil then return false end
    return org.grade >= need
end

---Returns ctx table or nil, errorMessage.
function DM.auth(src, perm)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, 'Player not found' end
    local org = DM.getOrg(Player)
    if not org then return nil, 'You are not part of an authorised operation' end
    if not DM.hasPerm(org, 'manage_drugs') then return nil, 'Your rank cannot use the drug menu' end
    if perm and perm ~= 'manage_drugs' and not DM.hasPerm(org, perm) then
        return nil, 'Your rank does not have this permission'
    end
    local gm = Config.GangMenu
    if gm.enabled and org.type == 'gang' and GetResourceState(gm.resource) == 'started' then
        local ex = exports[gm.resource]
        local ok, allowed = pcall(function() return ex[gm.permissionExport](ex, src, 'manage_drugs') end)
        if ok and allowed == false then return nil, 'The gang dashboard has not granted you drug management' end
    end
    return { src = src, Player = Player, org = org, cid = Player.PlayerData.citizenid }
end

------------------------------------------------------------
-- Rate limit and per-operation lock
------------------------------------------------------------
local lastCall = {}
function DM.rate(src, key, ms)
    local k = tostring(src) .. ':' .. key
    local now = GetGameTimer()
    local l = lastCall[k]
    if l and (now - l) < ms then return false end
    lastCall[k] = now
    return true
end

AddEventHandler('playerDropped', function()
    local prefix = tostring(source) .. ':'
    for k in pairs(lastCall) do
        if k:sub(1, #prefix) == prefix then lastCall[k] = nil end
    end
end)

local locks = {}
function DM.withLock(key, fn)
    if locks[key] then
        return { ok = false, error = 'Another action for your operation is still running. Try again.' }
    end
    locks[key] = true
    local ok, res = pcall(fn)
    locks[key] = nil
    if not ok then
        print(('[vbrp-drugmenu] handler error: %s'):format(tostring(res)))
        return { ok = false, error = 'Internal error' }
    end
    return res
end

------------------------------------------------------------
-- Position checks (server ped position, never client supplied)
------------------------------------------------------------
function DM.coords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local turfCache = { at = 0, owners = {} }
local function turfOwners()
    if os.time() - turfCache.at > 20 then
        local ok, rows = pcall(function() return MySQL.query.await('SELECT name, owner FROM gang_turfs') end)
        local owners = {}
        if ok and rows then
            for _, r in ipairs(rows) do owners[r.name] = r.owner end
        end
        turfCache.owners = owners
        turfCache.at = os.time()
    end
    return turfCache.owners
end

function DM.turfList()
    local cfg = DM.foreign('gangs')
    local list = (cfg and type(cfg.Turfs) == 'table') and cfg.Turfs or Config.FallbackTurfs
    local out = {}
    for _, t in ipairs(list) do
        if t.coords then
            out[#out + 1] = { name = t.name, coords = vector3(t.coords.x, t.coords.y, t.coords.z) }
        end
    end
    return out
end

function DM.ownedTurfs(orgKey)
    local owners = turfOwners()
    local out = {}
    for _, t in ipairs(DM.turfList()) do
        if owners[t.name] == orgKey then out[#out + 1] = t end
    end
    return out
end

---Ops spots usable by an operation: configured spots + owned turfs.
function DM.opsSpots(orgKey)
    local out = {}
    for _, s in ipairs(Config.OpsSpots) do
        local allowed = true
        if s.orgs then
            allowed = false
            for _, o in ipairs(s.orgs) do if o == orgKey then allowed = true break end end
        end
        if allowed then
            out[#out + 1] = { label = s.label or 'Ops spot', coords = vector3(s.coords.x, s.coords.y, s.coords.z), radius = s.radius or 15.0 }
        end
    end
    if Config.UseOwnedTurfs then
        for _, t in ipairs(DM.ownedTurfs(orgKey)) do
            out[#out + 1] = { label = 'Turf: ' .. t.name, coords = t.coords, radius = Config.TurfRadius }
        end
    end
    return out
end

function DM.buyerSpots()
    local out = {}
    for _, b in ipairs(Config.Buyers) do
        out[#out + 1] = { label = b.label or 'Buyer', coords = vector3(b.coords.x, b.coords.y, b.coords.z), radius = b.radius or Config.SellRange }
    end
    if Config.UseGangSellPoints then
        local cfg = DM.foreign('gangs')
        if cfg and type(cfg.DrugSellPoints) == 'table' then
            for i, c in ipairs(cfg.DrugSellPoints) do
                out[#out + 1] = { label = 'Sell point ' .. i, coords = vector3(c.x, c.y, c.z), radius = Config.SellRange }
            end
        end
    end
    return out
end

local function within(coords, spots)
    if not coords then return nil end
    for _, s in ipairs(spots) do
        if #(coords - s.coords) <= s.radius then return s end
    end
    return nil
end

function DM.atOps(src, orgKey) return within(DM.coords(src), DM.opsSpots(orgKey)) end
function DM.atBuyer(src) return within(DM.coords(src), DM.buyerSpots()) end

------------------------------------------------------------
-- Inventory helpers (qb-inventory exports)
------------------------------------------------------------
function DM.playerCount(src, item)
    return exports['qb-inventory']:GetItemCount(src, item) or 0
end

function DM.removeFromPlayer(src, item, n, reason)
    return exports['qb-inventory']:RemoveItem(src, item, n, false, reason) == true
end

---Gives up to n items, returns how many were really given. Unique items are
---added one by one (they never stack in qb-inventory).
function DM.giveToPlayer(src, item, n, reason)
    local info = QBCore.Shared.Items[item]
    if not info then return 0 end
    if info.unique then
        local given = 0
        for _ = 1, n do
            if not exports['qb-inventory']:AddItem(src, item, 1, false, {}, reason) then break end
            given = given + 1
        end
        return given
    end
    if exports['qb-inventory']:AddItem(src, item, n, false, false, reason) then return n end
    return 0
end

------------------------------------------------------------
-- Stock (DB, conditional updates = race safe)
------------------------------------------------------------
function DM.stockAll(orgKey)
    local rows = MySQL.query.await('SELECT item, amount FROM vbrp_drug_stock WHERE gang = ? AND amount > 0', { orgKey }) or {}
    local map = {}
    for _, r in ipairs(rows) do map[r.item] = r.amount end
    return map
end

function DM.stockGet(orgKey, item)
    return MySQL.scalar.await('SELECT amount FROM vbrp_drug_stock WHERE gang = ? AND item = ?', { orgKey, item }) or 0
end

function DM.stockAdd(orgKey, item, n)
    local affected = MySQL.update.await(
        'INSERT INTO vbrp_drug_stock (gang, item, amount) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE amount = amount + ?',
        { orgKey, item, n, n })
    return affected ~= nil and affected > 0
end

---Atomic take: only succeeds when enough is present (conditional UPDATE).
function DM.stockTake(orgKey, item, n)
    local affected = MySQL.update.await(
        'UPDATE vbrp_drug_stock SET amount = amount - ? WHERE gang = ? AND item = ? AND amount >= ?',
        { n, orgKey, item, n })
    return affected == 1
end

------------------------------------------------------------
-- Log
------------------------------------------------------------
function DM.log(orgKey, cid, action, item, amount, value, note)
    MySQL.insert.await(
        'INSERT INTO vbrp_drug_log (gang, citizenid, action, item, amount, value, note) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { orgKey, cid or '', action, item or '', math.floor(amount or 0), math.floor(value or 0), note and tostring(note):sub(1, 120) or nil })
    local gm = Config.GangMenu
    if gm.enabled and gm.logExport and GetResourceState(gm.resource) == 'started' then
        local ex = exports[gm.resource]
        pcall(function() ex[gm.logExport](ex, orgKey, cid, ('%s %s x%d'):format(action, item or '', amount or 0)) end)
    end
end

------------------------------------------------------------
-- Reputation / heat
------------------------------------------------------------
function DM.orgRow(orgKey)
    local now = os.time()
    MySQL.insert.await('INSERT IGNORE INTO vbrp_drug_org (gang, xp, heat, heat_at, xp_day, xp_day_start) VALUES (?, 0, 0, ?, 0, ?)', { orgKey, now, now })
    return MySQL.single.await('SELECT * FROM vbrp_drug_org WHERE gang = ?', { orgKey })
end

function DM.levelInfo(xp)
    local th = Config.Reputation.thresholds
    local level = 0
    for i, t in ipairs(th) do
        if xp >= t then level = i - 1 end
    end
    local floorXp = th[level + 1] or 0
    local nextXp = th[level + 2]
    return level, floorXp, nextXp
end

function DM.bonuses(level)
    local R = Config.Reputation
    return {
        price = math.min(R.priceBonusCap, level * R.priceBonusPerLevel),
        yield = math.min(R.yieldBonusCap, level * R.yieldBonusPerLevel),
        discount = math.min(R.supplyDiscountCap, level * R.supplyDiscountPerLevel),
    }
end

function DM.heatNow(row)
    local h = (row.heat or 0) - Config.Heat.decayPerHour * ((os.time() - (row.heat_at or os.time())) / 3600)
    if h < 0 then h = 0 end
    if h > Config.Heat.max then h = Config.Heat.max end
    return h
end

function DM.seizeChance(heat)
    local H = Config.Heat
    if heat < H.seizeThreshold then return 0 end
    return H.maxSeizeChance * (heat - H.seizeThreshold) / math.max(1, H.max - H.seizeThreshold)
end

function DM.addHeat(orgKey, amount)
    if not amount or amount <= 0 then return end
    local row = DM.orgRow(orgKey)
    local h = math.min(Config.Heat.max, DM.heatNow(row) + amount)
    MySQL.update.await('UPDATE vbrp_drug_org SET heat = ?, heat_at = ? WHERE gang = ?', { h, os.time(), orgKey })
end

---Adds xp respecting the daily cap. Returns the xp really added.
function DM.addXp(orgKey, amount)
    amount = math.floor(amount or 0)
    if amount <= 0 then return 0 end
    local row = DM.orgRow(orgKey)
    local now = os.time()
    local dayXp, dayStart = row.xp_day or 0, row.xp_day_start or now
    if now - dayStart >= 86400 then dayXp, dayStart = 0, now end
    local allowed = math.min(amount, Config.Reputation.xpDailyCap - dayXp)
    if allowed <= 0 then return 0 end
    MySQL.update.await('UPDATE vbrp_drug_org SET xp = xp + ?, xp_day = ?, xp_day_start = ? WHERE gang = ?',
        { allowed, dayXp + allowed, dayStart, orgKey })
    return allowed
end

------------------------------------------------------------
-- Pricing
------------------------------------------------------------
function DM.soldLastHour(item)
    return tonumber(MySQL.scalar.await(
        "SELECT COALESCE(SUM(amount), 0) FROM vbrp_drug_log WHERE action = 'sell' AND item = ? AND created_at >= (NOW() - INTERVAL 1 HOUR)",
        { item })) or 0
end

function DM.orgGrossLastHour(orgKey)
    return tonumber(MySQL.scalar.await(
        "SELECT COALESCE(SUM(`value`), 0) FROM vbrp_drug_log WHERE action = 'sell' AND gang = ? AND created_at >= (NOW() - INTERVAL 1 HOUR)",
        { orgKey })) or 0
end

---Per-unit price for an operation. All inputs are server config / DB.
function DM.unitPrice(product, level, soldHour)
    local S = Config.Sales
    local sat = math.max(S.floorMult, 1 - S.satStrength * (soldHour / math.max(1, product.depth or 100)))
    local bonus = DM.bonuses(level).price
    return product.price * (1 + bonus) * sat, sat
end

------------------------------------------------------------
-- Names
------------------------------------------------------------
function DM.names(cids)
    local out, need, seen = {}, {}, {}
    for _, cid in ipairs(cids) do
        if cid and cid ~= '' and not seen[cid] then
            seen[cid] = true
            local p = QBCore.Functions.GetPlayerByCitizenId(cid)
            if p and p.PlayerData.charinfo then
                out[cid] = ('%s %s'):format(p.PlayerData.charinfo.firstname or '', p.PlayerData.charinfo.lastname or '')
            elseif #need < 100 then
                need[#need + 1] = cid
            end
        end
    end
    if #need > 0 then
        local ph = string.rep('?,', #need):sub(1, -2)
        local rows = MySQL.query.await(('SELECT citizenid, charinfo FROM players WHERE citizenid IN (%s)'):format(ph), need) or {}
        for _, r in ipairs(rows) do
            local ci = json.decode(r.charinfo or '{}') or {}
            out[r.citizenid] = ('%s %s'):format(ci.firstname or '', ci.lastname or '')
        end
    end
    return out
end
