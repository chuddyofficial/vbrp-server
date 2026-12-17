-- vbrp-gangmenu core: database, ranks and permissions, stats, logs, helpers. Every other server file builds on VG.
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

VG = {}
VG.Ready = false
VG.HasLastUpdated = false

------------------------------------------------------------
-- Small helpers
------------------------------------------------------------

local locks = {}

--- Serialises fn per key across MySQL .await yield points (same idea as the qb-management ledger lock).
function VG.Lock(key, fn)
    while locks[key] do
        local p = promise.new()
        locks[key][#locks[key] + 1] = p
        Citizen.Await(p)
    end
    locks[key] = {}

    local results = table.pack(pcall(fn))

    local waiters = locks[key]
    locks[key] = nil
    for _, p in ipairs(waiters) do p:resolve(true) end

    if not results[1] then error(results[2], 0) end
    return table.unpack(results, 2, results.n)
end

function VG.Notify(src, msg, kind)
    TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary')
end

function VG.CharName(Player)
    local ci = Player and Player.PlayerData and Player.PlayerData.charinfo
    if ci and ci.firstname then
        local full = ('%s %s'):format(ci.firstname, ci.lastname or ''):gsub('%s+$', '')
        return full
    end
    return 'Unknown'
end

--- Whole number, not NaN/inf. Returns nil otherwise. Strings are accepted only when they are plain digits.
function VG.ToInt(v)
    if type(v) == 'string' then
        if not v:match('^%-?%d+$') or #v > 12 then return nil end
        v = tonumber(v)
    end
    if type(v) ~= 'number' or v ~= v or v == math.huge or v == -math.huge then return nil end
    if v ~= math.floor(v) then return nil end
    return v
end

--- Cleans a user string: strips control characters and trims. Returns nil when empty after cleaning.
function VG.CleanText(s, maxLen)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%c]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if #s == 0 then return nil end
    if #s > maxLen then s = s:sub(1, maxLen) end
    return s
end

------------------------------------------------------------
-- Action registry: the NUI talks to the server only through VG.Actions (see ui.lua for the gateway)
------------------------------------------------------------

VG.Actions = {}

function VG.Register(name, opts, fn)
    VG.Actions[name] = { fn = fn, mutating = opts.mutating == true, noGang = opts.noGang == true }
end

function VG.Fail(msg, extra)
    local r = extra or {}
    r.ok = false
    r.error = msg
    return r
end

function VG.Ok(t)
    t = t or {}
    t.ok = true
    return t
end

------------------------------------------------------------
-- Database
------------------------------------------------------------

