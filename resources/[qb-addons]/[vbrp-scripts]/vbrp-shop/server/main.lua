-- vbrp-shop server. Everything authoritative lives here: prices, promos, stock, limits, requirements, grants.
-- The NUI/client only sends intent: { id, qty, currency }. Any price/total sent by a client is treated as tampering.
local QBCore = exports['qb-core']:GetCoreObject()

local RES = GetCurrentResourceName()
local ready = false
local busy = {}       -- citizenid -> true while a purchase is running (prevents double-spend races)
local redeemed = {}   -- citizenid -> { [promoId] = true } (promo codes redeemed this session)

local CATEGORIES = { packages = true, items = true, mining = true, civilian = true, xp = true, reputation = true, boosters = true, special = true }
local KINDS = { item = true, package = true, booster = true, xp = true, rep = true, special = true }
local RARITIES = { common = true, uncommon = true, rare = true, legendary = true }
local BOOSTER_KINDS = { xp = true, rep = true, mining_luck = true }
local XP_CHUNK, REP_CHUNK = 500, 25 -- vbrp-economy per-call caps

-- ---------------------------------------------------------------- helpers
local function Eco(name, ...)
    local ok, a, b, c = pcall(function(...) return exports['vbrp-economy'][name](exports['vbrp-economy'], ...) end, ...)
    if not ok then
        print(('^1[vbrp-shop]^7 vbrp-economy:%s failed: %s'):format(name, tostring(a)))
        return nil
    end
    return a, b, c
end

local function Log(title, fields, color)
    Eco('Log', 'store', title, fields, color or 3447003)
end

local function Flag(src, code, detail, sev)
    Eco('Flag', src, code, detail, sev or 2)
end

local function isInt(n, lo, hi)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge and n % 1 == 0 and n >= lo and n <= hi
end

local function jdecode(s)
    if type(s) == 'table' then return s end
    if type(s) ~= 'string' or s == '' then return {} end
    local ok, t = pcall(json.decode, s)
    return (ok and type(t) == 'table') and t or {}
end

local function shopEnabled()
    local v = Eco('GetSetting', 'shop.enabled', true)
    if v == nil then return true end
    if v == false or v == 0 or v == '0' or v == 'false' then return false end
    return true
end

local function itemLabel(name)
    local it = QBCore.Shared.Items[name]
    return it and it.label or name
end

local function itemWeight(name)
    local it = QBCore.Shared.Items[name]
    return it and tonumber(it.weight) or 0
end

local function cleanStr(s, max)
    if type(s) ~= 'string' then return '' end
    s = s:gsub('[%c]', ' ')
    return s:sub(1, max)
end

