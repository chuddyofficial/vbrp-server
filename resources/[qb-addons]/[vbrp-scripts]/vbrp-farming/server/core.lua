-- ============================================================================
--  vbrp-farming  -  server core (shared helpers for both careers)
--  Nonce model: the client asks to START a task (server validates, issues a one-time nonce + duration),
--  runs the progress bar, then reports "finished" with that nonce. The server accepts it only when
--    - the nonce is the player's active one and of the same action,
--    - at least duration * minElapsedFactor has passed on the SERVER clock (and not more than ttl),
--    - the finisher re-validates job/duty, position and inventory/stock itself.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

VF = {}
VF.QBCore = QBCore
VF.Finishers = {}   -- [action] = function(src, entry, arg)  registered by the career modules
VF.Cancelers = {}   -- [action] = function(src, entry)       optional cleanup when a task is cancelled/dropped

local Active  = {}  -- [src] = { nonce, action, startedAt (ms), duration (ms), extra }
local rate    = {}  -- [src][kind] = ms
local payouts = {}  -- [citizenid][bucket] = { { t, a }, ... }
local nonceSeq = 0

-- ---------------------------------------------------------------------------
--  Small helpers
-- ---------------------------------------------------------------------------
function VF.Dbg(...)
    if Config.Debug then print('^3[vbrp-farming]^0', ...) end
end

function VF.Notify(src, msg, nType, ms)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', ms or 6000)
end

function VF.Finite(n)
    return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

function VF.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function VF.Chance(p) return math.random() < (p or 0) end
function VF.RandInt(a, b) return math.random(math.floor(a), math.floor(b)) end
function VF.Round(n) return math.floor(n + 0.5) end

function VF.RateLimited(src, kind, ms)
    local now = GetGameTimer()
    local bucket = rate[src]
    if not bucket then bucket = {}; rate[src] = bucket end
    if bucket[kind] and now - bucket[kind] < (ms or Config.Anti.requestGapMs) then return true end
    bucket[kind] = now
    return false
end

-- Deterministic pseudo random stream from a string (daily demand / contracts: identical after a restart)
function VF.Seeded(str)
    local h = 2166136261
    for i = 1, #str do
        h = (h ~ str:byte(i)) * 16777619 % 4294967296
    end
    local state = h
    return function()
        state = (state * 1664525 + 1013904223) % 4294967296
        return state / 4294967296
    end
end

function VF.Today() return os.date('%Y-%m-%d') end

-- ---------------------------------------------------------------------------
--  Player checks
-- ---------------------------------------------------------------------------
--- Player must hold `jobName`, be on duty and be alive/free. Returns Player or nil, message.
function VF.GetWorker(src, jobName)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, Config.Messages.notOnDuty end
    local job = Player.PlayerData.job
    if not job or job.name ~= jobName or not job.onduty then return nil, Config.Messages.notOnDuty end
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return nil, Config.Messages.notOnDuty end
    return Player
end

function VF.PedCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped), ped
end

--- Server position check: 2D distance <= radius + slack and vertical tolerance. `point` needs x, y (z optional).
function VF.Near(src, point, radius)
    local c = VF.PedCoords(src)
    if not c then return false end
    local dx, dy = c.x - point.x, c.y - point.y
    if math.sqrt(dx * dx + dy * dy) > (radius or 3.0) + Config.Anti.distSlack then return false end
    if point.z and math.abs(c.z - point.z) > Config.Anti.zTolerance then return false end
    return true
end

