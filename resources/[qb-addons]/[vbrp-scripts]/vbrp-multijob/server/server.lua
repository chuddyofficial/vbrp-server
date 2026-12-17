-- vbrp-multijob v4: a saved list of jobs per character with switching, duty, slots, favourite, time on duty, guard rails.
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end)

local lastJob = {}       -- [src] = { key = 'job:grade', name = 'job' } last job state seen for this player
local lastAction = {}    -- [src] = { switch = ms, duty = ms }
local fullWarned = {}    -- [src .. ':' .. job] = true once the "list full" notice was shown
local leftAt = {}        -- [citizenid] = os.time() of the last time a (non-default) job was left
local extraSlots = {}    -- [citizenid] = personal extra slots (cache of vbrp_multijob_slots)

-- ---------------------------------------------------------------------------------------------
-- database
-- ---------------------------------------------------------------------------------------------
local function ensureColumn(tbl, col, ddl)
    local exists = tonumber(MySQL.scalar.await(
        'SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?', { tbl, col })) or 0
    if exists == 0 then MySQL.query.await(('ALTER TABLE `%s` ADD COLUMN %s'):format(tbl, ddl)) end
end

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_multijobs` (
          `id` int(10) unsigned NOT NULL AUTO_INCREMENT,
          `citizenid` varchar(50) NOT NULL,
          `job` varchar(50) NOT NULL,
          `grade` int(11) NOT NULL DEFAULT 0,
          PRIMARY KEY (`id`),
          UNIQUE KEY `uq_citizen_job` (`citizenid`, `job`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
    ]])
    ensureColumn('vbrp_multijobs', 'pinned', '`pinned` TINYINT(1) NOT NULL DEFAULT 0')
    ensureColumn('vbrp_multijobs', 'seconds', '`seconds` INT UNSIGNED NOT NULL DEFAULT 0')
    ensureColumn('vbrp_multijobs', 'last_used', '`last_used` TIMESTAMP NULL DEFAULT NULL')
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_multijob_slots` (
          `citizenid` varchar(50) NOT NULL,
          `extra` tinyint(3) unsigned NOT NULL DEFAULT 0,
          PRIMARY KEY (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
    ]])
end)

-- ---------------------------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------------------------
local function isDefault(job) return job == Config.DefaultJobName end
local function jobDef(job) return QBCore.Shared.Jobs[job] end

local function gradeInfo(job, grade)
    local def = jobDef(job)
    return def and def.grades and def.grades[tostring(grade)] or nil
end

local function gradeCount(job)
    local def, n = jobDef(job), 0
    if def and def.grades then for _ in pairs(def.grades) do n = n + 1 end end
    return n
end

local function neverListed(job)
    for _, n in ipairs(Config.NeverList or {}) do if n == job then return true end end
    return false
end

--- Returns false when called again inside `ms` for the same kind of action.
local function rateLimit(src, kind, ms)
    local now = GetGameTimer()
    local entry = lastAction[src]
    if not entry then entry = {} lastAction[src] = entry end
    if entry[kind] and now - entry[kind] < ms then return false end
    entry[kind] = now
    return true
end

local function notify(src, msg, kind)
    TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary')
end

local function hasAce(src, ace)
    local ok, v = pcall(IsPlayerAceAllowed, tostring(src), ace)
    return ok and v == true
end

--- A Public Safety Director holds the psd grade in any of their saved jobs (see qb-core shared/jobs.lua).
local function psdGradeKey(job)
    local def = jobDef(job)
    if not def or not def.grades then return nil end
    for key, g in pairs(def.grades) do if g.psd then return tonumber(key) end end
    return nil
end

local function isDirector(citizenid)
    local rows = MySQL.query.await('SELECT job, grade FROM vbrp_multijobs WHERE citizenid = ?', { citizenid }) or {}
    for _, r in ipairs(rows) do
        local g = gradeInfo(r.job, r.grade)
        if g and g.psd then return true end
    end
    return false
end

-- slots: base + personal extra + best ACE bonus
local function personalExtra(citizenid)
    if extraSlots[citizenid] ~= nil then return extraSlots[citizenid] end
    local n = tonumber(MySQL.scalar.await('SELECT extra FROM vbrp_multijob_slots WHERE citizenid = ?', { citizenid })) or 0
    extraSlots[citizenid] = n
    return n
end

