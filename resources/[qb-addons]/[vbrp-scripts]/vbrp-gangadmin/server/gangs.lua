-- ============================================================================
--  Gang definitions: create, edit and delete gangs in game (Organizational Director + owner, ACE vbrp.gangmanage).
--  Definitions are saved in `vbrp_gangs` and applied to QBCore.Shared.Gangs through qb-core's AddGang / UpdateGang, so they
--  survive restarts: on start every saved row is applied again (a row for a gang that exists in qb-core/shared/gangs.lua
--  overrides that gang's label and ranks).
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end)

local A, W, fail, audit, withLock = GA.A, GA.W, GA.fail, GA.audit, GA.withLock
local ext, clean, isInt = GA.ext, GA.clean, GA.isInt

local ready = false
local readyP = promise.new()
local function waitReady() if not ready then Citizen.Await(readyP) end end

local function fresh() QBCore = exports['qb-core']:GetCoreObject() end

-- ---------------------------------------------------------------------------
--  helpers
-- ---------------------------------------------------------------------------
--- { { name, isboss }, ... } (index 1 = grade 0) -> the QBCore shape
local function toShared(label, grades)
    local def = { label = label, grades = {} }
    for i, g in ipairs(grades) do
        local entry = { name = g.name }
        if g.isboss then entry.isboss = true end
        def.grades[tostring(i - 1)] = entry
    end
    return def
end

--- the QBCore shape -> an ordered list
local function fromShared(def)
    local list = {}
    if not def or type(def.grades) ~= 'table' then return list end
    for key, g in pairs(def.grades) do
        local level = tonumber(key)
        if level then list[#list + 1] = { level = level, name = g.name or ('Grade ' .. key), isboss = g.isboss == true } end
    end
    table.sort(list, function(a, b) return a.level < b.level end)
    return list
end

local function validName(n) return type(n) == 'string' and n:match('^[a-z][a-z0-9_]+$') ~= nil and #n >= 3 and #n <= 24 and n ~= 'none' end

local function validGrades(list)
    if type(list) ~= 'table' or #list < 2 or #list > 10 then return nil, 'bad_grades' end
    local out, seen, boss = {}, {}, false
    for i, g in ipairs(list) do
        if type(g) ~= 'table' then return nil, 'bad_grades' end
        local nm = clean(g.name, 24)
        if not nm or #nm < 2 then return nil, 'bad_grade_name' end
        local key = nm:lower()
        if seen[key] then return nil, 'duplicate_grade' end
        seen[key] = true
        local isboss = g.isboss == true
        if isboss then boss = true end
        out[i] = { name = nm, isboss = isboss }
    end
    if not boss then return nil, 'need_boss' end
    return out
end

local function validColor(c)
    if c == nil or c == '' then return nil, true end
    if type(c) == 'string' and c:match('^#%x%x%x%x%x%x$') then return c:lower(), true end
    return nil, false
end

local function membersAt(gang, level)
    local n
    if level == nil then
        n = MySQL.scalar.await("SELECT COUNT(*) FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = ?", { gang }) or 0
    else
        n = MySQL.scalar.await("SELECT COUNT(*) FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = ? AND CAST(JSON_UNQUOTE(JSON_EXTRACT(gang, '$.grade.level')) AS UNSIGNED) = ?", { gang, level }) or 0
    end
    n = tonumber(n) or 0
    -- online players whose gang is not saved yet
    for _, id in ipairs(GetPlayers()) do
        local P = GA.playerOf(tonumber(id))
        local g = P and P.PlayerData.gang
        if g and g.name == gang and (level == nil or tonumber(g.grade and g.grade.level) == level) then
            local saved = MySQL.scalar.await("SELECT 1 FROM players WHERE citizenid = ? AND JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = ?", { P.PlayerData.citizenid, gang })
            if not saved then n = n + 1 end
        end
    end
    return n
end

--- Re-writes the stored gang data (label, grade name, boss flag) of every member after an edit
local function resyncMembers(gang)
    fresh()
    local rows = MySQL.query.await("SELECT citizenid, gang FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = ?", { gang }) or {}
    for _, r in ipairs(rows) do
        local ok, g = pcall(json.decode, r.gang or '{}')
        local level = ok and type(g) == 'table' and tonumber(g.grade and g.grade.level) or 0
        local P = QBCore.Functions.GetPlayerByCitizenId(r.citizenid)
        if P then
            P.Functions.SetGang(gang, tostring(level))
            P.Functions.Save()
        else
            local shared = QBCore.Shared.Gangs[gang]
            local grade = shared and shared.grades[tostring(level)]
            local data = {
                name = gang, label = shared and shared.label or gang, isboss = grade and grade.isboss == true or false,
                grade = { name = grade and grade.name or 'No Grades', level = grade and level or 0, isboss = grade and grade.isboss == true or false },
            }
            MySQL.update.await('UPDATE players SET gang = ? WHERE citizenid = ?', { json.encode(data), r.citizenid })
        end
    end
end

local function setColor(gang, color)
    if not color then return end
    pcall(function()
        MySQL.update.await('INSERT INTO vbrp_gang_settings (gang, color) VALUES (?, ?) ON DUPLICATE KEY UPDATE color = VALUES(color)', { gang, color })
    end)
end

local function getColor(gang)
    local ok, c = pcall(function() return MySQL.scalar.await('SELECT color FROM vbrp_gang_settings WHERE gang = ?', { gang }) end)
    return ok and c or nil
end

-- ---------------------------------------------------------------------------
--  database + apply saved definitions at start
-- ---------------------------------------------------------------------------
local function applyRow(row)
    local ok, list = pcall(json.decode, row.grades or '[]')
    if not ok or type(list) ~= 'table' or #list < 2 then
        print(('^3[vbrp-gangadmin] saved gang %s has bad grades, skipped^7'):format(tostring(row.name)))
        return
    end
    local def = toShared(row.label, list)
    fresh()
    if QBCore.Shared.Gangs[row.name] then
        exports['qb-core']:UpdateGang(row.name, def)
    else
        exports['qb-core']:AddGang(row.name, def)
    end
    if row.source == 'created' then ext('qb-gangs', 'RegisterGang', row.name) end
end

CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_gangs (
        name VARCHAR(24) NOT NULL PRIMARY KEY,
        label VARCHAR(40) NOT NULL,
        grades LONGTEXT NOT NULL,
        source VARCHAR(10) NOT NULL DEFAULT 'created',
        created_by VARCHAR(50) NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    )]])
    local rows = MySQL.query.await('SELECT name, label, grades, source FROM vbrp_gangs') or {}
    for _, r in ipairs(rows) do applyRow(r) end
    ready = true
    readyP:resolve(true)
    if #rows > 0 then print(('^2[vbrp-gangadmin] applied %d saved gang definition(s)^7'):format(#rows)) end
