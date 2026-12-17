-- vbrp-placer server: positions live in the database (table vbrp_placements) and are published to every script in
-- GlobalState['vbrp:placements'] (merged with the defaults from entries.lua). saved/cache.json mirrors the database so the
-- values are available synchronously at boot, before the database answers; the database stays the source of truth.

local QBCore = exports['qb-core']:GetCoreObject()

local resource = GetCurrentResourceName()
local KEY = 'vbrp:placements'

local entriesById = {}
for _, e in ipairs(PlacerEntries) do entriesById[e.id] = e end

local rows = {}      -- [id] = data saved with the tool (overrides the default)
local merged = {}    -- [id] = data published to GlobalState
local pending = {}   -- [resource name] = true: started with old values, restart to pick up the new ones

------------------------------------------------------------
-- defaults (the positions that used to be hard-coded in the configs)
------------------------------------------------------------

local function defaultFor(e)
    local d
    if e.currentPoly then
        d = { pts = {}, minZ = e.currentPoly.minZ, maxZ = e.currentPoly.maxZ }
        for i, p in ipairs(e.currentPoly.points) do d.pts[i] = { x = p.x, y = p.y } end
    elseif e.multi and e.current then
        d = { list = {} }
        for i, p in ipairs(e.current) do d.list[i] = { x = p.x, y = p.y, z = p.z, w = p.w } end
    elseif e.current and e.current[1] then
        local p = e.current[1]
        d = { x = p.x, y = p.y, z = p.z }
        if e.kind ~= 'point' then d.w = p.w end
        if e.kind == 'box' and e.size then d.size = { length = e.size.length, width = e.size.width, height = e.size.height } end
    end
    return d
end

