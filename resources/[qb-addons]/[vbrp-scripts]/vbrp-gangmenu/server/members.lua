-- Members: list, invite, accept/decline, remove, promote/demote/set rank, leave. All rank rules live here.
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

local invites = {}   -- [targetSrc] = { gang, fromSrc, fromCid, fromName, targetCid, expires }
local declined = {}  -- [targetCid] = os.time() until which the target cannot be invited again

------------------------------------------------------------
-- Gang data written the same way Player:SetGang does it
------------------------------------------------------------

local function gangData(gang, level)
    local shared = QBCore.Shared.Gangs[gang]
    local grade = shared and shared.grades[tostring(level)]
    local data = {
        name = gang,
        label = shared and shared.label or gang,
        grade = { name = grade and grade.name or 'No Grades', level = grade and level or 0, isboss = grade and grade.isboss == true or false },
    }
    if grade then data.isboss = grade.isboss == true end
    return data
end

--- Moves a citizen to (toGang, toLevel) only if they are currently in fromGang. Online players go through
--- Player.Functions.SetGang; offline players get a conditional, parameterised UPDATE on players.gang.
local function applyGang(cid, toGang, toLevel, fromGang)
    local T = QBCore.Functions.GetPlayerByCitizenId(cid)
    if T then
        local g = T.PlayerData.gang
        if not g or g.name ~= fromGang then return false end
        if T.Functions.SetGang(toGang, tostring(toLevel)) then
            T.Functions.Save()
            return true
        end
        return false
    end
    local affected = MySQL.update.await(
        "UPDATE players SET gang = ? WHERE citizenid = ? AND JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = ?",
        { json.encode(gangData(toGang, toLevel)), cid, fromGang })
    return affected ~= nil and affected > 0
end

--- One member of a gang (live data when online), or nil
local function getMember(gang, cid)
    if type(cid) ~= 'string' or #cid > 50 then return nil end
    local T = QBCore.Functions.GetPlayerByCitizenId(cid)
    if T then
        local g = T.PlayerData.gang
        if g and g.name == gang then
            return { cid = cid, name = VG.CharName(T), level = tonumber(g.grade and g.grade.level) or 0, online = true, src = T.PlayerData.source }
        end
        return nil
    end
    local row = MySQL.single.await('SELECT charinfo, gang FROM players WHERE citizenid = ?', { cid })
    if not row then return nil end
    local okG, g = pcall(json.decode, row.gang or '{}')
    if not okG or type(g) ~= 'table' or g.name ~= gang then return nil end
    local okC, ci = pcall(json.decode, row.charinfo or '{}')
    local name = okC and type(ci) == 'table' and ci.firstname and (ci.firstname .. ' ' .. (ci.lastname or '')) or 'Unknown'
    return { cid = cid, name = name, level = tonumber(g.grade and g.grade.level) or 0, online = false }
end
VG.GetMember = getMember

local function countBosses(gang)
    local n = 0
    for _, m in ipairs(VG.GetMembers(gang)) do
        if VG.IsBossLevel(gang, m.level) then n = n + 1 end
    end
    return n
end

------------------------------------------------------------
-- Rank rules
------------------------------------------------------------

--- May the actor act on this member at all (promote, demote, remove)?
--- Never on yourself, never on a boss grade, otherwise only on a lower grade (a boss may act on any non-boss).
local function targetAllowed(ctx, member)
    if member.cid == ctx.cid then return false end
    if VG.IsBossLevel(ctx.gang, member.level) then return false end
    if member.level < ctx.level then return true end
    return ctx.isboss
end

--- May the actor hand out grade `level`? Below own grade, or a boss grade when the actor is a boss.
local function gradeGrantable(ctx, level)
    if not VG.GradeExists(ctx.gang, level) then return false end
    if VG.IsBossLevel(ctx.gang, level) then return ctx.isboss and Config.Boss.allowPromoteToBoss == true end
    if ctx.isboss then return true end
    return level < ctx.level
end