local function slotLimit(citizenid, src)
    if isDirector(citizenid) then return 99 end
    local total = (Config.MaxJobs or 3) + personalExtra(citizenid)
    if src then
        for _, a in ipairs(Config.AceSlots or {}) do
            if hasAce(src, a.ace) then total = total + a.slots break end
        end
    end
    return math.min(total, Config.MaxSlotsTotal or 8)
end

local function countJobs(citizenid)
    return tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_multijobs WHERE citizenid = ?', { citizenid })) or 0
end

local function typeOf(job)
    local d = jobDef(job)
    return d and d.type or nil
end

--- Does adding `job` clash with an exclusive group the player already uses?
local function exclusiveClash(citizenid, job)
    local t = typeOf(job)
    if not t then return nil end
    if isDirector(citizenid) then return nil end
    for _, group in ipairs(Config.ExclusiveGroups or {}) do
        local inGroup = false
        for _, gt in ipairs(group) do if gt == t then inGroup = true end end
        if inGroup then
            local rows = MySQL.query.await('SELECT job FROM vbrp_multijobs WHERE citizenid = ? AND job <> ?', { citizenid, job }) or {}
            for _, r in ipairs(rows) do
                local rt = typeOf(r.job)
                for _, gt in ipairs(group) do
                    if rt == gt then return r.job end
                end
            end
        end
    end
    return nil
end

