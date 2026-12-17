--[[
VBRP custom functions (server side). Paired with client.lua in this folder.

Every callback re-checks permission and duty on the server (the client can be spoofed), validates the target, and only reads from our own
resources through pcall, so a stopped resource never breaks the panel.
]]

local QBCore = exports['qb-core']:GetCoreObject()

-- ---------------------------------------------------------------------------
--  helpers
-- ---------------------------------------------------------------------------
local function res(name) return GetResourceState(name) == 'started' end

local function call(resource, export, ...)
    if not res(resource) then return nil end
    local args = { ... }
    local ok, a = pcall(function() return exports[resource][export](exports[resource], table.unpack(args)) end)
    if ok then return a end
    return nil
end

local function onDuty(source)
    if type(IsOnDuty) == 'function' then
        local ok, v = pcall(IsOnDuty, source)
        if ok and v == false then return false end
    end
    return true
end

local function targetPlayer(target)
    target = tonumber(target)
    if not target or target <= 0 then return nil end
    return QBCore.Functions.GetPlayer(target)
end

local function money(n) return ('$%s'):format(tostring(math.floor(tonumber(n) or 0)):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')) end

local function hours(sec) return ('%.1f h'):format((tonumber(sec) or 0) / 3600) end

local function audit(source, action, target, detail)
    print(('[luxu_admin/vbrp] %s by %s on %s %s'):format(action, tostring(source), tostring(target), detail or ''))
    pcall(function()
        exports['vbrp-economy']:Log('admin', 'Luxu admin: ' .. action, {
            { name = 'Staff', value = tostring(source), inline = true },
            { name = 'Target', value = tostring(target), inline = true },
            { name = 'Detail', value = tostring(detail or '-'), inline = false },
        }, 10181046)
    end)
end

-- ---------------------------------------------------------------------------
--  buttons on a player (online)
-- ---------------------------------------------------------------------------
RegisterAddonCallback('vbrp_saved_jobs', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    local P = targetPlayer(target)
    if not P then return 'That player is not online.' end
    local cid = P.PlayerData.citizenid
    local job = P.PlayerData.job or {}
    local lines = { ('**%s %s** (%s)'):format(P.PlayerData.charinfo.firstname, P.PlayerData.charinfo.lastname, cid), '' }
    lines[#lines + 1] = ('Current: **%s**, %s, %s'):format(job.label or job.name or '-', job.grade and job.grade.name or '-', job.onduty and 'on duty' or 'off duty')
    local slots = call('vbrp-multijob', 'GetSlots', cid, tonumber(target))
    local rows = call('vbrp-multijob', 'GetJobs', cid)
    if type(rows) ~= 'table' then return table.concat(lines, '\n') .. '\n\nThe multi-job list is not available.' end
    lines[#lines + 1] = ('Saved jobs: %d of %d slots (extra slots given: %s)'):format(#rows, slots and slots.max or 0, tostring(call('vbrp-multijob', 'GetExtraSlots', cid) or 0))
    lines[#lines + 1] = ''
    for _, r in ipairs(rows) do
        local def = QBCore.Shared.Jobs[r.job]
        local g = def and def.grades and def.grades[tostring(r.grade)]
        lines[#lines + 1] = ('- **%s**: %s, %s on duty'):format(def and def.label or r.job, g and g.name or r.grade, hours(call('vbrp-multijob', 'GetDutySeconds', cid, r.job)))
    end
    return table.concat(lines, '\n')
end, 'player.update_job')

RegisterAddonCallback('vbrp_job_slot_up', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    local P = targetPlayer(target)
    if not P then return 'That player is not online.' end
    local cid = P.PlayerData.citizenid
    local now = tonumber(call('vbrp-multijob', 'GetExtraSlots', cid)) or 0
    if now >= 5 then return 'They already have the maximum of 5 extra slots.' end
    if call('vbrp-multijob', 'SetExtraSlots', cid, now + 1) ~= true then return 'Could not change the slots.' end
    audit(source, 'job slot +1', cid, ('extra slots %d -> %d'):format(now, now + 1))
    TriggerClientEvent('QBCore:Notify', tonumber(target), 'You were given an extra job slot.', 'success')
    return ('Extra job slots: %d.'):format(now + 1)
end, 'player.update_job')

RegisterAddonCallback('vbrp_job_slot_down', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    local P = targetPlayer(target)
    if not P then return 'That player is not online.' end
    local cid = P.PlayerData.citizenid
    local now = tonumber(call('vbrp-multijob', 'GetExtraSlots', cid)) or 0
    if now <= 0 then return 'They have no extra slots to remove.' end
    if call('vbrp-multijob', 'SetExtraSlots', cid, now - 1) ~= true then return 'Could not change the slots.' end
    audit(source, 'job slot -1', cid, ('extra slots %d -> %d'):format(now, now - 1))
    return ('Extra job slots: %d.'):format(now - 1)
end, 'player.update_job')

RegisterAddonCallback('vbrp_career', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    local P = targetPlayer(target)
    if not P then return 'That player is not online.' end
    local profile = call('vbrp-economy', 'GetProfile', tonumber(target))
    if type(profile) ~= 'table' then return 'The economy profile is not available.' end
    local lines = { ('**%s %s**'):format(P.PlayerData.charinfo.firstname, P.PlayerData.charinfo.lastname), '' }
    lines[#lines + 1] = ('Overall level **%s**, Beach Coins **%s**'):format(profile.general and profile.general.level or '?', tostring(profile.coins or 0))
    lines[#lines + 1] = ''
    local keys = {}
    for k in pairs(profile.tracks or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local t = profile.tracks[k]
        if k ~= 'general' and (t.level or 0) > 1 then lines[#lines + 1] = ('- %s: level %d (%s XP), %s'):format(k, t.level, tostring(t.xp), tostring(t.repTier)) end
    end
    return table.concat(lines, '\n')
end, 'player.view_money_accounts')

RegisterAddonCallback('vbrp_gang_info', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    local P = targetPlayer(target)
    if not P then return 'That player is not online.' end
    local g = P.PlayerData.gang or {}
    if not g.name or g.name == 'none' then return 'This player is not in a gang.' end
    local lines = { ('**%s**: %s%s'):format(g.label or g.name, g.grade and g.grade.name or '-', g.isboss and ' (boss)' or '') }
    local stats = call('vbrp-gangmenu', 'GetStats', g.name)
    if type(stats) == 'table' then lines[#lines + 1] = ('Level %s (%s), reputation %s'):format(tostring(stats.level), tostring(stats.title), tostring(stats.rep)) end
    local bal = call('qb-management', 'GetLedgerBalance', 'gang', g.name, 'checking')
    if bal then lines[#lines + 1] = ('Gang account: %s'):format(money(bal)) end
    lines[#lines + 1] = ''
    lines[#lines + 1] = 'Change ranks, funds and territories from /gangadmin.'
    return table.concat(lines, '\n')
end, 'player.update_job')

-- death lock (vbrp-fulldeath): a character that fully died cannot be played for a while
local function lockLines(target)
    local list = call('vbrp-fulldeath', 'StatusForSource', tonumber(target))
    if type(list) ~= 'table' then return nil, 'The death lock system is not running.' end
    if #list == 0 then return list, 'None of this player\'s characters is locked.' end
    local lines = {}
    for _, c in ipairs(list) do
        lines[#lines + 1] = ('- **%s** (%s): locked for %d more minute(s)'):format(c.name, c.citizenid, math.ceil(c.left / 60))
    end
    return list, table.concat(lines, '\n')
end

RegisterAddonCallback('vbrp_death_lock', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    local target = tonumber(target)
    if not target or not GetPlayerName(target) then return 'That player is not online.' end
    local _, text = lockLines(target)
    return text
end, 'player.revive')

RegisterAddonCallback('vbrp_death_lock_lift', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    local target = tonumber(target)
    if not target or not GetPlayerName(target) then return 'That player is not online.' end
    local n = call('vbrp-fulldeath', 'LiftForSource', target)
    if type(n) ~= 'number' then return 'The death lock system is not running.' end
    if n == 0 then return 'None of this player\'s characters is locked.' end
    audit(source, 'death lock lifted', tostring(target), ('%d character(s)'):format(n))
    TriggerClientEvent('QBCore:Notify', target, 'Staff lifted your death lock. You can play that character again.', 'success')
    return ('Lifted the lock on %d character(s).'):format(n)
end, 'player.revive')

-- police duty kit: what the officer was issued when they went on duty
RegisterAddonCallback('vbrp_police_kit', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    local P = targetPlayer(target)
    if not P then return 'That player is not online.' end
    local job = P.PlayerData.job or {}
    local kit = P.PlayerData.metadata and P.PlayerData.metadata.dutykit
    local lines = { ('**%s %s**: %s, %s'):format(P.PlayerData.charinfo.firstname, P.PlayerData.charinfo.lastname, job.label or job.name or '-', job.onduty and 'on duty' or 'off duty'), '' }
    if type(kit) ~= 'table' or not kit.active then
        lines[#lines + 1] = 'No duty kit is currently issued.'
    else
        lines[#lines + 1] = 'Kit issued:'
        local names = {}
        for item in pairs(kit.issued or {}) do names[#names + 1] = item end
        table.sort(names)
        for _, item in ipairs(names) do lines[#lines + 1] = ('- %s x%s'):format(item, tostring(kit.issued[item])) end
        lines[#lines + 1] = ''
        lines[#lines + 1] = 'Gear is taken back automatically when they go off duty or fully die.'
    end
    return table.concat(lines, '\n')
end, 'player.update_job')

-- ---------------------------------------------------------------------------
--  offline player
-- ---------------------------------------------------------------------------
RegisterOfflineAddonCallback('vbrp_off_saved_jobs', function(source, target)
    if not onDuty(source) then return 'You are not on duty.' end
    if type(target) ~= 'table' then return 'No player.' end
    local cid = tostring(target.charId or target.uniqueId or '')
    if cid == '' or #cid > 50 then return 'No character id.' end
    local ok, rows = pcall(function() return MySQL.query.await('SELECT job, grade, seconds FROM vbrp_multijobs WHERE citizenid = ? ORDER BY id', { cid }) end)
    if not ok or type(rows) ~= 'table' or #rows == 0 then return 'No saved jobs found for this character.' end
    local lines = { ('**%s**'):format(tostring(target.name or cid)), '' }
    for _, r in ipairs(rows) do
        local def = QBCore.Shared.Jobs[r.job]
        local g = def and def.grades and def.grades[tostring(r.grade)]
        lines[#lines + 1] = ('- **%s**: %s, %s on duty'):format(def and def.label or r.job, g and g.name or r.grade, hours(r.seconds))
    end
    return table.concat(lines, '\n')
end, 'offline_player.change_job')

-- ---------------------------------------------------------------------------
--  statistics page (cached: the page can be refreshed often)
-- ---------------------------------------------------------------------------
local cache = {}
local function cached(key, ttl, fn)
    local now = GetGameTimer()
    local c = cache[key]
    if c and now - c.t < ttl then return c.v end
    local ok, v = pcall(fn)
    if not ok then v = nil end
    cache[key] = { t = now, v = v }
    return v
end

local function scalar(sql, params)
    local ok, v = pcall(function() return MySQL.scalar.await(sql, params or {}) end)
    return ok and v or nil
end

RegisterAddonStatisticBlocksCallback('vbrp_stat_duty', function()
    local v = cached('duty', 20000, function()
        local counts, total = {}, 0
        for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
            local job = P.PlayerData.job
            if job and job.onduty and job.name ~= 'unemployed' then
                total = total + 1
                counts[job.label or job.name] = (counts[job.label or job.name] or 0) + 1
            end
        end
        local parts = {}
        for name, n in pairs(counts) do parts[#parts + 1] = { name, n } end
        table.sort(parts, function(a, b) return a[2] > b[2] end)
        local txt = {}
        for i = 1, math.min(4, #parts) do txt[#txt + 1] = ('%s %d'):format(parts[i][1], parts[i][2]) end
        return { total = total, text = #txt > 0 and table.concat(txt, ', ') or 'Nobody on duty' }
    end) or { total = 0, text = '-' }
    return { title = 'On duty now', value = v.total, description = v.text }
end)

RegisterAddonStatisticBlocksCallback('vbrp_stat_gangs', function()
    local v = cached('gangs', 20000, function()
        local counts, total = {}, 0
        for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
            local g = P.PlayerData.gang
            if g and g.name and g.name ~= 'none' then
                total = total + 1
                counts[g.label or g.name] = (counts[g.label or g.name] or 0) + 1
            end
        end
        local parts = {}
        for name, n in pairs(counts) do parts[#parts + 1] = { name, n } end
        table.sort(parts, function(a, b) return a[2] > b[2] end)
        local txt = {}
        for i = 1, math.min(4, #parts) do txt[#txt + 1] = ('%s %d'):format(parts[i][1], parts[i][2]) end
        return { total = total, text = #txt > 0 and table.concat(txt, ', ') or 'No gang members online' }
    end) or { total = 0, text = '-' }
    return { title = 'Gang members online', value = v.total, description = v.text }
end)

RegisterAddonStatisticBlocksCallback('vbrp_stat_shops', function()
    local v = cached('shops', 60000, function()
        local names = {}
        for name, j in pairs(QBCore.Shared.Jobs) do if j.type == 'mechanic' then names[#names + 1] = name end end
        if #names == 0 then return 0 end
        local qs = string.rep('?,', #names):sub(1, -2)
        return tonumber(scalar(("SELECT COALESCE(SUM(balance), 0) FROM mgmt_ledgers WHERE org_type = 'job' AND ledger_name = 'checking' AND org_name IN (%s)"):format(qs), names)) or 0
    end) or 0
    return { title = 'Mechanic shop accounts', value = v, description = 'Combined balance of every mechanic shop', formatToCash = true }
end)

RegisterAddonStatisticBlocksCallback('vbrp_stat_orders', function()
    local v = cached('orders', 60000, function()
        local n = tonumber(scalar("SELECT COUNT(*) FROM vbrp_mech_orders WHERE status = 'done' AND DATE(done_at) = CURDATE()")) or 0
        local sum = tonumber(scalar("SELECT COALESCE(SUM(total), 0) FROM vbrp_mech_orders WHERE status = 'done' AND DATE(done_at) = CURDATE()")) or 0
        return { n = n, sum = sum }
    end) or { n = 0, sum = 0 }
    return { title = 'Mechanic jobs today', value = v.n, description = ('Customers paid %s today'):format(money(v.sum)) }
end)

RegisterAddonStatisticBlocksCallback('vbrp_stat_coins', function()
    local v = cached('coins', 120000, function() return tonumber(scalar('SELECT COALESCE(SUM(coins), 0) FROM vbrp_wallet')) or 0 end) or 0
    return { title = 'Beach Coins in circulation', value = v, description = 'Total in every wallet' }
end)

RegisterAddonStatisticBlocksCallback('vbrp_stat_locked', function()
    local n = tonumber(call('vbrp-fulldeath', 'CountLocks')) or 0
    return { title = 'Characters locked', value = n, description = 'Died fully and waiting out the death lock' }
end)

RegisterAddonStatisticBlocksCallback('vbrp_stat_multijob', function()
    local v = cached('multijob', 120000, function()
        return tonumber(scalar('SELECT COUNT(*) FROM (SELECT citizenid FROM vbrp_multijobs GROUP BY citizenid HAVING COUNT(*) >= 2) t')) or 0
    end) or 0
    return { title = 'Characters with 2+ saved jobs', value = v, description = 'Using the multi-job list' }
end)
