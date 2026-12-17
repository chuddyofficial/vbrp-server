local QBCore = exports['qb-core']:GetCoreObject()
local RES = GetCurrentResourceName()

------------------------------------------------------------------ DB
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_events (
        id INT AUTO_INCREMENT PRIMARY KEY,
        title VARCHAR(80) NOT NULL,
        description TEXT NULL,
        etype VARCHAR(20) NOT NULL DEFAULT 'custom',
        start_ts BIGINT NOT NULL,
        duration_min INT NOT NULL DEFAULT 60,
        loc_name VARCHAR(100) NULL,
        loc_x DOUBLE NOT NULL DEFAULT 0, loc_y DOUBLE NOT NULL DEFAULT 0, loc_z DOUBLE NOT NULL DEFAULT 0,
        max_players INT NOT NULL DEFAULT 0,
        reward_text VARCHAR(200) NULL,
        status VARCHAR(12) NOT NULL DEFAULT 'scheduled',
        winners TEXT NULL,
        snapshot_done TINYINT NOT NULL DEFAULT 0,
        created_by VARCHAR(80) NULL,
        created_at BIGINT NOT NULL DEFAULT 0
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_event_going (
        event_id INT NOT NULL, citizenid VARCHAR(50) NOT NULL, name VARCHAR(80) NULL,
        created_at BIGINT NOT NULL DEFAULT 0, PRIMARY KEY (event_id, citizenid)
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_event_remind (
        event_id INT NOT NULL, citizenid VARCHAR(50) NOT NULL, PRIMARY KEY (event_id, citizenid)
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_event_attend (
        event_id INT NOT NULL, citizenid VARCHAR(50) NOT NULL, name VARCHAR(80) NULL,
        created_at BIGINT NOT NULL DEFAULT 0, PRIMARY KEY (event_id, citizenid)
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_event_rewards (
        event_id INT NOT NULL, citizenid VARCHAR(50) NOT NULL, kind VARCHAR(10) NOT NULL,
        item VARCHAR(50) NOT NULL DEFAULT '', amount INT NOT NULL DEFAULT 0, created_at BIGINT NOT NULL DEFAULT 0,
        PRIMARY KEY (event_id, citizenid, kind, item)
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_event_log (
        id INT AUTO_INCREMENT PRIMARY KEY, event_id INT NULL, actor VARCHAR(100) NULL,
        action VARCHAR(30) NOT NULL, detail VARCHAR(400) NULL, created_at BIGINT NOT NULL DEFAULT 0
    )]])
end)

------------------------------------------------------------------ helpers
local function now() return os.time() end

local function plr(src) return QBCore.Functions.GetPlayer(src) end

local function cidOf(src)
    local p = plr(src)
    return p and p.PlayerData.citizenid or nil
end

local function nameOf(src)
    local p = plr(src)
    if not p then return GetPlayerName(src) or 'unknown' end
    local ci = p.PlayerData.charinfo or {}
    return ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):gsub('^%s+', '')
end

local function isStaff(src)
    if not src or src <= 0 then return false end
    for _, perm in ipairs(Config.Permissions) do
        local ok, res = pcall(QBCore.Functions.HasPermission, src, perm)
        if ok and res then return true end
    end
    for _, ace in ipairs(Config.AceObjects) do
        if IsPlayerAceAllowed(src, ace) then return true end
    end
    return false
end

local function logAct(src, eventId, action, detail)
    local actor = src and src > 0 and (GetPlayerName(src) .. ' [' .. (cidOf(src) or '?') .. ']') or 'system'
    detail = tostring(detail or ''):sub(1, 390)
    print(('[vbrp-events] %s | event %s | %s | %s'):format(actor, tostring(eventId), action, detail))
    MySQL.insert('INSERT INTO vbrp_event_log (event_id, actor, action, detail, created_at) VALUES (?,?,?,?,?)',
        { eventId, actor, action, detail, now() })
end

local function notify(src, msg, typ)
    TriggerClientEvent('QBCore:Notify', src, msg, typ or 'primary', 6000)
end

local function trim(s) return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

local function fmt(ts) return os.date('%Y-%m-%d %H:%M', ts) end

local function parseTime(s)
    local y, mo, d, h, mi = tostring(s or ''):match('^(%d%d%d%d)%-(%d%d?)%-(%d%d?)[ T](%d%d?):(%d%d)')
    if not y then return nil end
    return os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h), min = tonumber(mi), sec = 0 })
end

local function typeValid(t)
    for _, v in ipairs(Config.EventTypes) do if v.id == t then return true end end
    return false
end

