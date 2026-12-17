-- ============================================================================
--  vbrp-mechanic  -  server core: database, helpers, staff levels, shop settings, money, audit, dispatcher.
--  Everything is decided here. The client reports what it sees and renders what it is told.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

MX = { QB = QBCore, A = {}, W = {} }   -- A = read actions, W = write actions (extra rate limit)

-- ---------------------------------------------------------------------------
--  small helpers
-- ---------------------------------------------------------------------------
function MX.isFinite(n) return type(n) == 'number' and n == n and n > -math.huge and n < math.huge end
function MX.isInt(n) return MX.isFinite(n) and n == math.floor(n) end
function MX.round(n) return math.floor(n + 0.5) end
function MX.clamp(v, lo, hi) if v < lo then return lo end if v > hi then return hi end return v end

function MX.clean(s, max)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%c]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if #s > (max or 120) then s = s:sub(1, max or 120) end
    return s
end

--- plate key: upper case, no spaces (qb stores plates both ways)
function MX.plate(p)
    if type(p) ~= 'string' then return nil end
    p = p:upper():gsub('%s+', '')
    if p == '' or #p > 12 or not p:match('^[%w%-]+$') then return nil end
    return p
end

function MX.notify(src, msg, kind)
    if src and src > 0 then TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary') end
end

