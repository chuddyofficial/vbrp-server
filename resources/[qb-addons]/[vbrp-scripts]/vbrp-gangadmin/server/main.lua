-- ============================================================================
--  vbrp-gangadmin  -  server. Staff tool for gang coordinators.
--  One dispatcher (`vbrp-gangadmin:cb:call`) with a fixed action whitelist. Every call re-checks access,
--  validates every value here (the page only sends intent), and every change needs a reason and is audit-logged
--  (own table, the gang's activity log in vbrp-gangmenu, and the economy `admin` Discord channel when available).
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local GM, GANGS, MGMT, ECON = 'vbrp-gangmenu', 'qb-gangs', 'qb-management', 'vbrp-economy'

-- gangs created or edited in game change QBCore.Shared.Gangs: take a fresh copy when that happens
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end)

GA = {}   -- shared with server/gangs.lua (loaded after this file)

-- ---------------------------------------------------------------------------
--  helpers
-- ---------------------------------------------------------------------------
local function isFinite(n) return type(n) == 'number' and n == n and n > -math.huge and n < math.huge end
local function isInt(n) return isFinite(n) and n == math.floor(n) end
local function clean(s, max)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%c]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if #s > (max or 120) then s = s:sub(1, max or 120) end
    return s
end

--- call an export of another resource: ok, a, b. ok=false when the resource is not started or errors
local function ext(res, name, ...)
    if GetResourceState(res) ~= 'started' then return false, 'resource_not_started' end
    local args = table.pack(...)
    local ok, a, b = pcall(function()
        local e = exports[res]
        return e[name](e, table.unpack(args, 1, args.n))
    end)
    if not ok then
        print(('^3[vbrp-gangadmin] %s:%s failed: %s^7'):format(res, name, tostring(a)))
        return false, tostring(a)
    end
    return true, a, b
end

local function playerOf(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

local function charName(p)
    local ci = p.PlayerData.charinfo
    return ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or p.PlayerData.citizenid
end

local function nameFromRow(row)
    local ok, ci = pcall(json.decode, row.charinfo or '{}')
    ci = ok and type(ci) == 'table' and ci or {}
    return (ci.firstname or '?') .. ' ' .. (ci.lastname or '')
end

local function hasAccess(src)
    if type(src) ~= 'number' or src <= 0 then return false end
    local okG, god = pcall(QBCore.Functions.HasPermission, src, 'god')
    if okG and god then return true end
    local okA, ace = pcall(IsPlayerAceAllowed, tostring(src), Config.Ace)
    return okA and ace == true
end

local limits = {}
local function rate(src, key, window, max)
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

local function actorOf(src)
    local p = playerOf(src)
    return p and ('%s (%s)'):format(charName(p), p.PlayerData.citizenid) or ('src ' .. tostring(src)), p and p.PlayerData.citizenid or nil
end

local function fail(err, extra)
    local r = extra or {}
    r.ok = false
    r.error = err
    return r
end

-- ---------------------------------------------------------------------------
--  database + audit
-- ---------------------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_gangadmin_audit (
        id INT AUTO_INCREMENT PRIMARY KEY,
        actor VARCHAR(120) NOT NULL,
        actor_cid VARCHAR(50) NULL,
        action VARCHAR(40) NOT NULL,
        gang VARCHAR(50) NULL,
        target VARCHAR(80) NULL,
        detail TEXT NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        KEY idx_gang (gang), KEY idx_created (created_at)
    )]])
    MySQL.update.await('DELETE FROM vbrp_gangadmin_audit WHERE created_at < (NOW() - INTERVAL ? DAY)', { Config.AuditRetentionDays })
end)

local function audit(src, action, gang, target, detail)
    local actor, cid = actorOf(src)
    local d = detail
    if type(d) == 'table' then
        local ok, enc = pcall(json.encode, d)
        d = ok and enc or tostring(d)
    end
    d = d and tostring(d):sub(1, 1500) or nil
    MySQL.insert('INSERT INTO vbrp_gangadmin_audit (actor, actor_cid, action, gang, target, detail) VALUES (?, ?, ?, ?, ?, ?)',
        { actor, cid or '', action:sub(1, 40), gang or '', target and tostring(target):sub(1, 80) or '', d or '' })
    if gang and gang ~= '' then
        ext(GM, 'Log', gang, cid, 'admin_' .. action, { staff = actor, target = target, detail = detail })
    end
    ext(ECON, 'Log', 'admin', 'Gang admin: ' .. action, {
        { name = 'Staff', value = actor, inline = true },
        { name = 'Gang', value = tostring(gang or '-'), inline = true },
        { name = 'Target', value = tostring(target or '-'), inline = true },
        { name = 'Detail', value = (d or '-'):sub(1, 900), inline = false },
    }, 15158332)