-- ---------------------------------------------------------------- schema + seed
local SCHEMA = {
    [[CREATE TABLE IF NOT EXISTS `vbrp_shop_products` (
  `id` INT NOT NULL AUTO_INCREMENT, `sku` VARCHAR(64) NOT NULL, `kind` VARCHAR(16) NOT NULL DEFAULT 'item',
  `name` VARCHAR(100) NOT NULL, `description` VARCHAR(600) NOT NULL DEFAULT '', `category` VARCHAR(24) NOT NULL DEFAULT 'items',
  `rarity` VARCHAR(16) NOT NULL DEFAULT 'common', `price` INT NOT NULL DEFAULT 0, `price_cash` INT NULL, `image` VARCHAR(64) NULL,
  `payload` LONGTEXT NULL, `req_level` INT NOT NULL DEFAULT 0, `req_track` VARCHAR(24) NULL, `req_rep` INT NOT NULL DEFAULT 0,
  `stock` INT NULL, `per_player_limit` INT NULL, `active` TINYINT(1) NOT NULL DEFAULT 1, `featured` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (`id`), UNIQUE KEY `uq_sku` (`sku`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `vbrp_shop_promos` (
  `id` INT NOT NULL AUTO_INCREMENT, `code` VARCHAR(32) NULL, `title` VARCHAR(100) NOT NULL, `discount_pct` INT NOT NULL DEFAULT 0,
  `product_id` INT NULL, `category` VARCHAR(24) NULL, `starts_at` DATETIME NULL, `ends_at` DATETIME NULL, `active` TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (`id`), KEY `idx_code` (`code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `vbrp_shop_purchases` (
  `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(50) NOT NULL, `product_id` INT NOT NULL, `sku` VARCHAR(64) NOT NULL,
  `qty` INT NOT NULL DEFAULT 1, `unit_price` INT NOT NULL DEFAULT 0, `total` INT NOT NULL DEFAULT 0, `promo_id` INT NULL,
  `status` VARCHAR(16) NOT NULL DEFAULT 'completed', `currency` VARCHAR(8) NOT NULL DEFAULT 'coins', `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`), KEY `idx_cid` (`citizenid`), KEY `idx_prod` (`product_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
}

local INSERT_PRODUCT = [[INSERT IGNORE INTO vbrp_shop_products
 (sku, kind, name, description, category, rarity, price, price_cash, image, payload, req_level, req_track, req_rep, stock, per_player_limit, active, featured)
 VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)]]

local UPSERT_PRODUCT = (INSERT_PRODUCT:gsub('INSERT IGNORE', 'INSERT', 1))

local function seedIfEmpty()
    local c = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_shop_products') or 0
    if c > 0 then return end
    local n = 0
    for _, p in ipairs(ShopSeed or {}) do
        MySQL.insert.await(INSERT_PRODUCT, {
            p.sku, p.kind, p.name, p.description or '', p.category or 'items', p.rarity or 'common', p.price, p.price_cash, p.image,
            json.encode(p.payload or {}), p.req_level or 0, p.req_track, p.req_rep or 0, p.stock, p.per_player_limit, 1, p.featured or 0,
        })
        n = n + 1
    end
    for _, pr in ipairs(ShopSeedPromos or {}) do
        MySQL.insert.await(
            'INSERT INTO vbrp_shop_promos (code, title, discount_pct, product_id, category, starts_at, ends_at, active) VALUES (?,?,?,?,?, NOW(), DATE_ADD(NOW(), INTERVAL ? DAY), 1)',
            { pr.code, pr.title, pr.discount_pct, pr.product_id, pr.category, pr.days or 14 })
    end
    print(('^2[vbrp-shop]^7 seeded %d products'):format(n))
end

CreateThread(function()
    for _, q in ipairs(SCHEMA) do MySQL.query.await(q) end
    -- upgrade path for tables created before the currency column existed
    local hasCur = MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbrp_shop_purchases' AND COLUMN_NAME = 'currency']])
    if (tonumber(hasCur) or 0) == 0 then MySQL.query.await("ALTER TABLE vbrp_shop_purchases ADD COLUMN currency VARCHAR(8) NOT NULL DEFAULT 'coins'") end
    seedIfEmpty()
    ready = true
    print('^2[vbrp-shop]^7 ready')
end)

-- ---------------------------------------------------------------- payload handling
-- Normalise any product payload into { items={{name,amount}}, xp={{track,amount}}, rep={{track,amount}}, booster={kind,multiplier,minutes}, coins=n }
-- Returns nil, reason when invalid (so a mis-edited DB row can never charge a player for nothing).
local function normalizeGrants(kind, payload)
    payload = jdecode(payload)
    local g = { items = {}, xp = {}, rep = {} }
    for _, it in ipairs(payload.items or {}) do
        if type(it) ~= 'table' or type(it.name) ~= 'string' or not QBCore.Shared.Items[it.name] then return nil, 'unknown item ' .. tostring(it and it.name) end
        local a = tonumber(it.amount) or 1
        if not isInt(a, 1, 500) then return nil, 'bad item amount' end
        g.items[#g.items + 1] = { name = it.name, amount = a }
    end
    local function track(list, src, label)
        for _, x in ipairs(src or {}) do
            if type(x) ~= 'table' or not Config.TrackNames[x.track or ''] then return false, 'bad ' .. label .. ' track' end
            if not isInt(tonumber(x.amount) or 0, 1, 100000) then return false, 'bad ' .. label .. ' amount' end
            list[#list + 1] = { track = x.track, amount = tonumber(x.amount) }
        end
        return true
    end
    if kind == 'xp' and payload.track then
        local ok, e = track(g.xp, { { track = payload.track, amount = payload.amount } }, 'xp'); if not ok then return nil, e end
    end
    if kind == 'rep' and payload.track then
        local ok, e = track(g.rep, { { track = payload.track, amount = payload.amount } }, 'rep'); if not ok then return nil, e end
    end
    local ok, e = track(g.xp, payload.xp, 'xp'); if not ok then return nil, e end
    ok, e = track(g.rep, payload.rep, 'rep'); if not ok then return nil, e end
    if payload.booster ~= nil then
        local b = payload.booster
        if type(b) ~= 'table' or not BOOSTER_KINDS[b.kind or ''] then return nil, 'bad booster kind' end
        local m, mins = tonumber(b.multiplier), tonumber(b.minutes)
        if not m or m ~= m or m < 1 or m > 5 or not isInt(mins or 0, 1, 1440) then return nil, 'bad booster values' end
        g.booster = { kind = b.kind, multiplier = m, minutes = mins }
    end
    if payload.coins ~= nil then
        if not isInt(tonumber(payload.coins) or 0, 1, 50000) then return nil, 'bad coins' end
        g.coins = tonumber(payload.coins)
    end
    if #g.items == 0 and #g.xp == 0 and #g.rep == 0 and not g.booster and not g.coins then return nil, 'empty payload' end
    return g
end

local function maxQtyFor(row, g)
    local p = jdecode(row.payload)
    local m = tonumber(p.max_qty)
    if m and isInt(m, 1, 99) then return m end
    if row.kind == 'item' then return Config.MaxQtyDefault end
    return Config.MaxQtyOther
end

-- ---------------------------------------------------------------- promos
local function loadPromos()
    return MySQL.query.await([[SELECT id, code, title, discount_pct, product_id, category,
        UNIX_TIMESTAMP(starts_at) AS starts_ts, UNIX_TIMESTAMP(ends_at) AS ends_ts, active
        FROM vbrp_shop_promos WHERE active = 1 AND (starts_at IS NULL OR starts_at <= NOW()) AND (ends_at IS NULL OR ends_at >= NOW())]]) or {}
end

local function promoApplies(pr, row, cid)
    if pr.code and pr.code ~= '' then
        if not (redeemed[cid] and redeemed[cid][pr.id]) then return false end
    end
    if pr.product_id then return pr.product_id == row.id end
    if pr.category and pr.category ~= '' then return pr.category == row.category end
    return true
end

-- best single discount (no stacking)
local function bestPromo(promos, row, cid)
    local best
    for _, pr in ipairs(promos) do
        local pct = tonumber(pr.discount_pct) or 0
        if pct > 0 and pct <= 90 and promoApplies(pr, row, cid) then
            if not best or pct > best.discount_pct then best = pr end
        end
    end
    return best
end

local function discounted(price, pct)
    if not price then return nil end
    if not pct or pct <= 0 then return price end
    local v = math.floor(price * (100 - pct) / 100 + 0.5)
    if price > 0 and v < 1 then v = 1 end
    return v
end

-- ---------------------------------------------------------------- discount perks (vbrp-progression, optional)
-- One-use shop_discount perks. Everything is pcall-wrapped so the shop works when vbrp-progression is stopped.
local function bestPerk(src)
    local ok, list = pcall(function() return exports['vbrp-progression']:GetPerks(src, 'shop_discount') end)
    if not ok or type(list) ~= 'table' then return nil end
    local best
    for _, p in ipairs(list) do
        local pct = tonumber(p.data and p.data.pct)
        if pct and pct >= 1 and pct <= 90 and pct % 1 == 0 and isInt(p.id, 1, 2147483647) and (not best or pct > best.pct) then
            best = { id = p.id, pct = pct, label = p.label, expiresAt = p.expiresAt }
        end
    end
    return best
end

-- ---------------------------------------------------------------- catalogue for the UI
local function lockInfo(row, prog)
    local trk = row.req_track
    if (row.req_level or 0) > 0 then
        local t = trk or 'general'
        local lv = prog[t] and prog[t].level or 0
        if lv < row.req_level then
            return ('Requires %s level %d (you are %d)'):format(Config.TrackNames[t] or t, row.req_level, lv)
        end
    end
    if (row.req_rep or 0) > 0 then
        local t = trk or 'general'
        local rp = prog[t] and prog[t].rep or 0
        if rp < row.req_rep then
            return ('Requires %s reputation %d (you have %d)'):format(Config.TrackNames[t] or t, row.req_rep, rp)
        end
    end
    return nil
end

local function playerProgress(src)
    local out = {}
    local prof = Eco('GetProfile', src)
    for track in pairs(Config.TrackNames) do
        local p = Eco('GetProgress', src, track)
        out[track] = { level = p and p.level or 0, xp = p and p.xp or 0, rep = p and p.rep or 0, repTier = p and p.repTier or nil, nextLevelXp = p and p.nextLevelXp or nil }
    end
    return out, prof
end

local function purchasedCounts(cid)
    local rows = MySQL.query.await("SELECT product_id, SUM(qty) AS q FROM vbrp_shop_purchases WHERE citizenid = ? AND status = 'completed' GROUP BY product_id", { cid }) or {}
    local m = {}
    for _, r in ipairs(rows) do m[r.product_id] = tonumber(r.q) or 0 end
    return m
end

local function decorate(row, promos, prog, bought, cid)
    local g = normalizeGrants(row.kind, row.payload)
    local pr = bestPromo(promos, row, cid)
    local pct = pr and pr.discount_pct or 0
    local lock = lockInfo(row, prog)
    local limit = row.per_player_limit
    local maxq = maxQtyFor(row, g)
    local left = limit and math.max(0, limit - (bought[row.id] or 0)) or nil
    local contents = { items = {}, xp = {}, rep = {} }
    if g then
        for _, it in ipairs(g.items) do contents.items[#contents.items + 1] = { name = it.name, label = itemLabel(it.name), amount = it.amount } end
        for _, x in ipairs(g.xp) do contents.xp[#contents.xp + 1] = { track = x.track, label = Config.TrackNames[x.track], amount = x.amount } end
        for _, x in ipairs(g.rep) do contents.rep[#contents.rep + 1] = { track = x.track, label = Config.TrackNames[x.track], amount = x.amount } end
        contents.booster = g.booster
        contents.coins = g.coins
    end
    local reqTrack = row.req_track or (((row.req_level or 0) > 0 or (row.req_rep or 0) > 0) and 'general' or nil)
    return {
        id = row.id, sku = row.sku, kind = row.kind, name = row.name, description = row.description, category = row.category, rarity = row.rarity,
        image = row.image, price = discounted(row.price, pct), basePrice = row.price,
        priceCash = row.price_cash and discounted(row.price_cash, pct) or nil, baseCash = row.price_cash,
        discountPct = pct, promoId = pr and pr.id or nil, promoTitle = pr and pr.title or nil, promoEnds = pr and pr.ends_ts or nil,
        contents = contents, tags = jdecode(row.payload).tags or {},
        reqLevel = row.req_level or 0, reqRep = row.req_rep or 0, reqTrack = reqTrack, reqTrackLabel = reqTrack and Config.TrackNames[reqTrack] or nil,
        locked = lock ~= nil, lockReason = lock,
        stock = row.stock, limit = limit, left = left, bought = bought[row.id] or 0, maxQty = maxq,
        soldOut = (row.stock ~= nil and row.stock <= 0) or (left ~= nil and left <= 0),
        featured = row.featured == 1 or row.featured == true, valid = g ~= nil,
        createdTs = row.created_ts,
    }
end

local function buildCatalog(src, Player)
    local cid = Player.PlayerData.citizenid
    local rows = MySQL.query.await('SELECT *, UNIX_TIMESTAMP(created_at) AS created_ts FROM vbrp_shop_products WHERE active = 1 ORDER BY featured DESC, id ASC') or {}
    local promos = loadPromos()
    local prog, prof = playerProgress(src)
    local bought = purchasedCounts(cid)
    local products = {}
    for _, row in ipairs(rows) do
        local d = decorate(row, promos, prog, bought, cid)
        if d.valid then products[#products + 1] = d end
    end
    local promoOut = {}
    for _, pr in ipairs(promos) do
        promoOut[#promoOut + 1] = {
            id = pr.id, title = pr.title, pct = pr.discount_pct, category = pr.category, productId = pr.product_id, ends = pr.ends_ts,
            needsCode = (pr.code and pr.code ~= '') and true or false, active = (not pr.code or pr.code == '' or (redeemed[cid] and redeemed[cid][pr.id])) and true or false,
        }
    end
    local boosters = {}
    for _, b in ipairs(Eco('GetBoosters', src) or {}) do
        boosters[#boosters + 1] = { kind = b.kind, multiplier = b.multiplier, remaining = b.remaining }
    end
    local money = Player.PlayerData.money or {}
    return {
        enabled = true, perk = bestPerk(src),
        coins = Eco('GetCoins', src) or 0,
        cash = money.cash or 0,
        player = { name = (Player.PlayerData.charinfo and (Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname)) or 'Citizen' },
        progress = prog, boosters = boosters, promos = promoOut, products = products,
        trackNames = Config.TrackNames,
    }
end

-- ---------------------------------------------------------------- callbacks: catalogue / history / redeem
QBCore.Functions.CreateCallback('vbrp-shop:cb:catalog', function(src, cb)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not ready then return cb({ enabled = false, error = 'not_ready' }) end
    if not Eco('RateLimit', src, 'shop:catalog', Config.CatalogRateLimit.window, Config.CatalogRateLimit.max) then return cb({ enabled = false, error = 'rate' }) end
    if not shopEnabled() then return cb({ enabled = false, error = 'disabled' }) end
    cb(buildCatalog(src, Player))
end)

QBCore.Functions.CreateCallback('vbrp-shop:cb:history', function(src, cb)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not ready then return cb({}) end
    if not Eco('RateLimit', src, 'shop:history', Config.CatalogRateLimit.window, Config.CatalogRateLimit.max) then return cb({}) end
    local rows = MySQL.query.await([[SELECT p.id, p.product_id, p.sku, p.qty, p.unit_price, p.total, p.promo_id, p.status, p.currency, UNIX_TIMESTAMP(p.created_at) AS ts,
        pr.name, pr.image, pr.rarity, pr.kind FROM vbrp_shop_purchases p LEFT JOIN vbrp_shop_products pr ON pr.id = p.product_id
        WHERE p.citizenid = ? ORDER BY p.id DESC LIMIT ?]], { Player.PlayerData.citizenid, Config.HistoryLimit }) or {}
    cb(rows)
end)

QBCore.Functions.CreateCallback('vbrp-shop:cb:redeem', function(src, cb, code)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not ready then return cb({ ok = false, message = 'Shop not ready.' }) end
    if not Eco('RateLimit', src, 'shop:redeem', 60, 6) then return cb({ ok = false, message = 'Too many attempts. Wait a minute.' }) end
    if type(code) ~= 'string' then Flag(src, 'shop_tamper', 'redeem non-string', 1) return cb({ ok = false, message = 'Invalid code.' }) end
    code = code:gsub('^%s+', ''):gsub('%s+$', ''):upper()
    if #code < 3 or #code > 32 or code:find('[^%w_%-]') then return cb({ ok = false, message = 'That code is not valid.' }) end
    local cid = Player.PlayerData.citizenid
    for _, pr in ipairs(loadPromos()) do
        if pr.code and pr.code:upper() == code then
            redeemed[cid] = redeemed[cid] or {}
            if redeemed[cid][pr.id] then return cb({ ok = false, message = 'Code already active on your account.' }) end
            redeemed[cid][pr.id] = true
            Log('Promo code redeemed', { { name = 'Player', value = cid, inline = true }, { name = 'Code', value = code, inline = true }, { name = 'Discount', value = pr.discount_pct .. '%', inline = true } })
            return cb({ ok = true, message = ('%s unlocked: %d%% off.'):format(pr.title, pr.discount_pct), catalog = buildCatalog(src, Player) })
        end
    end
    cb({ ok = false, message = 'That code is not valid or has expired.' })
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    if P then busy[P.PlayerData.citizenid] = nil end
end)

-- ---------------------------------------------------------------- purchase
local MESSAGES = {
    disabled = 'The shop is currently closed.', not_ready = 'The shop is starting up. Try again in a moment.', rate = 'Slow down a little.',
    busy = 'Another purchase is still processing.', bad_request = 'Invalid request.', unknown_product = 'That product is not available.',
    product_invalid = 'This product is misconfigured. Please report it to staff.', locked = 'You do not meet the requirements for this product.',
    sold_out = 'Sold out.', limit = 'You have reached the purchase limit for this product.', qty = 'Invalid quantity.',
    no_space = 'Not enough inventory space for this purchase. Nothing was charged.', no_cash_price = 'This product cannot be bought with cash.',
    insufficient_coins = 'Not enough Beach Coins.', insufficient_cash = 'Not enough cash.', grant_failed = 'Delivery failed. You were refunded.',
    payment_failed = 'Payment failed. Nothing was charged.', no_perk = 'You have no discount perk available.',
}
local function fail(code, extra)
    local r = { ok = false, error = code, message = MESSAGES[code] or 'Purchase failed.' }
    if extra then for k, v in pairs(extra) do r[k] = v end end
    return r
end

-- Unique (tool) items occupy one slot per unit and are granted one unit at a time (own durability each);
-- stackable items take one slot unless the player already holds a stack.
local function canHold(src, Player, grants, qty)
    local totalWeight, slotsNeeded = 0, 0
    local owned = {}
    for _, v in pairs(Player.PlayerData.items or {}) do if v and v.name then owned[v.name] = true end end
    local counted = {}
    for _, it in ipairs(grants.items) do
        local amount = it.amount * qty
        local ok = exports['qb-inventory']:CanAddItem(src, it.name, amount) -- per-item weight/slot sanity
        if not ok then return false end
        totalWeight = totalWeight + itemWeight(it.name) * amount
        local def = QBCore.Shared.Items[it.name]
        if def and def.unique then
            slotsNeeded = slotsNeeded + amount
        elseif not owned[it.name] and not counted[it.name] then
            slotsNeeded = slotsNeeded + 1
            counted[it.name] = true
        end
    end
    -- combined checks (CanAddItem only validates one stack at a time)
    local okFree, free = pcall(function() return exports['qb-inventory']:GetFreeWeight(src) end)
    if okFree and type(free) == 'number' and totalWeight > free then return false end
    local okS, _, slotsFree = pcall(function() return exports['qb-inventory']:GetSlots(src) end)
    if okS and type(slotsFree) == 'number' and slotsNeeded > slotsFree then return false end
    return true
end

local function itemInfoFor(name)
    local def = QBCore.Shared.Items[name]
    if def and def.unique then
        local d = Config.ToolDurability[name] or 100
        return { durability = d }
    end
    return nil
end

local function grantAll(src, row, g, qty)
    local given = {}
    local function rollback()
        for _, it in ipairs(given) do pcall(function() exports['qb-inventory']:RemoveItem(src, it.name, it.amount, false, 'vbrp-shop rollback') end) end
    end
    for _, it in ipairs(g.items) do
        local amount = it.amount * qty
        local def = QBCore.Shared.Items[it.name]
        if def and def.unique then
            for _ = 1, amount do
                local ok = exports['qb-inventory']:AddItem(src, it.name, 1, false, itemInfoFor(it.name), 'vbrp-shop:' .. row.sku)
                if not ok then rollback() return false, 'item ' .. it.name end
                given[#given + 1] = { name = it.name, amount = 1 }
            end
        else
            local ok = exports['qb-inventory']:AddItem(src, it.name, amount, false, itemInfoFor(it.name), 'vbrp-shop:' .. row.sku)
            if not ok then rollback() return false, 'item ' .. it.name end
            given[#given + 1] = { name = it.name, amount = amount }
        end
    end
    local reason = 'shop:' .. row.sku
    for _, x in ipairs(g.xp) do
        local left = x.amount * qty
        while left > 0 do
            local n = math.min(left, XP_CHUNK)
            local r = Eco('AwardXP', src, x.track, n, reason)
            if not (r and r.ok) then rollback() return false, 'xp ' .. x.track end
            left = left - n
        end
    end
    for _, x in ipairs(g.rep) do
        local left = x.amount * qty
        while left > 0 do
            local n = math.min(left, REP_CHUNK)
            local r = Eco('AwardRep', src, x.track, n, reason)
            if not (r and r.ok) then rollback() return false, 'rep ' .. x.track end
            left = left - n
        end
    end
    if g.booster then
        local r = Eco('ActivateBooster', src, g.booster.kind, g.booster.multiplier, math.min(1440, g.booster.minutes * qty), 'shop:' .. row.sku)
        if not (r and r.ok) then rollback() return false, 'booster' end
    end
    if g.coins then
        local ok = Eco('AddCoins', src, g.coins * qty, reason, 'vbrp-shop')
        if not ok then rollback() return false, 'coins' end
    end
    return true
end

local function buy(src, data)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return fail('bad_request') end
    if not ready then return fail('not_ready') end
    if not shopEnabled() then return fail('disabled') end
    if not Eco('RateLimit', src, 'shop:buy', Config.BuyRateLimit.window, Config.BuyRateLimit.max) then return fail('rate') end
    local cid = Player.PlayerData.citizenid

    -- shape validation. A legitimate NUI never sends a price, total or anything beyond these three fields.
    if type(data) ~= 'table' then Flag(src, 'shop_tamper', 'non-table buy payload', 2) return fail('bad_request') end
    if data.price ~= nil or data.total ~= nil or data.unit_price ~= nil or data.unitPrice ~= nil or data.discount ~= nil then
        Flag(src, 'shop_tamper', 'client supplied price fields: ' .. json.encode({ data.price, data.total, data.unit_price, data.unitPrice, data.discount }), 2)
        return fail('bad_request')
    end
    if data.usePerk ~= nil and type(data.usePerk) ~= 'boolean' then Flag(src, 'shop_tamper', 'bad usePerk', 1) return fail('bad_request') end
    local id, qty, currency = data.id, data.qty, data.currency or 'coins'
    if not isInt(id, 1, 2147483647) then Flag(src, 'shop_tamper', 'bad product id ' .. tostring(id), 2) return fail('bad_request') end
    if not isInt(qty, 1, 9999) then Flag(src, 'shop_tamper', 'bad qty ' .. tostring(qty), 2) return fail('qty') end
    if currency ~= 'coins' and currency ~= 'cash' then Flag(src, 'shop_tamper', 'bad currency', 2) return fail('bad_request') end

    if busy[cid] then return fail('busy') end
    busy[cid] = true
    local ok, res = pcall(function()
        -- re-read everything from the database
        local row = MySQL.single.await('SELECT * FROM vbrp_shop_products WHERE id = ? AND active = 1', { id })
        if not row then return fail('unknown_product') end
        local g, why = normalizeGrants(row.kind, row.payload)
        if not g then
            Log('Shop product invalid', { { name = 'SKU', value = row.sku, inline = true }, { name = 'Reason', value = tostring(why), inline = true } }, 15158332)
            return fail('product_invalid')
        end

        local prog = {}
        for track in pairs(Config.TrackNames) do
            if track == (row.req_track or 'general') then prog[track] = Eco('GetProgress', src, track) or { level = 0, rep = 0 } end
        end
        if lockInfo(row, prog) then return fail('locked') end

        local bought = purchasedCounts(cid)[row.id] or 0
        local maxq = maxQtyFor(row, g)
        if qty > maxq then Flag(src, 'shop_tamper', ('qty %d over max %d for %s'):format(qty, maxq, row.sku), 1) return fail('qty') end
        if row.per_player_limit and bought + qty > row.per_player_limit then return fail('limit') end
        if row.stock ~= nil and row.stock < qty then return fail('sold_out') end

        local pr = bestPromo(loadPromos(), row, cid)
        local pct = pr and pr.discount_pct or 0
        -- optional one-use discount perk: stacks after the promo, chosen by the server (client only says yes/no)
        local perk
        if data.usePerk == true then
            perk = bestPerk(src)
            if not perk then return fail('no_perk') end
        end
        local function priceFor(base)
            local v = discounted(base, pct)
            if perk then v = discounted(v, perk.pct) end
            return v
        end
        local unit, payCash
        if currency == 'cash' then
            if not row.price_cash then return fail('no_cash_price') end
            unit = priceFor(row.price_cash); payCash = true
        else
            unit = priceFor(row.price)
        end
        local total = unit * qty
        if not isInt(total, 0, 2000000000) then return fail('qty') end

        -- balance pre-check (RemoveCoins/RemoveMoney remain the atomic gate)
        if payCash then
            if (Player.Functions.GetMoney('cash') or 0) < total then return fail('insufficient_cash') end
        else
            if (Eco('GetCoins', src) or 0) < total then return fail('insufficient_coins') end
        end

        -- inventory space BEFORE charging
        if #g.items > 0 and not canHold(src, Player, g, qty) then return fail('no_space') end

        -- reserve stock atomically
        local reserved = false
        if row.stock ~= nil then
            local affected = MySQL.update.await('UPDATE vbrp_shop_products SET stock = stock - ? WHERE id = ? AND stock IS NOT NULL AND stock >= ?', { qty, row.id, qty })
            if not affected or affected < 1 then return fail('sold_out') end
            reserved = true
        end
        local function releaseStock()
            if reserved then MySQL.update.await('UPDATE vbrp_shop_products SET stock = stock + ? WHERE id = ?', { qty, row.id }) reserved = false end
        end

        -- charge
        local newBalance
        if total > 0 then
            if payCash then
                if not Player.Functions.RemoveMoney('cash', total, 'vbrp-shop:' .. row.sku) then releaseStock() return fail('insufficient_cash') end
                newBalance = Player.Functions.GetMoney('cash')
            else
                local okc, bal = Eco('RemoveCoins', src, total, 'shop:' .. row.sku .. ' x' .. qty, 'vbrp-shop')
                if not okc then releaseStock() return fail('insufficient_coins') end
                newBalance = bal
            end
        end

        -- deliver; any failure refunds
        local gok, gwhy = grantAll(src, row, g, qty)
        if not gok then
            if total > 0 then
                if payCash then Player.Functions.AddMoney('cash', total, 'vbrp-shop refund')
                else Eco('AddCoins', src, total, 'shop refund ' .. row.sku, 'vbrp-shop') end
            end
            releaseStock()
            Log('Purchase FAILED (refunded)', {
                { name = 'Player', value = cid, inline = true }, { name = 'SKU', value = row.sku, inline = true },
                { name = 'Qty / Total', value = qty .. ' / ' .. total .. (payCash and ' $' or ' BC'), inline = true }, { name = 'Step', value = tostring(gwhy), inline = false },
            }, 15158332)
            return fail('grant_failed')
        end

        -- consume the perk only now that delivery succeeded
        local perkUsed = false
        if perk then
            local okp, took = pcall(function() return exports['vbrp-progression']:ConsumePerk(src, perk.id) end)
            perkUsed = okp and took == true
            if not perkUsed then
                Log('Discount perk could not be consumed', { { name = 'Player', value = cid, inline = true }, { name = 'Perk', value = tostring(perk.id), inline = true }, { name = 'SKU', value = row.sku, inline = true } }, 15158332)
            end
        end
        local pid = MySQL.insert.await('INSERT INTO vbrp_shop_purchases (citizenid, product_id, sku, qty, unit_price, total, promo_id, status, currency) VALUES (?,?,?,?,?,?,?,?,?)',
            { cid, row.id, row.sku, qty, unit, total, pr and pr.id or nil, 'completed', payCash and 'cash' or 'coins' })
        if not pid then
            Log('Purchase delivered but NOT recorded', { { name = 'Player', value = cid, inline = true }, { name = 'SKU', value = row.sku, inline = true } }, 15158332)
        end
        Eco('IncStat', src, 'shop_purchases', 1)
        Log('Shop purchase', {
            { name = 'Player', value = ('%s (%s) [%d]'):format(GetPlayerName(src) or '?', cid, src), inline = false },
            { name = 'Product', value = ('%s (%s)'):format(row.name, row.sku), inline = true },
            { name = 'Qty', value = tostring(qty), inline = true },
            { name = 'Paid', value = payCash and ('$' .. total) or (total .. ' BC'), inline = true },
            { name = 'Promo', value = pr and ('%s (-%d%%)'):format(pr.title, pct) or 'none', inline = false },
            { name = 'Perk', value = perk and ('-%d%% (perk #%d)'):format(perk.pct, perk.id) or 'none', inline = false },
        }, 5763719)

        TriggerClientEvent('vbrp:client:toast', src, 'reward', 'Purchase complete', ('%s x%d'):format(row.name, qty), 5000)
        return {
            ok = true, balance = (not payCash) and newBalance or (Eco('GetCoins', src) or 0), cash = Player.Functions.GetMoney('cash'),
            receipt = { id = pid, name = row.name, sku = row.sku, qty = qty, unit = unit, total = total, currency = payCash and 'cash' or 'coins', promo = pr and pr.title or nil, perkPct = perk and perk.pct or nil },
        }
    end)
    busy[cid] = nil
    if not ok then
        print('^1[vbrp-shop]^7 purchase error: ' .. tostring(res))
        Log('Purchase error', { { name = 'Player', value = cid, inline = true }, { name = 'Error', value = tostring(res):sub(1, 500), inline = false } }, 15158332)
        return fail('payment_failed')
    end
    return res
end

QBCore.Functions.CreateCallback('vbrp-shop:cb:buy', function(src, cb, data)
    local ok, res = pcall(buy, src, data)
    if not ok then print('^1[vbrp-shop]^7 buy crashed: ' .. tostring(res)) return cb(fail('payment_failed')) end
    if res.ok then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player then res.catalog = buildCatalog(src, Player) end
    end
    cb(res)
end)

-- ---------------------------------------------------------------- admin exports (server-only; no client events)
local function audit(actor, action, target, detail)
    Eco('Audit', tostring(actor or 'system'), action, tostring(target or ''), detail or '', 1)
    Eco('Log', 'admin', 'Shop: ' .. action, { { name = 'Actor', value = tostring(actor or 'system'), inline = true }, { name = 'Target', value = tostring(target or ''), inline = true }, { name = 'Detail', value = tostring(detail or ''):sub(1, 900), inline = false } }, 15844367)
end

local function rowOut(r)
    r.payload = jdecode(r.payload)
    return r
end

function ListProducts()
    local rows = MySQL.query.await('SELECT *, UNIX_TIMESTAMP(created_at) AS created_ts FROM vbrp_shop_products ORDER BY id ASC') or {}
    for _, r in ipairs(rows) do rowOut(r) end
    return rows
end

-- p: { id?, sku, kind, name, description?, category, rarity?, price, price_cash?, image?, payload, req_level?, req_track?, req_rep?, stock?, per_player_limit?, active?, featured? }
function UpsertProduct(p, actor)
    if type(p) ~= 'table' then return false, 'bad_product' end
    local sku = cleanStr(p.sku, 64):gsub('%s', '')
    if sku == '' then return false, 'sku_required' end
    local kind = p.kind or 'item'
    if not KINDS[kind] then return false, 'bad_kind' end
    local category = p.category or 'items'
    if not CATEGORIES[category] then return false, 'bad_category' end
    local rarity = p.rarity or 'common'
    if not RARITIES[rarity] then return false, 'bad_rarity' end
    local name = cleanStr(p.name, 100)
    if name == '' then return false, 'name_required' end
    if not isInt(tonumber(p.price) or -1, 0, 10000000) then return false, 'bad_price' end
    local cash = p.price_cash
    if cash ~= nil and not isInt(tonumber(cash) or -1, 0, 100000000) then return false, 'bad_price_cash' end
    local lvl, rep = tonumber(p.req_level) or 0, tonumber(p.req_rep) or 0
    if not isInt(lvl, 0, 50) or not isInt(rep, 0, 1000) then return false, 'bad_requirement' end
    if p.req_track ~= nil and not Config.TrackNames[p.req_track] then return false, 'bad_track' end
    if p.stock ~= nil and not isInt(tonumber(p.stock) or -1, 0, 1000000) then return false, 'bad_stock' end
    if p.per_player_limit ~= nil and not isInt(tonumber(p.per_player_limit) or 0, 1, 100000) then return false, 'bad_limit' end
    local payload = p.payload
    if type(payload) == 'string' then payload = jdecode(payload) end
    local g, why = normalizeGrants(kind, payload)
    if not g then return false, 'bad_payload: ' .. tostring(why) end
    local pj = json.encode(payload)
    local image = p.image and cleanStr(p.image, 64):gsub('[^%w_%-]', '') or nil
    local active = (p.active == nil or p.active == true or p.active == 1) and 1 or 0
    local featured = (p.featured == true or p.featured == 1) and 1 or 0
    local id = tonumber(p.id)
    if id then
        local n = MySQL.update.await([[UPDATE vbrp_shop_products SET sku=?, kind=?, name=?, description=?, category=?, rarity=?, price=?, price_cash=?, image=?, payload=?,
            req_level=?, req_track=?, req_rep=?, stock=?, per_player_limit=?, active=?, featured=? WHERE id=?]],
            { sku, kind, name, cleanStr(p.description or '', 600), category, rarity, p.price, cash, image, pj, lvl, p.req_track, rep, p.stock, p.per_player_limit, active, featured, id })
        if not n or n < 1 then
            local exists = MySQL.scalar.await('SELECT id FROM vbrp_shop_products WHERE id = ?', { id })
            if not exists then return false, 'not_found' end
        end
        audit(actor, 'UpsertProduct', id, sku)
        return true, id
    end
    local newId = MySQL.insert.await(UPSERT_PRODUCT .. ' ON DUPLICATE KEY UPDATE kind=VALUES(kind), name=VALUES(name), description=VALUES(description), category=VALUES(category), rarity=VALUES(rarity), price=VALUES(price), price_cash=VALUES(price_cash), image=VALUES(image), payload=VALUES(payload), req_level=VALUES(req_level), req_track=VALUES(req_track), req_rep=VALUES(req_rep), stock=VALUES(stock), per_player_limit=VALUES(per_player_limit), active=VALUES(active), featured=VALUES(featured)',
        { sku, kind, name, cleanStr(p.description or '', 600), category, rarity, p.price, cash, image, pj, lvl, p.req_track, rep, p.stock, p.per_player_limit, active, featured })
    if not newId then return false, 'db_error' end
    if newId == 0 then newId = MySQL.scalar.await('SELECT id FROM vbrp_shop_products WHERE sku = ?', { sku }) end
    audit(actor, 'UpsertProduct', newId, sku)
    return true, newId
end

function DeleteProduct(id, actor)
    id = tonumber(id)
    if not id then return false, 'bad_id' end
    local sku = MySQL.scalar.await('SELECT sku FROM vbrp_shop_products WHERE id = ?', { id })
    if not sku then return false, 'not_found' end
    MySQL.update.await('DELETE FROM vbrp_shop_products WHERE id = ?', { id })
    MySQL.update.await('DELETE FROM vbrp_shop_promos WHERE product_id = ?', { id })
    audit(actor, 'DeleteProduct', id, sku)
    return true
end

function SetPrice(id, price, actor)
    id = tonumber(id); price = tonumber(price)
    if not id or not isInt(price or -1, 0, 10000000) then return false, 'bad_args' end
    local old = MySQL.scalar.await('SELECT price FROM vbrp_shop_products WHERE id = ?', { id })
    if old == nil then return false, 'not_found' end
    MySQL.update.await('UPDATE vbrp_shop_products SET price = ? WHERE id = ?', { price, id })
    audit(actor, 'SetPrice', id, ('%d -> %d BC'):format(old, price))
    return true, old
end

function ListPromos()
    return MySQL.query.await('SELECT *, UNIX_TIMESTAMP(starts_at) AS starts_ts, UNIX_TIMESTAMP(ends_at) AS ends_ts FROM vbrp_shop_promos ORDER BY id DESC') or {}
end

-- p: { id?, code?, title, discount_pct, product_id?, category?, starts_at? ('YYYY-MM-DD HH:MM:SS'), ends_at?, active? }
function UpsertPromo(p, actor)
    if type(p) ~= 'table' then return false, 'bad_promo' end
    local title = cleanStr(p.title, 100)
    if title == '' then return false, 'title_required' end
    local pct = tonumber(p.discount_pct)
    if not isInt(pct or -1, 1, 90) then return false, 'bad_discount' end
    local code = p.code and cleanStr(p.code, 32):gsub('[^%w_%-]', ''):upper() or nil
    if code == '' then code = nil end
    if p.category ~= nil and not CATEGORIES[p.category] then return false, 'bad_category' end
    local function dt(v)
        if v == nil then return nil end
        if type(v) ~= 'string' or not v:match('^%d%d%d%d%-%d%d%-%d%d[ T]%d%d:%d%d:%d%d$') then return false end
        return (v:gsub('T', ' '))
    end
    local s, e = dt(p.starts_at), dt(p.ends_at)
    if s == false or e == false then return false, 'bad_date' end
    local active = (p.active == nil or p.active == true or p.active == 1) and 1 or 0
    local id = tonumber(p.id)
    if id then
        MySQL.update.await('UPDATE vbrp_shop_promos SET code=?, title=?, discount_pct=?, product_id=?, category=?, starts_at=?, ends_at=?, active=? WHERE id=?',
            { code, title, pct, p.product_id, p.category, s, e, active, id })
        audit(actor, 'UpsertPromo', id, title)
        return true, id
    end
    local nid = MySQL.insert.await('INSERT INTO vbrp_shop_promos (code, title, discount_pct, product_id, category, starts_at, ends_at, active) VALUES (?,?,?,?,?,?,?,?)',
        { code, title, pct, p.product_id, p.category, s, e, active })
    if not nid then return false, 'db_error' end
    audit(actor, 'UpsertPromo', nid, title)
    return true, nid
end

function DeletePromo(id, actor)
    id = tonumber(id)
    if not id then return false, 'bad_id' end
    local n = MySQL.update.await('DELETE FROM vbrp_shop_promos WHERE id = ?', { id })
    if not n or n < 1 then return false, 'not_found' end
    audit(actor, 'DeletePromo', id, '')
    return true
end

-- filter: { citizenid?, limit?, offset? }
function GetPurchases(filter)
    filter = type(filter) == 'table' and filter or {}
    local limit = math.max(1, math.min(500, tonumber(filter.limit) or 50))
    local offset = math.max(0, tonumber(filter.offset) or 0)
    local sql = 'SELECT p.*, UNIX_TIMESTAMP(p.created_at) AS ts, pr.name FROM vbrp_shop_purchases p LEFT JOIN vbrp_shop_products pr ON pr.id = p.product_id'
    local args = {}
    if filter.citizenid then sql = sql .. ' WHERE p.citizenid = ?'; args[#args + 1] = tostring(filter.citizenid) end
    sql = sql .. ' ORDER BY p.id DESC LIMIT ? OFFSET ?'
    args[#args + 1] = limit; args[#args + 1] = offset
    return MySQL.query.await(sql, args) or {}
end

function GetShopStats()
    local t = MySQL.single.await([[SELECT COUNT(*) AS purchases, COALESCE(SUM(CASE WHEN currency = 'coins' THEN total ELSE 0 END),0) AS revenue, COUNT(DISTINCT citizenid) AS buyers FROM vbrp_shop_purchases WHERE status = 'completed']]) or {}
    local d = MySQL.single.await([[SELECT COUNT(*) AS purchases, COALESCE(SUM(CASE WHEN currency = 'coins' THEN total ELSE 0 END),0) AS revenue FROM vbrp_shop_purchases WHERE status = 'completed' AND created_at >= DATE_SUB(NOW(), INTERVAL 1 DAY)]]) or {}
    local top = MySQL.query.await([[SELECT sku, SUM(qty) AS units, SUM(CASE WHEN currency = 'coins' THEN total ELSE 0 END) AS revenue FROM vbrp_shop_purchases WHERE status = 'completed' GROUP BY sku ORDER BY units DESC LIMIT 10]]) or {}
    local pc = MySQL.single.await('SELECT COUNT(*) AS total, COALESCE(SUM(active),0) AS active FROM vbrp_shop_products') or {}
    return {
        purchases = t.purchases or 0, revenue = tonumber(t.revenue) or 0, buyers = t.buyers or 0,
        last24h = { purchases = d.purchases or 0, revenue = tonumber(d.revenue) or 0 },
        topProducts = top, products = pc.total or 0, activeProducts = tonumber(pc.active) or 0, activePromos = #loadPromos(), enabled = shopEnabled(),
    }
end

exports('ListProducts', ListProducts)
exports('UpsertProduct', UpsertProduct)
exports('DeleteProduct', DeleteProduct)
exports('SetPrice', SetPrice)
exports('ListPromos', ListPromos)
exports('UpsertPromo', UpsertPromo)
exports('DeletePromo', DeletePromo)
exports('GetPurchases', GetPurchases)
exports('GetShopStats', GetShopStats)
