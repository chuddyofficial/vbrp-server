-- The single entry point the NUI uses (via the client), plus dashboard, permissions, settings and logs.
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

------------------------------------------------------------
-- Gateway: every request is validated here before an action runs
------------------------------------------------------------

local function handle(src, action, data)
    if type(action) ~= 'string' or #action > 40 then return VG.Fail('invalid_request') end
    local a = VG.Actions[action]
    if not a then return VG.Fail('invalid_request') end
    if not VG.Ready then return VG.Fail('starting') end
    if VG.RateLimited(src, a.mutating) then return VG.Fail('rate_limited') end

    local ctx, why = VG.GetContext(src, a.noGang)
    if not ctx then return VG.Fail(why or 'no_gang') end
    if type(data) ~= 'table' then data = {} end

    local ok, result = pcall(a.fn, ctx, data)
    if not ok then
        print(('^1[vbrp-gangmenu] action %s failed: %s^0'):format(action, tostring(result)))
        return VG.Fail('server_error')
    end
    return result
end

QBCore.Functions.CreateCallback('vbrp-gangmenu:server:call', function(source, cb, action, data)
    cb(handle(source, action, data))
end)

local function permList(set)
    local list = {}
    for _, p in ipairs(Config.Permissions) do
        if set[p.key] then list[#list + 1] = p.key end
    end
    return list
end

local function finiteOrNil(n)
    if n == nil or n == math.huge or n ~= n then return nil end
    return n
end

------------------------------------------------------------
-- Bootstrap
------------------------------------------------------------

VG.Register('app.bootstrap', {}, function(ctx)
    local shared = QBCore.Shared.Gangs[ctx.gang]
    local settings = VG.GetSettings(ctx.gang)
    local catalog = {}
    for _, p in ipairs(Config.Permissions) do catalog[#catalog + 1] = { key = p.key, label = p.label, desc = p.desc } end
    return VG.Ok({
        gang = { name = ctx.gang, label = shared.label, color = settings.color, motto = settings.motto },
        me = { name = ctx.name, rank = ctx.rank.name, level = ctx.level, isBoss = ctx.isboss, perms = permList(ctx.perms) },
        permissionCatalog = catalog,
        hasStash = #VG.StashLocations(ctx.gang) > 0 or not Config.Stash.requireLocation,
        maxRankLimit = Config.Funds.maxRankDailyLimit,
    })
end)

------------------------------------------------------------
-- Activity text
------------------------------------------------------------

local function decode(details)
    if type(details) ~= 'string' then return {} end
    local ok, t = pcall(json.decode, details)
    if ok and type(t) == 'table' then return t end
    return { text = details }
end

local function money(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return '$' .. out
end

local function describe(action, actor, d)
    actor = actor or 'Someone'
    local target = d.name or d.target or 'a member'
    if action == 'member_joined' then return ('%s joined the gang'):format(d.name or actor)
    elseif action == 'member_left' then return ('%s left the gang'):format(d.name or actor)
    elseif action == 'member_removed' then return ('%s removed %s'):format(actor, target)
    elseif action == 'member_promoted' then return ('%s promoted %s to %s'):format(actor, target, d.rank or 'a higher rank')
    elseif action == 'member_demoted' then return ('%s demoted %s to %s'):format(actor, target, d.rank or 'a lower rank')
    elseif action == 'invite_sent' then return ('%s invited %s'):format(actor, d.name or 'a player')
    elseif action == 'fund_deposit' then return ('%s deposited %s'):format(actor, money(d.amount))
    elseif action == 'fund_withdraw' then return ('%s withdrew %s'):format(actor, money(d.amount))
    elseif action == 'stash_open' then return ('%s opened the stash'):format(actor)
    elseif action == 'vehicle_added' then return ('%s added a %s to the fleet'):format(actor, d.model or 'vehicle')
    elseif action == 'vehicle_removed' then return ('%s removed %s from the fleet'):format(actor, d.plate or 'a vehicle')
    elseif action == 'vehicle_taken' then return ('%s took out %s (%s)'):format(actor, d.model or 'a vehicle', d.plate or '')
    elseif action == 'vehicle_stored' then return ('%s returned %s'):format(actor, d.plate or 'a vehicle')
    elseif action == 'vehicle_recalled' then return ('%s recalled %s'):format(actor, d.plate or 'a vehicle')
    elseif action == 'turf_captured' then return ('Captured %s'):format(d.turf or 'a territory')
    elseif action == 'turf_lost' then return ('Lost %s'):format(d.turf or 'a territory')
    elseif action == 'turf_income' then return ('Territory income %s from %s turf(s)'):format(money(d.amount), tostring(d.turfs or '?'))
    elseif action == 'level_up' then return d.text or 'Gang level increased'
    elseif action == 'rank_updated' then return ('%s updated the %s rank'):format(actor, d.rank or 'a')
    elseif action == 'rank_reset' then return ('%s reset the %s rank'):format(actor, d.rank or 'a')
    elseif action == 'settings_updated' then return ('%s updated gang settings'):format(actor)
    end
    return action:gsub('_', ' ') .. (d.text and (': ' .. d.text) or '')
end

local function fetchLogs(gang, onlyPublic, limit, offset, filter)
    local sql = 'SELECT id, citizenid, action, details, UNIX_TIMESTAMP(created_at) * 1000 AS t FROM vbrp_gang_logs WHERE gang = ?'
    local params = { gang }
    if filter then
        sql = sql .. ' AND action = ?'
        params[#params + 1] = filter
    end
    sql = sql .. ' ORDER BY id DESC LIMIT ? OFFSET ?'
    params[#params + 1] = limit
    params[#params + 1] = offset

    local rows = MySQL.query.await(sql, params) or {}
    local cids = {}
    for _, r in ipairs(rows) do cids[#cids + 1] = r.citizenid end
    local names = VG.NameMap(cids)

    local out = {}
    for _, r in ipairs(rows) do
        if not onlyPublic or Config.Logs.publicActions[r.action] then
            out[#out + 1] = {
                id = r.id, t = tonumber(r.t), action = r.action,
                actor = r.citizenid and (names[r.citizenid] or r.citizenid) or nil,
                text = describe(r.action, r.citizenid and names[r.citizenid] or nil, decode(r.details)),
            }
        end
    end
    return out, #rows
end

------------------------------------------------------------
-- Dashboard
------------------------------------------------------------

VG.Register('dashboard.get', {}, function(ctx)
    local members = VG.GetMembers(ctx.gang)
    local online = 0
    for _, m in ipairs(members) do
        if m.online then online = online + 1 end
    end

    local stats = VG.GetStats(ctx.gang)
    local hRoom, dRoom, hour, day = VG.RepRoom(ctx.gang)
    local funds = VG.FundsSummary(ctx)
    local turf = VG.TurfSummary(ctx)

    local status = online > 0 and 'Active' or 'Quiet'
    if (turf.contested or 0) > 0 then status = 'Contested' end

    local activities = {}
    if turf.available then
        activities[#activities + 1] = { label = 'Territories held', value = ('%d of %d'):format(turf.owned, turf.total or 0) }
        if (turf.contested or 0) > 0 then activities[#activities + 1] = { label = 'Contested now', value = tostring(turf.contested), hot = true } end
        if turf.income then
            activities[#activities + 1] = { label = 'Territory income', value = ('%s / %d min'):format(money(turf.income.total), turf.income.everyMinutes or 0) }
        end
    end
    local drugs = VG.DrugSummary(ctx)
    if drugs and drugs.available then
        activities[#activities + 1] = { label = 'Pickup points', value = tostring(drugs.pickupPoints or 0) }
        activities[#activities + 1] = { label = 'Sell points', value = tostring(drugs.sellPoints or 0) }
    end

    local feed = fetchLogs(ctx.gang, not ctx.perms.view_logs, 20, 0, nil)
    while #feed > 8 do table.remove(feed) end

    local progression = {}
    for _, l in ipairs(Config.Levels) do
        progression[#progression + 1] = { level = l.level, title = l.title, rep = l.rep, unlocks = l.unlocks or {}, reached = stats.level >= l.level }
    end

    return VG.Ok({
        stats = stats,
        funds = { balance = funds.balance, bankOnline = funds.bankOnline },
        members = { total = #members, online = online, max = (Config.Gangs[ctx.gang] and Config.Gangs[ctx.gang].maxMembers) or Config.MaxMembers },
        status = status,
        activities = activities,
        feed = feed,
        progression = progression,
        repCaps = {
            hourly = Config.Rep.hourlyCap or 0, daily = Config.Rep.dailyCap or 0,
            hourRoom = finiteOrNil(hRoom), dayRoom = finiteOrNil(dRoom), hourEarned = hour, dayEarned = day,
        },
    })
end)

------------------------------------------------------------
-- Logs
------------------------------------------------------------

VG.Register('logs.list', {}, function(ctx, data)
    if not ctx.perms.view_logs then return VG.Fail('no_permission') end
    local offset = VG.ToInt(data.offset) or 0
    if offset < 0 or offset > 10000 then offset = 0 end
    local filter = data.filter
    if filter ~= nil and (type(filter) ~= 'string' or #filter > 40 or not filter:match('^[%w_]+$')) then filter = nil end

    local size = Config.Logs.pageSize
    local rows, fetched = fetchLogs(ctx.gang, false, size + 1, offset, filter)
    local hasMore = fetched > size
    if hasMore then table.remove(rows) end

    local actions = {}
    for _, r in ipairs(MySQL.query.await('SELECT DISTINCT action FROM vbrp_gang_logs WHERE gang = ? ORDER BY action LIMIT 40', { ctx.gang }) or {}) do
        actions[#actions + 1] = r.action
    end
    return VG.Ok({ logs = rows, hasMore = hasMore, offset = offset, pageSize = size, actions = actions })
end)

------------------------------------------------------------
-- Ranks and permissions
------------------------------------------------------------

local function canEditRank(ctx, level)
    if not VG.GradeExists(ctx.gang, level) then return false end
    return ctx.isboss or level < ctx.level
end

VG.Register('perms.get', {}, function(ctx)
    local ranks = {}
    for _, g in ipairs(VG.Grades(ctx.gang)) do
        local info = VG.RankInfo(ctx.gang, g.level)
        local editable = ctx.perms.manage_permissions == true and canEditRank(ctx, g.level)
        ranks[#ranks + 1] = {
            level = g.level, name = info.name, baseName = info.baseName, isBoss = info.isboss,
            perms = permList(info.perms), withdrawLimit = info.withdrawLimit,
            custom = info.customLabel or info.customPerms,
            canEdit = editable and not info.isboss,
            canRename = editable,
        }
    end
    return VG.Ok({ ranks = ranks, mine = permList(ctx.perms), myLimit = ctx.rank.withdrawLimit, maxLimit = Config.Funds.maxRankDailyLimit })
end)

VG.Register('perms.save', { mutating = true }, function(ctx, data)
    if not ctx.perms.manage_permissions then return VG.Fail('no_permission') end
    local level = VG.ToInt(data.level)
    if not level or not canEditRank(ctx, level) then return VG.Fail('rank_too_high') end
    local isBossRank = VG.IsBossLevel(ctx.gang, level)
    local info = VG.RankInfo(ctx.gang, level)
    local raw = VG.RawRank(ctx.gang, level)

    -- label
    local label = raw and raw.label or nil
    if data.label ~= nil then
        local cleaned = VG.CleanText(data.label, 24)
        if not cleaned or #cleaned < 2 or not cleaned:match("^[%w%s%-%.']+$") then return VG.Fail('invalid_label') end
        label = cleaned ~= info.baseName and cleaned or nil
    end

    local perms, limit
    if not isBossRank then
        if type(data.permissions) ~= 'table' then return VG.Fail('invalid_request') end
        perms = {}
        for key, value in pairs(data.permissions) do
            if VG.PermKeys[key] and value == true then
                -- nobody can hand out a permission they do not hold themselves (unless the rank already had it)
                if not ctx.perms[key] and not info.perms[key] then return VG.Fail('cannot_grant', { perm = key }) end
                perms[key] = true
            end
        end
        limit = VG.ToInt(data.withdrawLimit)
        if limit == nil then limit = info.withdrawLimit end
        limit = math.max(0, math.min(limit, Config.Funds.maxRankDailyLimit))
        if not ctx.isboss and limit > ctx.rank.withdrawLimit then return VG.Fail('limit_too_high', { max = ctx.rank.withdrawLimit }) end
    end

    return VG.Lock('ranks:' .. ctx.gang, function()
        VG.SaveRank(ctx.gang, level, label, perms, limit)
        VG.Log(ctx.gang, ctx.cid, 'rank_updated', { rank = label or info.baseName, level = level })
        return VG.Ok({})
    end)
end)

VG.Register('perms.reset', { mutating = true }, function(ctx, data)
    if not ctx.perms.manage_permissions then return VG.Fail('no_permission') end
    local level = VG.ToInt(data.level)
    if not level or not canEditRank(ctx, level) then return VG.Fail('rank_too_high') end
    local info = VG.RankInfo(ctx.gang, level)
    return VG.Lock('ranks:' .. ctx.gang, function()
        VG.ResetRank(ctx.gang, level)
        VG.Log(ctx.gang, ctx.cid, 'rank_reset', { rank = info.baseName, level = level })
        return VG.Ok({})
    end)
end)

------------------------------------------------------------
-- Settings
------------------------------------------------------------

VG.Register('settings.get', {}, function(ctx)
    local s = VG.GetSettings(ctx.gang)
    s.canEdit = ctx.perms.manage_settings == true
    return VG.Ok(s)
end)

VG.Register('settings.save', { mutating = true }, function(ctx, data)
    if not ctx.perms.manage_settings then return VG.Fail('no_permission') end
    local motto = data.motto == nil and '' or VG.CleanText(data.motto, 80)
    local description = data.description == nil and '' or VG.CleanText(data.description, 400)
    if data.motto ~= nil and data.motto ~= '' and not motto then return VG.Fail('invalid_text') end
    if data.description ~= nil and data.description ~= '' and not description then return VG.Fail('invalid_text') end
    local color = data.color
    if color ~= nil and color ~= '' and (type(color) ~= 'string' or not color:match('^#%x%x%x%x%x%x$')) then return VG.Fail('invalid_color') end
    color = color or ''

    MySQL.insert.await(
        'INSERT INTO vbrp_gang_settings (gang, motto, description, color, updated_by) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE motto = VALUES(motto), description = VALUES(description), color = VALUES(color), updated_by = VALUES(updated_by)',
        { ctx.gang, motto or '', description or '', color, ctx.cid })
    VG.Log(ctx.gang, ctx.cid, 'settings_updated', {})
    return VG.Ok(VG.GetSettings(ctx.gang))
end)
