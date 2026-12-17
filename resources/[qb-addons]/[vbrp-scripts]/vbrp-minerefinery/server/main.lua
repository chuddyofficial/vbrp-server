-- ============================================================================
--  vbrp-minerefinery / server core  (prefix: vbrp-refinery)
--  Shared helpers (global table R), database tables, price market (daily drift, supply pressure), exports.
--  Everything is decided here; the client only sends intent (which station / recipe / item / contract id).
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

R = { QBCore = QBCore }
local ECON, INV = 'vbrp-economy', 'qb-inventory'

-- ---------------------------------------------------------------------------
--  Safe wrappers around vbrp-economy / qb-inventory (never throw)
-- ---------------------------------------------------------------------------
function R.E(name, ...)
    local args = table.pack(...)
    local ok, a, b, c = pcall(function()
        return exports[ECON][name](exports[ECON], table.unpack(args, 1, args.n))
    end)
    if not ok then
        print(('^1[vbrp-refinery] vbrp-economy:%s failed: %s^0'):format(name, tostring(a)))
        return nil
    end
    return a, b, c
end

function R.Inv(name, ...)
    local args = table.pack(...)
    local ok, a, b = pcall(function()
        return exports[INV][name](exports[INV], table.unpack(args, 1, args.n))
    end)
    if not ok then
        print(('^1[vbrp-refinery] qb-inventory:%s failed: %s^0'):format(name, tostring(a)))
        return nil
    end
    return a, b
end