--- Add a job to the list or refresh its grade. A new job is refused when the list is full.
---@return boolean ok, string|nil reason
local function saveJob(citizenid, job, grade, src)
    if type(job) ~= 'string' or isDefault(job) or not jobDef(job) or neverListed(job) then return false, 'invalid' end
    grade = math.floor(tonumber(grade) or 0)
    if not gradeInfo(job, grade) then return false, 'invalid' end

    local isPsdGrade = gradeInfo(job, grade).psd == true
    local existing = MySQL.scalar.await('SELECT id FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { citizenid, job })
    if existing then
        MySQL.update.await('UPDATE vbrp_multijobs SET grade = ? WHERE id = ?', { grade, existing })
    else
        if not isPsdGrade then
            if countJobs(citizenid) >= slotLimit(citizenid, src) then return false, 'full' end
            if exclusiveClash(citizenid, job) then return false, 'exclusive' end
        end
        MySQL.insert.await('INSERT INTO vbrp_multijobs (citizenid, job, grade) VALUES (?, ?, ?)', { citizenid, job, grade })
    end
    if isPsdGrade then
        -- Public Safety Director: every emergency service job at the same rank (idempotent)
        for _, other in ipairs(Config.DirectorJobs or {}) do
            local key = other ~= job and psdGradeKey(other) or nil
            if key then
                local has = MySQL.scalar.await('SELECT id FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { citizenid, other })
                if has then
                    MySQL.update.await('UPDATE vbrp_multijobs SET grade = ? WHERE id = ?', { key, has })
                else
                    MySQL.insert.await('INSERT INTO vbrp_multijobs (citizenid, job, grade) VALUES (?, ?, ?)', { citizenid, other, key })
                end
            end
        end
    end
    return true
end

--- Keep the job the player is on right now in their list.
local function syncCurrent(src, Player)
    local job = Player.PlayerData.job
    if not job or isDefault(job.name) then return end
    local grade = job.grade and tonumber(job.grade.level) or 0
    local ok, reason = saveJob(Player.PlayerData.citizenid, job.name, grade, src)
    if not ok then
        local key = src .. ':' .. job.name
        if not fullWarned[key] and (reason == 'full' or reason == 'exclusive') then
            fullWarned[key] = true
            if reason == 'full' then
                notify(src, ('Your job list is full (%d). Remove one with /%s to keep %s.'):format(slotLimit(Player.PlayerData.citizenid, src), Config.Command, job.label or job.name), 'error')
            else
                notify(src, ('%s is not saved to your list: you already keep a job of the same kind.'):format(job.label or job.name), 'error')
            end
        end
    end
end

--- Why can this player not switch right now? Returns a short text or nil.
local function blockedReason(Player, targetJob)
    local md = Player.PlayerData.metadata or {}
    for _, key in ipairs(Config.BlockedMetadata or {}) do
        if md[key] then
            return ({ ishandcuffed = 'You cannot change jobs while handcuffed.', isdead = 'You cannot change jobs while down.', inlaststand = 'You cannot change jobs while down.' })[key] or 'You cannot change jobs right now.'
        end
    end
    if Config.BlockInJail and (tonumber(md.injail) or 0) > 0 then return 'You cannot change jobs in jail.' end
    if targetJob and not isDirector(Player.PlayerData.citizenid) then
        local t = typeOf(targetJob)
        local cd = t and Config.TypeCooldownSeconds and Config.TypeCooldownSeconds[t]
        local left = leftAt[Player.PlayerData.citizenid]
        if cd and left then
            local wait = cd - (os.time() - left)
            if wait > 0 then
                return ('You switched jobs a moment ago. Wait %d:%02d before taking this job.'):format(math.floor(wait / 60), wait % 60)
            end
        end
    end
    return nil
end

local function typeInfo(t)
    return (Config.TypeInfo or {})[t or ''] or (Config.TypeInfo or {}).default or {}
end

local function buildData(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    local cid = Player.PlayerData.citizenid
    local job = Player.PlayerData.job or {}
    local info = typeInfo(job.type)
    local current = {
        name = job.name,
        label = job.label or job.name,
        gradeName = job.grade and job.grade.name or '',
        grade = job.grade and tonumber(job.grade.level) or 0,
        onduty = job.onduty and true or false,
        isDefault = isDefault(job.name),
        type = job.type,
        payment = job.grade and tonumber(job.grade.payment) or 0,
        isboss = (job.grade and job.grade.isboss) and true or false,
        icon = info.icon, color = info.color,
    }

    local jobs = {}
    local rows = MySQL.query.await('SELECT job, grade, pinned, seconds, UNIX_TIMESTAMP(last_used) AS last_used FROM vbrp_multijobs WHERE citizenid = ? ORDER BY pinned DESC, id', { cid }) or {}
    for _, row in ipairs(rows) do
        local def = jobDef(row.job)
        local g = gradeInfo(row.job, row.grade)
        if def and g then
            local ti = typeInfo(def.type)
            jobs[#jobs + 1] = {
                name = row.job,
                label = def.label or row.job,
                grade = tonumber(row.grade) or 0,
                gradeName = g.name or '',
                grades = gradeCount(row.job),
                current = row.job == job.name,
                type = def.type,
                payment = tonumber(g.payment) or 0,
                isboss = g.isboss and true or false,
                pinned = tonumber(row.pinned) == 1,
                seconds = tonumber(row.seconds) or 0,
                lastUsed = tonumber(row.last_used),
                icon = ti.icon, color = ti.color, blurb = ti.blurb,
                blocked = (row.job ~= job.name) and blockedReason(Player, row.job) or nil,
            }
        end
    end

    local def = jobDef(Config.DefaultJobName)
    local fallback = nil
    if def and not current.isDefault then
        fallback = { name = Config.DefaultJobName, label = def.label or Config.DefaultJobName, blocked = blockedReason(Player, Config.DefaultJobName) }
    end

    return {
        current = current,
        jobs = jobs,
        fallback = fallback,
        max = slotLimit(cid, src),
        dutyDisabled = Config.DisableDutyToggle == true,
        trackTime = Config.TrackDutyTime == true,
    }
end

local function refresh(src)
    local data = buildData(src)
    if data then TriggerClientEvent('vbrp-multijob:client:refresh', src, data) end
end

-- ---------------------------------------------------------------------------------------------
-- keeping the list in step with the rest of the server (hiring, firing, promotions, admin /setjob)
-- ---------------------------------------------------------------------------------------------
AddEventHandler('QBCore:Server:OnJobUpdate', function(src, job)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(job) ~= 'table' or not job.name then return end

    local key = job.name .. ':' .. tostring(job.grade and job.grade.level or 0)
    local prev = lastJob[src]
    if prev and prev.key == key then return end -- duty toggles and other no-change updates
    lastJob[src] = { key = key, name = job.name }

    if isDefault(job.name) then
        -- Dropped to the default job by someone else (fired, resigned): that job leaves the list.
        if prev and prev.name and not isDefault(prev.name) then
            MySQL.update.await('DELETE FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { Player.PlayerData.citizenid, prev.name })
        end
        return
    end

    syncCurrent(src, Player)
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local src = Player and Player.PlayerData and Player.PlayerData.source
    if not src then return end
    local job = Player.PlayerData.job
    if job then
        lastJob[src] = { key = job.name .. ':' .. tostring(job.grade and job.grade.level or 0), name = job.name }
    end
    syncCurrent(src, Player)
end)

local function forget(src)
    if type(src) ~= 'number' then return end
    lastJob[src] = nil
    lastAction[src] = nil
    for key in pairs(fullWarned) do
        if key:find('^' .. src .. ':') then fullWarned[key] = nil end
    end
end

AddEventHandler('playerDropped', function() forget(source) end)
AddEventHandler('QBCore:Server:OnPlayerUnload', function(src) forget(src) end)

-- ---------------------------------------------------------------------------------------------
-- time on duty
-- ---------------------------------------------------------------------------------------------
CreateThread(function()
    if not Config.TrackDutyTime then return end
    while true do
        Wait(60000)
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            local P = src and QBCore.Functions.GetPlayer(src)
            local job = P and P.PlayerData.job
            if job and job.onduty and not isDefault(job.name) then
                MySQL.update('UPDATE vbrp_multijobs SET seconds = seconds + 60, last_used = NOW() WHERE citizenid = ? AND job = ?', { P.PlayerData.citizenid, job.name })
            end
        end
    end
end)

-- ---------------------------------------------------------------------------------------------
-- menu actions (the client only ever sends a job name; grade and permission come from the database)
-- ---------------------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-multijob:server:getData', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player then syncCurrent(source, Player) end
    cb(buildData(source))
end)

local function setDuty(src, Player, onDuty)
    Player.Functions.SetJobDuty(onDuty)
    TriggerEvent('QBCore:Server:SetDuty', src, onDuty)
    TriggerClientEvent('QBCore:Client:SetDuty', src, onDuty)
end

local function doSwitch(src, jobName, goOnDuty)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(jobName) ~= 'string' then return false end
    if not rateLimit(src, 'switch', Config.SwitchCooldownMs or 2000) then return false end

    jobName = jobName:lower()
    local current = Player.PlayerData.job
    if current and current.name == jobName then
        if goOnDuty and not current.onduty and not Config.DisableDutyToggle then setDuty(src, Player, true) refresh(src) end
        return false
    end

    local why = blockedReason(Player, jobName)
    if why then notify(src, why, 'error') return false end

    local grade = 0
    if not isDefault(jobName) then
        local row = MySQL.single.await('SELECT grade FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { Player.PlayerData.citizenid, jobName })
        if not row then
            notify(src, 'That job is not in your list.', 'error')
            return false
        end
        grade = tonumber(row.grade) or 0
        if not jobDef(jobName) or not gradeInfo(jobName, grade) then
            notify(src, 'That job is no longer available.', 'error')
            return false
        end
    elseif not jobDef(jobName) then
        return false
    end

    -- Store the grade the player holds in the job they are leaving, so a promotion is not lost.
    syncCurrent(src, Player)

    local fromName = current and current.name

    -- Mark the change as ours first so the OnJobUpdate handler does not treat it as a firing.
    lastJob[src] = { key = jobName .. ':' .. tostring(grade), name = jobName }
    if not Player.Functions.SetJob(jobName, grade) then
        lastJob[src] = current and { key = current.name .. ':' .. tostring(current.grade and current.grade.level or 0), name = current.name } or nil
        notify(src, 'Could not switch jobs.', 'error')
        return false
    end

    -- the type cooldown counts from the moment a (non-default) job was left
    if fromName and not isDefault(fromName) then leftAt[Player.PlayerData.citizenid] = os.time() end

    MySQL.update('UPDATE vbrp_multijobs SET last_used = NOW() WHERE citizenid = ? AND job = ?', { Player.PlayerData.citizenid, jobName })

    local label = jobDef(jobName).label or jobName
    if goOnDuty and not isDefault(jobName) and not Config.DisableDutyToggle then
        setDuty(src, Player, true)
        notify(src, ('You are now working as %s and on duty.'):format(label), 'success')
    else
        notify(src, ('You are now working as %s.'):format(label), 'success')
    end
    TriggerEvent('vbrp-multijob:server:switched', src, fromName, jobName)
    refresh(src)
    return true
end

RegisterNetEvent('vbrp-multijob:server:switch', function(jobName, goOnDuty)
    doSwitch(source, jobName, goOnDuty == true)
end)

RegisterNetEvent('vbrp-multijob:server:remove', function(jobName)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(jobName) ~= 'string' then return end
    if not rateLimit(src, 'switch', 500) then return end

    jobName = jobName:lower()
    if isDefault(jobName) then return end
    local current = Player.PlayerData.job
    if current and current.name == jobName then
        notify(src, 'Switch to another job before removing this one.', 'error')
        return
    end

    MySQL.update.await('DELETE FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { Player.PlayerData.citizenid, jobName })
    notify(src, 'Job removed from your list.', 'primary')
    refresh(src)
end)

RegisterNetEvent('vbrp-multijob:server:pin', function(jobName)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(jobName) ~= 'string' then return end
    if not rateLimit(src, 'pin', 500) then return end
    local cid = Player.PlayerData.citizenid
    jobName = jobName:lower()
    local row = MySQL.single.await('SELECT pinned FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { cid, jobName })
    if not row then return end
    local pin = tonumber(row.pinned) ~= 1
    MySQL.update.await('UPDATE vbrp_multijobs SET pinned = 0 WHERE citizenid = ?', { cid })
    if pin then MySQL.update.await('UPDATE vbrp_multijobs SET pinned = 1 WHERE citizenid = ? AND job = ?', { cid, jobName }) end
    refresh(src)
end)

RegisterNetEvent('vbrp-multijob:server:toggleDuty', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    if Config.DisableDutyToggle then return end
    if not rateLimit(src, 'duty', Config.DutyCooldownMs or 750) then return end

    local job = Player.PlayerData.job
    if not job or isDefault(job.name) then
        notify(src, 'Your current job has no duty status.', 'error')
        return
    end

    local onDuty = not job.onduty
    setDuty(src, Player, onDuty)
    notify(src, onDuty and 'You are now on duty.' or 'You are now off duty.', onDuty and 'success' or 'primary')
    refresh(src)
end)

-- ---------------------------------------------------------------------------------------------
-- exports
-- ---------------------------------------------------------------------------------------------
exports('AddJob', function(citizenid, job, grade)
    return saveJob(citizenid, tostring(job or ''):lower(), grade)
end)

exports('RemoveJob', function(citizenid, job)
    if type(citizenid) ~= 'string' or type(job) ~= 'string' then return false end
    return (MySQL.update.await('DELETE FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { citizenid, job:lower() }) or 0) > 0
end)

exports('GetJobs', function(citizenid)
    if type(citizenid) ~= 'string' then return {} end
    return MySQL.query.await('SELECT job, grade FROM vbrp_multijobs WHERE citizenid = ? ORDER BY id', { citizenid }) or {}
end)

exports('GetSlots', function(citizenid, src)
    if type(citizenid) ~= 'string' then return nil end
    return { used = countJobs(citizenid), max = slotLimit(citizenid, src) }
end)

exports('SetExtraSlots', function(citizenid, n)
    n = math.floor(tonumber(n) or -1)
    if type(citizenid) ~= 'string' or n < 0 or n > 5 then return false end
    MySQL.update.await('INSERT INTO vbrp_multijob_slots (citizenid, extra) VALUES (?, ?) ON DUPLICATE KEY UPDATE extra = VALUES(extra)', { citizenid, n })
    extraSlots[citizenid] = n
    return true
end)

exports('GetExtraSlots', function(citizenid)
    if type(citizenid) ~= 'string' then return 0 end
    return personalExtra(citizenid)
end)

exports('GetDutySeconds', function(citizenid, job)
    if type(citizenid) ~= 'string' or type(job) ~= 'string' then return 0 end
    return tonumber(MySQL.scalar.await('SELECT seconds FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { citizenid, job:lower() })) or 0
end)

-- ---------------------------------------------------------------------------------------------
-- commands
-- ---------------------------------------------------------------------------------------------
if Config.QuickCommand and Config.QuickCommand ~= '' then
    -- /job <name>: switch to a job in your list by its name (or part of its label); /job alone opens the menu (client side)
    RegisterCommand(Config.QuickCommand, function(src, args)
        if src == 0 then return end
        local want = tostring(args[1] or ''):lower()
        if want == '' then return TriggerClientEvent('vbrp-multijob:client:open', src) end
        local Player = QBCore.Functions.GetPlayer(src)
        if not Player then return end
        local rows = MySQL.query.await('SELECT job FROM vbrp_multijobs WHERE citizenid = ?', { Player.PlayerData.citizenid }) or {}
        local pick
        if want == 'none' or want == Config.DefaultJobName then pick = Config.DefaultJobName end
        for _, r in ipairs(rows) do
            local def = jobDef(r.job)
            if r.job == want or (def and tostring(def.label or ''):lower():find(want, 1, true)) then pick = r.job break end
        end
        if not pick then return notify(src, 'No job in your list matches that.', 'error') end
        doSwitch(src, pick, true)
    end, false)
end

if Config.DutyCommand and Config.DutyCommand ~= '' then
    RegisterCommand(Config.DutyCommand, function(src)
        if src == 0 then return end
        TriggerClientEvent('vbrp-multijob:client:duty', src)
    end, false)
end

QBCore.Commands.Add('addmultijob', 'Add a job to a player\'s job list (admin)', {
    { name = 'id', help = 'Server ID' },
    { name = 'job', help = 'Job name' },
    { name = 'grade', help = 'Grade (default 0)' },
}, true, function(source, args)
    local target = QBCore.Functions.GetPlayer(tonumber(args[1]) or -1)
    if not target then notify(source, 'Player not online.', 'error') return end
    local ok, reason = saveJob(target.PlayerData.citizenid, tostring(args[2] or ''):lower(), args[3] or 0, target.PlayerData.source)
    if ok then
        notify(source, 'Job added to the list.', 'success')
        notify(target.PlayerData.source, 'A job was added to your list. Open it with /' .. Config.Command .. '.', 'success')
        refresh(target.PlayerData.source)
    else
        notify(source, reason == 'full' and 'Their job list is full.' or reason == 'exclusive' and 'They already keep a job of the same kind.' or 'Invalid job or grade.', 'error')
    end
end, Config.AdminPermission or 'admin')

QBCore.Commands.Add('removemultijob', 'Remove a job from a player\'s job list (admin)', {
    { name = 'id', help = 'Server ID' },
    { name = 'job', help = 'Job name' },
}, true, function(source, args)
    local target = QBCore.Functions.GetPlayer(tonumber(args[1]) or -1)
    if not target then notify(source, 'Player not online.', 'error') return end
    MySQL.update.await('DELETE FROM vbrp_multijobs WHERE citizenid = ? AND job = ?', { target.PlayerData.citizenid, tostring(args[2] or ''):lower() })
    notify(source, 'Removed from their list (if it was there).', 'success')
    refresh(target.PlayerData.source)
end, Config.AdminPermission or 'admin')

QBCore.Commands.Add('viewjobs', 'Show a player\'s saved jobs (admin)', {
    { name = 'id', help = 'Server ID' },
}, true, function(source, args)
    local target = QBCore.Functions.GetPlayer(tonumber(args[1]) or -1)
    if not target then notify(source, 'Player not online.', 'error') return end
    local rows = MySQL.query.await('SELECT job, grade, seconds FROM vbrp_multijobs WHERE citizenid = ? ORDER BY id', { target.PlayerData.citizenid }) or {}
    local parts = {}
    for _, r in ipairs(rows) do
        local g = gradeInfo(r.job, r.grade)
        parts[#parts + 1] = ('%s (%s, %.1f h)'):format(r.job, g and g.name or r.grade, (tonumber(r.seconds) or 0) / 3600)
    end
    local msg = ('Jobs (%d/%d): %s'):format(#rows, slotLimit(target.PlayerData.citizenid, target.PlayerData.source), #parts > 0 and table.concat(parts, ', ') or 'none')
    if source == 0 then print('[vbrp-multijob] ' .. msg) else notify(source, msg, 'primary') end
end, Config.AdminPermission or 'admin')

QBCore.Commands.Add('setjobslots', 'Give a player extra job slots (admin)', {
    { name = 'id', help = 'Server ID' },
    { name = 'extra', help = 'Extra slots (0 to 5)' },
}, true, function(source, args)
    local target = QBCore.Functions.GetPlayer(tonumber(args[1]) or -1)
    if not target then notify(source, 'Player not online.', 'error') return end
    local n = math.floor(tonumber(args[2]) or -1)
    if n < 0 or n > 5 then notify(source, 'Extra slots must be 0 to 5.', 'error') return end
    local cid = target.PlayerData.citizenid
    MySQL.update.await('INSERT INTO vbrp_multijob_slots (citizenid, extra) VALUES (?, ?) ON DUPLICATE KEY UPDATE extra = VALUES(extra)', { cid, n })
    extraSlots[cid] = n
    notify(source, ('Set to %d extra slot(s).'):format(n), 'success')
    notify(target.PlayerData.source, ('You now have %d job slots.'):format(slotLimit(cid, target.PlayerData.source)), 'success')
    refresh(target.PlayerData.source)
end, Config.AdminPermission or 'admin')
