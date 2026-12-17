local QBCore = exports['qb-core']:GetCoreObject()

-- ---------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------

local lastCall = {} -- [src] = { [key] = gameTimer }

-- returns true if the call is allowed, false if the player is calling too fast
local function rateOk(src, key, ms)
    local t = GetGameTimer()
    lastCall[src] = lastCall[src] or {}
    local prev = lastCall[src][key]
    if prev and (t - prev) < ms then return false end
    lastCall[src][key] = t
    return true
end

-- returns Player if the source is a valid police officer, otherwise nil
local function getCop(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    local job = Player.PlayerData.job
    if not job then return nil end
    if job.type == 'leo' or job.name == Config.Job then return Player end
    return nil
end

local function fullName(Player)
    local ci = Player.PlayerData.charinfo or {}
    return ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
end

local function callsignOf(Player)
    local md = Player.PlayerData.metadata or {}
    local cs = md.callsign
    if cs == nil or cs == '' or cs == 'NO CALLSIGN' then return '---' end
    return tostring(cs)
end

local function gradeOf(Player)
    local g = Player.PlayerData.job and Player.PlayerData.job.grade or {}
    return tostring(g.name or 'Officer'), tonumber(g.level) or 0, g.isboss == true
end

-- strips control characters (keeps newline/tab), trims, limits length
local function clean(s, maxLen, multiline)
    if type(s) ~= 'string' then return '' end
    s = s:gsub('\r\n', '\n'):gsub('\r', '\n')
    if multiline then
        s = s:gsub('[%z\1-\8\11\12\14-\31\127]', '')
    else
        s = s:gsub('[%z\1-\31\127]', ' ')
    end
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    if #s > maxLen then s = s:sub(1, maxLen) end
    return s
end

local function isSupervisor(Player)
    local _, level, boss = gradeOf(Player)
    return boss or level >= (Config.Reports.SupervisorGrade or 99)
end

-- ---------------------------------------------------------------------------
-- duty tracking (in memory, per citizenid, for this server session)
-- ---------------------------------------------------------------------------

local duty = {} -- [citizenid] = { on, since, accum, log = { {t, on, note} } }

local function pushLog(rec, on, note)
    rec.log[#rec.log + 1] = { t = os.time(), on = on, note = note }
    if #rec.log > 60 then table.remove(rec.log, 1) end
end

-- compares the real QBCore duty state with what we last saw and records changes
local function syncDuty(Player)
    local cid = Player.PlayerData.citizenid
    local cur = Player.PlayerData.job and Player.PlayerData.job.onduty == true or false
    local rec = duty[cid]
    if not rec then
        rec = { on = cur, since = cur and os.time() or nil, accum = 0, log = {} }
        duty[cid] = rec
        if cur then pushLog(rec, true, 'Already on duty when the workstation was first used') end
        return rec
    end
    if rec.on ~= cur then
        if cur then
            rec.since = os.time()
        else
            if rec.since then rec.accum = rec.accum + (os.time() - rec.since) end
            rec.since = nil
        end
        rec.on = cur
        pushLog(rec, cur)
    end
    return rec
end

local function dutySnapshot(rec)
    local total = rec.accum
    if rec.on and rec.since then total = total + (os.time() - rec.since) end
    return { onDuty = rec.on, since = rec.since, totalSeconds = total, now = os.time() }
end

-- client tells us it toggled duty; we verify the real state ourselves
RegisterNetEvent('pd-duty-terminal:server:dutyChanged', function()
    local src = source
    if not rateOk(src, 'dutyChanged', 300) then return end
    local Player = getCop(src)
    if not Player then return end
    syncDuty(Player)
end)

-- also catch toggles done elsewhere (qb-policejob, radial menu...)
AddEventHandler('QBCore:ToggleDuty', function()
    local src = source
    SetTimeout(500, function()
        local Player = getCop(src)
        if Player then syncDuty(Player) end
    end)
end)

AddEventHandler('playerDropped', function()
    lastCall[source] = nil
end)

-- ---------------------------------------------------------------------------
-- callbacks: duty / roster / bulletins / shift log
-- ---------------------------------------------------------------------------

QBCore.Functions.CreateCallback('pd-duty-terminal:server:dutyState', function(source, cb)
    local Player = getCop(source)
    if not Player or not rateOk(source, 'dutyState', 400) then return cb(nil) end
    cb(dutySnapshot(syncDuty(Player)))
end)

QBCore.Functions.CreateCallback('pd-duty-terminal:server:roster', function(source, cb)
    local Player = getCop(source)
    if not Player or not rateOk(source, 'roster', 1000) then return cb(nil) end
    local list = {}
    for _, p in pairs(QBCore.Functions.GetQBPlayers()) do
        local job = p.PlayerData.job
        if job and job.type == 'leo' and job.onduty then
            local grade, level = gradeOf(p)
            list[#list + 1] = {
                name = fullName(p),
                callsign = callsignOf(p),
                grade = grade,
                level = level,
                dept = tostring(job.label or job.name or ''),
            }
        end
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    cb(list)
end)

QBCore.Functions.CreateCallback('pd-duty-terminal:server:bulletins', function(source, cb)
    local Player = getCop(source)
    if not Player or not rateOk(source, 'bulletins', 800) then return cb(nil) end
    local out = {}
    for _, b in ipairs(Config.Bulletins or {}) do
        out[#out + 1] = {
            level = tostring(b.level or 'info'),
            title = tostring(b.title or ''),
            text = tostring(b.text or ''),
            date = tostring(b.date or ''),
        }
    end
    cb(out)
end)

QBCore.Functions.CreateCallback('pd-duty-terminal:server:shiftLog', function(source, cb)
    local Player = getCop(source)
    if not Player or not rateOk(source, 'shiftLog', 800) then return cb(nil) end
    local rec = syncDuty(Player)
    local out = {}
    for i = #rec.log, 1, -1 do
        local e = rec.log[i]
        out[#out + 1] = { t = e.t, on = e.on, note = e.note }
    end
    local snap = dutySnapshot(rec)
    cb({ entries = out, totalSeconds = snap.totalSeconds })
end)

-- ---------------------------------------------------------------------------
-- reports (own table, auto-created)
-- ---------------------------------------------------------------------------

local REPORT_TYPES = { incident = true, arrest = true, traffic = true, general = true }
local tableReady = false

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_terminal_reports` (
            `id` int(10) unsigned NOT NULL AUTO_INCREMENT,
            `citizenid` varchar(50) NOT NULL,
            `author_name` varchar(100) NOT NULL DEFAULT '',
            `callsign` varchar(20) NOT NULL DEFAULT '',
            `type` varchar(20) NOT NULL DEFAULT 'general',
            `title` varchar(100) NOT NULL,
            `location` varchar(150) NOT NULL DEFAULT '',
            `involved` varchar(500) NOT NULL DEFAULT '',
            `plates` varchar(255) NOT NULL DEFAULT '',
            `narrative` text NOT NULL,
            `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
            `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_citizenid` (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
    ]])
    tableReady = true
end)