end

local function reasonOf(p)
    local r = clean(p.reason, Config.ReasonMax)
    if not r or #r < Config.ReasonMin then return nil end
    return r
end

-- ---------------------------------------------------------------------------
--  gang data
-- ---------------------------------------------------------------------------
local function gangShared(name)
    if type(name) ~= 'string' or name == 'none' then return nil end
    return QBCore.Shared.Gangs[name]
end

local function gradesOf(name)
    local g = gangShared(name)
    local list = {}
    if not g or type(g.grades) ~= 'table' then return list end
    for key, grade in pairs(g.grades) do
        local level = tonumber(key)
        if level then list[#list + 1] = { level = level, name = grade.name or ('Grade ' .. key), isboss = grade.isboss == true } end
    end
    table.sort(list, function(a, b) return a.level < b.level end)
    return list
end

local function gangList()
    local list = {}
    for name in pairs(QBCore.Shared.Gangs) do
        if name ~= 'none' then list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

--- Gang data written the same way Player:SetGang does it
local function gangData(name, level)
    if name == 'none' then
        return { name = 'none', label = 'No Gang Affiliation', isboss = false, grade = { name = 'none', level = 0, isboss = false } }
    end
    local shared = QBCore.Shared.Gangs[name]
    local grade = shared and shared.grades[tostring(level)]
    return {
        name = name, label = shared and shared.label or name, isboss = grade and grade.isboss == true or false,
        grade = { name = grade and grade.name or 'No Grades', level = grade and level or 0, isboss = grade and grade.isboss == true or false },
    }
end

local function balanceOf(gang)
    local ok, bal = ext(MGMT, 'GetLedgerBalance', 'gang', gang, Config.Ledger)
    if ok then return tonumber(bal) or 0 end
    return nil
end

local function statsOf(gang)
    local ok, s = ext(GM, 'GetStats', gang)
    if ok and type(s) == 'table' then return s end
    return nil
end

local function turfState()
    local ok, t = ext(GANGS, 'GetTurfState')
    if ok and type(t) == 'table' then return t end
    return nil
end

--- Resolve a target: online server id (number or digits) or a citizenid. Returns cid, Player|nil, err
local function resolveTarget(t)
    if type(t) == 'string' and t:match('^%d+$') and #t <= 5 then t = tonumber(t) end
    if type(t) == 'number' then
        if not isInt(t) or t <= 0 then return nil, nil, 'bad_target' end
        local p = playerOf(t)
        if not p then return nil, nil, 'player_not_online' end
        return p.PlayerData.citizenid, p
    end
    if type(t) ~= 'string' or #t < 1 or #t > 50 or not t:match('^[%w_%-]+$') then return nil, nil, 'bad_target' end
    local p = QBCore.Functions.GetPlayerByCitizenId(t)
    if p and p.PlayerData then return p.PlayerData.citizenid, p end
    local row = MySQL.scalar.await('SELECT citizenid FROM players WHERE citizenid = ? COLLATE utf8mb4_unicode_ci LIMIT 1', { t })
    if not row then return nil, nil, 'unknown_citizen' end
    return row, nil
end

--- Current gang of a citizen: { name, level, charName, online }
local function currentOf(cid, Player)
    if Player then
        local g = Player.PlayerData.gang or {}
        return { name = g.name or 'none', level = tonumber(g.grade and g.grade.level) or 0, charName = charName(Player), online = true }
    end
    local row = MySQL.single.await('SELECT charinfo, gang FROM players WHERE citizenid = ? LIMIT 1', { cid })
    if not row then return nil end
    local ok, g = pcall(json.decode, row.gang or '{}')
    g = ok and type(g) == 'table' and g or {}
    return { name = g.name or 'none', level = tonumber(g.grade and g.grade.level) or 0, charName = nameFromRow(row), online = false }
end

--- Moves a citizen to (gang, level). Online: SetGang + Save. Offline: conditional UPDATE on their current gang.
local function applyGang(cid, Player, toGang, toLevel, fromGang)
    if Player then
        if Player.Functions.SetGang(toGang, tostring(toLevel)) then
            Player.Functions.Save()
            return true
        end
        return false
    end
    local n = MySQL.update.await("UPDATE players SET gang = ? WHERE citizenid = ? AND COALESCE(JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')), 'none') = ?",
        { json.encode(gangData(toGang, toLevel)), cid, fromGang })
    return n ~= nil and n > 0
end

-- ---------------------------------------------------------------------------
--  actions
-- ---------------------------------------------------------------------------
local A = {}   -- read actions
local W = {}   -- write actions (extra rate limit)
local locks = {}
local function withLock(key, fn)
    if locks[key] then return fail('busy') end
    locks[key] = true
    local ok, res = pcall(fn)
    locks[key] = nil
    if not ok then error(res, 0) end
    return res
end

--- Creating, editing and deleting gangs is a separate permission (the Organizational Director and the owner).
--- Note: a sibling ACE object on purpose. `vbrp.gangadmin.x` would be allowed by anyone holding `vbrp.gangadmin`.
local function canManage(src)
    if type(src) ~= 'number' or src <= 0 then return false end
    local okG, god = pcall(QBCore.Functions.HasPermission, src, 'god')
    if okG and god then return true end
    local okA, ace = pcall(IsPlayerAceAllowed, tostring(src), Config.AceManage)
    return okA and ace == true
end

GA.A, GA.W, GA.fail, GA.audit, GA.withLock = A, W, fail, audit, withLock
GA.canManage, GA.reasonOf, GA.ext, GA.clean, GA.isInt = canManage, reasonOf, ext, clean, isInt
GA.balanceOf, GA.charName, GA.playerOf, GA.gangData, GA.gradesOf, GA.gangList = balanceOf, charName, playerOf, gangData, gradesOf, gangList

A.overview = function(src, p)
    local counts = {}
    local rows = MySQL.query.await("SELECT COALESCE(JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')), 'none') AS g, COUNT(*) AS c FROM players GROUP BY g") or {}
    for _, r in ipairs(rows) do counts[r.g] = tonumber(r.c) or 0 end
    local online = {}
    for _, id in ipairs(GetPlayers()) do
        local pl = playerOf(tonumber(id))
        local g = pl and pl.PlayerData.gang
        if g and g.name and g.name ~= 'none' then online[g.name] = (online[g.name] or 0) + 1 end
    end
    local turfs, owned = turfState(), {}
    for _, t in ipairs(turfs or {}) do
        if t.owner and t.owner ~= 'none' then owned[t.owner] = (owned[t.owner] or 0) + 1 end
    end
    local list = {}
    for _, name in ipairs(gangList()) do
        local sh = QBCore.Shared.Gangs[name]
        local s = statsOf(name)
        list[#list + 1] = {
            name = name, label = sh.label or name, members = counts[name] or 0, online = online[name] or 0,
            balance = balanceOf(name), rep = s and s.rep, level = s and s.level, title = s and s.title, turfs = owned[name] or 0,
        }
    end
    return { ok = true, gangs = list, ledgerUp = GetResourceState(MGMT) == 'started', gangMenuUp = GetResourceState(GM) == 'started', turfUp = turfs ~= nil }
end

A.gang = function(src, p)
    local name = p.gang
    if not gangShared(name) then return fail('unknown_gang') end
    local rows = MySQL.query.await(
        "SELECT citizenid, charinfo, gang FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = ? LIMIT ?",
        { name, Config.MemberListLimit }) or {}
    local members, seen = {}, {}
    for _, r in ipairs(rows) do
        local on = QBCore.Functions.GetPlayerByCitizenId(r.citizenid)
        local level, nm, src2
        if on then
            local g = on.PlayerData.gang
            if g and g.name == name then level = tonumber(g.grade and g.grade.level) or 0 end
            nm, src2 = charName(on), on.PlayerData.source
        else
            local ok, g = pcall(json.decode, r.gang or '{}')
            level = ok and type(g) == 'table' and tonumber(g.grade and g.grade.level) or 0
            nm = nameFromRow(r)
        end
        if level then
            seen[r.citizenid] = true
            members[#members + 1] = { cid = r.citizenid, name = nm, level = level, online = on ~= nil, id = src2 }
        end
    end
    -- online members whose gang change is not saved to the database yet
    for _, id in ipairs(GetPlayers()) do
        local pl = playerOf(tonumber(id))
        local g = pl and pl.PlayerData.gang
        if pl and g and g.name == name and not seen[pl.PlayerData.citizenid] then
            members[#members + 1] = { cid = pl.PlayerData.citizenid, name = charName(pl), level = tonumber(g.grade and g.grade.level) or 0, online = true, id = pl.PlayerData.source }
        end
    end
    table.sort(members, function(a, b) if a.level ~= b.level then return a.level > b.level end return a.name < b.name end)

    local turfs, owned = turfState(), {}
    for _, t in ipairs(turfs or {}) do
        if t.owner == name then owned[#owned + 1] = t.name end
    end
    local logs = MySQL.query.await("SELECT action, citizenid, details, UNIX_TIMESTAMP(created_at) * 1000 AS t FROM vbrp_gang_logs WHERE gang = ? ORDER BY id DESC LIMIT 30", { name }) or {}
    return {
        ok = true, gang = name, label = gangShared(name).label or name, grades = gradesOf(name), members = members,
        balance = balanceOf(name), stats = statsOf(name), turfs = owned, logs = logs,
    }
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
            local nm = charName(pl)
            if tostring(n) == q or nm:lower():find(ql, 1, true) or pl.PlayerData.citizenid:lower():find(ql, 1, true) then
                seen[pl.PlayerData.citizenid] = true
                local g = pl.PlayerData.gang or {}
                out[#out + 1] = { cid = pl.PlayerData.citizenid, name = nm, id = n, online = true, gang = g.name or 'none', grade = g.grade and g.grade.name or '' }
            end
        end
    end
    if #q >= 2 then
        local esc = q:gsub('[\\%%_]', function(c) return '\\' .. c end)
        local rows = MySQL.query.await('SELECT citizenid, charinfo, gang FROM players WHERE citizenid = ? COLLATE utf8mb4_unicode_ci OR charinfo LIKE ? LIMIT 15', { q, '%' .. esc .. '%' }) or {}
        for _, r in ipairs(rows) do
            if not seen[r.citizenid] then
                local ok, g = pcall(json.decode, r.gang or '{}')
                g = ok and type(g) == 'table' and g or {}
                out[#out + 1] = { cid = r.citizenid, name = nameFromRow(r), online = false, gang = g.name or 'none', grade = g.grade and g.grade.name or '' }
            end
        end
    end
    return { ok = true, results = out }
end

A.players = function(src, p)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local n = tonumber(id)
        local pl = n and playerOf(n)
        if pl then
            local g = pl.PlayerData.gang or {}
            list[#list + 1] = { id = n, name = charName(pl), cid = pl.PlayerData.citizenid, gang = g.name or 'none', grade = g.grade and g.grade.name or '' }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { ok = true, players = list }
end

A.turfs = function(src, p)
    local t = turfState()
    if not t then return fail('turf_unavailable') end
    return { ok = true, turfs = t }
end

A.audit = function(src, p)
    local limit = Config.PageSize
    local offset = math.max(0, math.floor(tonumber(p.offset) or 0))
    local rows
    if gangShared(p.gang) then
        rows = MySQL.query.await('SELECT actor, action, gang, target, detail, UNIX_TIMESTAMP(created_at) * 1000 AS t FROM vbrp_gangadmin_audit WHERE gang = ? ORDER BY id DESC LIMIT ? OFFSET ?', { p.gang, limit, offset })
    else
        rows = MySQL.query.await('SELECT actor, action, gang, target, detail, UNIX_TIMESTAMP(created_at) * 1000 AS t FROM vbrp_gangadmin_audit ORDER BY id DESC LIMIT ? OFFSET ?', { limit, offset })
    end
    return { ok = true, rows = rows or {}, limit = limit, offset = offset }
end

-- set a citizen's gang and grade (also used to appoint a boss)
W.setmember = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    local toGang, toLevel = p.gang, p.grade
    if toGang ~= 'none' then
        if not gangShared(toGang) then return fail('unknown_gang') end
        if type(toLevel) ~= 'number' or not isInt(toLevel) then return fail('bad_grade') end
        local found = false
        for _, g in ipairs(gradesOf(toGang)) do if g.level == toLevel then found = true break end end
        if not found then return fail('bad_grade') end
    else
        toLevel = 0
    end
    local cid, Player, err = resolveTarget(p.target)
    if not cid then return fail(err) end
    return withLock('member:' .. cid, function()
        local cur = currentOf(cid, Player)
        if not cur then return fail('unknown_citizen') end
        if cur.name == toGang and cur.level == toLevel then return fail('no_change') end
        if not applyGang(cid, Player, toGang, toLevel, cur.name) then return fail('failed') end
        local action = (toGang == 'none') and 'member_removed' or 'member_set'
        audit(src, action, toGang ~= 'none' and toGang or cur.name, cid, { name = cur.charName, from = cur.name .. ':' .. cur.level, to = toGang .. ':' .. toLevel, reason = reason })
        if Player then
            TriggerClientEvent('QBCore:Notify', Player.PlayerData.source,
                toGang == 'none' and 'Staff removed you from your gang.' or ('Staff set your gang to %s.'):format(gangData(toGang, toLevel).label), 'primary')
        end
        return { ok = true }
    end)
end

-- gang account adjustment through the qb-management ledger
W.fund = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if not gangShared(p.gang) then return fail('unknown_gang') end
    if p.op ~= 'deposit' and p.op ~= 'withdraw' then return fail('bad_op') end
    local amount = p.amount
    if type(amount) ~= 'number' or not isInt(amount) or amount < 1 or amount > Config.Max.fund then return fail('bad_amount') end
    return withLock('fund:' .. p.gang, function()
        local note = ('Staff %s: %s'):format(p.op, reason):sub(1, 150)
        local ok, res, receipt = ext(MGMT, 'ApplyLedgerTransaction', 'gang', p.gang, Config.Ledger, p.op == 'deposit' and amount or -amount, p.op, note, nil)
        if not ok then return fail('ledger_unavailable') end
        if not res then return fail('insufficient_funds') end
        audit(src, 'fund_' .. p.op, p.gang, nil, { amount = amount, receipt = receipt, reason = reason })
        return { ok = true, balance = balanceOf(p.gang) }
    end)
end

-- reputation: add / remove / set (bypasses the hourly and daily gain caps on purpose; it is a staff correction)
W.rep = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if not gangShared(p.gang) then return fail('unknown_gang') end
    if p.op ~= 'add' and p.op ~= 'remove' and p.op ~= 'set' then return fail('bad_op') end
    local amount = p.amount
    local ceiling = p.op == 'set' and (Config.Max.repSet or 100000) or Config.Max.rep
    local floorV = p.op == 'set' and 0 or 1
    if type(amount) ~= 'number' or not isInt(amount) or amount < floorV or amount > ceiling then return fail('bad_amount') end
    return withLock('rep:' .. p.gang, function()
        local before = statsOf(p.gang)
        if not before then return fail('gangmenu_unavailable') end -- also guarantees the stats row exists
        local cur = before.rep or 0
        local target
        if p.op == 'add' then target = cur + amount elseif p.op == 'remove' then target = cur - amount else target = amount end
        target = math.max(0, target)
        MySQL.update.await('UPDATE vbrp_gang_stats SET rep = ? WHERE gang = ?', { target, p.gang })
        local after = statsOf(p.gang)
        if after then MySQL.update.await('UPDATE vbrp_gang_stats SET level = ? WHERE gang = ?', { after.level, p.gang }) end
        audit(src, 'rep_' .. p.op, p.gang, nil, { from = cur, to = target, level = after and after.level, reason = reason })
        return { ok = true, stats = after }
    end)
end

-- territory owner override (qb-gangs hook)
W.turf = function(src, p)
    local reason = reasonOf(p)
    if not reason then return fail('reason_required') end
    if type(p.turf) ~= 'string' or #p.turf > 60 then return fail('unknown_turf') end
    if p.owner ~= 'none' and not gangShared(p.owner) then return fail('unknown_gang') end
    local state = turfState()
    if not state then return fail('turf_unavailable') end
    local prev
    for _, t in ipairs(state) do if t.name == p.turf then prev = t.owner end end
    if not prev then return fail('unknown_turf') end
    if prev == p.owner then return fail('no_change') end
    local ok, res = ext(GANGS, 'SetTurfOwner', p.turf, p.owner)
    if not ok or res ~= true then return fail('failed') end
    audit(src, 'turf_set', p.owner ~= 'none' and p.owner or prev, p.turf, { from = prev, to = p.owner, reason = reason })
    return { ok = true }
end

-- ---------------------------------------------------------------------------
--  callbacks
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-gangadmin:cb:open', function(src, cb)
    if not rate(src, 'open', 10, 5) then return cb({ ok = false }) end
    if not hasAccess(src) then
        print(('^3[vbrp-gangadmin] /%s refused for src %s (ace %s not granted)^7'):format(Config.Command, tostring(src), Config.Ace))
        return cb({ ok = false })
    end
    audit(src, 'open', nil, nil, nil)
    cb({
        ok = true, max = Config.Max, reasonMin = Config.ReasonMin, reasonMax = Config.ReasonMax, manage = canManage(src),
        gangs = (function() local l = {} for _, n in ipairs(gangList()) do l[#l + 1] = { name = n, label = QBCore.Shared.Gangs[n].label or n, grades = gradesOf(n) } end return l end)(),
    })
end)

QBCore.Functions.CreateCallback('vbrp-gangadmin:cb:call', function(src, cb, action, payload)
    if not hasAccess(src) then return cb({ ok = false, error = 'forbidden' }) end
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
        print(('^1[vbrp-gangadmin] action %s failed: %s^7'):format(action, tostring(res)))
        return cb({ ok = false, error = 'server_error' })
    end
    cb(res)
end)