function R.Player(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not P.PlayerData or not P.PlayerData.citizenid then return nil end
    return P
end

function R.Notify(src, kind, title, msg, ms)
    TriggerClientEvent('vbrp:client:toast', src, kind or 'info', title or '', msg or '', ms or 4500)
end

function R.Flag(src, code, detail, sev)
    R.E('Flag', src, 'refinery_' .. code, detail, sev or 2)
end

function R.RateOk(src, key, window, calls)
    local r = R.E('RateLimit', src, 'rf_' .. key, window, calls)
    return r == true
end

function R.Near(src, coords, radius)
    local r = R.E('NearCoords', src, vector3(coords.x, coords.y, coords.z), radius)
    return r == true
end

function R.Label(item)
    local it = QBCore.Shared.Items[item]
    return it and it.label or item
end

function R.PlayerName(P)
    local ci = P.PlayerData.charinfo or {}
    return ('%s %s (%s)'):format(ci.firstname or '?', ci.lastname or '', P.PlayerData.citizenid)
end

--- strict positive-integer check (rejects NaN / inf / fractions / non numbers / out of range)
function R.Int(v, lo, hi)
    if type(v) ~= 'number' or v ~= v or v == math.huge or v == -math.huge then return nil end
    if v ~= math.floor(v) then return nil end
    if v < lo or v > hi then return nil end
    return math.tointeger(v) or v
end

function R.Count(src, item)
    return tonumber(R.Inv('GetItemCount', src, item)) or 0
end

function R.Level(src, track)
    local p = R.E('GetProgress', src, track)
    return p and p.level or 0, p
end

function R.Progress(src, track)
    local p = R.E('GetProgress', src, track) or {}
    return { level = p.level or 0, xp = p.xp or 0, nextLevelXp = p.nextLevelXp or 0, levelXp = p.levelXp or 0,
        rep = p.rep or 0, repTier = p.repTier or 'Newcomer', maxed = p.maxed or false }
end

-- ---------------------------------------------------------------------------
--  Tables (CREATE TABLE IF NOT EXISTS; install.sql mirrors these)
-- ---------------------------------------------------------------------------
local function createTables()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_refinery_contracts` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `tier` VARCHAR(16) NOT NULL,
        `item` VARCHAR(48) NOT NULL,
        `qty` INT NOT NULL,
        `reward_cash` INT NOT NULL,
        `reward_xp` INT NOT NULL DEFAULT 0,
        `reward_rep` INT NOT NULL DEFAULT 0,
        `reward_bc` INT NOT NULL DEFAULT 0,
        `status` VARCHAR(12) NOT NULL DEFAULT 'open',
        `citizenid` VARCHAR(50) NULL,
        `created_at` INT NOT NULL,
        `expires_at` INT NOT NULL,
        `accepted_at` INT NULL,
        `done_at` INT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_status` (`status`, `expires_at`),
        KEY `idx_cid` (`citizenid`, `status`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_refinery_daily` (
        `day` INT NOT NULL,
        `item` VARCHAR(48) NOT NULL,
        `qty` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`day`, `item`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_refinery_flags` (
        `citizenid` VARCHAR(50) NOT NULL,
        `flag` VARCHAR(64) NOT NULL,
        `created_at` INT NOT NULL,
        PRIMARY KEY (`citizenid`, `flag`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
end

--- one-time flag (first-sell tiers, milestones). true = newly set.
function R.ClaimFlag(cid, flag)
    local ok, res = pcall(function()
        return MySQL.update.await('INSERT IGNORE INTO vbrp_refinery_flags (citizenid, flag, created_at) VALUES (?, ?, ?)', { cid, flag, os.time() })
    end)
    return ok and (tonumber(res) or 0) > 0
end

-- ---------------------------------------------------------------------------
--  Market: prices[item] = current price (also stored in vbrp_settings 'refinery.price.<item>')
--          base[item]   = admin/base price ('refinery.base.<item>', default Config.Items[item].price)
-- ---------------------------------------------------------------------------
local prices, base = {}, {}
local today = function() return math.floor(os.time() / 86400) end
R.Ready = false

local function setSetting(key, value, actor)
    local ok = R.E('SetSetting', key, value, actor or 'vbrp-refinery')
    return ok
end

local function loadPrices()
    for item, def in pairs(Config.Items) do
        local b = tonumber(R.E('GetSetting', 'refinery.base.' .. item, nil))
        base[item] = (b and b >= 1) and math.floor(b) or def.price
        local p = tonumber(R.E('GetSetting', 'refinery.price.' .. item, nil))
        prices[item] = (p and p >= 1) and math.floor(p) or base[item]
    end
end

local function rollDay()
    local d = today()
    local last = tonumber(R.E('GetSetting', 'refinery.day', 0)) or 0
    if last == d then return end
    local sold = {}
    local ok, rows = pcall(function() return MySQL.query.await('SELECT item, qty FROM vbrp_refinery_daily WHERE day = ?', { d - 1 }) end)
    if ok and rows then for _, r in ipairs(rows) do sold[r.item] = r.qty end end
    local D = Config.Drift
    for item, def in pairs(Config.Items) do
        local tier = Config.Tiers[def.tier]
        local pressure = D.pressure * math.min(1.5, (sold[item] or 0) / math.max(1, tier.expected))
        local m = 1.0 + (math.random() * 2 - 1) * D.noise - pressure
        m = math.max(D.min, math.min(D.max, m))
        local newPrice = math.max(1, math.floor(base[item] * m + 0.5))
        if newPrice ~= prices[item] then
            prices[item] = newPrice
            setSetting('refinery.price.' .. item, newPrice, 'vbrp-refinery:daily')
        end
    end
    setSetting('refinery.day', d, 'vbrp-refinery:daily')
    pcall(function() MySQL.update.await('DELETE FROM vbrp_refinery_daily WHERE day < ?', { d - 7 }) end)
    print('^2[vbrp-refinery] daily price drift applied^0')
end

function R.Price(item) return prices[item] end
function R.BasePrice(item) return base[item] end

function R.AddSupply(item, qty)
    local d = today()
    MySQL.update('INSERT INTO vbrp_refinery_daily (day, item, qty) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE qty = qty + VALUES(qty)', { d, item, qty })
end

--- External edits of refinery.price.<item> (e.g. /econadmin): adopt as new price AND new base.
AddEventHandler('vbrp-economy:server:settingChanged', function(key, value)
    if type(key) ~= 'string' then return end
    local item = key:match('^refinery%.price%.(.+)$')
    if not item or not Config.Items[item] then return end
    local v = tonumber(value)
    if not v or v < 1 then return end
    v = math.floor(v)
    if prices[item] == v then return end -- our own write
    prices[item] = v
    base[item] = v
    setSetting('refinery.base.' .. item, v, 'vbrp-refinery:sync')
end)

-- ---------------------------------------------------------------------------
--  Exports
-- ---------------------------------------------------------------------------
exports('GetPrices', function()
    local out = {}
    for item, def in pairs(Config.Items) do
        local p, b = prices[item] or def.price, base[item] or def.price
        out[item] = { item = item, label = R.Label(item), tier = def.tier, price = p, base = b, default = def.price,
            change = b > 0 and math.floor((p / b - 1) * 1000 + 0.5) / 10 or 0 }
    end
    return out
end)

exports('SetPrice', function(item, price, actor)
    if type(item) ~= 'string' or not Config.Items[item] then return false, 'unknown_item' end
    price = R.Int(tonumber(price), 1, 1000000)
    if not price then return false, 'invalid_price' end
    base[item] = price
    prices[item] = price
    setSetting('refinery.base.' .. item, price, actor or 'export')
    setSetting('refinery.price.' .. item, price, actor or 'export')
    return true
end)

-- ---------------------------------------------------------------------------
--  Start-up
-- ---------------------------------------------------------------------------
CreateThread(function()
    local t = 0
    while GetResourceState(ECON) ~= 'started' and t < 120 do Wait(500); t = t + 1 end
    while R.E('IsReady') ~= true and t < 240 do Wait(500); t = t + 1 end
    createTables()
    math.randomseed(os.time() + GetGameTimer())
    loadPrices()
    rollDay()
    R.Ready = true
    -- sanity: report ids missing from qb-core
    local missing = {}
    local function chk(n) if not QBCore.Shared.Items[n] then missing[n] = true end end
    for item in pairs(Config.Items) do chk(item) end
    for _, r in pairs(Config.Recipes) do
        for n in pairs(r.inputs) do chk(n) end
        for n in pairs(r.outputs) do chk(n) end
        if r.tool then chk(r.tool) end
    end
    local list = {}
    for n in pairs(missing) do list[#list + 1] = n end
    if #list > 0 then table.sort(list); print(('^3[vbrp-refinery] items missing from qb-core: %s^0'):format(table.concat(list, ', '))) end
    print('^2[vbrp-refinery] ready^0')
    while true do
        Wait(15 * 60 * 1000)
        rollDay()
    end
end)