local function ts(v)
    -- oxmysql returns timestamps as ms epoch numbers (or strings on some configs)
    if type(v) == 'number' then
        if v > 100000000000 then return math.floor(v / 1000) end
        return v
    end
    return 0
end

QBCore.Functions.CreateCallback('pd-duty-terminal:server:reportList', function(source, cb, scope)
    local Player = getCop(source)
    if not Player or not tableReady or not rateOk(source, 'reportList', 600) then return cb(nil) end
    local limit = tonumber(Config.Reports.ListLimit) or 100
    local rows
    if scope == 'all' and isSupervisor(Player) then
        rows = MySQL.query.await(
            'SELECT id, citizenid, author_name, callsign, type, title, location, created_at, updated_at FROM vbrp_terminal_reports ORDER BY id DESC LIMIT ?',
            { limit })
    else
        scope = 'mine'
        rows = MySQL.query.await(
            'SELECT id, citizenid, author_name, callsign, type, title, location, created_at, updated_at FROM vbrp_terminal_reports WHERE citizenid = ? ORDER BY id DESC LIMIT ?',
            { Player.PlayerData.citizenid, limit })
    end
    local mine = Player.PlayerData.citizenid
    local out = {}
    for _, r in ipairs(rows or {}) do
        out[#out + 1] = {
            id = r.id, type = r.type, title = r.title, location = r.location,
            author = r.author_name, callsign = r.callsign,
            own = r.citizenid == mine,
            created = ts(r.created_at), updated = ts(r.updated_at),
        }
    end
    cb({ reports = out, scope = scope, canViewAll = isSupervisor(Player) })
end)