local function stateOf(ev, t)
    if ev.status == 'cancelled' then return 'cancelled' end
    local e = ev.start_ts + ev.duration_min * 60
    if t < ev.start_ts then return 'upcoming' end
    if t < e then return 'active' end
    return 'past'
end

local function decodeWinners(ev)
    if not ev.winners or ev.winners == '' then return {} end
    local ok, r = pcall(json.decode, ev.winners)
    return ok and type(r) == 'table' and r or {}
end

------------------------------------------------------------------ list
local function buildList(src, staff)
    local t = now()
    local cid = cidOf(src)
    local rows = MySQL.query.await([[SELECT e.*,
        (SELECT COUNT(*) FROM vbrp_event_going g WHERE g.event_id = e.id) AS going_n,
        (SELECT COUNT(*) FROM vbrp_event_attend a WHERE a.event_id = e.id) AS attend_n
        FROM vbrp_events e WHERE e.start_ts > ? ORDER BY e.start_ts DESC LIMIT 150]], { t - 60 * 86400 }) or {}
    local mineGoing, mineRem = {}, {}
    if cid then
        for _, r in ipairs(MySQL.query.await('SELECT event_id FROM vbrp_event_going WHERE citizenid = ?', { cid }) or {}) do mineGoing[r.event_id] = true end
        for _, r in ipairs(MySQL.query.await('SELECT event_id FROM vbrp_event_remind WHERE citizenid = ?', { cid }) or {}) do mineRem[r.event_id] = true end
    end
    local out = {}
    for _, ev in ipairs(rows) do
        local st = stateOf(ev, t)
        if staff or st ~= 'cancelled' then
            out[#out + 1] = {
                id = ev.id, title = ev.title, desc = ev.description or '', type = ev.etype,
                start = ev.start_ts, startStr = fmt(ev.start_ts), dur = ev.duration_min,
                loc = ev.loc_name or '', x = ev.loc_x, y = ev.loc_y, z = ev.loc_z,
                max = ev.max_players, reward = ev.reward_text or '', state = st,
                winners = decodeWinners(ev), going = ev.going_n, attended = ev.attend_n,
                myGoing = mineGoing[ev.id] or false, myRemind = mineRem[ev.id] or false,
                snap = ev.snapshot_done == 1,
            }
        end
    end
    return out
end

lib.callback.register('vbrp-events:list', function(src)
    local staff = isStaff(src)
    return { staff = staff, now = now(), nowStr = fmt(now()), events = buildList(src, staff), types = Config.EventTypes,
             limits = { cash = Config.MaxCash, coins = Config.MaxCoins, item = Config.MaxItemAmount, winners = Config.MaxWinners, radius = Config.AttendRadius } }
end)

------------------------------------------------------------------ player actions
local function getEvent(id)
    id = tonumber(id)
    if not id then return nil end
    return MySQL.single.await('SELECT * FROM vbrp_events WHERE id = ?', { id })
end

lib.callback.register('vbrp-events:going', function(src, id, on)
    local cid = cidOf(src)
    local ev = getEvent(id)
    if not cid or not ev then return false, 'Event not found' end
    local st = stateOf(ev, now())
    if st == 'cancelled' or st == 'past' then return false, 'This event is over' end
    if on then
        if ev.max_players > 0 then
            local c = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_event_going WHERE event_id = ?', { ev.id }) or 0
            local already = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_event_going WHERE event_id = ? AND citizenid = ?', { ev.id, cid }) or 0
            if already == 0 and c >= ev.max_players then return false, 'Event is full' end
        end
        MySQL.query.await('INSERT IGNORE INTO vbrp_event_going (event_id, citizenid, name, created_at) VALUES (?,?,?,?)', { ev.id, cid, nameOf(src), now() })
    else
        MySQL.query.await('DELETE FROM vbrp_event_going WHERE event_id = ? AND citizenid = ?', { ev.id, cid })
    end
    return true
end)

lib.callback.register('vbrp-events:remind', function(src, id, on)
    local cid = cidOf(src)
    local ev = getEvent(id)
    if not cid or not ev then return false end
    if on then
        MySQL.query.await('INSERT IGNORE INTO vbrp_event_remind (event_id, citizenid) VALUES (?,?)', { ev.id, cid })
    else
        MySQL.query.await('DELETE FROM vbrp_event_remind WHERE event_id = ? AND citizenid = ?', { ev.id, cid })
    end
    return true
end)

