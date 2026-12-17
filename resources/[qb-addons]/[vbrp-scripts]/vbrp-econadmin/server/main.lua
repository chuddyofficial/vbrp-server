-- ============================================================================
--  vbrp-econadmin  -  server. Every callback re-checks exports['vbrp-economy']:IsAdmin(src).
--  One dispatcher (`vbrp-eadmin:cb:call`) with a fixed action whitelist. All values are validated here;
--  the page only sends intent. Writes are audit-logged (vbrp_audit via economy Audit) and posted to the `admin` channel.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local ECON = 'vbrp-economy'

local trackSet = {}
for _, t in ipairs(Config.Tracks) do trackSet[t] = true end

-- ---------------------------------------------------------------------------
--  helpers
-- ---------------------------------------------------------------------------
local function eco(name, ...)
    local args = table.pack(...)
    local ok, a, b, c = pcall(function()
        local e = exports[ECON]
        return e[name](e, table.unpack(args, 1, args.n))
    end)
    if not ok then
        print(('^3[vbrp-econadmin] economy call %s failed: %s^7'):format(name, tostring(a)))
        return nil
    end
    return a, b, c
end

--- call an export of another resource, nil when it is not running or errors
local function ext(res, name, ...)
    if GetResourceState(res) ~= 'started' then return nil, 'resource_not_started' end
    local args = table.pack(...)
    local ok, a, b = pcall(function()
        local e = exports[res]
        return e[name](e, table.unpack(args, 1, args.n))
    end)
    if not ok then return nil, tostring(a) end
    return a, b
end

local function isFinite(n) return type(n) == 'number' and n == n and n > -math.huge and n < math.huge end
local function isInt(n) return isFinite(n) and n == math.floor(n) end
local function clean(s, max)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%c]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if #s > (max or 120) then s = s:sub(1, max or 120) end
    return s
end