local function neighbourGrade(gang, level, up)
    local best
    for _, g in ipairs(VG.Grades(gang)) do
        if up and g.level > level and (not best or g.level < best) then best = g.level end
        if not up and g.level < level and (not best or g.level > best) then best = g.level end
    end
    return best
end

--- Grades the actor may move this member to, per the rules above (direction decides promote/demote permission).
local function allowedGrades(ctx, member)
    local list = {}
    if not targetAllowed(ctx, member) then return list end
    for _, g in ipairs(VG.Grades(ctx.gang)) do
        if g.level ~= member.level and gradeGrantable(ctx, g.level) then
            local needed = g.level > member.level and 'promote' or 'demote'
            if ctx.perms[needed] then list[#list + 1] = g.level end
        end
    end
    return list
end

------------------------------------------------------------
-- List
------------------------------------------------------------

VG.Register('members.list', {}, function(ctx)
    local members = VG.GetMembers(ctx.gang)
    table.sort(members, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        if a.online ~= b.online then return a.online end
        return (a.name or '') < (b.name or '')
    end)

    local out = {}
    for _, m in ipairs(members) do
        local info = VG.RankInfo(ctx.gang, m.level)
        out[#out + 1] = {
            cid = m.cid, name = m.name, level = m.level,
            rank = info and info.name or ('Grade ' .. m.level),
            isBoss = info and info.isboss or false,
            online = m.online, lastSeen = m.lastSeen, isSelf = m.cid == ctx.cid,
            can = {
                remove = ctx.perms.remove == true and targetAllowed(ctx, m),
                grades = allowedGrades(ctx, m),
            },
        }
    end

    local ranks = {}
    for _, g in ipairs(VG.Grades(ctx.gang)) do
        local info = VG.RankInfo(ctx.gang, g.level)
        ranks[#ranks + 1] = { level = g.level, name = info.name, isboss = g.isboss }
    end

    return VG.Ok({ members = out, ranks = ranks, max = (Config.Gangs[ctx.gang] and Config.Gangs[ctx.gang].maxMembers) or Config.MaxMembers })
end)

------------------------------------------------------------
-- Invite
------------------------------------------------------------

local function maxMembers(gang)
    return (Config.Gangs[gang] and Config.Gangs[gang].maxMembers) or Config.MaxMembers
end

local function hasGang(Player)
    local g = Player.PlayerData.gang
    return g ~= nil and g.name ~= nil and g.name ~= 'none'
end

local function distanceBetween(a, b)
    local pa, pb = GetPlayerPed(a), GetPlayerPed(b)
    if pa == 0 or pb == 0 then return math.huge end
    return #(GetEntityCoords(pa) - GetEntityCoords(pb))
end

VG.Register('members.nearby', {}, function(ctx)
    if not ctx.perms.invite then return VG.Fail('no_permission') end
    local list = {}
    for _, src in ipairs(QBCore.Functions.GetPlayers()) do
        if src ~= ctx.src then
            local P = QBCore.Functions.GetPlayer(src)
            if P and not hasGang(P) and distanceBetween(ctx.src, src) <= Config.Invite.maxDistance then
                list[#list + 1] = { id = src, name = VG.CharName(P) }
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return VG.Ok({ players = list })
end)

VG.Register('members.invite', { mutating = true }, function(ctx, data)
    if not ctx.perms.invite then return VG.Fail('no_permission') end
    local tsrc = VG.ToInt(type(data) == 'table' and data.target)
    if not tsrc or tsrc <= 0 or tsrc == ctx.src then return VG.Fail('invalid_target') end

    local T = QBCore.Functions.GetPlayer(tsrc)
    if not T then return VG.Fail('player_offline') end
    if hasGang(T) then return VG.Fail('already_in_gang') end
    if distanceBetween(ctx.src, tsrc) > Config.Invite.maxDistance then return VG.Fail('too_far') end

    local tcid = T.PlayerData.citizenid
    if declined[tcid] and declined[tcid] > os.time() then return VG.Fail('recently_declined') end
    local pending = invites[tsrc]
    if pending and pending.expires > os.time() then return VG.Fail('invite_pending') end

    if #VG.GetMembers(ctx.gang) >= maxMembers(ctx.gang) then return VG.Fail('gang_full') end

    invites[tsrc] = {
        gang = ctx.gang, fromSrc = ctx.src, fromCid = ctx.cid, fromName = ctx.name, targetCid = tcid,
        expires = os.time() + Config.Invite.expireSeconds,
    }
    TriggerClientEvent('vbrp-gangmenu:client:invite', tsrc, {
        gang = QBCore.Shared.Gangs[ctx.gang].label, from = ctx.name, seconds = Config.Invite.expireSeconds,
    })
    VG.Log(ctx.gang, ctx.cid, 'invite_sent', { target = tcid, name = VG.CharName(T) })
    return VG.Ok({ name = VG.CharName(T) })
end)

local function closeInvite(tsrc, inv, cooldown)
    invites[tsrc] = nil
    if cooldown and inv then declined[inv.targetCid] = os.time() + Config.Invite.declineCooldownSeconds end
    TriggerClientEvent('vbrp-gangmenu:client:inviteClosed', tsrc)
end

VG.Register('invite.respond', { noGang = true, mutating = true }, function(ctx, data)
    local inv = invites[ctx.src]
    if not inv then return VG.Fail('no_invite') end
    local accept = type(data) == 'table' and data.accept == true

    if inv.expires <= os.time() then
        closeInvite(ctx.src, inv, true)
        return VG.Fail('invite_expired')
    end

    if not accept then
        closeInvite(ctx.src, inv, true)
        if QBCore.Functions.GetPlayer(inv.fromSrc) then VG.Notify(inv.fromSrc, ('%s declined your gang invite.'):format(ctx.name), 'error') end
        return VG.Ok({ declined = true })
    end

    -- re-validate everything at the moment of acceptance
    closeInvite(ctx.src, inv, false)
    if hasGang(ctx.Player) then return VG.Fail('already_in_gang') end
    if not VG.Gang(inv.gang) then return VG.Fail('invalid_gang') end

    local inviter = QBCore.Functions.GetPlayer(inv.fromSrc)
    if not inviter or inviter.PlayerData.citizenid ~= inv.fromCid then return VG.Fail('inviter_gone') end
    local ig = inviter.PlayerData.gang
    local ilevel = ig and tonumber(ig.grade and ig.grade.level)
    if not ig or ig.name ~= inv.gang or not ilevel or not VG.HasPerm(inv.gang, ilevel, 'invite') then return VG.Fail('inviter_gone') end

    local startLevel = Config.Invite.startGrade
    if not startLevel or not VG.GradeExists(inv.gang, startLevel) or VG.IsBossLevel(inv.gang, startLevel) then
        startLevel = VG.LowestGrade(inv.gang)
    end

    return VG.Lock('gangjoin:' .. inv.gang, function()
        if #VG.GetMembers(inv.gang) >= maxMembers(inv.gang) then return VG.Fail('gang_full') end
        if not applyGang(ctx.cid, inv.gang, startLevel, 'none') then return VG.Fail('failed') end
        VG.Log(inv.gang, ctx.cid, 'member_joined', { name = ctx.name, invitedBy = inv.fromCid })
        VG.NotifyGang(inv.gang, ('%s joined the gang.'):format(ctx.name), 'success', ctx.src)
        VG.Notify(ctx.src, ('You joined %s.'):format(QBCore.Shared.Gangs[inv.gang].label), 'success')
        return VG.Ok({ joined = true })
    end)
end)

-- expire pending invites
CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()
        for tsrc, inv in pairs(invites) do
            if inv.expires <= now then closeInvite(tsrc, inv, true) end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    invites[src] = nil
    for tsrc, inv in pairs(invites) do
        if inv.fromSrc == src then closeInvite(tsrc, inv, false) end
    end
end)

------------------------------------------------------------
-- Rank changes, removal, leaving
------------------------------------------------------------

VG.Register('members.setRank', { mutating = true }, function(ctx, data)
    if type(data) ~= 'table' or type(data.cid) ~= 'string' then return VG.Fail('invalid_request') end
    local mode = data.mode
    if mode ~= 'promote' and mode ~= 'demote' and mode ~= 'set' then return VG.Fail('invalid_request') end

    return VG.Lock('member:' .. data.cid, function()
        local member = getMember(ctx.gang, data.cid)
        if not member then return VG.Fail('not_a_member') end
        if member.cid == ctx.cid then return VG.Fail('cannot_target_self') end
        if VG.IsBossLevel(ctx.gang, member.level) then return VG.Fail('boss_protected') end
        if not targetAllowed(ctx, member) then return VG.Fail('rank_too_low') end

        local newLevel
        if mode == 'promote' then newLevel = neighbourGrade(ctx.gang, member.level, true)
        elseif mode == 'demote' then newLevel = neighbourGrade(ctx.gang, member.level, false)
        else newLevel = VG.ToInt(data.level) end
        if not newLevel or not VG.GradeExists(ctx.gang, newLevel) then return VG.Fail('invalid_rank') end
        if newLevel == member.level then return VG.Fail('same_rank') end

        local needed = newLevel > member.level and 'promote' or 'demote'
        if not ctx.perms[needed] then return VG.Fail('no_permission') end
        if not gradeGrantable(ctx, newLevel) then return VG.Fail('rank_too_high') end

        if not applyGang(member.cid, ctx.gang, newLevel, ctx.gang) then return VG.Fail('failed') end

        local info = VG.RankInfo(ctx.gang, newLevel)
        VG.Log(ctx.gang, ctx.cid, newLevel > member.level and 'member_promoted' or 'member_demoted',
            { target = member.cid, name = member.name, from = member.level, to = newLevel, rank = info.name })
        if member.online and member.src then
            VG.Notify(member.src, ('You are now %s.'):format(info.name), newLevel > member.level and 'success' or 'primary')
        end
        return VG.Ok({ rank = info.name })
    end)
end)

VG.Register('members.remove', { mutating = true }, function(ctx, data)
    if not ctx.perms.remove then return VG.Fail('no_permission') end
    if type(data) ~= 'table' or type(data.cid) ~= 'string' then return VG.Fail('invalid_request') end

    return VG.Lock('member:' .. data.cid, function()
        local member = getMember(ctx.gang, data.cid)
        if not member then return VG.Fail('not_a_member') end
        if member.cid == ctx.cid then return VG.Fail('cannot_target_self') end
        if VG.IsBossLevel(ctx.gang, member.level) then return VG.Fail('boss_protected') end
        if not targetAllowed(ctx, member) then return VG.Fail('rank_too_low') end

        if not applyGang(member.cid, 'none', 0, ctx.gang) then return VG.Fail('failed') end
        VG.Log(ctx.gang, ctx.cid, 'member_removed', { target = member.cid, name = member.name })
        if member.online and member.src then VG.Notify(member.src, 'You were removed from the gang.', 'error') end
        return VG.Ok({})
    end)
end)

VG.Register('members.leave', { mutating = true }, function(ctx)
    return VG.Lock('member:' .. ctx.cid, function()
        if ctx.isboss and countBosses(ctx.gang) <= 1 then return VG.Fail('last_boss') end
        if not applyGang(ctx.cid, 'none', 0, ctx.gang) then return VG.Fail('failed') end
        VG.Log(ctx.gang, ctx.cid, 'member_left', { name = ctx.name })
        VG.NotifyGang(ctx.gang, ('%s left the gang.'):format(ctx.name), 'primary', ctx.src)
        VG.Notify(ctx.src, 'You left the gang.', 'primary')
        return VG.Ok({ left = true })
    end)
end)

VG.CanActOn = targetAllowed
VG.GradeGrantable = gradeGrantable