function VF.OnFoot(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return GetVehiclePedIsIn(ped, false) == 0
end

-- ---------------------------------------------------------------------------
--  Nonces (one active task per player)
-- ---------------------------------------------------------------------------
local function newNonce()
    nonceSeq = nonceSeq + 1
    return ('%x%06x%06x'):format(nonceSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end

local function activeFor(src)
    local a = Active[src]
    if a and GetGameTimer() > a.startedAt + a.duration + Config.Anti.nonceTtlExtraSec * 1000 then
        local cancel = VF.Cancelers[a.action]
        Active[src] = nil
        if cancel then pcall(cancel, src, a) end
        return nil
    end
    return a
end
VF.ActiveFor = activeFor

--- Returns nonce, or nil + message when the player already has a task running.
function VF.IssueNonce(src, action, duration, extra)
    if activeFor(src) then return nil, Config.Messages.busy end
    local nonce = newNonce()
    Active[src] = { nonce = nonce, action = action, startedAt = GetGameTimer(), duration = math.floor(duration), extra = extra or {} }
    return nonce
end

function VF.NonceAlive(src, nonce)
    local a = activeFor(src)
    return a ~= nil and a.nonce == nonce
end

--- Consumes the nonce. Returns entry, or nil + reason.
function VF.Redeem(src, nonce, action)
    local a = activeFor(src)
    if not a or type(nonce) ~= 'string' or a.nonce ~= nonce or a.action ~= action then return nil, 'nonce' end
    local elapsed = GetGameTimer() - a.startedAt
    Active[src] = nil
    if elapsed < a.duration * Config.Anti.minElapsedFactor then
        VF.Dbg(('finish too early from %s (%d of %d ms)'):format(src, elapsed, a.duration))
        return nil, 'early'
    end
    return a
end

function VF.ClearActive(src)
    local a = Active[src]
    Active[src] = nil
    if a and VF.Cancelers[a.action] then pcall(VF.Cancelers[a.action], src, a) end
end

-- Generic client -> server events
RegisterNetEvent('vbrp-farming:finish', function(nonce, arg)
    local src = source
    if VF.RateLimited(src, 'finish', 150) then return end
    local a = activeFor(src)
    if not a or type(nonce) ~= 'string' or a.nonce ~= nonce then return end
    local fn = VF.Finishers[a.action]
    if not fn then return end
    local entry, why = VF.Redeem(src, nonce, a.action)
    if not entry then
        if why == 'early' then VF.Notify(src, Config.Messages.tooSoon, 'error', 3000) end
        return
    end
    local ok, err = pcall(fn, src, entry, arg == true)
    if not ok then print(('^1[vbrp-farming] %s finisher failed for %s: %s^0'):format(a.action, src, tostring(err))) end
end)

RegisterNetEvent('vbrp-farming:cancel', function(nonce)
    local src = source
    local a = Active[src]
    if not a or a.nonce ~= nonce then return end
    VF.ClearActive(src)
end)

AddEventHandler('playerDropped', function()
    local src = source
    VF.ClearActive(src)
    rate[src] = nil
end)

-- ---------------------------------------------------------------------------
--  Money
-- ---------------------------------------------------------------------------
local function capUsed(cid, bucket)
    local byBucket = payouts[cid]
    local list = byBucket and byBucket[bucket]
    local used = 0
    if list then
        local cutoff = os.time() - 3600
        local keep = {}
        for _, row in ipairs(list) do
            if row.t >= cutoff then keep[#keep + 1] = row; used = used + row.a end
        end
        byBucket[bucket] = keep
    end
    return used
end

function VF.CapLeft(cid, bucket, cap)
    return math.max(0, cap - capUsed(cid, bucket))
end

--- Pays `amount` cash capped by what is left of the rolling hourly allowance. Returns the amount paid (0 when capped).
function VF.PayCapped(src, cid, bucket, cap, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return 0 end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return 0 end
    local left = VF.CapLeft(cid, bucket, cap)
    if left <= 0 then return 0 end
    if amount > left then amount = left end
    if not Player.Functions.AddMoney('cash', amount, reason or 'vbrp-farming') then return 0 end
    local byBucket = payouts[cid]
    if not byBucket then byBucket = {}; payouts[cid] = byBucket end
    local list = byBucket[bucket]
    if not list then list = {}; byBucket[bucket] = list end
    list[#list + 1] = { t = os.time(), a = amount }
    return amount
end

--- Takes cash first, then bank. Returns true when the full amount was taken.
function VF.Charge(src, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return true end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return false end
    for _, account in ipairs({ 'cash', 'bank' }) do
        local have = tonumber(Player.PlayerData.money[account]) or 0
        if have >= amount and Player.Functions.RemoveMoney(account, amount, reason or 'vbrp-farming') then return true end
    end
    return false
end

--- Fine: bank first, then cash; takes what is available up to `amount` (never errors). Returns the amount taken.
function VF.Fine(src, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return 0 end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return 0 end
    local taken = 0
    for _, account in ipairs({ 'bank', 'cash' }) do
        local want = amount - taken
        if want <= 0 then break end
        local have = math.floor(tonumber(Player.PlayerData.money[account]) or 0)
        local part = math.min(have, want)
        if part > 0 and Player.Functions.RemoveMoney(account, part, reason or 'vbrp-farming:fine') then taken = taken + part end
    end
    return taken
end

-- ---------------------------------------------------------------------------
--  Inventory (qb-inventory exports; Player.Functions has no inventory methods on this server)
-- ---------------------------------------------------------------------------
local INV = 'qb-inventory'

function VF.Count(src, item)
    local ok, n = pcall(function() return exports[INV]:GetItemCount(src, item) end)
    return ok and tonumber(n) or 0
end

function VF.Has(src, item, amount)
    local ok, r = pcall(function() return exports[INV]:HasItem(src, item, amount or 1) end)
    return ok and r == true
end

function VF.CanCarry(src, item, amount)
    local ok, r = pcall(function() return exports[INV]:CanAddItem(src, item, amount or 1) end)
    return ok and r == true
end

function VF.Give(src, item, amount, reason)
    if amount <= 0 then return true end
    local ok, r = pcall(function() return exports[INV]:AddItem(src, item, amount, false, false, reason or 'vbrp-farming') end)
    return ok and r == true
end

function VF.Take(src, item, amount, reason)
    if amount <= 0 then return true end
    local ok, r = pcall(function() return exports[INV]:RemoveItem(src, item, amount, false, reason or 'vbrp-farming') end)
    return ok and r == true
end

-- ---------------------------------------------------------------------------
--  vbrp-careers (optional)
-- ---------------------------------------------------------------------------
local function careersUp()
    return GetResourceState('vbrp-careers') == 'started'
end

function VF.RegisterCareer(key, def)
    local clean = { label = def.label, job = def.job, levels = {} }
    for i, lv in ipairs(def.levels) do
        clean.levels[i] = { xp = lv.xp, title = lv.title, payMult = lv.payMult, grade = lv.grade }
    end
    local function register()
        if not careersUp() then return end
        local ok, err = pcall(function() return exports['vbrp-careers']:RegisterCareer(key, clean) end)
        if not ok then print(('^3[vbrp-farming] RegisterCareer(%s) failed: %s^0'):format(key, tostring(err))) end
    end
    AddEventHandler('vbrp-careers:server:ready', register)
    register()
end

function VF.AddXP(src, key, amount)
    if not careersUp() or not amount or amount == 0 then return end
    pcall(function() exports['vbrp-careers']:AddXP(src, key, amount) end)
end

--- Returns the 1-based level (1 when vbrp-careers is not running) clamped to #levels.
function VF.Level(src, key, levels)
    local level = 1
    if careersUp() then
        local ok, p = pcall(function() return exports['vbrp-careers']:GetProgress(src, key) end)
        if ok and type(p) == 'table' and tonumber(p.level) then level = math.floor(p.level) end
    end
    return VF.Clamp(level, 1, #levels), levels[VF.Clamp(level, 1, #levels)]
end

function VF.PayMult(src, key)
    if not careersUp() then return 1.0 end
    local ok, m = pcall(function() return exports['vbrp-careers']:GetPayMult(src, key) end)
    if ok and type(m) == 'number' and m > 0 then return m end
    return 1.0
end

-- Callback wrapper: the handler returns up to 4 values (ok, a, b, c); errors become a generic failure
function VF.Callback(name, handler)
    QBCore.Functions.CreateCallback(name, function(src, cb, ...)
        local args = { ... }
        local ok, a, b, c, d = pcall(function() return handler(src, table.unpack(args)) end)
        if not ok then
            print(('^1[vbrp-farming] callback %s failed: %s^0'):format(name, tostring(a)))
            return cb(false, Config.Messages.error)
        end
        cb(a, b, c, d)
    end)
end

-- ---------------------------------------------------------------------------
--  Database bootstrap (CREATE TABLE IF NOT EXISTS: sql/install.sql holds the same statements)
-- ---------------------------------------------------------------------------
VF.DbReady = false
VF.OnDbReady = {}

CreateThread(function()
    local statements = {
        [[CREATE TABLE IF NOT EXISTS `vbrp_winery_batches` (
            `id`         INT NOT NULL AUTO_INCREMENT,
            `citizenid`  VARCHAR(50) NOT NULL,
            `quality`    TINYINT UNSIGNED NOT NULL,
            `bottles`    TINYINT UNSIGNED NOT NULL,
            `status`     VARCHAR(12) NOT NULL DEFAULT 'pressed',
            `pressed_at` BIGINT NOT NULL,
            `ready_at`   BIGINT NULL,
            PRIMARY KEY (`id`),
            KEY `idx_owner_status` (`citizenid`, `status`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_winery_contracts` (
            `day`       DATE NOT NULL,
            `idx`       TINYINT UNSIGNED NOT NULL,
            `fulfilled` SMALLINT UNSIGNED NOT NULL DEFAULT 0,
            PRIMARY KEY (`day`, `idx`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_vendor_stock` (
            `id`         INT NOT NULL AUTO_INCREMENT,
            `citizenid`  VARCHAR(50) NOT NULL,
            `item`       VARCHAR(32) NOT NULL,
            `qty`        INT NOT NULL,
            `expires_at` BIGINT NOT NULL DEFAULT 0,
            PRIMARY KEY (`id`),
            KEY `idx_owner` (`citizenid`, `item`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_vendor_permits` (
            `citizenid`  VARCHAR(50) NOT NULL,
            `expires_at` BIGINT NOT NULL,
            PRIMARY KEY (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    }
    for _, sql in ipairs(statements) do MySQL.query.await(sql) end
    VF.DbReady = true
    for _, fn in ipairs(VF.OnDbReady) do
        local ok, err = pcall(fn)
        if not ok then print('^1[vbrp-farming] startup hook failed: ' .. tostring(err) .. '^0') end
    end
    print('^2[vbrp-farming] database ready^0')
end)

function VF.WhenDbReady(fn)
    if VF.DbReady then fn() else VF.OnDbReady[#VF.OnDbReady + 1] = fn end
end
