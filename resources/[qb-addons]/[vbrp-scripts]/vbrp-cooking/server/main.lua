-- ============================================================================
--  vbrp-cooking  -  server core: helpers, DB, station registry, staff tools
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

VC = { QBCore = QBCore, Stations = {}, Ready = false }
local rate = {}

function VC.Dbg(...)
    if Config.Debug then print('^3[vbrp-cooking]^0', ...) end
end

function VC.Toast(src, kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerClientEvent('vbrp:client:toast', src, kind, title, msg, ms or 5000)
    else
        TriggerClientEvent('QBCore:Notify', src, (title and (title .. ': ') or '') .. tostring(msg or ''),
            kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 5000)
    end
end

function VC.Finite(n) return type(n) == 'number' and n == n and n > -1e12 and n < 1e12 end

function VC.GetPlayer(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

function VC.IsStaff(src)
    if type(src) ~= 'number' or src <= 0 then return false end
    local ok, r = pcall(function() return QBCore.Functions.HasPermission(src, Config.Permission) end)
    return ok and r == true
end

--- true = allowed
function VC.RateOK(src)
    local now = GetGameTimer()
    local list = rate[src] or {}
    local fresh = {}
    for _, t in ipairs(list) do if now - t < Config.RateWindowSec * 1000 then fresh[#fresh + 1] = t end end
    if #fresh >= Config.RateMax then rate[src] = fresh; return false end
    fresh[#fresh + 1] = now
    rate[src] = fresh
    return true
end

function VC.Capable(Player)
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return false end
    local ped = GetPlayerPed(Player.PlayerData.source)
    if not ped or ped == 0 then return false end
    if GetVehiclePedIsIn(ped, false) ~= 0 then return false end
    return true
end

--- job / gang restriction ('' or nil = everyone)
function VC.JobAllowed(Player, job)
    if not job or job == '' then return true end
    local pd = Player.PlayerData
    if pd.job and pd.job.name == job then return true end
    if pd.gang and pd.gang.name == job then return true end
    return false
end

--- player close enough to the registered cooking spot of the station?
function VC.NearStation(src, st, extra)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    local reach = Config.UseDistance + (extra or 0.0)
    local function near(x, y, z)
        local dx, dy = c.x - x, c.y - y
        return math.sqrt(dx * dx + dy * dy) <= reach and math.abs(c.z - z) <= Config.UseZTolerance
    end
    return near(st.sx, st.sy, st.sz) or near(st.x, st.y, st.z)
end

local function clampStr(s, max)
    if type(s) ~= 'string' then return '' end
    s = s:gsub('[%c]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    return s:sub(1, max)
end

local function sanitizeJob(s)
    s = clampStr(s, 40)
    if s == '' then return '' end
    if not s:match('^[%w_%-]+$') then return nil end
    return s
end

local function publicStation(st)
    return {
        id = st.id, label = st.label, type = st.type, model = st.model,
        x = st.x, y = st.y, z = st.z, h = st.h, sx = st.sx, sy = st.sy, sz = st.sz, sh = st.sh,
        job = st.job, by = st.by,
    }
end
VC.PublicStation = publicStation

-- ---------------------------------------------------------------------------
--  Database
-- ---------------------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vbrp_cook_stations (
            id INT AUTO_INCREMENT PRIMARY KEY,
            label VARCHAR(60) NOT NULL,
            station_type VARCHAR(20) NOT NULL,
            model BIGINT NOT NULL DEFAULT 0,
            x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL, heading DOUBLE NOT NULL DEFAULT 0,
            sx DOUBLE NOT NULL, sy DOUBLE NOT NULL, sz DOUBLE NOT NULL, sh DOUBLE NOT NULL DEFAULT 0,
            job VARCHAR(50) NOT NULL DEFAULT '',
            created_by VARCHAR(60) NOT NULL DEFAULT '',
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vbrp_cook_skill (
            citizenid VARCHAR(50) PRIMARY KEY,
            xp INT NOT NULL DEFAULT 0,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )
    ]])
    local rows = MySQL.query.await('SELECT * FROM vbrp_cook_stations') or {}
    for _, r in ipairs(rows) do
        if Config.StationTypes[r.station_type] then
            VC.Stations[r.id] = {
                id = r.id, label = r.label, type = r.station_type, model = tonumber(r.model) or 0,
                x = r.x + 0.0, y = r.y + 0.0, z = r.z + 0.0, h = r.heading + 0.0,
                sx = r.sx + 0.0, sy = r.sy + 0.0, sz = r.sz + 0.0, sh = r.sh + 0.0,
                job = r.job or '', by = r.created_by or '',
            }
        end
    end
    VC.Ready = true
    print(('^2[vbrp-cooking]^0 loaded %d station(s), %d recipe(s)'):format(#rows, #Config.Recipes))
end)

-- ---------------------------------------------------------------------------
--  Station list for clients (join / resource restart)
-- ---------------------------------------------------------------------------
lib.callback.register('vbrp-cooking:cb:getStations', function(src)
    local waited = 0
    while not VC.Ready and waited < 100 do Wait(100); waited = waited + 1 end
    local out = {}
    for _, st in pairs(VC.Stations) do out[#out + 1] = publicStation(st) end
    return out
end)

-- ---------------------------------------------------------------------------
--  Staff commands (permission re-checked on every server event)
-- ---------------------------------------------------------------------------
QBCore.Commands.Add(Config.Commands.place, 'Aim at a stove/grill/oven/etc and register it as a cooking station (admin)', {}, false, function(src)
    if src == 0 or not VC.IsStaff(src) then return end
    TriggerClientEvent('vbrp-cooking:client:beginPlace', src)
end, Config.Permission)

QBCore.Commands.Add(Config.Commands.manage, 'List, teleport to, edit or remove cooking stations (admin)', {}, false, function(src)
    if src == 0 or not VC.IsStaff(src) then return end
    local out = {}
    for _, st in pairs(VC.Stations) do out[#out + 1] = publicStation(st) end
    table.sort(out, function(a, b) return a.id < b.id end)
    TriggerClientEvent('vbrp-cooking:client:openManage', src, out)
end, Config.Permission)

RegisterNetEvent('vbrp-cooking:server:createStation', function(data)
    local src = source
    if not VC.IsStaff(src) or not VC.RateOK(src) then return end
    if type(data) ~= 'table' then return end
    local stype = data.type
    if type(stype) ~= 'string' or not Config.StationTypes[stype] then return end
    local job = sanitizeJob(data.job)
    if job == nil then return VC.Toast(src, 'error', 'Cooking', 'Invalid job/gang name') end
    local label = clampStr(data.label, 40)
    if label == '' then label = Config.StationTypes[stype].label end
    for _, k in ipairs({ 'x', 'y', 'z', 'h', 'sx', 'sy', 'sz', 'sh' }) do
        if not VC.Finite(data[k]) then return end
    end
    local model = math.floor(tonumber(data.model) or 0)
    if not VC.Finite(model) then model = 0 end

    local ped = GetPlayerPed(src)
    local pc = GetEntityCoords(ped)
    local function dist(x, y, z) return #(vector3(pc.x, pc.y, pc.z) - vector3(x, y, z)) end
    if dist(data.sx, data.sy, data.sz) > 6.0 or dist(data.x, data.y, data.z) > 15.0 then
        return VC.Toast(src, 'error', 'Cooking', 'You are too far from that station')
    end
    local n = 0
    for _ in pairs(VC.Stations) do n = n + 1 end
    if n >= 500 then return VC.Toast(src, 'error', 'Cooking', 'Station limit reached') end

    local Player = VC.GetPlayer(src)
    local by = Player and (Player.PlayerData.citizenid) or ('src' .. src)
    local id = MySQL.insert.await(
        'INSERT INTO vbrp_cook_stations (label, station_type, model, x, y, z, heading, sx, sy, sz, sh, job, created_by) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)',
        { label, stype, model, data.x, data.y, data.z, data.h, data.sx, data.sy, data.sz, data.sh, job, by })
    if not id then return VC.Toast(src, 'error', 'Cooking', 'Database error') end
    local st = {
        id = id, label = label, type = stype, model = model, x = data.x + 0.0, y = data.y + 0.0, z = data.z + 0.0, h = data.h + 0.0,
        sx = data.sx + 0.0, sy = data.sy + 0.0, sz = data.sz + 0.0, sh = data.sh + 0.0, job = job, by = by,
    }
    VC.Stations[id] = st
    TriggerClientEvent('vbrp-cooking:client:stationAdded', -1, publicStation(st))
    VC.Toast(src, 'success', 'Cooking', ('Station #%d (%s) created'):format(id, label))
end)

RegisterNetEvent('vbrp-cooking:server:editStation', function(id, data)
    local src = source
    if not VC.IsStaff(src) or not VC.RateOK(src) then return end
    local st = VC.Stations[tonumber(id) or -1]
    if not st or type(data) ~= 'table' then return end
    if type(data.type) ~= 'string' or not Config.StationTypes[data.type] then return end
    local job = sanitizeJob(data.job)
    if job == nil then return VC.Toast(src, 'error', 'Cooking', 'Invalid job/gang name') end
    local label = clampStr(data.label, 40)
    if label == '' then label = Config.StationTypes[data.type].label end
    st.label, st.type, st.job = label, data.type, job
    MySQL.update('UPDATE vbrp_cook_stations SET label = ?, station_type = ?, job = ? WHERE id = ?', { label, data.type, job, st.id })
    TriggerClientEvent('vbrp-cooking:client:stationUpdated', -1, publicStation(st))
    VC.Toast(src, 'success', 'Cooking', ('Station #%d updated'):format(st.id))
end)

RegisterNetEvent('vbrp-cooking:server:moveStand', function(id)
    local src = source
    if not VC.IsStaff(src) or not VC.RateOK(src) then return end
    local st = VC.Stations[tonumber(id) or -1]
    if not st then return end
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    if #(vector3(c.x, c.y, c.z) - vector3(st.x, st.y, st.z)) > 6.0 then
        return VC.Toast(src, 'error', 'Cooking', 'Stand next to the station first')
    end
    st.sx, st.sy, st.sz, st.sh = c.x + 0.0, c.y + 0.0, c.z + 0.0, GetEntityHeading(ped) + 0.0
    MySQL.update('UPDATE vbrp_cook_stations SET sx = ?, sy = ?, sz = ?, sh = ? WHERE id = ?', { st.sx, st.sy, st.sz, st.sh, st.id })
    TriggerClientEvent('vbrp-cooking:client:stationUpdated', -1, publicStation(st))
    VC.Toast(src, 'success', 'Cooking', 'Cooking spot moved to where you stand')
end)

RegisterNetEvent('vbrp-cooking:server:removeStation', function(id)
    local src = source
    if not VC.IsStaff(src) or not VC.RateOK(src) then return end
    id = tonumber(id)
    local st = id and VC.Stations[id]
    if not st then return end
    VC.Stations[id] = nil
    MySQL.update('DELETE FROM vbrp_cook_stations WHERE id = ?', { id })
    TriggerClientEvent('vbrp-cooking:client:stationRemoved', -1, id)
    VC.Toast(src, 'success', 'Cooking', ('Station #%d removed'):format(id))
end)

AddEventHandler('playerDropped', function()
    local src = source
    rate[src] = nil
    if VC.OnDropped then VC.OnDropped(src) end
end)