local function rebuild()
    merged = {}
    local stored = {}
    for _, e in ipairs(PlacerEntries) do
        merged[e.id] = rows[e.id] or defaultFor(e)
        if rows[e.id] then stored[#stored + 1] = e.id end
    end
    GlobalState[KEY] = merged
    GlobalState['vbrp:placements:stored'] = stored
end

-- the same table always gives the same text, so unchanged data never looks "changed"
local function canon(v)
    if type(v) == 'table' then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. '=' .. canon(v[k]) end
        return '{' .. table.concat(parts, ',') .. '}'
    end
    if type(v) == 'number' then return ('%.4f'):format(v) end
    return tostring(v)
end

------------------------------------------------------------
-- cache file
------------------------------------------------------------

local function readCache()
    local raw = LoadResourceFile(resource, Config.CacheFile)
    if not raw or raw == '' then return nil end
    local ok, t = pcall(json.decode, raw)
    if ok and type(t) == 'table' then return t end
    return nil
end

local function writeCache()
    SaveResourceFile(resource, Config.CacheFile, json.encode(rows), -1)
end

------------------------------------------------------------
-- restarting the scripts that use the changed positions
------------------------------------------------------------

local function markPending(id)
    local e = entriesById[id]
    if e and e.resources then
        for _, res in ipairs(e.resources) do pending[res] = true end
    end
end

local function pendingList()
    local list = {}
    for res in pairs(pending) do list[#list + 1] = res end
    table.sort(list)
    return list
end

local function applyPending()
    local list = pendingList()
    pending = {}
    local done = {}
    for _, res in ipairs(list) do
        -- only resources named in entries.lua, never the placer itself (everything that depends on it would stop)
        if res ~= resource and GetResourceState(res) == 'started' then
            ExecuteCommand('restart ' .. res)
            done[#done + 1] = res
            Wait(400)
        end
    end
    return done
end

------------------------------------------------------------
-- boot: publish what we know at once, then check the database
------------------------------------------------------------

do
    local cached = readCache()
    if cached then
        for id, d in pairs(cached) do
            if entriesById[id] and type(d) == 'table' then rows[id] = d end
        end
    end
    rebuild()
end

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_placements` (
            `id` VARCHAR(64) NOT NULL,
            `data` LONGTEXT NOT NULL,
            `updated_by` VARCHAR(80) NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])

    local result = MySQL.query.await('SELECT `id`, `data` FROM `vbrp_placements`') or {}
    local fresh = {}
    for _, r in ipairs(result) do
        if entriesById[r.id] then
            local ok, d = pcall(json.decode, r.data)
            if ok and type(d) == 'table' then fresh[r.id] = d end
        end
    end

    -- anything that differs from the cache we started with: publish the database version and restart its scripts
    local changed = {}
    for id, d in pairs(fresh) do
        if canon(d) ~= canon(rows[id]) then changed[#changed + 1] = id end
    end
    for id in pairs(rows) do
        if not fresh[id] then changed[#changed + 1] = id end
    end
    if #changed > 0 then
        rows = fresh
        writeCache()
        rebuild()
        for _, id in ipairs(changed) do markPending(id) end
        print(('[vbrp-placer] database differs from the cache (%d entries), restarting: %s'):format(#changed, table.concat(pendingList(), ', ')))
        Wait(1500)
        applyPending()
    end
end)

------------------------------------------------------------
-- validation of what the tool sends
------------------------------------------------------------

local function num(n, lo, hi)
    return type(n) == 'number' and n == n and n >= lo and n <= hi
end

local function round4(n) return math.floor(n * 10000 + 0.5) / 10000 end

local function cleanPos(p, withHeading)
    if type(p) ~= 'table' or not num(p.x, -10000, 10000) or not num(p.y, -10000, 10000) or not num(p.z, -1000, 3000) then return nil end
    local out = { x = round4(p.x), y = round4(p.y), z = round4(p.z) }
    if withHeading then
        if not num(p.w, -720, 720) then return nil end
        out.w = round4(p.w % 360.0)
    end
    return out
end

local function sanitize(e, data)
    local k = e.kind
    if k == 'poly' then
        if type(data.pts) ~= 'table' or #data.pts < 3 or #data.pts > 32 then return nil end
        if not num(data.minZ, -1000, 3000) or not num(data.maxZ, -1000, 3000) or data.maxZ <= data.minZ then return nil end
        local out = { pts = {}, minZ = round4(data.minZ), maxZ = round4(data.maxZ) }
        for i, p in ipairs(data.pts) do
            if type(p) ~= 'table' or not num(p.x, -10000, 10000) or not num(p.y, -10000, 10000) then return nil end
            out.pts[i] = { x = round4(p.x), y = round4(p.y) }
        end
        return out
    end
    if e.multi then
        if type(data.list) ~= 'table' or #data.list < 1 or #data.list > 64 then return nil end
        local out = { list = {} }
        for i, p in ipairs(data.list) do
            local c = cleanPos(p, true)
            if not c then return nil end
            out.list[i] = c
        end
        return out
    end
    if k == 'door' then return nil end
    local out = cleanPos(data, k ~= 'point')
    if not out then return nil end
    if k == 'box' and type(data.size) == 'table' then
        local s = data.size
        if not num(s.length, 0.1, 60) or not num(s.width, 0.1, 60) or not num(s.height, 0.1, 60) then return nil end
        out.size = { length = round4(s.length), width = round4(s.width), height = round4(s.height) }
    end
    return out
end

local function allowed(src)
    return QBCore.Functions.HasPermission(src, Config.Permission)
end

local function logLine(src, id, text)
    local who = GetPlayerName(src) or ('id ' .. tostring(src))
    local old = LoadResourceFile(resource, Config.SaveFile) or ''
    local combined = old .. ('\n=== %s   %s   by %s ===\n%s\n'):format(os.date('%Y-%m-%d %H:%M:%S'), id, who, text)
    if #combined > Config.MaxSaveBytes then combined = combined:sub(#combined - Config.MaxSaveBytes + 1) end
    SaveResourceFile(resource, Config.SaveFile, combined, -1)
    print(('[vbrp-placer] %s %s'):format(who, id))
end

------------------------------------------------------------
-- tool events
------------------------------------------------------------

local lastSet = {}

RegisterNetEvent('vbrp-placer:server:set', function(id, data)
    local src = source
    if not allowed(src) then return end
    if type(id) ~= 'string' or type(data) ~= 'table' then return end
    local e = entriesById[id]
    if not e then return end
    local now = GetGameTimer()
    if lastSet[src] and now - lastSet[src] < 200 then return end
    lastSet[src] = now

    local clean = sanitize(e, data)
    if not clean then
        TriggerClientEvent('vbrp-placer:client:rejected', src, id)
        return
    end

    MySQL.query.await(
        'INSERT INTO `vbrp_placements` (`id`, `data`, `updated_by`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `data` = VALUES(`data`), `updated_by` = VALUES(`updated_by`)',
        { id, json.encode(clean), (GetPlayerName(src) or ''):sub(1, 80) })
    rows[id] = clean
    writeCache()
    rebuild()
    markPending(id)
    logLine(src, id, json.encode(clean))
    TriggerClientEvent('vbrp-placer:client:saved', src, id, pendingList())
end)

-- X in the tool: forget the saved position, the default from entries.lua applies again
RegisterNetEvent('vbrp-placer:server:reset', function(id)
    local src = source
    if not allowed(src) then return end
    if type(id) ~= 'string' or not entriesById[id] or not rows[id] then return end
    MySQL.query.await('DELETE FROM `vbrp_placements` WHERE `id` = ?', { id })
    rows[id] = nil
    writeCache()
    rebuild()
    markPending(id)
    logLine(src, id, 'reset to default')
    TriggerClientEvent('vbrp-placer:client:saved', src, id, pendingList())
end)

-- leaving the tool (or P): restart the scripts whose positions changed so they use them
RegisterNetEvent('vbrp-placer:server:apply', function()
    local src = source
    if not allowed(src) then return end
    local done = applyPending()
    TriggerClientEvent('vbrp-placer:client:applied', src, done)
end)

AddEventHandler('playerDropped', function()
    lastSet[source] = nil
end)

QBCore.Commands.Add(Config.Command, 'Placement tool: fly around, click and save positions to the database (Admin Only)', {}, false, function(source)
    TriggerClientEvent('vbrp-placer:client:toggle', source)
end, Config.Permission)

exports('Get', function(id) return merged[id] end)
exports('GetAll', function() return merged end)