------------------------------------------------------------------ staff: save / cancel
lib.callback.register('vbrp-events:save', function(src, d)
    if not isStaff(src) then return false, 'No permission' end
    if type(d) ~= 'table' then return false, 'Bad data' end
    local title = trim(d.title):sub(1, Config.MaxTitle)
    if #title < 3 then return false, 'Title is too short' end
    local etype = typeValid(d.type) and d.type or 'custom'
    local desc = trim(d.desc):sub(1, Config.MaxDescription)
    local dur = math.floor(tonumber(d.dur) or 60)
    if dur < 5 then dur = 5 end
    if dur > Config.MaxDurationMin then dur = Config.MaxDurationMin end
    local startTs
    if d.now then startTs = now() else
        startTs = parseTime(d.startStr)
        if not startTs then return false, 'Start time must look like 2026-10-08 20:30 (server time)' end
    end
    local x, y, z = tonumber(d.x), tonumber(d.y), tonumber(d.z)
    if not x or not y or not z then return false, 'Location coordinates are missing' end
    local maxp = math.max(0, math.min(500, math.floor(tonumber(d.max) or 0)))
    local loc = trim(d.loc):sub(1, 100)
    local reward = trim(d.reward):sub(1, 200)
    local id = tonumber(d.id)
    if id then
        local ev = getEvent(id)
        if not ev then return false, 'Event not found' end
        if ev.status == 'cancelled' then return false, 'Cancelled events cannot be edited' end
        MySQL.query.await([[UPDATE vbrp_events SET title=?, description=?, etype=?, start_ts=?, duration_min=?, loc_name=?,
            loc_x=?, loc_y=?, loc_z=?, max_players=?, reward_text=? WHERE id=?]],
            { title, desc, etype, startTs, dur, loc, x, y, z, maxp, reward, id })
        logAct(src, id, 'edit', title .. ' @ ' .. fmt(startTs))
        TriggerEvent('vbrp-events:internal:reset', id)
    else
        id = MySQL.insert.await([[INSERT INTO vbrp_events (title, description, etype, start_ts, duration_min, loc_name, loc_x, loc_y, loc_z,
            max_players, reward_text, created_by, created_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)]],
            { title, desc, etype, startTs, dur, loc, x, y, z, maxp, reward, GetPlayerName(src), now() })
        logAct(src, id, 'create', title .. ' @ ' .. fmt(startTs))
    end
    return true, id
end)

lib.callback.register('vbrp-events:cancel', function(src, id)
    if not isStaff(src) then return false end
    local ev = getEvent(id)
    if not ev then return false end
    MySQL.query.await("UPDATE vbrp_events SET status='cancelled' WHERE id = ?", { ev.id })
    logAct(src, ev.id, 'cancel', ev.title)
    TriggerClientEvent('chat:addMessage', -1, { color = { 255, 79, 158 }, multiline = true, args = { 'EVENTS', 'The event "' .. ev.title .. '" was cancelled.' } })
    return true
end)

------------------------------------------------------------------ staff: going list / export
local function goingRows(id)
    return MySQL.query.await('SELECT citizenid, name FROM vbrp_event_going WHERE event_id = ? ORDER BY created_at', { id }) or {}
end

lib.callback.register('vbrp-events:lists', function(src, id)
    if not isStaff(src) then return false end
    local ev = getEvent(id)
    if not ev then return false end
    return { going = goingRows(ev.id), attended = MySQL.query.await('SELECT citizenid, name FROM vbrp_event_attend WHERE event_id = ? ORDER BY name', { ev.id }) or {} }
end)