function MX.player(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

function MX.name(P)
    local ci = P.PlayerData.charinfo
    return ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or P.PlayerData.citizenid
end

function MX.isMechanic(P) return P ~= nil and IsMechanicJob(P.PlayerData.job) end
function MX.shopOf(P) return MX.isMechanic(P) and P.PlayerData.job.name or nil end
function MX.isBoss(P)
    local j = P and P.PlayerData.job
    return j ~= nil and (j.isboss == true or (j.grade and j.grade.isboss == true))
end
function MX.onDuty(P)
    if not Config.RequireDuty then return true end
    return P.PlayerData.job.onduty == true
end

local function hasAce(src, ace)
    local ok, v = pcall(IsPlayerAceAllowed, tostring(src), ace)
    return ok and v == true
end
function MX.isAdmin(src)
    if type(src) ~= 'number' or src <= 0 then return false end
    local ok, god = pcall(QBCore.Functions.HasPermission, src, 'god')
    return (ok and god) or hasAce(src, Config.AdminAce)
end

--- call an export of another resource: ok, a, b
function MX.ext(res, name, ...)
    if GetResourceState(res) ~= 'started' then return false, 'resource_not_started' end
    local args = table.pack(...)
    local ok, a, b = pcall(function()
        local e = exports[res]
        return e[name](e, table.unpack(args, 1, args.n))
    end)
    if not ok then
        print(('^3[vbrp-mechanic] %s:%s failed: %s^7'):format(res, name, tostring(a)))
        return false, tostring(a)
    end
    return true, a, b
end

function MX.fail(err, extra)
    local r = extra or {}
    r.ok = false
    r.error = err
    return r
end

-- ---------------------------------------------------------------------------
--  rate limit
-- ---------------------------------------------------------------------------
local limits = {}
function MX.rate(src, key, window, max)
    local k = key .. ':' .. src
    local now = os.time()
    local e = limits[k]
    if not e or now - e.t >= window then e = { t = now, n = 0 }; limits[k] = e end
    e.n = e.n + 1
    return e.n <= max
end
AddEventHandler('playerDropped', function()
    local suffix = ':' .. source
    for k in pairs(limits) do
        if k:sub(-#suffix) == suffix then limits[k] = nil end
    end
end)

-- per-key lock: one money/order operation at a time per key
local locks = {}
function MX.withLock(key, fn)
    if locks[key] then return MX.fail('busy') end
    locks[key] = true
    local ok, res = pcall(fn)
    locks[key] = nil
    if not ok then error(res, 0) end
    return res
end

-- ---------------------------------------------------------------------------
--  database
-- ---------------------------------------------------------------------------
local readyP = promise.new()
local isReady = false
function MX.WaitReady()
    if isReady then return end
    Citizen.Await(readyP)
end

CreateThread(function()
    local sys = {}
    for _, s in ipairs(Config.Systems) do sys[#sys + 1] = ('`%s` FLOAT NOT NULL DEFAULT 100'):format(s.key) end
    local ddl = {
        ([[CREATE TABLE IF NOT EXISTS vbrp_mech_vehicles (
            plate VARCHAR(12) NOT NULL PRIMARY KEY,
            %s,
            mileage FLOAT NOT NULL DEFAULT 0,
            km_safe FLOAT NOT NULL DEFAULT 0,
            tune LONGTEXT NULL,
            handling LONGTEXT NULL,
            swap VARCHAR(30) NOT NULL DEFAULT 'stock',
            scrapped TINYINT(1) NOT NULL DEFAULT 0,
            last_service TIMESTAMP NULL DEFAULT NULL,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )]]):format(table.concat(sys, ',\n            ')),
        [[CREATE TABLE IF NOT EXISTS vbrp_mech_stations (
            id INT AUTO_INCREMENT PRIMARY KEY,
            shop VARCHAR(50) NOT NULL,
            type VARCHAR(20) NOT NULL,
            label VARCHAR(60) NULL,
            x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL, h DOUBLE NOT NULL DEFAULT 0,
            radius FLOAT NOT NULL DEFAULT 3,
            created_by VARCHAR(50) NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            KEY idx_shop (shop)
        )]],
        [[CREATE TABLE IF NOT EXISTS vbrp_mech_orders (
            id INT AUTO_INCREMENT PRIMARY KEY,
            shop VARCHAR(50) NOT NULL,
            plate VARCHAR(12) NOT NULL,
            model VARCHAR(60) NULL,
            customer_cid VARCHAR(50) NULL,
            customer_name VARCHAR(80) NULL,
            mech_cid VARCHAR(50) NOT NULL,
            mech_name VARCHAR(80) NULL,
            `lines` LONGTEXT NOT NULL,
            done_lines INT NOT NULL DEFAULT 0,
            total INT NOT NULL DEFAULT 0,
            free TINYINT(1) NOT NULL DEFAULT 0,
            field TINYINT(1) NOT NULL DEFAULT 0,
            status VARCHAR(12) NOT NULL DEFAULT 'quote',
            account VARCHAR(10) NULL,
            commission INT NOT NULL DEFAULT 0,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            paid_at TIMESTAMP NULL DEFAULT NULL,
            done_at TIMESTAMP NULL DEFAULT NULL,
            KEY idx_shop (shop), KEY idx_plate (plate), KEY idx_status (status)
        )]],
        [[CREATE TABLE IF NOT EXISTS vbrp_mech_staff (
            citizenid VARCHAR(50) NOT NULL PRIMARY KEY,
            name VARCHAR(80) NULL,
            xp INT NOT NULL DEFAULT 0,
            jobs INT NOT NULL DEFAULT 0,
            earned INT NOT NULL DEFAULT 0
        )]],
        [[CREATE TABLE IF NOT EXISTS vbrp_mech_shops (
            shop VARCHAR(50) NOT NULL PRIMARY KEY,
            labour FLOAT NOT NULL DEFAULT 1,
            commission INT NOT NULL DEFAULT 30
        )]],
        [[CREATE TABLE IF NOT EXISTS vbrp_mech_buys (
            citizenid VARCHAR(50) NOT NULL,
            day DATE NOT NULL,
            qty INT NOT NULL DEFAULT 0,
            PRIMARY KEY (citizenid, day)
        )]],
        [[CREATE TABLE IF NOT EXISTS vbrp_mech_audit (
            id INT AUTO_INCREMENT PRIMARY KEY,
            actor VARCHAR(120) NOT NULL,
            actor_cid VARCHAR(50) NULL,
            shop VARCHAR(50) NULL,
            action VARCHAR(40) NOT NULL,
            target VARCHAR(80) NULL,
            detail TEXT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            KEY idx_created (created_at), KEY idx_shop (shop)
        )]],
    }
    for _, q in ipairs(ddl) do
        local ok, err = pcall(MySQL.query.await, q)
        if not ok then print(('^1[vbrp-mechanic] schema step failed: %s^7'):format(tostring(err))) end
    end
    pcall(MySQL.update.await, 'DELETE FROM vbrp_mech_audit WHERE created_at < (NOW() - INTERVAL ? DAY)', { Config.AuditRetentionDays })
    pcall(MySQL.update.await, "UPDATE vbrp_mech_orders SET status = 'expired' WHERE status = 'quote'")
    pcall(MySQL.update.await, 'DELETE FROM vbrp_mech_buys WHERE day < (CURDATE() - INTERVAL 7 DAY)')
    isReady = true
    readyP:resolve(true)
    print('^2[vbrp-mechanic] ready^7')
end)

-- ---------------------------------------------------------------------------
--  staff levels
-- ---------------------------------------------------------------------------
function MX.levelFor(xp)
    local cur = Config.Levels[1]
    for _, l in ipairs(Config.Levels) do
        if xp >= l.xp then cur = l end
    end
    local nextL
    for _, l in ipairs(Config.Levels) do
        if l.level > cur.level then nextL = l break end
    end
    return cur.level, cur.title, nextL and nextL.xp or nil, cur.xp
end

local staffCache = {}
function MX.staff(cid, name)
    MX.WaitReady()
    local row = staffCache[cid]
    if row then return row end
    row = MySQL.single.await('SELECT citizenid, name, xp, jobs, earned FROM vbrp_mech_staff WHERE citizenid = ?', { cid })
    if not row then
        row = { citizenid = cid, name = name or cid, xp = 0, jobs = 0, earned = 0 }
        MySQL.insert('INSERT IGNORE INTO vbrp_mech_staff (citizenid, name) VALUES (?, ?)', { cid, row.name })
    end
    staffCache[cid] = row
    return row
end

function MX.addXP(cid, name, xp, jobs, earned)
    local row = MX.staff(cid, name)
    local before = MX.levelFor(row.xp)
    row.xp = row.xp + math.max(0, math.floor(xp or 0))
    row.jobs = row.jobs + (jobs or 0)
    row.earned = row.earned + math.max(0, math.floor(earned or 0))
    if name then row.name = name end
    MySQL.update('UPDATE vbrp_mech_staff SET xp = ?, jobs = ?, earned = ?, name = ? WHERE citizenid = ?', { row.xp, row.jobs, row.earned, row.name, cid })
    local after = MX.levelFor(row.xp)
    return after > before, after
end

function MX.level(P)
    local row = MX.staff(P.PlayerData.citizenid, MX.name(P))
    return (MX.levelFor(row.xp))
end

-- ---------------------------------------------------------------------------
--  shop settings (boss editable)
-- ---------------------------------------------------------------------------
local shopCache = {}
function MX.shop(shop)
    MX.WaitReady()
    local row = shopCache[shop]
    if row then return row end
    row = MySQL.single.await('SELECT labour, commission FROM vbrp_mech_shops WHERE shop = ?', { shop })
    if not row then
        row = { labour = Config.Shop.defaultLabour, commission = Config.Shop.defaultCommission }
    end
    row.labour = MX.clamp(tonumber(row.labour) or 1, Config.Shop.labourMin, Config.Shop.labourMax)
    row.commission = MX.clamp(math.floor(tonumber(row.commission) or 0), 0, Config.Shop.commissionMax)
    shopCache[shop] = row
    return row
end

function MX.saveShop(shop, labour, commission)
    local row = { labour = MX.clamp(labour, Config.Shop.labourMin, Config.Shop.labourMax), commission = MX.clamp(math.floor(commission), 0, Config.Shop.commissionMax) }
    shopCache[shop] = row
    MySQL.update.await('INSERT INTO vbrp_mech_shops (shop, labour, commission) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE labour = VALUES(labour), commission = VALUES(commission)',
        { shop, row.labour, row.commission })
    return row
end

-- ---------------------------------------------------------------------------
--  shop money (qb-management ledger, org type 'job')
-- ---------------------------------------------------------------------------
function MX.balance(shop)
    local ok, bal = MX.ext('qb-management', 'GetLedgerBalance', 'job', shop, Config.Shop.ledger)
    if ok then return tonumber(bal) or 0 end
    return nil
end

--- delta > 0 pays into the shop account, < 0 takes out. Returns true, receipt
function MX.ledger(shop, delta, kind, reason, cid)
    local ok, res, receipt = MX.ext('qb-management', 'ApplyLedgerTransaction', 'job', shop, Config.Shop.ledger, delta, kind, (reason or ''):sub(1, 150), cid)
    if not ok or not res then return false end
    return true, receipt
end

-- ---------------------------------------------------------------------------
--  audit + Discord
-- ---------------------------------------------------------------------------
function MX.audit(src, action, shop, target, detail)
    local actor, cid = 'system', nil
    local P = src and MX.player(src)
    if P then actor, cid = ('%s (%s)'):format(MX.name(P), P.PlayerData.citizenid), P.PlayerData.citizenid end
    local d = detail
    if type(d) == 'table' then
        local ok, enc = pcall(json.encode, d)
        d = ok and enc or tostring(d)
    end
    d = d and tostring(d):sub(1, 1500) or ''
    MySQL.insert('INSERT INTO vbrp_mech_audit (actor, actor_cid, shop, action, target, detail) VALUES (?, ?, ?, ?, ?, ?)',
        { actor, cid or '', shop or '', action:sub(1, 40), target and tostring(target):sub(1, 80) or '', d })
    MX.ext('vbrp-economy', 'Log', 'admin', 'Mechanic: ' .. action, {
        { name = 'Who', value = actor, inline = true },
        { name = 'Shop', value = tostring(shop or '-'), inline = true },
        { name = 'Target', value = tostring(target or '-'), inline = true },
        { name = 'Detail', value = (d ~= '' and d or '-'):sub(1, 900), inline = false },
    }, 3447003)
end

-- ---------------------------------------------------------------------------
--  vehicle in front of / belonging to a player
-- ---------------------------------------------------------------------------
--- Validates a vehicle claimed by a client: it exists, its plate matches and it is within `maxDist` of the player.
function MX.vehicleNear(src, netId, plate, maxDist)
    if type(netId) ~= 'number' then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil end
    local ped = GetPlayerPed(src)
    if ped == 0 then return nil end
    if #(GetEntityCoords(ent) - GetEntityCoords(ped)) > (maxDist or 12.0) then return nil end
    local actual = MX.plate(GetVehicleNumberPlateText(ent) or '')
    if not actual or actual ~= plate then return nil end
    return ent
end

-- ---------------------------------------------------------------------------
--  dispatcher: one callback, fixed action whitelist, every call re-checks the player
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-mechanic:cb:call', function(src, cb, action, payload)
    if type(action) ~= 'string' or type(payload) ~= 'table' then return cb({ ok = false, error = 'bad_request' }) end
    local P = MX.player(src)
    if not P then return cb({ ok = false, error = 'no_player' }) end
    local rl = Config.RateLimit
    if not MX.rate(src, 'general', rl.general.window, rl.general.max) then return cb({ ok = false, error = 'rate_limited' }) end
    local fn = MX.A[action]
    if not fn then
        fn = MX.W[action]
        if not fn then return cb({ ok = false, error = 'unknown_action' }) end
        if not MX.rate(src, 'write', rl.write.window, rl.write.max) then return cb({ ok = false, error = 'rate_limited' }) end
    end
    MX.WaitReady()
    local ok, res = pcall(fn, src, payload, P)
    if not ok then
        print(('^1[vbrp-mechanic] action %s failed: %s^7'):format(action, tostring(res)))
        return cb({ ok = false, error = 'server_error' })
    end
    cb(res)
end)
