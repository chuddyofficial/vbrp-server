-- vbrp-news / server/menu.lua  (NEWS-MENU worker)
-- Media team control center: live control proxy, newsroom stories, rundown, public feed,
-- team, equipment, archive.
--
-- Callbacks (ox_lib):
--   vbrp-news:menu:open            () -> { ok, data } | { ok=false, err }   (bootstrap for the NUI)
--   vbrp-news:menu:access          () -> boolean                            (cheap re-check, used by the client)
--   vbrp-news:menu:call            (name, args) -> { ok, data?, err? }      (dispatch table below)
-- Public feed (any player, for the phone app), registered BOTH as ox_lib and QBCore callback:
--   vbrp-news:server:getFeed       (limit, beforeId) -> { posts = {...}, hasMore = bool }
-- Export:
--   exports['vbrp-news']:GetFeed(limit, beforeId)  -> same table as above (no rate limit)

local QBCore = exports['qb-core']:GetCoreObject()

local JOB = 'reporter'
local CATEGORIES = { Breaking = true, Crime = true, Politics = true, Business = true, Sport = true, Weather = true, Community = true }
local STATUSES = { Draft = true, Ready = true, Aired = true, Archived = true }
local PRIORITIES = { low = true, normal = true, high = true, urgent = true }
local GEAR = { 'newscam', 'newsmic', 'newsbmic' }
local GEAR_COOLDOWN = 3600
local MAX = { title = 120, body = 8000, ticker = 200, name = 60, url = 300, summary = 300, label = 40 }

local ready = false

-- ---------------------------------------------------------------- helpers

--- Call an export of the news-core worker safely. Returns ok, a, b.
local function news(fn, ...)
    local ok, a, b = pcall(function(...)
        local res = exports['vbrp-news']
        local f = res[fn]
        if not f then return nil end
        return f(res, ...)
    end, ...)
    if not ok then return false, nil, nil end
    return true, a, b
end

local function cfg()
    local ok, a = news('GetConfig')
    if ok and type(a) == 'table' then return a end
    return {}
end

local function channelName()
    local c = cfg()
    if c.channelName then return tostring(c.channelName) end
    if type(Config) == 'table' and Config.ChannelName then return tostring(Config.ChannelName) end
    return 'Vice Beach News'
end

local function getPlayer(src) return QBCore.Functions.GetPlayer(src) end

local function isAdmin(src)
    local ok, r = pcall(QBCore.Functions.HasPermission, src, 'admin')
    if ok and r then return true end
    ok, r = pcall(QBCore.Functions.HasPermission, src, 'god')
    return ok and r and true or false
end

local function jobHasBossGrade()
    local j = QBCore.Shared.Jobs and QBCore.Shared.Jobs[JOB]
    if not j or not j.grades then return false end
    for _, g in pairs(j.grades) do
        if g.isboss then return true end
    end
    return false
end

local function hasReporterJob(P)
    return P and P.PlayerData.job and P.PlayerData.job.name == JOB
end

--- Access: reporter job or admin (or the core worker says staff).
local function hasAccess(src)
    if type(src) ~= 'number' or src <= 0 then return false end
    local P = getPlayer(src)
    if not P then return false end
    if hasReporterJob(P) then return true end
    if isAdmin(src) then return true end
    local ok, staff = news('IsNewsStaff', src)
    return ok and staff == true
end

local function isBoss(src, P)
    P = P or getPlayer(src)
    if not P then return false end
    if isAdmin(src) then return true end
    local job = P.PlayerData.job
    if job and job.name == JOB and (job.isboss or (job.grade and job.grade.isboss)) then return true end
    return false
end