local function playerOf(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

local function nameOfPlayer(p)
    local ci = p.PlayerData.charinfo
    return ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or p.PlayerData.citizenid
end

local function actorOf(src)
    local p = playerOf(src)
    return ('econadmin:%s (src %d)'):format(p and p.PlayerData.citizenid or 'unknown', src)
end

local function adminOK(src)
    if type(src) ~= 'number' or src <= 0 then return false end
    return eco('IsAdmin', src) == true
end

local function rate(src, key, window, max)
    local r = eco('RateLimit', src, 'eadmin_' .. key, window, max)
    return r == true
end

local function audit(src, action, target, detail, severity)
    eco('Audit', actorOf(src), 'eadmin.' .. action, target, detail, severity or 1)
    local fields = {
        { name = 'Admin', value = actorOf(src), inline = true },
        { name = 'Action', value = action, inline = true },
        { name = 'Target', value = tostring(target or '-'), inline = true },
    }
    if detail ~= nil then
        local d = type(detail) == 'table' and json.encode(detail) or tostring(detail)
        fields[#fields + 1] = { name = 'Detail', value = d:sub(1, 900), inline = false }
    end
    eco('Log', 'admin', 'Econadmin: ' .. action, fields, 10181046)
end

local function reasonOf(payload)
    local r = clean(payload.reason, Config.ReasonMax)
    if not r or #r < Config.ReasonMin then return nil end
    return r
end

local function toast(src, kind, title, msg)
    if src then TriggerClientEvent('vbrp:client:toast', src, kind, title, msg or '', 5000) end
end

--- Resolve a target: online server id (number or digits) or a citizenid. Returns cid, src|nil, Player|nil, err
local function resolveTarget(t)
    if type(t) == 'string' and t:match('^%d+$') and #t <= 5 then t = tonumber(t) end
    if type(t) == 'number' then
        if not isInt(t) or t <= 0 then return nil, nil, nil, 'bad_target' end
        local p = playerOf(t)
        if not p then return nil, nil, nil, 'player_not_online' end
        return p.PlayerData.citizenid, t, p
    end
    if type(t) ~= 'string' or #t < 1 or #t > 50 or not t:match('^[%w_%-]+$') then return nil, nil, nil, 'bad_target' end
    local p = QBCore.Functions.GetPlayerByCitizenId(t)
    if p and p.PlayerData then return p.PlayerData.citizenid, p.PlayerData.source, p end
    local row = MySQL.scalar.await('SELECT citizenid FROM players WHERE citizenid = ? COLLATE utf8mb4_unicode_ci LIMIT 1', { t })
    if not row then return nil, nil, nil, 'unknown_citizen' end
    return row, nil, nil
end

local function fail(err, extra)
    local r = extra or {}
    r.ok = false
    r.error = err
    return r
end

local function page(payload)
    local limit = math.floor(tonumber(payload.limit) or Config.PageSize)
    limit = math.max(1, math.min(Config.MaxPage, limit))
    local offset = math.max(0, math.floor(tonumber(payload.offset) or 0))
    return limit, offset
end

-- ---------------------------------------------------------------------------
--  settings validation
-- ---------------------------------------------------------------------------
local function matchRule(key)
    if type(key) ~= 'string' or #key > 100 then return nil end
    for _, r in ipairs(Config.SettingRules) do
        if r.key and r.key == key then return r end
        if r.prefix and key:sub(1, #r.prefix) == r.prefix then
            local suffix = key:sub(#r.prefix + 1)
            if suffix ~= '' then
                if r.suffix == 'track' and trackSet[suffix] then return r end
                if r.suffix == 'item' and QBCore.Shared.Items[suffix] then return r end
                if r.suffix == 'source' and suffix:match('^[%w_%-]+$') and #suffix <= 40 then return r end
            end
        end
    end
    return nil
end

local function validateSettingValue(rule, v)
    if rule.kind == 'bool' then
        if type(v) ~= 'boolean' then return nil end
        return v
    end
    if type(v) ~= 'number' or not isFinite(v) or v < 0 then return nil end
    if rule.kind == 'mult' then
        if v > Config.Max.multiplier then return nil end
        return math.floor(v * 1000 + 0.5) / 1000
    elseif rule.kind == 'weight' then
        if v > Config.Max.dropWeight then return nil end
        return v
    elseif rule.kind == 'int' then
        if not isInt(v) or v > (rule.max or 1000000) then return nil end
        return v
    end
    return nil
end

local SETTING_PREFIXES = { 'xp.', 'rep.', 'mining.', 'payout.', 'shop.', 'referral.' }
local function listSettings()
    local all = eco('ListSettings') or {}
    local out = {}
    for k, v in pairs(all) do
        for _, p in ipairs(SETTING_PREFIXES) do
            if k:sub(1, #p) == p then out[k] = v break end
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
--  actions
-- ---------------------------------------------------------------------------
local A = {}       -- read actions
local W = {}       -- write actions (extra rate limit)

A.players = function(src, p)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local n = tonumber(id)
        local pl = n and playerOf(n)
        if pl then
            local job = pl.PlayerData.job or {}
            list[#list + 1] = { id = n, name = nameOfPlayer(pl), cid = pl.PlayerData.citizenid, job = job.label or job.name or '-' }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { ok = true, players = list }
end

A.find = function(src, p)
    local q = clean(p.q, 50)
    if not q or #q < 1 then return fail('empty_query') end
    local out, seen = {}, {}
    local ql = q:lower()
    for _, id in ipairs(GetPlayers()) do
        local n = tonumber(id)
        local pl = n and playerOf(n)
        if pl then
            local nm = nameOfPlayer(pl)
            if tostring(n) == q or nm:lower():find(ql, 1, true) or pl.PlayerData.citizenid:lower():find(ql, 1, true) then
                seen[pl.PlayerData.citizenid] = true
                out[#out + 1] = { cid = pl.PlayerData.citizenid, name = nm, id = n, online = true }
            end
        end
    end
    if #q >= 2 then
        local esc = q:gsub('[\\%%_]', function(c) return '\\' .. c end)
        local rows = MySQL.query.await(
            'SELECT citizenid, charinfo FROM players WHERE citizenid = ? COLLATE utf8mb4_unicode_ci OR charinfo LIKE ? LIMIT 15', { q, '%' .. esc .. '%' }) or {}
        for _, r in ipairs(rows) do
            if not seen[r.citizenid] then
                local ok, ci = pcall(json.decode, r.charinfo or '{}')
                ci = ok and ci or {}
                out[#out + 1] = { cid = r.citizenid, name = ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')), online = false }
            end
        end
    end
    return { ok = true, results = out }
end

A.profile = function(src, p)
    local cid, tsrc, pl, err = resolveTarget(p.target)
    if not cid then return fail(err) end
    local prof = eco('GetProfile', cid)
    if not prof then return fail('no_profile') end
    local wallet = eco('GetWallet', cid)
    local tracks = {}
    for _, t in ipairs(Config.Tracks) do
        local d = prof.tracks and prof.tracks[t]
        if d then tracks[#tracks + 1] = { track = t, xp = d.xp, level = d.level, nextLevelXp = d.nextLevelXp, rep = d.rep, repTier = d.repTier } end
    end
    return {
        ok = true, cid = cid, id = tsrc, online = tsrc ~= nil, name = pl and nameOfPlayer(pl) or nil,
        coins = prof.coins, wallet = wallet, tracks = tracks, boosters = prof.boosters or {}, stats = prof.stats or {},
        job = pl and pl.PlayerData.job and pl.PlayerData.job.label or nil,
    }
end

A.settings = function(src, p)
    local rules = {}
    for _, r in ipairs(Config.SettingRules) do rules[#rules + 1] = { key = r.key, prefix = r.prefix, kind = r.kind, suffix = r.suffix } end
    local drops = ext('vbrp-mining', 'GetDropItems')
    local dropList = {}
    if type(drops) == 'table' then
        for item, d in pairs(drops) do dropList[#dropList + 1] = { item = item, tier = d.tier, base = d.base, override = d.override, effective = d.effective } end
        table.sort(dropList, function(a, b) return a.item < b.item end)
    end
    return { ok = true, settings = listSettings(), rules = rules, tracks = Config.Tracks, drops = dropList, max = Config.Max }
end

A.shop = function(src, p)
    local list, e1 = ext('vbrp-shop', 'ListProducts')
    if not list then return fail('shop_unavailable', { detail = e1 }) end
    local out = {}
    for _, r in ipairs(list) do
        out[#out + 1] = { id = r.id, sku = r.sku, name = r.name, kind = r.kind, category = r.category, price = r.price, active = r.active, stock = r.stock }
    end
    local stats = ext('vbrp-shop', 'GetShopStats')
    return { ok = true, products = out, stats = stats, enabled = eco('GetSetting', 'shop.enabled', true) }
end

A.purchases = function(src, p)
    local limit, offset = page(p)
    local filter = { limit = limit, offset = offset }
    if p.citizenid ~= nil then
        if type(p.citizenid) ~= 'string' or not p.citizenid:match('^[%w_%-]{1,50}$') then return fail('bad_citizenid') end
        filter.citizenid = p.citizenid
    end
    local rows, e = ext('vbrp-shop', 'GetPurchases', filter)
    if not rows then return fail('shop_unavailable', { detail = e }) end
    return { ok = true, rows = rows }
end

A.refinery = function(src, p)
    local prices, e = ext('vbrp-minerefinery', 'GetPrices')
    if not prices then return fail('refinery_unavailable', { detail = e }) end
    local out = {}
    for item, d in pairs(prices) do out[#out + 1] = { item = item, label = d.label, tier = d.tier, price = d.price, base = d.base, default = d.default, change = d.change } end
    table.sort(out, function(a, b) return a.item < b.item end)
    return { ok = true, prices = out }
end

A.logs = function(src, p)
    local limit, offset = page(p)
    local kind = p.kind
    local cid
    if p.citizenid ~= nil and p.citizenid ~= '' then
        if type(p.citizenid) ~= 'string' or not p.citizenid:match('^[%w_%-]{1,50}$') then return fail('bad_citizenid') end
        cid = p.citizenid
    end
    if kind == 'transactions' then
        local f = { limit = limit, offset = offset }
        if cid then f.citizenid = cid end
        return { ok = true, kind = kind, rows = eco('GetTransactions', f) or {} }
    elseif kind == 'audit' or kind == 'flags' or kind == 'admin' then
        local f = { limit = limit, offset = offset }
        if cid then f.target = cid end
        if kind == 'flags' then
            f.action = 'flag.'
            if tonumber(p.minSeverity) then f.minSeverity = math.max(0, math.min(3, math.floor(tonumber(p.minSeverity)))) end
        elseif kind == 'admin' then
            f.action = 'eadmin.'
        else
            if type(p.action) == 'string' and p.action:match('^[%w_%.%-]{1,40}$') then f.action = p.action end
            if tonumber(p.minSeverity) then f.minSeverity = math.max(0, math.min(3, math.floor(tonumber(p.minSeverity)))) end
        end
        return { ok = true, kind = kind, rows = eco('GetAudit', f) or {} }
    end
    return fail('bad_kind')
end

-- ---------------------------------------------------------------------------
--  write actions
-- ---------------------------------------------------------------------------
W.coins = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if p.op ~= 'add' and p.op ~= 'remove' then return fail('bad_op') end
    local amount = p.amount
    if not isInt(amount) or amount < 1 or amount > Config.Max.coins then return fail('bad_amount') end
    local cid, tsrc, _, err = resolveTarget(p.target)
    if not cid then return fail(err) end
    local actor = actorOf(src)
    local ok, bal, why
    if p.op == 'add' then ok, bal, why = eco('AddCoins', cid, amount, 'admin: ' .. reason, actor)
    else ok, bal, why = eco('RemoveCoins', cid, amount, 'admin: ' .. reason, actor) end
    if not ok then return fail(why or 'failed', { balance = bal }) end
    audit(src, 'coins.' .. p.op, cid, { amount = amount, balance = bal, reason = reason })
    return { ok = true, balance = bal }
end

W.xp = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if type(p.track) ~= 'string' or not trackSet[p.track] then return fail('bad_track') end
    local amount = p.amount
    if not isInt(amount) or amount < 1 or amount > Config.Max.xp then return fail('bad_amount') end
    local cid, tsrc, _, err = resolveTarget(p.target)
    if not cid then return fail(err) end
    local remaining, gained, last = amount, 0, nil
    while remaining > 0 do
        local n = math.min(500, remaining)
        local r = eco('AwardXP', cid, p.track, n, 'admin: ' .. reason)
        if not r or not r.ok then
            audit(src, 'xp.partial', cid, { track = p.track, requested = amount, gained = gained, error = r and r.error }, 2)
            return fail(r and r.error or 'failed', { gained = gained })
        end
        gained = gained + (r.gained or 0)
        last = r
        remaining = remaining - n
    end
    audit(src, 'xp.add', cid, { track = p.track, requested = amount, gained = gained, level = last and last.level, reason = reason })
    return { ok = true, gained = gained, xp = last and last.xp, level = last and last.level }
end

W.rep = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if type(p.track) ~= 'string' or not trackSet[p.track] then return fail('bad_track') end
    local amount = p.amount
    if not isInt(amount) or amount < 1 or amount > Config.Max.rep then return fail('bad_amount') end
    local cid, tsrc, _, err = resolveTarget(p.target)
    if not cid then return fail(err) end
    local remaining, gained, last = amount, 0, nil
    while remaining > 0 do
        local n = math.min(25, remaining)
        local r = eco('AwardRep', cid, p.track, n, 'admin: ' .. reason)
        if not r or not r.ok then
            audit(src, 'rep.partial', cid, { track = p.track, requested = amount, gained = gained, error = r and r.error }, 2)
            return fail(r and r.error or 'failed', { gained = gained })
        end
        gained = gained + (r.gained or 0)
        last = r
        remaining = remaining - n
    end
    audit(src, 'rep.add', cid, { track = p.track, requested = amount, gained = gained, rep = last and last.rep, reason = reason })
    return { ok = true, gained = gained, rep = last and last.rep, tier = last and last.tier }
end

W.item = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if p.op ~= 'add' and p.op ~= 'remove' then return fail('bad_op') end
    if type(p.item) ~= 'string' or not QBCore.Shared.Items[p.item] or Config.BlockedItems[p.item] then return fail('bad_item') end
    local amount = p.amount
    if not isInt(amount) or amount < 1 or amount > Config.Max.items then return fail('bad_amount') end
    local cid, tsrc, pl, err = resolveTarget(p.target)
    if not cid then return fail(err) end
    if not tsrc then return fail('player_not_online') end
    local inv = exports['qb-inventory']
    if p.op == 'add' then
        local okC, can = pcall(function() return inv:CanAddItem(tsrc, p.item, amount) end)
        if not okC or can ~= true then return fail('inventory_full') end
        local okA, added = pcall(function() return inv:AddItem(tsrc, p.item, amount, false, false, 'econadmin: ' .. reason) end)
        if not okA or added ~= true then return fail('add_failed') end
    else
        local okN, have = pcall(function() return inv:GetItemCount(tsrc, p.item) end)
        if not okN or (tonumber(have) or 0) < amount then return fail('not_enough_items', { have = okN and tonumber(have) or 0 }) end
        local okR, removed = pcall(function() return inv:RemoveItem(tsrc, p.item, amount, false, 'econadmin: ' .. reason) end)
        if not okR or removed ~= true then return fail('remove_failed') end
    end
    audit(src, 'item.' .. p.op, cid, { item = p.item, amount = amount, reason = reason })
    return { ok = true }
end

W.booster = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    local okKind = false
    for _, k in ipairs(Config.Booster.kinds) do if k == p.kind then okKind = true end end
    if not okKind then return fail('bad_kind') end
    local mult, minutes = p.multiplier, p.minutes
    if type(mult) ~= 'number' or not isFinite(mult) or mult < 1.0 or mult > Config.Max.boosterMult then return fail('bad_multiplier') end
    if not isInt(minutes) or minutes < 1 or minutes > Config.Max.boosterMinutes then return fail('bad_minutes') end
    local cid, _, _, err = resolveTarget(p.target)
    if not cid then return fail(err) end
    local r = eco('ActivateBooster', cid, p.kind, mult, minutes, 'admin:' .. reason:sub(1, 50))
    if not r or not r.ok then return fail(r and r.error or 'failed') end
    audit(src, 'booster.activate', cid, { kind = p.kind, multiplier = mult, minutes = minutes, reason = reason })
    return { ok = true, multiplier = r.multiplier, remaining = r.remaining }
end

W.setting = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    local rule = matchRule(p.key)
    if not rule then return fail('setting_not_allowed') end
    local value = nil
    if not p.reset then
        value = validateSettingValue(rule, p.value)
        if value == nil then return fail('bad_value') end
    end
    local ok, why = eco('SetSetting', p.key, value, actorOf(src))
    if not ok then return fail(why or 'failed') end
    audit(src, 'setting', p.key, { value = value == nil and '(reset)' or value, reason = reason })
    return { ok = true, key = p.key, value = value }
end

W.shopPrice = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if not isInt(p.id) or p.id < 1 then return fail('bad_id') end
    if not isInt(p.price) or p.price < 0 or p.price > Config.Max.price then return fail('bad_price') end
    local ok, old = ext('vbrp-shop', 'SetPrice', p.id, p.price, actorOf(src))
    if not ok then return fail(type(old) == 'string' and old or 'shop_unavailable') end
    audit(src, 'shop.price', tostring(p.id), { old = old, new = p.price, reason = reason })
    return { ok = true }
end

W.refineryPrice = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if type(p.item) ~= 'string' or not QBCore.Shared.Items[p.item] then return fail('bad_item') end
    if not isInt(p.price) or p.price < 1 or p.price > math.min(Config.Max.price, 1000000) then return fail('bad_price') end
    local ok, why = ext('vbrp-minerefinery', 'SetPrice', p.item, p.price, actorOf(src))
    if not ok then return fail(why or 'refinery_unavailable') end
    audit(src, 'refinery.price', p.item, { price = p.price, reason = reason })
    return { ok = true }
end

-- ---------------------------------------------------------------------------
--  callbacks
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-eadmin:cb:open', function(src, cb)
    print(('^5[vbrp-econadmin] /econadmin requested by src %s^7'):format(tostring(src)))
    if not rate(src, 'open', 10, 5) then
        print(('^3[vbrp-econadmin] /econadmin refused for %s: rate limited (or vbrp-economy RateLimit did not answer)^7'):format(tostring(src)))
        return cb({ ok = false })
    end
    if not adminOK(src) then
        -- diagnostic: show exactly which check failed, so a refused staff member can be fixed quickly
        local _, qbAdmin = pcall(QBCore.Functions.HasPermission, src, 'admin')
        local _, qbGod = pcall(QBCore.Functions.HasPermission, src, 'god')
        local _, ace = pcall(IsPlayerAceAllowed, tostring(src), 'vbrp.econadmin')
        print(('^3[vbrp-econadmin] /econadmin refused for src %s: IsAdmin=%s qbAdmin=%s qbGod=%s ace(vbrp.econadmin)=%s economy=%s^7'):format(
            tostring(src), tostring(eco('IsAdmin', src)), tostring(qbAdmin), tostring(qbGod), tostring(ace), GetResourceState(ECON)))
        eco('Flag', src, 'eadmin_denied_open', 'opened econadmin without permission', 1)
        return cb({ ok = false })
    end
    audit(src, 'open', nil, nil, 0)
    cb({ ok = true, tracks = Config.Tracks, max = Config.Max, kinds = Config.Booster.kinds, reasonMin = Config.ReasonMin, reasonMax = Config.ReasonMax })
end)

QBCore.Functions.CreateCallback('vbrp-eadmin:cb:call', function(src, cb, action, payload)
    if not adminOK(src) then
        eco('Flag', src, 'eadmin_denied_call', tostring(action):sub(1, 30), 2)
        return cb({ ok = false, error = 'forbidden' })
    end
    if type(action) ~= 'string' or type(payload) ~= 'table' then return cb({ ok = false, error = 'bad_request' }) end
    local rl = Config.RateLimit
    if not rate(src, 'general', rl.general.window, rl.general.max) then return cb({ ok = false, error = 'rate_limited' }) end
    local fn = A[action]
    if not fn then
        fn = W[action]
        if not fn then return cb({ ok = false, error = 'unknown_action' }) end
        if not rate(src, 'write', rl.write.window, rl.write.max) then return cb({ ok = false, error = 'rate_limited' }) end
    end
    local ok, res = pcall(fn, src, payload)
    if not ok then
        print(('^1[vbrp-econadmin] action %s failed: %s^7'):format(action, tostring(res)))
        return cb({ ok = false, error = 'server_error' })
    end
    cb(res)
end)