lib.callback.register('vbrp-events:export', function(src, id)
    if not isStaff(src) then return false end
    local ev = getEvent(id)
    if not ev then return false end
    local lines = { 'list,citizenid,name' }
    for _, r in ipairs(goingRows(ev.id)) do lines[#lines + 1] = ('going,%s,"%s"'):format(r.citizenid, (r.name or ''):gsub('"', "'")) end
    for _, r in ipairs(MySQL.query.await('SELECT citizenid, name FROM vbrp_event_attend WHERE event_id = ?', { ev.id }) or {}) do
        lines[#lines + 1] = ('attended,%s,"%s"'):format(r.citizenid, (r.name or ''):gsub('"', "'"))
    end
    local csv = table.concat(lines, '\n') .. '\n'
    local file = ('exports/event_%d.csv'):format(ev.id)
    pcall(SaveResourceFile, RES, file, csv, -1)
    logAct(src, ev.id, 'export', #lines - 1 .. ' rows')
    return { csv = csv, file = file }
end)

------------------------------------------------------------------ staff: giveaway
lib.callback.register('vbrp-events:giveaway', function(src, id, count)
    if not isStaff(src) then return false, 'No permission' end
    local ev = getEvent(id)
    if not ev then return false, 'Event not found' end
    count = math.max(1, math.min(Config.MaxWinners, math.floor(tonumber(count) or 1)))
    local prev = decodeWinners(ev)
    local taken = {}
    for _, w in ipairs(prev) do taken[w.cid] = true end
    local pool = {}
    for _, r in ipairs(goingRows(ev.id)) do
        if not taken[r.citizenid] then pool[#pool + 1] = r end
    end
    if #pool == 0 then return false, 'Nobody left in the "going" list' end
    local picked = {}
    math.randomseed(os.time() + GetGameTimer())
    for _ = 1, math.min(count, #pool) do
        local i = math.random(1, #pool)
        local r = table.remove(pool, i)
        picked[#picked + 1] = { cid = r.citizenid, name = r.name }
        prev[#prev + 1] = picked[#picked]
    end
    MySQL.query.await('UPDATE vbrp_events SET winners = ? WHERE id = ?', { json.encode(prev), ev.id })
    local names = {}
    for _, w in ipairs(picked) do names[#names + 1] = w.name end
    logAct(src, ev.id, 'giveaway', table.concat(names, ', '))
    local text = table.concat(names, ', ')
    TriggerClientEvent('chat:addMessage', -1, { color = { 255, 79, 158 }, multiline = true, args = { 'GIVEAWAY', ev.title .. ' winners: ' .. text } })
    TriggerClientEvent('vbrp-events:banner', -1, { kind = 'winners', title = ev.title, winners = text, id = ev.id })
    return true, picked
end)

------------------------------------------------------------------ attendance snapshot
local function snapshot(src, ev)
    local c = vector3(ev.loc_x, ev.loc_y, ev.loc_z)
    local n = 0
    for _, s in ipairs(GetPlayers()) do
        s = tonumber(s)
        local p = plr(s)
        if p then
            local ped = GetPlayerPed(s)
            if ped and ped ~= 0 and #(GetEntityCoords(ped) - c) <= Config.AttendRadius then
                local res = MySQL.query.await('INSERT IGNORE INTO vbrp_event_attend (event_id, citizenid, name, created_at) VALUES (?,?,?,?)',
                    { ev.id, p.PlayerData.citizenid, nameOf(s), now() })
                if res and (res.affectedRows or 0) > 0 then
                    n = n + 1
                    pcall(function() exports['vbrp-economy']:IncStat(s, 'events_attended', 1) end)
                end
            end
        end
    end
    MySQL.query.await('UPDATE vbrp_events SET snapshot_done = 1 WHERE id = ?', { ev.id })
    logAct(src, ev.id, 'attendance', ('%d new players within %dm'):format(n, math.floor(Config.AttendRadius)))
    return n
end

lib.callback.register('vbrp-events:snapshot', function(src, id)
    if not isStaff(src) then return false end
    local ev = getEvent(id)
    if not ev then return false end
    return true, snapshot(src, ev)
end)

------------------------------------------------------------------ staff: rewards
local function itemOk(name)
    if type(name) ~= 'string' or not QBCore.Shared.Items[name] then return false end
    for _, pre in ipairs(Config.BlockedItemPrefixes) do
        if name:sub(1, #pre) == pre then return false end
    end
    return true
end

lib.callback.register('vbrp-events:reward', function(src, id, who, kind, item, amount)
    if not isStaff(src) then return false, 'No permission' end
    local ev = getEvent(id)
    if not ev then return false, 'Event not found' end
    amount = math.floor(tonumber(amount) or 0)
    kind = tostring(kind)
    local maxAmt
    if kind == 'cash' then maxAmt = Config.MaxCash
    elseif kind == 'coins' then maxAmt = Config.MaxCoins
    elseif kind == 'item' then
        maxAmt = Config.MaxItemAmount
        item = tostring(item or ''):lower()
        if not itemOk(item) then return false, 'Item not allowed or does not exist' end
    else return false, 'Unknown reward type' end
    if amount < 1 or amount > maxAmt then return false, ('Amount must be 1-%d'):format(maxAmt) end
    if kind ~= 'item' then item = '' end

    local list = who == 'going' and 'vbrp_event_going' or 'vbrp_event_attend'
    local rows = MySQL.query.await('SELECT citizenid FROM ' .. list .. ' WHERE event_id = ?', { ev.id }) or {}
    if #rows == 0 then return false, 'The list is empty (take an attendance snapshot first)' end
    local online = {}
    for _, s in ipairs(GetPlayers()) do
        local c = cidOf(tonumber(s))
        if c then online[c] = tonumber(s) end
    end
    local given, skipped, offline = 0, 0, 0
    for _, r in ipairs(rows) do
        local target = online[r.citizenid]
        if not target then
            offline = offline + 1
        else
            local ins = MySQL.query.await('INSERT IGNORE INTO vbrp_event_rewards (event_id, citizenid, kind, item, amount, created_at) VALUES (?,?,?,?,?,?)',
                { ev.id, r.citizenid, kind, item, amount, now() })
            if not ins or (ins.affectedRows or 0) == 0 then
                skipped = skipped + 1
            else
                local P = plr(target)
                local ok = false
                if kind == 'cash' then
                    ok = P.Functions.AddMoney('cash', amount, 'event-reward-' .. ev.id)
                elseif kind == 'item' then
                    ok = P.Functions.AddItem(item, amount)
                    if ok then TriggerClientEvent('qb-inventory:client:ItemBox', target, QBCore.Shared.Items[item], 'add', amount) end
                else
                    local s, res = pcall(function() return exports['vbrp-economy']:AddCoins(target, amount, 'Event reward: ' .. ev.title, src) end)
                    ok = s and res and true or false
                end
                if ok then
                    given = given + 1
                    notify(target, ('Event reward from "%s": %s'):format(ev.title, kind == 'item' and (amount .. 'x ' .. QBCore.Shared.Items[item].label) or (kind == 'cash' and ('$' .. amount) or (amount .. ' Beach Coins'))), 'success')
                else
                    MySQL.query('DELETE FROM vbrp_event_rewards WHERE event_id=? AND citizenid=? AND kind=? AND item=?', { ev.id, r.citizenid, kind, item })
                end
            end
        end
    end
    logAct(src, ev.id, 'reward', ('%s %s x%d to %s: given %d, already %d, offline %d'):format(kind, item, amount, who, given, skipped, offline))
    return true, ('Given to %d players (%d already rewarded, %d offline)'):format(given, skipped, offline)
end)

------------------------------------------------------------------ announcements
local sent = {}

AddEventHandler('vbrp-events:internal:reset', function(id) sent[id] = nil end)

local function announce(ev, offset)
    local kind = offset == 0 and 'start' or (offset >= 600 and 'soon15' or 'soon1')
    local rem = {}
    for _, r in ipairs(MySQL.query.await('SELECT citizenid FROM vbrp_event_remind WHERE event_id = ?', { ev.id }) or {}) do rem[r.citizenid] = true end
    for _, r in ipairs(MySQL.query.await('SELECT citizenid FROM vbrp_event_going WHERE event_id = ?', { ev.id }) or {}) do rem[r.citizenid] = true end
    local label = offset == 0 and 'has started' or ('starts in %d min'):format(math.max(1, math.floor(offset / 60)))
    TriggerClientEvent('vbrp-events:banner', -1, {
        kind = kind, id = ev.id, title = ev.title, loc = ev.loc_name or '', remaining = math.max(0, ev.start_ts - now()),
        x = ev.loc_x, y = ev.loc_y, reward = ev.reward_text or '', type = ev.etype,
    })
    for _, s in ipairs(GetPlayers()) do
        local c = cidOf(tonumber(s))
        if c and rem[c] then notify(tonumber(s), ('Event "%s" %s.'):format(ev.title, label), 'primary') end
    end
end

CreateThread(function()
    Wait(8000)
    while true do
        local t = now()
        local rows = MySQL.query.await("SELECT * FROM vbrp_events WHERE status='scheduled' AND start_ts > ? AND start_ts < ?", { t - 300, t + 1000 }) or {}
        for _, ev in ipairs(rows) do
            sent[ev.id] = sent[ev.id] or {}
            local rem = ev.start_ts - t
            for _, off in ipairs(Config.Reminders) do
                if not sent[ev.id][off] and rem <= off and rem > off - 120 then
                    sent[ev.id][off] = true
                    announce(ev, off)
                elseif rem <= off - 120 then
                    sent[ev.id][off] = true
                end
            end
        end
        if Config.AutoSnapshotAfterMin > 0 then
            local due = MySQL.query.await("SELECT * FROM vbrp_events WHERE status='scheduled' AND snapshot_done = 0 AND start_ts + ? <= ? AND start_ts + ? > ?",
                { Config.AutoSnapshotAfterMin * 60, t, Config.AutoSnapshotAfterMin * 60 + 1800, t }) or {}
            for _, ev in ipairs(due) do snapshot(0, ev) end
        end
        Wait(15000)
    end
end)