local function cid(P) return P.PlayerData.citizenid end
local function fullName(P)
    local c = P.PlayerData.charinfo or {}
    local n = ((c.firstname or '') .. ' ' .. (c.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
    return n
end

-- rate limiter: per source + key, minimum seconds between calls
local lastCall = {}
local function limited(src, key, secs)
    local k = src .. ':' .. key
    local now = GetGameTimer()
    local l = lastCall[k]
    if l and (now - l) < (secs * 1000) then return true end
    lastCall[k] = now
    return false
end
AddEventHandler('playerDropped', function()
    local p = tostring(source) .. ':'
    for k in pairs(lastCall) do
        if k:sub(1, #p) == p then lastCall[k] = nil end
    end
end)

-- text sanitising
local function clean(s, max, allowNewline)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%z\1-\8\11\12\14-\31]', '')
    if not allowNewline then s = s:gsub('[\r\n\t]', ' ') end
    s = s:gsub('^%s+', ''):gsub('%s+$', '')
    if #s > max then s = s:sub(1, max) end
    return s
end

local function validUrl(u)
    if u == nil or u == '' then return '' end
    if type(u) ~= 'string' or #u > MAX.url then return nil end
    if u:sub(1, 8):lower() ~= 'https://' then return nil end
    if u:find('[%s"\'<>\\`%c]') then return nil end
    if #u <= 8 then return nil end
    return u
end

local function toNum(v, default)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return default end
    return math.floor(v)
end

local function fail(err) return { ok = false, err = err } end
local function good(data) return { ok = true, data = data } end

-- ---------------------------------------------------------------- database

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_news_stories` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `title` VARCHAR(120) NOT NULL,
        `category` VARCHAR(20) NOT NULL DEFAULT 'Community',
        `body` TEXT NULL,
        `photo` VARCHAR(300) NOT NULL DEFAULT '',
        `status` VARCHAR(12) NOT NULL DEFAULT 'Draft',
        `priority` VARCHAR(10) NOT NULL DEFAULT 'normal',
        `author_cid` VARCHAR(50) NOT NULL DEFAULT '',
        `author_name` VARCHAR(80) NOT NULL DEFAULT '',
        `assigned_name` VARCHAR(80) NOT NULL DEFAULT '',
        `created_at` BIGINT NOT NULL DEFAULT 0,
        `updated_at` BIGINT NOT NULL DEFAULT 0,
        `aired_at` BIGINT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`),
        KEY `idx_status` (`status`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_news_rundown` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `story_id` INT NOT NULL,
        `position` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uq_story` (`story_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_news_posts` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `story_id` INT NOT NULL DEFAULT 0,
        `headline` VARCHAR(120) NOT NULL,
        `summary` VARCHAR(300) NOT NULL DEFAULT '',
        `body` TEXT NULL,
        `category` VARCHAR(20) NOT NULL DEFAULT 'Community',
        `photo` VARCHAR(300) NOT NULL DEFAULT '',
        `author_name` VARCHAR(80) NOT NULL DEFAULT '',
        `author_cid` VARCHAR(50) NOT NULL DEFAULT '',
        `published_at` BIGINT NOT NULL DEFAULT 0,
        `breaking` TINYINT(1) NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`),
        KEY `idx_pub` (`published_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_news_presets` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `kind` VARCHAR(10) NOT NULL,
        `a` VARCHAR(200) NOT NULL DEFAULT '',
        `b` VARCHAR(200) NOT NULL DEFAULT '',
        `author_cid` VARCHAR(50) NOT NULL DEFAULT '',
        PRIMARY KEY (`id`),
        KEY `idx_kind` (`kind`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_news_gear` (
        `citizenid` VARCHAR(50) NOT NULL,
        `last_collect` BIGINT NOT NULL DEFAULT 0,
        PRIMARY KEY (`citizenid`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
    ready = true
end)

-- ---------------------------------------------------------------- public feed

local function rowToPost(r)
    return {
        id = r.id, headline = r.headline, summary = r.summary or '', body = r.body or '',
        category = r.category, photo = r.photo or '', author = r.author_name or '',
        publishedAt = r.published_at, breaking = (r.breaking == 1 or r.breaking == true),
    }
end

local function GetFeed(limit, beforeId)
    if not ready then return { posts = {}, hasMore = false } end
    limit = math.min(30, math.max(1, toNum(limit, 20)))
    beforeId = toNum(beforeId, 0)
    local rows
    if beforeId > 0 then
        rows = MySQL.query.await('SELECT * FROM vbrp_news_posts WHERE id < ? ORDER BY id DESC LIMIT ?', { beforeId, limit + 1 })
    else
        rows = MySQL.query.await('SELECT * FROM vbrp_news_posts ORDER BY id DESC LIMIT ?', { limit + 1 })
    end
    rows = rows or {}
    local hasMore = #rows > limit
    local posts = {}
    for i = 1, math.min(#rows, limit) do posts[#posts + 1] = rowToPost(rows[i]) end
    return { posts = posts, hasMore = hasMore }
end
exports('GetFeed', GetFeed)

lib.callback.register('vbrp-news:server:getFeed', function(src, limit, beforeId)
    if type(src) ~= 'number' or src <= 0 or limited(src, 'feed', 1) then return { posts = {}, hasMore = false, rateLimited = true } end
    return GetFeed(limit, beforeId)
end)
QBCore.Functions.CreateCallback('vbrp-news:server:getFeed', function(src, cb, limit, beforeId)
    if type(src) ~= 'number' or src <= 0 or limited(src, 'feed', 1) then
        return cb({ posts = {}, hasMore = false, rateLimited = true })
    end
    cb(GetFeed(limit, beforeId))
end)

-- ---------------------------------------------------------------- handlers

local H = {}
local RATE = {} -- per handler minimum seconds between calls

local function storyRow(r)
    return {
        id = r.id, title = r.title, category = r.category, body = r.body or '', photo = r.photo or '',
        status = r.status, priority = r.priority, authorCid = r.author_cid, author = r.author_name,
        assigned = r.assigned_name or '', createdAt = r.created_at, updatedAt = r.updated_at, airedAt = r.aired_at,
    }
end

local function getStory(id)
    id = toNum(id, 0)
    if id <= 0 then return nil end
    return MySQL.single.await('SELECT * FROM vbrp_news_stories WHERE id = ?', { id })
end

local function canEditStory(src, P, s)
    return s.author_cid == cid(P) or isBoss(src, P)
end

-- ----- live control
local function liveState(src)
    local ok, mine = news('GetBroadcastForSource', src)
    local ok2, all = news('GetLiveBroadcasts')
    local out = { coreOnline = ok and ok2 and (all ~= nil), mine = nil, all = {} }
    if type(mine) == 'table' then out.mine = mine end
    if type(all) == 'table' then out.all = all end
    return out
end

H['live.state'] = function(src)
    local d = liveState(src)
    d.now = os.time()
    return good(d)
end

H['live.start'] = function(src, a)
    local title = clean(a.title, MAX.title)
    if not title or title == '' then return fail('Enter a broadcast title.') end
    local ok, r1, r2 = news('StartBroadcast', src, title)
    if not ok then return fail('News system is offline.') end
    if r1 == false or r1 == nil then return fail(type(r2) == 'string' and r2 or 'Could not go live (do you hold a camera?).') end
    return good({ id = r2 })
end

H['live.end'] = function(src)
    local ok, r = news('EndBroadcast', src)
    if not ok then return fail('News system is offline.') end
    if not r then return fail('You are not live.') end
    return good(true)
end

H['live.ticker'] = function(src, a)
    local t = clean(a.text, MAX.ticker)
    if not t or t == '' then return fail('Enter ticker text.') end
    local ok, r = news('SetTicker', src, t)
    if not ok then return fail('News system is offline.') end
    if not r then return fail('Go live first to push to the ticker.') end
    return good(true)
end

H['live.lowerthird'] = function(src, a)
    local n, t = clean(a.name, MAX.name), clean(a.title, MAX.name)
    if not n or n == '' then return fail('Enter a name.') end
    local ok, r = news('SetLowerThird', src, n, t or '')
    if not ok then return fail('News system is offline.') end
    if not r then return fail('Go live first.') end
    return good(true)
end

H['live.breaking'] = function(src, a)
    local on = a.on == true
    local h = clean(a.headline, MAX.ticker) or ''
    if on and h == '' then return fail('Enter a breaking headline.') end
    local ok, r = news('SetBreaking', src, on, h)
    if not ok then return fail('News system is offline.') end
    if not r then return fail('Go live first.') end
    return good(true)
end

H['live.alert'] = function(src, a)
    local h = clean(a.headline, MAX.title)
    local b = clean(a.body, MAX.ticker) or ''
    if not h or h == '' then return fail('Enter a headline.') end
    local ok, r = news('SendBreakingAlert', src, h, b)
    if not ok then return fail('News system is offline.') end
    if not r then return fail('Alert could not be sent.') end
    return good(true)
end
RATE['live.alert'] = 15

-- ----- presets
H['preset.list'] = function()
    local rows = MySQL.query.await('SELECT id, kind, a, b FROM vbrp_news_presets ORDER BY id DESC LIMIT 100') or {}
    local out = { ticker = {}, talent = {} }
    for _, r in ipairs(rows) do
        local t = out[r.kind]
        if t then t[#t + 1] = { id = r.id, a = r.a, b = r.b } end
    end
    return good(out)
end

H['preset.save'] = function(src, a, P)
    local kind = a.kind
    if kind ~= 'ticker' and kind ~= 'talent' then return fail('Bad preset type.') end
    local pa = clean(a.a, kind == 'ticker' and MAX.ticker or MAX.name)
    local pb = kind == 'talent' and (clean(a.b, MAX.name) or '') or ''
    if not pa or pa == '' then return fail('Preset is empty.') end
    local c = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_news_presets WHERE kind = ?', { kind }) or 0
    if c >= 30 then return fail('Preset limit reached (30). Delete one first.') end
    MySQL.insert.await('INSERT INTO vbrp_news_presets (kind, a, b, author_cid) VALUES (?, ?, ?, ?)', { kind, pa, pb, cid(P) })
    return good(true)
end
RATE['preset.save'] = 1

H['preset.delete'] = function(src, a, P)
    local id = toNum(a.id, 0)
    if id <= 0 then return fail('Bad preset.') end
    local r = MySQL.single.await('SELECT author_cid FROM vbrp_news_presets WHERE id = ?', { id })
    if not r then return fail('Preset not found.') end
    if r.author_cid ~= cid(P) and not isBoss(src, P) then return fail('Only the author or a boss can delete this preset.') end
    MySQL.update.await('DELETE FROM vbrp_news_presets WHERE id = ?', { id })
    return good(true)
end

-- ----- stories
H['story.list'] = function(src, a)
    local rows = MySQL.query.await('SELECT * FROM vbrp_news_stories ORDER BY (status = \'Archived\'), updated_at DESC LIMIT 300') or {}
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = storyRow(r) end
    local P = getPlayer(src)
    return good({ stories = out, me = P and cid(P) or '', boss = isBoss(src, P) })
end

H['story.save'] = function(src, a, P)
    local id = toNum(a.id, 0)
    local title = clean(a.title, MAX.title)
    if not title or title == '' then return fail('A title is required.') end
    local category = CATEGORIES[a.category] and a.category or nil
    if not category then return fail('Pick a category.') end
    local status = STATUSES[a.status] and a.status or 'Draft'
    local priority = PRIORITIES[a.priority] and a.priority or 'normal'
    local body = clean(a.body or '', MAX.body, true) or ''
    local photo = validUrl(a.photo)
    if photo == nil then return fail('Photo must be an https:// link (max 300 characters).') end
    local assigned = clean(a.assigned or '', MAX.name) or ''
    local now = os.time()
    if id > 0 then
        local s = getStory(id)
        if not s then return fail('Story not found.') end
        if not canEditStory(src, P, s) then return fail('Only the author or a boss can edit this story.') end
        local aired = s.aired_at
        if status == 'Aired' and (aired or 0) == 0 then aired = now end
        MySQL.update.await('UPDATE vbrp_news_stories SET title=?, category=?, body=?, photo=?, status=?, priority=?, assigned_name=?, updated_at=?, aired_at=? WHERE id=?',
            { title, category, body, photo, status, priority, assigned, now, aired or 0, id })
        return good({ id = id })
    end
    local cnt = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_news_stories WHERE author_cid = ? AND status <> \'Archived\'', { cid(P) }) or 0
    if cnt >= 200 then return fail('Too many open stories. Archive some first.') end
    local nid = MySQL.insert.await('INSERT INTO vbrp_news_stories (title, category, body, photo, status, priority, author_cid, author_name, assigned_name, created_at, updated_at, aired_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)',
        { title, category, body, photo, status, priority, cid(P), clean(fullName(P), MAX.name) or '', assigned, now, now, status == 'Aired' and now or 0 })
    return good({ id = nid })
end
RATE['story.save'] = 1

H['story.delete'] = function(src, a, P)
    local s = getStory(a.id)
    if not s then return fail('Story not found.') end
    if not canEditStory(src, P, s) then return fail('Only the author or a boss can delete this story.') end
    MySQL.update.await('DELETE FROM vbrp_news_rundown WHERE story_id = ?', { s.id })
    MySQL.update.await('DELETE FROM vbrp_news_stories WHERE id = ?', { s.id })
    return good(true)
end

H['story.setStatus'] = function(src, a, P)
    local s = getStory(a.id)
    if not s then return fail('Story not found.') end
    local status = STATUSES[a.status] and a.status
    if not status then return fail('Bad status.') end
    local now = os.time()
    MySQL.update.await('UPDATE vbrp_news_stories SET status=?, updated_at=?, aired_at=? WHERE id=?',
        { status, now, (status == 'Aired' and (s.aired_at or 0) == 0) and now or (s.aired_at or 0), s.id })
    return good(true)
end

H['story.toTicker'] = function(src, a)
    local s = getStory(a.id)
    if not s then return fail('Story not found.') end
    local ok, r = news('SetTicker', src, clean(s.title, MAX.ticker))
    if not ok then return fail('News system is offline.') end
    if not r then return fail('Go live first to push to the ticker.') end
    return good(true)
end
RATE['story.toTicker'] = 1

-- ----- rundown
local function rundownList()
    local rows = MySQL.query.await([[SELECT r.id AS rid, r.position, s.* FROM vbrp_news_rundown r
        JOIN vbrp_news_stories s ON s.id = r.story_id ORDER BY r.position ASC, r.id ASC]]) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local s = storyRow(r)
        s.rid = r.rid
        out[#out + 1] = s
    end
    return out
end

local function renumber()
    local rows = MySQL.query.await('SELECT id FROM vbrp_news_rundown ORDER BY position ASC, id ASC') or {}
    for i, r in ipairs(rows) do
        MySQL.update.await('UPDATE vbrp_news_rundown SET position = ? WHERE id = ?', { i, r.id })
    end
end

H['rundown.list'] = function() return good(rundownList()) end

H['rundown.add'] = function(src, a)
    local s = getStory(a.id)
    if not s then return fail('Story not found.') end
    local c = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_news_rundown') or 0
    if c >= 40 then return fail('Rundown is full (40).') end
    local ex = MySQL.scalar.await('SELECT id FROM vbrp_news_rundown WHERE story_id = ?', { s.id })
    if ex then return fail('Already in the rundown.') end
    local pos = (MySQL.scalar.await('SELECT MAX(position) FROM vbrp_news_rundown') or 0) + 1
    MySQL.insert.await('INSERT INTO vbrp_news_rundown (story_id, position) VALUES (?, ?)', { s.id, pos })
    return good(true)
end

H['rundown.remove'] = function(src, a)
    MySQL.update.await('DELETE FROM vbrp_news_rundown WHERE story_id = ?', { toNum(a.id, 0) })
    renumber()
    return good(true)
end

H['rundown.move'] = function(src, a)
    local sid = toNum(a.id, 0)
    local dir = a.dir == 'up' and -1 or (a.dir == 'down' and 1 or 0)
    if sid <= 0 or dir == 0 then return fail('Bad move.') end
    renumber()
    local rows = MySQL.query.await('SELECT id, story_id, position FROM vbrp_news_rundown ORDER BY position ASC') or {}
    for i, r in ipairs(rows) do
        if r.story_id == sid then
            local o = rows[i + dir]
            if o then
                MySQL.update.await('UPDATE vbrp_news_rundown SET position = ? WHERE id = ?', { o.position, r.id })
                MySQL.update.await('UPDATE vbrp_news_rundown SET position = ? WHERE id = ?', { r.position, o.id })
            end
            break
        end
    end
    return good(true)
end
RATE['rundown.move'] = 0.3

H['rundown.clear'] = function(src, a, P)
    MySQL.update.await('DELETE FROM vbrp_news_rundown')
    return good(true)
end

-- ----- publish
H['publish.list'] = function(src)
    local ready_ = MySQL.query.await('SELECT * FROM vbrp_news_stories WHERE status IN (\'Ready\',\'Aired\') ORDER BY updated_at DESC LIMIT 100') or {}
    local posts = MySQL.query.await('SELECT * FROM vbrp_news_posts ORDER BY id DESC LIMIT 100') or {}
    local published = {}
    for _, p in ipairs(posts) do published[p.story_id] = p.id end
    local st = {}
    for _, r in ipairs(ready_) do
        local s = storyRow(r)
        s.postId = published[r.id]
        st[#st + 1] = s
    end
    local pp = {}
    for _, p in ipairs(posts) do
        local x = rowToPost(p)
        x.storyId = p.story_id
        x.authorCid = p.author_cid
        pp[#pp + 1] = x
    end
    local P = getPlayer(src)
    return good({ stories = st, posts = pp, me = P and cid(P) or '', boss = isBoss(src, P) })
end

H['publish.post'] = function(src, a, P)
    local s = getStory(a.id)
    if not s then return fail('Story not found.') end
    if s.status ~= 'Ready' and s.status ~= 'Aired' then return fail('Only Ready stories can be published.') end
    if MySQL.scalar.await('SELECT id FROM vbrp_news_posts WHERE story_id = ?', { s.id }) then
        return fail('This story is already published. Unpublish it first.')
    end
    local headline = clean(a.headline or s.title, MAX.title)
    if not headline or headline == '' then headline = s.title end
    local summary = clean(a.summary or '', MAX.summary)
    if not summary or summary == '' then summary = clean((s.body or ''):sub(1, MAX.summary), MAX.summary) or '' end
    local breaking = a.breaking == true
    local pid = MySQL.insert.await('INSERT INTO vbrp_news_posts (story_id, headline, summary, body, category, photo, author_name, author_cid, published_at, breaking) VALUES (?,?,?,?,?,?,?,?,?,?)',
        { s.id, headline, summary, s.body or '', s.category, s.photo or '', s.author_name or '', cid(P), os.time(), breaking and 1 or 0 })
    MySQL.update.await('DELETE FROM vbrp_news_posts WHERE id <= ?', { (pid or 0) - 500 }) -- keep the newest ~500
    local alerted = false
    if breaking then
        local ok, r = news('SendBreakingAlert', src, headline, summary)
        alerted = ok and r == true
    end
    return good({ id = pid, alerted = alerted })
end
RATE['publish.post'] = 3

H['publish.unpublish'] = function(src, a, P)
    local id = toNum(a.id, 0)
    local p = id > 0 and MySQL.single.await('SELECT id, author_cid FROM vbrp_news_posts WHERE id = ?', { id })
    if not p then return fail('Post not found.') end
    if p.author_cid ~= cid(P) and not isBoss(src, P) then return fail('Only the publisher or a boss can unpublish.') end
    MySQL.update.await('DELETE FROM vbrp_news_posts WHERE id = ?', { id })
    return good(true)
end

-- ----- team
H['team.list'] = function(src)
    local out = {}
    for s, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if hasReporterJob(P) then
            local ok, b = news('GetBroadcastForSource', tonumber(s))
            out[#out + 1] = {
                src = tonumber(s), name = fullName(P), grade = (P.PlayerData.job.grade and P.PlayerData.job.grade.name) or 'Reporter',
                level = (P.PlayerData.job.grade and P.PlayerData.job.grade.level) or 0,
                onduty = P.PlayerData.job.onduty and true or false, live = (ok and type(b) == 'table') and (b.title or true) or false,
                boss = (P.PlayerData.job.isboss or (P.PlayerData.job.grade and P.PlayerData.job.grade.isboss)) and true or false,
            }
        end
    end
    table.sort(out, function(x, y) return (x.level or 0) > (y.level or 0) end)
    local P = getPlayer(src)
    return good({
        members = out, me = src, onduty = P and P.PlayerData.job.onduty and true or false,
        isReporter = hasReporterJob(P) and true or false,
        bossControls = jobHasBossGrade() and isBoss(src, P),
    })
end

H['team.duty'] = function(src, a, P)
    if not hasReporterJob(P) then return fail('You are not on the news team.') end
    local on = a.on == true
    P.Functions.SetJobDuty(on)
    TriggerClientEvent('QBCore:Notify', src, on and 'You are now on duty.' or 'You are now off duty.', 'primary')
    return good({ onduty = on })
end
RATE['team.duty'] = 2

H['team.recruit'] = function(src, a, P)
    if not jobHasBossGrade() or not isBoss(src, P) then return fail('Boss access required.') end
    local tid = toNum(a.id, 0)
    if tid <= 0 or tid == src then return fail('Enter another player ID.') end
    local T = getPlayer(tid)
    if not T then return fail('Player not online.') end
    T.Functions.SetJob(JOB, 0)
    TriggerClientEvent('QBCore:Notify', tid, 'You joined the news team.', 'success')
    return good(true)
end
RATE['team.recruit'] = 2

H['team.fire'] = function(src, a, P)
    if not jobHasBossGrade() or not isBoss(src, P) then return fail('Boss access required.') end
    local tid = toNum(a.id, 0)
    local T = tid > 0 and getPlayer(tid)
    if not T or not hasReporterJob(T) then return fail('That player is not on the team.') end
    if tid == src then return fail('You cannot remove yourself.') end
    T.Functions.SetJob('unemployed', 0)
    TriggerClientEvent('QBCore:Notify', tid, 'You were removed from the news team.', 'error')
    return good(true)
end
RATE['team.fire'] = 2

-- ----- equipment
local function hqCoords()
    local hq = type(Config) == 'table' and Config.HQ or nil
    if not hq then return nil end
    local c = hq.coords or hq.pos or hq
    if c and c.x and c.y and c.z then return c, tonumber(hq.radius) or 40.0 end
    return nil
end

local function hasItem(src, name)
    local ok, r = pcall(function() return exports['qb-inventory']:HasItem(src, name, 1) end)
    return ok and r and true or false
end

local function gearList(src)
    local out = {}
    for _, g in ipairs(GEAR) do
        local def = QBCore.Shared.Items[g]
        out[#out + 1] = { name = g, label = def and def.label or g, exists = def ~= nil, has = def ~= nil and hasItem(src, g) }
    end
    return out
end

H['equip.state'] = function(src, a, P)
    local last = MySQL.scalar.await('SELECT last_collect FROM vbrp_news_gear WHERE citizenid = ?', { cid(P) }) or 0
    local wait = math.max(0, (last + GEAR_COOLDOWN) - os.time())
    local c = hqCoords()
    return good({ gear = gearList(src), cooldown = wait, needsHQ = c ~= nil, isReporter = hasReporterJob(P) and true or false })
end

H['equip.collect'] = function(src, a, P)
    if not hasReporterJob(P) then return fail('Only news team members can collect equipment.') end
    local c, radius = hqCoords()
    if c then
        local ped = GetPlayerPed(src)
        local p = ped and ped ~= 0 and GetEntityCoords(ped)
        if not p or #(vector3(p.x, p.y, p.z) - vector3(c.x, c.y, c.z)) > radius then
            return fail('You need to be at the news HQ to collect equipment.')
        end
    end
    local last = MySQL.scalar.await('SELECT last_collect FROM vbrp_news_gear WHERE citizenid = ?', { cid(P) }) or 0
    if os.time() - last < GEAR_COOLDOWN then
        return fail(('Equipment can be collected once per hour (%d min left).'):format(math.ceil((GEAR_COOLDOWN - (os.time() - last)) / 60)))
    end
    local given = {}
    for _, g in ipairs(GEAR) do
        if QBCore.Shared.Items[g] and not hasItem(src, g) then
            local ok, added = pcall(function() return exports['qb-inventory']:AddItem(src, g, 1, false, nil, 'vbrp-news:collect') end)
            if ok and added then given[#given + 1] = g end
        end
    end
    if #given == 0 then return fail('You already carry everything (or your bag is full).') end
    MySQL.query.await('INSERT INTO vbrp_news_gear (citizenid, last_collect) VALUES (?, ?) ON DUPLICATE KEY UPDATE last_collect = VALUES(last_collect)', { cid(P), os.time() })
    for _, g in ipairs(given) do
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[g], 'add', 1)
    end
    return good({ given = given, gear = gearList(src) })
end
RATE['equip.collect'] = 3

-- ----- archive
local function normTime(v)
    if type(v) ~= 'number' then return 0 end
    if v > 100000000000 then return math.floor(v / 1000) end
    return math.floor(v)
end

H['archive.list'] = function(src, a)
    local q = clean(a.q or '', 60) or ''
    local filter = a.filter
    local like = '%' .. q:gsub('[%%_\\]', '\\%0') .. '%'
    local broadcasts, stories = {}, {}
    if filter ~= 'stories' then
        local ok, rows = pcall(function()
            return MySQL.query.await('SELECT id, title, reporter_name, started_at, ended_at, peak_viewers FROM vbrp_news_broadcasts WHERE title LIKE ? OR reporter_name LIKE ? ORDER BY id DESC LIMIT 100', { like, like })
        end)
        if ok and type(rows) == 'table' then
            for _, r in ipairs(rows) do
                local s, e = normTime(r.started_at), normTime(r.ended_at)
                broadcasts[#broadcasts + 1] = {
                    id = r.id, title = r.title, reporter = r.reporter_name, startedAt = s, endedAt = e,
                    duration = (e > 0 and s > 0) and math.max(0, e - s) or 0, peak = r.peak_viewers or 0,
                }
            end
        end
    end
    if filter ~= 'broadcasts' then
        local rows = MySQL.query.await('SELECT * FROM vbrp_news_stories WHERE status = \'Aired\' AND (title LIKE ? OR author_name LIKE ? OR category LIKE ?) ORDER BY aired_at DESC LIMIT 100', { like, like, like }) or {}
        for _, r in ipairs(rows) do stories[#stories + 1] = storyRow(r) end
    end
    return good({ broadcasts = broadcasts, stories = stories })
end
RATE['archive.list'] = 0.5

-- ---------------------------------------------------------------- entry points

lib.callback.register('vbrp-news:menu:access', function(src)
    return hasAccess(src)
end)

lib.callback.register('vbrp-news:menu:open', function(src)
    if limited(src, 'open', 1) then return fail('Slow down.') end
    if not hasAccess(src) then return fail('Media team only.') end
    local P = getPlayer(src)
    if not P then return fail('No character.') end
    return good({
        channel = channelName(), name = fullName(P), src = src,
        job = P.PlayerData.job and P.PlayerData.job.label or '',
        grade = P.PlayerData.job and P.PlayerData.job.grade and P.PlayerData.job.grade.name or '',
        boss = isBoss(src, P), admin = isAdmin(src), now = os.time(),
        reporter = hasReporterJob(P) and true or false,
        categories = { 'Breaking', 'Crime', 'Politics', 'Business', 'Sport', 'Weather', 'Community' },
        statuses = { 'Draft', 'Ready', 'Aired', 'Archived' },
        priorities = { 'low', 'normal', 'high', 'urgent' },
    })
end)

lib.callback.register('vbrp-news:menu:call', function(src, name, args)
    if type(src) ~= 'number' or src <= 0 then return fail('Invalid source.') end
    if not ready then return fail('News database is still starting.') end
    if type(name) ~= 'string' or not H[name] then return fail('Unknown action.') end
    if not hasAccess(src) then return { ok = false, err = 'Media team only.', denied = true } end
    local P = getPlayer(src)
    if not P then return fail('No character.') end
    if type(args) ~= 'table' then args = {} end
    local rate = RATE[name]
    if rate and limited(src, name, rate) then return fail('Please wait a moment.') end
    if limited(src, 'any', 0.05) then return fail('Too many requests.') end
    local ok, res = pcall(H[name], src, args, P)
    if not ok then
        print(('[vbrp-news] menu handler %s error: %s'):format(name, tostring(res)))
        return fail('Server error.')
    end
    return res
end)
