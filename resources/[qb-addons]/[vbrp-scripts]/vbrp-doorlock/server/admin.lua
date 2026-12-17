local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end)

local lastAdmin = {} -- [source] = GetGameTimer(), keeps a stuck UI from hammering the database

local function isStaff(src)
    return QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god')
        or IsPlayerAceAllowed(src, 'command')
end

------------------------------------------------------------
-- Input validation. Everything from the panel is treated as hostile.
------------------------------------------------------------

local function trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end

local function finite(n, limit)
    return type(n) == 'number' and n == n and n > -limit and n < limit
end

--- `{ name = grade }` from either a map or a list of `{ name, grade }` rows.
local function gradeMap(value, label, known)
    local out, count = {}, 0
    if value == nil then return out end
    if type(value) ~= 'table' then return nil, label .. ' must be a list.' end
    local entries = {}
    if value[1] ~= nil then
        for _, row in ipairs(value) do
            if type(row) ~= 'table' then return nil, label .. ': bad row.' end
            entries[#entries + 1] = { row.name, row.grade }
        end
    else
        for k, v in pairs(value) do entries[#entries + 1] = { k, v } end
    end
    for _, e in ipairs(entries) do
        local name, grade = e[1], tonumber(e[2])
        if type(name) ~= 'string' then return nil, label .. ': bad name.' end
        name = trim(name):lower()
        if name ~= '' then
            if #name > 50 or not name:match('^[%w_%-]+$') then return nil, ('%s: "%s" is not a valid name.'):format(label, name) end
            if known and not known[name] then return nil, ('%s: "%s" does not exist.'):format(label, name) end
            if not grade or grade ~= math.floor(grade) or grade < 0 or grade > 50 then
                return nil, ('%s: grade for "%s" must be a whole number 0-50.'):format(label, name)
            end
            if not out[name] then count = count + 1 end
            out[name] = grade
            if count > 30 then return nil, label .. ': too many entries (max 30).' end
        end
    end
    return out
end

local function stringList(value, label, pattern, maxLen, maxCount)
    local out, seen = {}, {}
    if value == nil then return out end
    if type(value) ~= 'table' then return nil, label .. ' must be a list.' end
    for _, v in pairs(value) do
        if type(v) ~= 'string' then return nil, label .. ': bad entry.' end
        v = trim(v)
        if v ~= '' then
            if #v > maxLen or not v:match(pattern) then return nil, ('%s: "%s" is not valid.'):format(label, v) end
            if not seen[v] then
                seen[v] = true
                out[#out + 1] = v
            end
        end
    end
    if #out > maxCount then return nil, ('%s: too many entries (max %d).'):format(label, maxCount) end
    return out
end

--- Another door already uses this exact object: two entries for one object fight over its state.
local function partInUse(part, ignoreId)
    for id, door in pairs(DoorStore.doors) do
        if id ~= ignoreId then
            for _, p in ipairs(door.parts) do
                if p.model == part.model and #(vector3(p.x, p.y, p.z) - vector3(part.x, part.y, part.z)) < 0.3 then
                    return door
                end
            end
        end
    end
end

---@return table|nil clean, string|nil error
local function sanitize(payload, existing)
    if type(payload) ~= 'table' then return nil, 'Bad request.' end

    local name = type(payload.name) == 'string' and trim(payload.name) or ''
    if #name < 1 or #name > 60 then return nil, 'The name must be 1-60 characters.' end

    local lockType = payload.lockType
    if lockType ~= 'standard' and lockType ~= 'keypad' then return nil, 'Pick a lock type.' end

    if type(payload.parts) ~= 'table' or #payload.parts < 1 or #payload.parts > 2 then
        return nil, 'Select one door (or two for a double door).'
    end
    local parts = {}
    for i = 1, #payload.parts do
        local p = payload.parts[i]
        if type(p) ~= 'table' then return nil, 'Bad door part.' end
        local model, x, y, z, h = tonumber(p.model), tonumber(p.x), tonumber(p.y), tonumber(p.z), tonumber(p.heading) or 0.0
        if not (finite(model, 4294967296) and model == math.floor(model)) then return nil, 'Bad door model.' end
        if not (finite(x, 20000) and finite(y, 20000) and finite(z, 5000) and finite(h, 100000)) then return nil, 'Bad door position.' end
        -- door hashes come through JSON as unsigned or signed; store the signed 32 bit form the natives return
        if model > 2147483647 then model = model - 4294967296 end
        local part = { model = math.floor(model), x = x, y = y, z = z, heading = h % 360.0 }
        local other = partInUse(part, existing and existing.id)
        if other then return nil, ('That door already belongs to "%s" (#%d).'):format(other.name, other.id) end
        parts[i] = part
    end
    if #parts == 2 and parts[1].model == parts[2].model and #(vector3(parts[1].x, parts[1].y, parts[1].z) - vector3(parts[2].x, parts[2].y, parts[2].z)) < 0.3 then
        return nil, 'Both parts are the same door.'
    end

    local code = nil
    if lockType == 'keypad' then
        local given = payload.code
        if given ~= nil and type(given) ~= 'string' then return nil, 'Bad code.' end
        given = given and trim(given) or ''
        if given == '' then
            code = existing and existing.code or nil -- blank on edit keeps the current code
            if not code then return nil, 'Keypad doors need a code (3-8 digits).' end
        elseif not given:match('^%d+$') or #given < 3 or #given > 8 then
            return nil, 'The code must be 3-8 digits.'
        else
            code = given
        end
    end

    local a = type(payload.access) == 'table' and payload.access or {}
    local err
    local access = { bypass = a.bypass == true }
    access.jobs, err = gradeMap(a.jobs, 'Jobs', QBCore.Shared.Jobs)
    if err then return nil, err end
    access.jobTypes, err = gradeMap(a.jobTypes, 'Job types')
    if err then return nil, err end
    access.gangs, err = gradeMap(a.gangs, 'Gangs', QBCore.Shared.Gangs)
    if err then return nil, err end
    access.citizenids, err = stringList(a.citizenids, 'Citizen IDs', '^%w+$', 20, 50)
    if err then return nil, err end
    access.items, err = stringList(a.items, 'Items', '^[%w_%-]+$', 50, 10)
    if err then return nil, err end
    for _, item in ipairs(access.items) do
        if QBCore.Shared.Items and not QBCore.Shared.Items[item] then return nil, ('Items: "%s" does not exist.'):format(item) end
    end

    local s = type(payload.settings) == 'table' and payload.settings or {}
    local maxDistance = tonumber(s.maxDistance)
    if not finite(maxDistance, 1000) or maxDistance < 1 or maxDistance > 15 then return nil, 'Max distance must be 1-15 m.' end
    local relock = tonumber(s.autoLockSeconds)
    if not relock or relock ~= math.floor(relock) or relock < 0 or relock > 3600 then return nil, 'Auto relock must be 0-3600 seconds.' end
    local alertJob = s.alertJob
    if alertJob ~= nil and type(alertJob) ~= 'string' then return nil, 'Bad alert job.' end
    alertJob = alertJob and trim(alertJob):lower() or ''
    if #alertJob > 30 or (alertJob ~= '' and not alertJob:match('^[%w_%-]+$')) then return nil, 'Alert job must be a job type like leo.' end
    local settings = DoorStore.NormalizeSettings({
        maxDistance = maxDistance,
        autoLockSeconds = relock,
        slides = s.slides == true,
        garage = s.garage == true,
        onDutyOnly = s.onDutyOnly == true,
        alertJob = alertJob ~= '' and alertJob or nil,
    }, lockType)

    return {
        name = name,
        parts = parts,
        lockType = lockType,
        code = code,
        access = access,
        settings = settings,
        locked = payload.locked ~= false,
    }
end

------------------------------------------------------------
-- Panel
------------------------------------------------------------

local function panelData()
    local jobs, gangs, jobTypes, seenType = {}, {}, {}, {}
    for name, job in pairs(QBCore.Shared.Jobs or {}) do
        jobs[#jobs + 1] = { name = name, label = job.label or name }
        if job.type and not seenType[job.type] then
            seenType[job.type] = true
            jobTypes[#jobTypes + 1] = job.type
        end
    end
    for name, gang in pairs(QBCore.Shared.Gangs or {}) do
        if name ~= 'none' then gangs[#gangs + 1] = { name = name, label = gang.label or name } end
    end
    table.sort(jobs, function(x, y) return x.name < y.name end)
    table.sort(gangs, function(x, y) return x.name < y.name end)
    table.sort(jobTypes)
    return { doors = DoorStore.List(), jobs = jobs, gangs = gangs, jobTypes = jobTypes }
end

QBCore.Commands.Add(Config.AdminCommand, 'Open the door manager (Admin Only)', {}, false, function(source)
    if not isStaff(source) then return end
    TriggerClientEvent('vbrp-doorlock:client:openAdmin', source, panelData())
end, 'admin')

local actions = {}

function actions.list()
    return { ok = true, doors = DoorStore.List() }
end

function actions.save(src, payload)
    local id = payload and payload.id ~= nil and tonumber(payload.id) or nil
    local existing = id and DoorStore.doors[id] or nil
    if id and not existing then return { ok = false, error = 'That door no longer exists.' } end

    local clean, err = sanitize(payload, existing)
    if not clean then return { ok = false, error = err } end

    local partsJson, accessJson, settingsJson = json.encode(clean.parts), json.encode(clean.access), json.encode(clean.settings)
    if existing then
        MySQL.update.await('UPDATE `vbrp_doors` SET `name` = ?, `doors` = ?, `lock_type` = ?, `access` = ?, `code` = ?, `settings` = ? WHERE `id` = ?',
            { clean.name, partsJson, clean.lockType, accessJson, clean.code, settingsJson, id })
    else
        local Player = QBCore.Functions.GetPlayer(src)
        id = MySQL.insert.await('INSERT INTO `vbrp_doors` (`name`, `doors`, `lock_type`, `locked`, `access`, `code`, `settings`, `created_by`) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            { clean.name, partsJson, clean.lockType, clean.locked and 1 or 0, accessJson, clean.code, settingsJson, Player and Player.PlayerData.citizenid or tostring(src) })
        if not id then return { ok = false, error = 'Database insert failed.' } end
    end

    local door = DoorStore.Reload(id)
    if not door then return { ok = false, error = 'Saved, but the door could not be loaded back.' } end
    DoorStore.SyncAll()
    print(('[vbrp-doorlock] %s %s door #%d "%s"'):format(GetPlayerName(src) or src, existing and 'edited' or 'created', id, clean.name))
    return { ok = true, id = id, doors = DoorStore.List() }
end

function actions.delete(src, payload)
    local id = type(payload) == 'table' and tonumber(payload.id)
    local door = id and DoorStore.doors[id]
    if not door then return { ok = false, error = 'That door no longer exists.' } end
    MySQL.query.await('DELETE FROM `vbrp_doors` WHERE `id` = ?', { id })
    DoorStore.Remove(id)
    DoorStore.SyncAll()
    print(('[vbrp-doorlock] %s deleted door #%d "%s"'):format(GetPlayerName(src) or src, id, door.name))
    return { ok = true, doors = DoorStore.List() }
end

function actions.toggle(_, payload)
    local id = type(payload) == 'table' and tonumber(payload.id)
    local door = id and DoorStore.doors[id]
    if not door then return { ok = false, error = 'That door no longer exists.' } end
    DoorStore.SetLocked(door, not door.locked)
    return { ok = true, doors = DoorStore.List() }
end

function actions.teleport(_, payload)
    local id = type(payload) == 'table' and tonumber(payload.id)
    local door = id and DoorStore.doors[id]
    if not door then return { ok = false, error = 'That door no longer exists.' } end
    local p = door.parts[1]
    return { ok = true, coords = { x = p.x, y = p.y, z = p.z, w = p.heading } }
end

QBCore.Functions.CreateCallback('vbrp-doorlock:server:admin', function(src, cb, action, payload)
    if not isStaff(src) then return cb({ ok = false, error = 'You do not have permission.' }) end
    if type(action) ~= 'string' or not actions[action] then return cb({ ok = false, error = 'Unknown action.' }) end
    local now = GetGameTimer()
    if lastAdmin[src] and (now - lastAdmin[src]) < 250 then return cb({ ok = false, error = 'Slow down.' }) end
    lastAdmin[src] = now

    local ok, result = pcall(actions[action], src, payload)
    if not ok then
        print(('[vbrp-doorlock] admin action %s failed: %s'):format(action, tostring(result)))
        return cb({ ok = false, error = 'Server error, see the console.' })
    end
    cb(result)
end)

AddEventHandler('playerDropped', function()
    lastAdmin[source] = nil
end)