end)

-- qb-gangs may start after us: register the created gangs with it again
AddEventHandler('onResourceStart', function(res)
    if res ~= 'qb-gangs' then return end
    Wait(1500)
    local rows = MySQL.query.await("SELECT name FROM vbrp_gangs WHERE source = 'created'") or {}
    for _, r in ipairs(rows) do ext('qb-gangs', 'RegisterGang', r.name) end
end)

-- ---------------------------------------------------------------------------
--  actions
-- ---------------------------------------------------------------------------
local function denied(src) return not GA.canManage(src) end

--- list for the page (name, label, grades)
A.gangs_list = function(src, p)
    fresh()
    local out = {}
    for _, name in ipairs(GA.gangList()) do
        out[#out + 1] = { name = name, label = QBCore.Shared.Gangs[name].label or name, grades = GA.gradesOf(name) }
    end
    return { ok = true, gangs = out }
end

--- everything the editor needs about one gang
A.gang_def = function(src, p)
    if denied(src) then return fail('forbidden') end
    waitReady()
    fresh()
    local name = p.gang
    local sh = type(name) == 'string' and name ~= 'none' and QBCore.Shared.Gangs[name]
    if not sh then return fail('unknown_gang') end
    local row = MySQL.single.await('SELECT source FROM vbrp_gangs WHERE name = ?', { name })
    local grades = fromShared(sh)
    for _, g in ipairs(grades) do g.members = membersAt(name, g.level) end
    return { ok = true, gang = name, label = sh.label or name, color = getColor(name), grades = grades, source = row and row.source or 'file',
             members = membersAt(name, nil), balance = GA.balanceOf(name) }
end

W.gang_create = function(src, p)
    if denied(src) then return fail('forbidden') end
    waitReady()
    local reason = GA.reasonOf(p)
    if not reason then return fail('reason_required') end
    if not validName(p.name) then return fail('bad_name') end
    local label = clean(p.label, 40)
    if not label or #label < 3 then return fail('bad_label') end
    local grades, err = validGrades(p.grades)
    if not grades then return fail(err) end
    local color, okColor = validColor(p.color)
    if not okColor then return fail('bad_color') end
    fresh()
    if QBCore.Shared.Gangs[p.name] then return fail('gang_exists') end
    return withLock('gangdef:' .. p.name, function()
        local P = GA.playerOf(src)
        MySQL.insert.await('INSERT INTO vbrp_gangs (name, label, grades, source, created_by) VALUES (?, ?, ?, ?, ?)',
            { p.name, label, json.encode(grades), 'created', P and P.PlayerData.citizenid or '' })
        local ok, msg = exports['qb-core']:AddGang(p.name, toShared(label, grades))
        if not ok then
            MySQL.update.await('DELETE FROM vbrp_gangs WHERE name = ?', { p.name })
            return fail('failed', { detail = msg })
        end
        setColor(p.name, color)
        if p.turf ~= false then ext('qb-gangs', 'RegisterGang', p.name) end
        audit(src, 'gang_create', p.name, nil, { label = label, grades = #grades, reason = reason })
        return { ok = true }
    end)
end

W.gang_edit = function(src, p)
    if denied(src) then return fail('forbidden') end
    waitReady()
    local reason = GA.reasonOf(p)
    if not reason then return fail('reason_required') end
    fresh()
    local name = p.gang
    local sh = type(name) == 'string' and name ~= 'none' and QBCore.Shared.Gangs[name]
    if not sh then return fail('unknown_gang') end
    local label = clean(p.label, 40)
    if not label or #label < 3 then return fail('bad_label') end
    local grades, err = validGrades(p.grades)
    if not grades then return fail(err) end
    local color, okColor = validColor(p.color)
    if not okColor then return fail('bad_color') end

    return withLock('gangdef:' .. name, function()
        local current = fromShared(sh)
        -- ranks can only be removed from the top, and only when nobody holds them
        for level = #grades, #current - 1 do
            if membersAt(name, level) > 0 then
                return fail('grade_in_use', { level = level, grade = current[level + 1] and current[level + 1].name })
            end
        end
        local row = MySQL.single.await('SELECT source FROM vbrp_gangs WHERE name = ?', { name })
        MySQL.update.await('INSERT INTO vbrp_gangs (name, label, grades, source) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE label = VALUES(label), grades = VALUES(grades)',
            { name, label, json.encode(grades), row and row.source or 'override' })
        local ok, msg = exports['qb-core']:UpdateGang(name, toShared(label, grades))
        if not ok then return fail('failed', { detail = msg }) end
        setColor(name, color)
        resyncMembers(name)
        audit(src, 'gang_edit', name, nil, { label = { sh.label, label }, grades = { #current, #grades }, reason = reason })
        return { ok = true }
    end)
end

W.gang_delete = function(src, p)
    if denied(src) then return fail('forbidden') end
    waitReady()
    local reason = GA.reasonOf(p)
    if not reason then return fail('reason_required') end
    local name = p.gang
    if type(name) ~= 'string' or p.confirm ~= name then return fail('confirm_mismatch') end
    local row = MySQL.single.await('SELECT source FROM vbrp_gangs WHERE name = ?', { name })
    if not row or row.source ~= 'created' then return fail('not_deletable') end
    return withLock('gangdef:' .. name, function()
        if membersAt(name, nil) > 0 then return fail('has_members') end
        local bal = GA.balanceOf(name)
        if bal == nil then return fail('ledger_unavailable') end
        if bal > 0 then return fail('has_funds', { balance = bal }) end
        exports['qb-core']:RemoveGang(name)
        MySQL.update.await('DELETE FROM vbrp_gangs WHERE name = ?', { name })
        ext('qb-gangs', 'UnregisterGang', name)
        audit(src, 'gang_delete', name, nil, { reason = reason })
        return { ok = true }
    end)
end