local function setupDatabase()
    local ddl = {
        [[CREATE TABLE IF NOT EXISTS `vbrp_gang_stats` (
            `gang` VARCHAR(50) NOT NULL,
            `rep` INT NOT NULL DEFAULT 0,
            `level` INT NOT NULL DEFAULT 1,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`gang`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_gang_logs` (
            `id` BIGINT NOT NULL AUTO_INCREMENT,
            `gang` VARCHAR(50) NOT NULL,
            `citizenid` VARCHAR(50) DEFAULT NULL,
            `action` VARCHAR(40) NOT NULL,
            `details` TEXT DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `gang_time` (`gang`, `created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_gang_rep_log` (
            `id` BIGINT NOT NULL AUTO_INCREMENT,
            `gang` VARCHAR(50) NOT NULL,
            `amount` INT NOT NULL,
            `reason` VARCHAR(80) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `gang_time` (`gang`, `created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_gang_ranks` (
            `gang` VARCHAR(50) NOT NULL,
            `grade` INT NOT NULL,
            `label` VARCHAR(40) DEFAULT NULL,
            `permissions` TEXT DEFAULT NULL,
            `withdraw_limit` INT DEFAULT NULL,
            PRIMARY KEY (`gang`, `grade`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_gang_settings` (
            `gang` VARCHAR(50) NOT NULL,
            `motto` VARCHAR(80) DEFAULT NULL,
            `description` VARCHAR(400) DEFAULT NULL,
            `color` VARCHAR(7) DEFAULT NULL,
            `updated_by` VARCHAR(50) DEFAULT NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`gang`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_gang_fund_tx` (
            `id` BIGINT NOT NULL AUTO_INCREMENT,
            `gang` VARCHAR(50) NOT NULL,
            `citizenid` VARCHAR(50) NOT NULL,
            `type` ENUM('deposit','withdraw') NOT NULL,
            `amount` INT NOT NULL,
            `account` VARCHAR(20) NOT NULL,
            `status` ENUM('pending','done','failed') NOT NULL DEFAULT 'pending',
            `receipt` VARCHAR(30) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `gang_time` (`gang`, `created_at`),
            KEY `member_time` (`gang`, `citizenid`, `type`, `created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_gang_seen` (
            `citizenid` VARCHAR(50) NOT NULL,
            `gang` VARCHAR(50) NOT NULL,
            `last_seen` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`citizenid`),
            KEY `gang` (`gang`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    }
    for _, q in ipairs(ddl) do MySQL.query.await(q) end

    local col = MySQL.single.await("SHOW COLUMNS FROM `players` LIKE 'last_updated'")
    VG.HasLastUpdated = col ~= nil

    if Config.Logs.retentionDays and Config.Logs.retentionDays > 0 then
        MySQL.update.await('DELETE FROM vbrp_gang_logs WHERE created_at < (NOW() - INTERVAL ? DAY)', { Config.Logs.retentionDays })
        MySQL.update.await('DELETE FROM vbrp_gang_rep_log WHERE created_at < (NOW() - INTERVAL 3 DAY)')
    end

    VG.LoadRanks()
    VG.Ready = true
end

function VG.WaitReady()
    while not VG.Ready do Wait(50) end
end

CreateThread(function()
    while GetResourceState('oxmysql') ~= 'started' do Wait(100) end
    local ok, err = pcall(setupDatabase)
    if not ok then print(('^1[vbrp-gangmenu] database setup failed: %s^0'):format(tostring(err))) end
end)

------------------------------------------------------------
-- Gangs and grades (always read from QBCore.Shared.Gangs, nothing is hard-coded)
------------------------------------------------------------

local excluded = {}
for _, g in ipairs(Config.ExcludedGangs or {}) do excluded[g] = true end

function VG.Gang(name)
    if type(name) ~= 'string' or name == 'none' or excluded[name] then return nil end
    return QBCore.Shared.Gangs[name]
end

function VG.GangList()
    local list = {}
    for name in pairs(QBCore.Shared.Gangs) do
        if VG.Gang(name) then list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

--- Grades of a gang sorted by level: { { level, name, isboss } }
function VG.Grades(gang)
    local g = VG.Gang(gang)
    local list = {}
    if not g or type(g.grades) ~= 'table' then return list end
    for key, grade in pairs(g.grades) do
        local level = tonumber(key)
        if level then list[#list + 1] = { level = level, name = grade.name or ('Grade ' .. key), isboss = grade.isboss == true } end
    end
    table.sort(list, function(a, b) return a.level < b.level end)
    return list
end

function VG.GradeExists(gang, level)
    local g = VG.Gang(gang)
    return g ~= nil and type(level) == 'number' and g.grades[tostring(level)] ~= nil
end

function VG.IsBossLevel(gang, level)
    local g = VG.Gang(gang)
    local grade = g and g.grades[tostring(level)]
    return grade ~= nil and grade.isboss == true
end

--- The lowest grade level (used for new members)
function VG.LowestGrade(gang)
    local grades = VG.Grades(gang)
    return grades[1] and grades[1].level or 0
end

------------------------------------------------------------
-- Ranks and permissions
------------------------------------------------------------

local permKeys = {}
for _, p in ipairs(Config.Permissions) do permKeys[p.key] = true end
VG.PermKeys = permKeys

local rankRows = {} -- [gang][level] = { label, perms (set or nil), limit }

function VG.LoadRanks()
    rankRows = {}
    local rows = MySQL.query.await('SELECT gang, grade, label, permissions, withdraw_limit FROM vbrp_gang_ranks') or {}
    for _, row in ipairs(rows) do
        local perms
        if row.permissions then
            local ok, decoded = pcall(json.decode, row.permissions)
            if ok and type(decoded) == 'table' then
                perms = {}
                for k, v in pairs(decoded) do
                    if permKeys[k] and v == true then perms[k] = true end
                end
            end
        end
        rankRows[row.gang] = rankRows[row.gang] or {}
        rankRows[row.gang][row.grade] = { label = row.label, perms = perms, limit = row.withdraw_limit }
    end
end

local function bestEntry(map, level)
    local bestKey
    for k in pairs(map) do
        if type(k) == 'number' and k <= level and (not bestKey or k > bestKey) then bestKey = k end
    end
    return bestKey and map[bestKey] or nil
end

local function toSet(list)
    local set = {}
    if type(list) ~= 'table' then return set end
    for k, v in pairs(list) do
        if type(k) == 'number' and type(v) == 'string' and permKeys[v] then set[v] = true
        elseif type(k) == 'string' and permKeys[k] and v == true then set[k] = true end
    end
    return set
end

local function allPerms()
    local set = {}
    for k in pairs(permKeys) do set[k] = true end
    return set
end

--- Resolved rank information of (gang, level): label, permission set, daily withdraw limit.
function VG.RankInfo(gang, level)
    local g = VG.Gang(gang)
    local grade = g and g.grades[tostring(level)]
    if not grade then return nil end

    local isboss = grade.isboss == true
    local gcfg = Config.Gangs[gang]
    local cfgRank = gcfg and gcfg.ranks and gcfg.ranks[level]
    local row = rankRows[gang] and rankRows[gang][level]

    local perms
    if isboss then
        perms = allPerms()
    elseif row and row.perms then
        perms = row.perms
    elseif cfgRank and cfgRank.permissions then
        perms = toSet(cfgRank.permissions)
    else
        perms = toSet(bestEntry(Config.DefaultRankPermissions, level))
    end

    local limit
    if isboss then
        limit = Config.Funds.bossDailyLimit or 0
    elseif row and row.limit then
        limit = row.limit
    elseif cfgRank and cfgRank.withdrawLimit then
        limit = cfgRank.withdrawLimit
    else
        limit = bestEntry(Config.Funds.rankDailyLimits, level) or 0
    end
    limit = math.max(0, math.min(limit, Config.Funds.maxRankDailyLimit or limit))
    if isboss then limit = Config.Funds.bossDailyLimit or 0 end

    local label = (row and row.label) or (cfgRank and cfgRank.label) or grade.name
    return {
        level = level,
        baseName = grade.name,
        name = label,
        isboss = isboss,
        perms = perms,
        withdrawLimit = limit,
        customLabel = (row and row.label ~= nil) or false,
        customPerms = (row and row.perms ~= nil) or false,
    }
end

function VG.HasPerm(gang, level, perm)
    local info = VG.RankInfo(gang, level)
    return info ~= nil and info.perms[perm] == true
end

function VG.SaveRank(gang, level, label, perms, limit)
    MySQL.insert.await(
        "INSERT INTO vbrp_gang_ranks (gang, grade, label, permissions, withdraw_limit) VALUES (?, ?, NULLIF(?, ''), NULLIF(?, ''), NULLIF(?, -1)) ON DUPLICATE KEY UPDATE label = VALUES(label), permissions = VALUES(permissions), withdraw_limit = VALUES(withdraw_limit)",
        { gang, level, label or '', perms and json.encode(perms) or '', limit or -1 })
    rankRows[gang] = rankRows[gang] or {}
    rankRows[gang][level] = { label = label, perms = perms, limit = limit }
end

function VG.ResetRank(gang, level)
    MySQL.update.await('DELETE FROM vbrp_gang_ranks WHERE gang = ? AND grade = ?', { gang, level })
    if rankRows[gang] then rankRows[gang][level] = nil end
end

function VG.RawRank(gang, level)
    return rankRows[gang] and rankRows[gang][level] or nil
end

------------------------------------------------------------
-- Requests: context, rate limits
------------------------------------------------------------

--- Who is asking, derived from the server's own PlayerData. Returns ctx, or nil and a reason.
function VG.GetContext(src, allowNoGang)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, 'no_player' end
    local g = Player.PlayerData.gang
    local ctx = { src = src, Player = Player, cid = Player.PlayerData.citizenid, name = VG.CharName(Player) }
    if g and VG.Gang(g.name) then
        local level = tonumber(g.grade and g.grade.level)
        if not level or not VG.GradeExists(g.name, level) then return nil, 'bad_grade' end
        ctx.gang = g.name
        ctx.level = level
        ctx.isboss = VG.IsBossLevel(g.name, level)
        ctx.rank = VG.RankInfo(g.name, level)
        ctx.perms = ctx.rank.perms
        return ctx
    end
    if allowNoGang then return ctx end
    return nil, 'no_gang'
end

local buckets = {}   -- [src] = { start, count, lastMutate }

--- true when this request must be refused (too many in the window, or a mutation too soon after the last one)
function VG.RateLimited(src, mutating)
    local now = GetGameTimer()
    local b = buckets[src]
    if not b then
        b = { start = now, count = 0, lastMutate = 0 }
        buckets[src] = b
    end
    if now - b.start > Config.RateLimit.windowMs then
        b.start = now
        b.count = 0
    end
    b.count = b.count + 1
    if b.count > Config.RateLimit.burst then return true end
    if mutating then
        if now - b.lastMutate < Config.RateLimit.mutateMs then return true end
        b.lastMutate = now
    end
    return false
end

AddEventHandler('playerDropped', function()
    buckets[source] = nil
end)

------------------------------------------------------------
-- Online members
------------------------------------------------------------

function VG.OnlineMembers(gang)
    local list = {}
    for _, src in ipairs(QBCore.Functions.GetPlayers()) do
        local P = QBCore.Functions.GetPlayer(src)
        local g = P and P.PlayerData.gang
        if g and g.name == gang then
            list[#list + 1] = { src = src, cid = P.PlayerData.citizenid, name = VG.CharName(P), level = tonumber(g.grade and g.grade.level) or 0, Player = P }
        end
    end
    return list
end

function VG.NotifyGang(gang, msg, kind, exceptSrc)
    for _, m in ipairs(VG.OnlineMembers(gang)) do
        if m.src ~= exceptSrc then VG.Notify(m.src, msg, kind) end
    end
end

--- Every member of a gang, online (live data) and offline (database): { cid, name, level, online, src, lastSeen }
function VG.GetMembers(gang)
    local query = "SELECT citizenid, charinfo, gang" .. (VG.HasLastUpdated and ", UNIX_TIMESTAMP(last_updated) * 1000 AS lu" or "") ..
        " FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = ? LIMIT ?"
    local rows = MySQL.query.await(query, { gang, Config.MemberListLimit }) or {}

    local seenRows = MySQL.query.await('SELECT citizenid, UNIX_TIMESTAMP(last_seen) * 1000 AS t FROM vbrp_gang_seen WHERE gang = ?', { gang }) or {}
    local seenMap = {}
    for _, r in ipairs(seenRows) do seenMap[r.citizenid] = tonumber(r.t) end

    local online = {}
    for _, src in ipairs(QBCore.Functions.GetPlayers()) do
        local P = QBCore.Functions.GetPlayer(src)
        if P then online[P.PlayerData.citizenid] = { src = src, Player = P } end
    end

    local members, have = {}, {}
    for _, row in ipairs(rows) do
        local cid = row.citizenid
        local on = online[cid]
        local level, name
        if on then
            local g = on.Player.PlayerData.gang
            if g and g.name == gang then
                level = tonumber(g.grade and g.grade.level) or 0
                name = VG.CharName(on.Player)
            end
        else
            local okG, g = pcall(json.decode, row.gang or '{}')
            local okC, ci = pcall(json.decode, row.charinfo or '{}')
            level = okG and type(g) == 'table' and tonumber(g.grade and g.grade.level) or 0
            name = okC and type(ci) == 'table' and ci.firstname and (ci.firstname .. ' ' .. (ci.lastname or '')) or 'Unknown'
        end
        if level then
            have[cid] = true
            members[#members + 1] = {
                cid = cid, name = name, level = level, online = on ~= nil, src = on and on.src or nil,
                lastSeen = (not on) and (seenMap[cid] or (row.lu and tonumber(row.lu))) or nil,
            }
        end
    end
    -- online members whose gang change is not saved to the database yet
    for cid, on in pairs(online) do
        local g = on.Player.PlayerData.gang
        if not have[cid] and g and g.name == gang then
            members[#members + 1] = { cid = cid, name = VG.CharName(on.Player), level = tonumber(g.grade and g.grade.level) or 0, online = true, src = on.src }
        end
    end
    return members
end

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    local g = P and P.PlayerData.gang
    if g and VG.Gang(g.name) then
        MySQL.insert('INSERT INTO vbrp_gang_seen (citizenid, gang) VALUES (?, ?) ON DUPLICATE KEY UPDATE gang = VALUES(gang), last_seen = CURRENT_TIMESTAMP',
            { P.PlayerData.citizenid, g.name })
    end
end)

------------------------------------------------------------
-- Logs
------------------------------------------------------------

function VG.Log(gang, citizenid, action, details)
    if type(gang) ~= 'string' or type(action) ~= 'string' then return false end
    if details ~= nil and type(details) ~= 'string' then
        local ok, enc = pcall(json.encode, details)
        details = ok and enc or tostring(details)
    end
    if details and #details > 1000 then details = details:sub(1, 1000) end
    if type(citizenid) ~= 'string' then citizenid = '' end
    -- no nil values in parameter arrays (they would leave holes): empty strings become NULL in SQL
    MySQL.insert("INSERT INTO vbrp_gang_logs (gang, citizenid, action, details) VALUES (?, NULLIF(?, ''), ?, NULLIF(?, ''))", { gang, citizenid, action:sub(1, 40), details or '' })
    return true
end

------------------------------------------------------------
-- Stats, levels and reputation
------------------------------------------------------------

local ensured = {}

local function ensureStats(gang)
    if ensured[gang] then return end
    MySQL.insert.await('INSERT IGNORE INTO vbrp_gang_stats (gang, rep, level) VALUES (?, 0, 1)', { gang })
    ensured[gang] = true
end

local function levelFor(rep)
    local cur = Config.Levels[1]
    for _, l in ipairs(Config.Levels) do
        if rep >= l.rep then cur = l end
    end
    return cur
end

function VG.LevelInfo(rep)
    rep = math.max(0, math.floor(tonumber(rep) or 0))
    local cur = levelFor(rep)
    local nextL
    for _, l in ipairs(Config.Levels) do
        if l.level > cur.level and (not nextL or l.level < nextL.level) then nextL = l end
    end
    local info = { level = cur.level, title = cur.title, rep = rep, curRep = cur.rep }
    if nextL then
        info.nextLevel = nextL.level
        info.nextTitle = nextL.title
        info.nextRep = nextL.rep
        info.progress = math.max(0, math.min(1, (rep - cur.rep) / math.max(1, nextL.rep - cur.rep)))
    else
        info.progress = 1
    end
    return info
end

function VG.GetStats(gang)
    if not VG.Gang(gang) then return nil end
    VG.WaitReady()
    ensureStats(gang)
    local row = MySQL.single.await('SELECT rep, level FROM vbrp_gang_stats WHERE gang = ?', { gang })
    local rep = row and tonumber(row.rep) or 0
    local info = VG.LevelInfo(rep)
    return info
end

--- Remaining positive rep a gang may still earn: hourly, daily
function VG.RepRoom(gang)
    local hour = MySQL.scalar.await('SELECT COALESCE(SUM(amount), 0) FROM vbrp_gang_rep_log WHERE gang = ? AND amount > 0 AND created_at >= (NOW() - INTERVAL 1 HOUR)', { gang }) or 0
    local day = MySQL.scalar.await('SELECT COALESCE(SUM(amount), 0) FROM vbrp_gang_rep_log WHERE gang = ? AND amount > 0 AND created_at >= (NOW() - INTERVAL 1 DAY)', { gang }) or 0
    local hCap, dCap = Config.Rep.hourlyCap or 0, Config.Rep.dailyCap or 0
    local hRoom = hCap > 0 and math.max(0, hCap - hour) or math.huge
    local dRoom = dCap > 0 and math.max(0, dCap - day) or math.huge
    return hRoom, dRoom, hour, day
end

--- Adds (or removes, with a negative amount) reputation. Positive gains are capped per hour and per day.
--- Returns the amount actually applied and the new total.
function VG.AddRep(gang, amount, reason, citizenid)
    if not VG.Gang(gang) then return 0, 0 end
    amount = tonumber(amount)
    if not amount or amount ~= amount then return 0, 0 end
    amount = math.floor(amount)
    local ceiling = Config.Rep.maxPerCall or 1000
    amount = math.max(-ceiling, math.min(ceiling, amount))
    if amount == 0 then return 0, (VG.GetStats(gang) or {}).rep or 0 end
    VG.WaitReady()

    return VG.Lock('rep:' .. gang, function()
        ensureStats(gang)
        local grant = amount
        if amount > 0 then
            local hRoom, dRoom = VG.RepRoom(gang)
            grant = math.max(0, math.min(amount, hRoom, dRoom))
        end

        local before = MySQL.scalar.await('SELECT rep FROM vbrp_gang_stats WHERE gang = ?', { gang }) or 0
        if grant == 0 then return 0, before end

        MySQL.update.await('UPDATE vbrp_gang_stats SET rep = GREATEST(0, rep + ?) WHERE gang = ?', { grant, gang })
        local after = MySQL.scalar.await('SELECT rep FROM vbrp_gang_stats WHERE gang = ?', { gang }) or before
        MySQL.insert.await('INSERT INTO vbrp_gang_rep_log (gang, amount, reason) VALUES (?, ?, ?)', { gang, grant, type(reason) == 'string' and reason:sub(1, 80) or '' })

        local oldLevel, newLevel = levelFor(before).level, levelFor(after).level
        if newLevel ~= oldLevel then
            MySQL.update.await('UPDATE vbrp_gang_stats SET level = ? WHERE gang = ?', { newLevel, gang })
            if newLevel > oldLevel then
                local title = levelFor(after).title
                VG.Log(gang, citizenid, 'level_up', ('Reached level %d (%s)'):format(newLevel, title))
                VG.NotifyGang(gang, ('Your gang reached level %d: %s'):format(newLevel, title), 'success')
            end
        end
        return grant, after
    end)
end

exports('AddRep', function(gang, amount, reason, citizenid) return VG.AddRep(gang, amount, reason, citizenid) end)
exports('GetStats', function(gang) return VG.GetStats(gang) end)
exports('Log', function(gang, citizenid, action, details) return VG.Log(gang, citizenid, action, details) end)
exports('GetRankPermissions', function(gang, level)
    local info = VG.RankInfo(gang, tonumber(level) or -1)
    return info and info.perms or nil
end)
exports('HasGangPermission', function(src, perm)
    local ctx = VG.GetContext(src)
    return ctx ~= nil and ctx.perms[perm] == true
end)

------------------------------------------------------------
-- Settings
------------------------------------------------------------

function VG.GetSettings(gang)
    local row = MySQL.single.await('SELECT motto, description, color FROM vbrp_gang_settings WHERE gang = ?', { gang }) or {}
    local gcfg = Config.Gangs[gang]
    return {
        motto = row.motto or '',
        description = row.description or '',
        color = (row.color ~= nil and row.color ~= '') and row.color or (gcfg and gcfg.color) or '#6ea8fe',
    }
end