QBCore.Functions.CreateCallback('pd-duty-terminal:server:reportGet', function(source, cb, id)
    local Player = getCop(source)
    id = math.floor(tonumber(id) or 0)
    if not Player or not tableReady or id <= 0 or not rateOk(source, 'reportGet', 300) then return cb(nil) end
    local r = MySQL.single.await('SELECT * FROM vbrp_terminal_reports WHERE id = ?', { id })
    if not r then return cb(nil) end
    local own = r.citizenid == Player.PlayerData.citizenid
    if not own and not isSupervisor(Player) then return cb(nil) end
    cb({
        id = r.id, type = r.type, title = r.title, location = r.location,
        involved = r.involved, plates = r.plates, narrative = r.narrative,
        author = r.author_name, callsign = r.callsign, own = own,
        created = ts(r.created_at), updated = ts(r.updated_at),
    })
end)

-- data: { id?, type, title, location, involved, plates, narrative }
QBCore.Functions.CreateCallback('pd-duty-terminal:server:reportSave', function(source, cb, data)
    local Player = getCop(source)
    if not Player or not tableReady then return cb({ ok = false, error = 'Not available.' }) end
    if not rateOk(source, 'reportSave', 1500) then return cb({ ok = false, error = 'Slow down, try again in a moment.' }) end
    if type(data) ~= 'table' then return cb({ ok = false, error = 'Bad request.' }) end

    local rtype = type(data.type) == 'string' and data.type:lower() or 'general'
    if not REPORT_TYPES[rtype] then rtype = 'general' end
    local title = clean(data.title, 100, false)
    local location = clean(data.location, 150, false)
    local involved = clean(data.involved, 500, true)
    local plates = clean(data.plates, 255, false)
    local narrative = clean(data.narrative, 4000, true)
    if title == '' then return cb({ ok = false, error = 'A title is required.' }) end
    if narrative == '' then return cb({ ok = false, error = 'The narrative cannot be empty.' }) end

    local cid = Player.PlayerData.citizenid
    local id = math.floor(tonumber(data.id) or 0)

    if id > 0 then
        local affected = MySQL.update.await(
            'UPDATE vbrp_terminal_reports SET type = ?, title = ?, location = ?, involved = ?, plates = ?, narrative = ? WHERE id = ? AND citizenid = ?',
            { rtype, title, location, involved, plates, narrative, id, cid })
        -- affected can be 0 when nothing changed; make sure the row is really theirs
        if not affected or affected == 0 then
            local row = MySQL.single.await('SELECT id FROM vbrp_terminal_reports WHERE id = ? AND citizenid = ?', { id, cid })
            if not row then return cb({ ok = false, error = 'You can only edit your own reports.' }) end
        end
        return cb({ ok = true, id = id })
    end

    local cnt = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_terminal_reports WHERE citizenid = ?', { cid })
    if (tonumber(cnt) or 0) >= (Config.Reports.MaxPerOfficer or 300) then
        return cb({ ok = false, error = 'Report limit reached. Delete an old report first.' })
    end
    local newId = MySQL.insert.await(
        'INSERT INTO vbrp_terminal_reports (citizenid, author_name, callsign, type, title, location, involved, plates, narrative) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { cid, fullName(Player):sub(1, 100), callsignOf(Player):sub(1, 20), rtype, title, location, involved, plates, narrative })
    if not newId then return cb({ ok = false, error = 'Could not save the report.' }) end
    cb({ ok = true, id = newId })
end)

QBCore.Functions.CreateCallback('pd-duty-terminal:server:reportDelete', function(source, cb, id)
    local Player = getCop(source)
    id = math.floor(tonumber(id) or 0)
    if not Player or not tableReady or id <= 0 then return cb({ ok = false, error = 'Bad request.' }) end
    if not rateOk(source, 'reportDelete', 1000) then return cb({ ok = false, error = 'Slow down.' }) end
    local affected = MySQL.update.await('DELETE FROM vbrp_terminal_reports WHERE id = ? AND citizenid = ?',
        { id, Player.PlayerData.citizenid })
    if not affected or affected == 0 then return cb({ ok = false, error = 'You can only delete your own reports.' }) end
    cb({ ok = true })
end)
