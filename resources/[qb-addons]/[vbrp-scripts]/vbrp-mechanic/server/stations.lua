-- Stations (bays, parts counters, stashes): placed in game from the tablet admin tab, saved here.
-- The position is the placing player's own server-side position, never a client-supplied coordinate.
local QBCore = MX.QB

local stations = {}   -- id -> { id, shop, type, label, x, y, z, h, radius }

local function load()
    MX.WaitReady()
    stations = {}
    local rows = MySQL.query.await('SELECT id, shop, type, label, x, y, z, h, radius FROM vbrp_mech_stations') or {}
    for _, r in ipairs(rows) do
        if Config.StationTypes[r.type] then
            stations[r.id] = { id = r.id, shop = r.shop, type = r.type, label = r.label or Config.StationTypes[r.type].label, x = r.x, y = r.y, z = r.z, h = r.h, radius = r.radius }
        end
    end
end

local function listFor(shop)
    local out = {}
    for _, s in pairs(stations) do
        if shop == nil or s.shop == shop then out[#out + 1] = s end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function MX.pushStations()
    for _, id in ipairs(GetPlayers()) do
        local n = tonumber(id)
        local P = n and MX.player(n)
        if P then
            local shop = MX.shopOf(P)
            TriggerClientEvent('vbrp-mechanic:client:stations', n, shop and listFor(shop) or {})
        end
    end
end

CreateThread(function()
    load()
    MX.pushStations()
end)

QBCore.Functions.CreateCallback('vbrp-mechanic:cb:stations', function(src, cb)
    local P = MX.player(src)
    local shop = P and MX.shopOf(P)
    cb(shop and listFor(shop) or {})
end)

-- a mechanic who changes job gets the right set of targets
AddEventHandler('QBCore:Server:OnJobUpdate', function(src)
    local P = MX.player(src)
    local shop = P and MX.shopOf(P)
    TriggerClientEvent('vbrp-mechanic:client:stations', src, shop and listFor(shop) or {})
end)

--- the station of `shop` (of one of the given types) the player is standing at, or nil
function MX.stationNear(src, shop, types, extra)
    local ped = GetPlayerPed(src)
    if ped == 0 then return nil end
    local pos = GetEntityCoords(ped)
    for _, s in pairs(stations) do
        if s.shop == shop and types[s.type] then
            if #(pos - vector3(s.x, s.y, s.z)) <= s.radius + (extra or Config.StationSlack) then return s end
        end
    end
    return nil
end

--- is the vehicle entity inside a bay of the shop
function MX.bayOf(shop, ent)
    local pos = GetEntityCoords(ent)
    for _, s in pairs(stations) do
        if s.shop == shop and s.type == 'bay' and #(pos - vector3(s.x, s.y, s.z)) <= s.radius + Config.StationSlack then return s end
    end
    return nil
end

-- ---------------------------------------------------------------------------
--  stash
-- ---------------------------------------------------------------------------
local lastStash = {}
RegisterNetEvent('vbrp-mechanic:server:openStash', function(stationId)
    local src = source
    local P = MX.player(src)
    local shop = P and MX.shopOf(P)
    if not shop then return end
    if lastStash[src] and GetGameTimer() - lastStash[src] < 1500 then return end
    lastStash[src] = GetGameTimer()
    local s = stations[tonumber(stationId)]
    if not s or s.type ~= 'stash' or s.shop ~= shop then return end
    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ped) - vector3(s.x, s.y, s.z)) > s.radius + Config.StationSlack then return end
    exports['qb-inventory']:OpenInventory(src, 'mechshop_' .. shop, {
        label = (QBCore.Shared.Jobs[shop] and QBCore.Shared.Jobs[shop].label or shop) .. ' Stash',
        maxweight = Config.Stash.weight, slots = Config.Stash.slots,
    })
end)
AddEventHandler('playerDropped', function() lastStash[source] = nil end)

-- ---------------------------------------------------------------------------
--  admin tab: place / remove stations, reset a vehicle, read the audit log
-- ---------------------------------------------------------------------------
local function shopExists(name)
    local j = type(name) == 'string' and QBCore.Shared.Jobs[name]
    return j and IsMechanicJob({ name = name, type = j.type }) or false
end

local function canManage(src, P, shop)
    if MX.isAdmin(src) then return true end
    return MX.isBoss(P) and MX.shopOf(P) == shop
end

MX.A.stations = function(src, p, P)
    local shop = MX.shopOf(P)
    if MX.isAdmin(src) then
        local shops = {}
        for name, j in pairs(QBCore.Shared.Jobs) do
            if shopExists(name) then shops[#shops + 1] = { name = name, label = j.label or name } end
        end
        table.sort(shops, function(a, b) return a.name < b.name end)
        return { ok = true, stations = listFor(nil), shops = shops, admin = true }
    end
    if shop and MX.isBoss(P) then return { ok = true, stations = listFor(shop), shops = { { name = shop, label = P.PlayerData.job.label } }, admin = false } end
    return MX.fail('forbidden')
end

MX.W.station_add = function(src, p, P)
    local shop = MX.isAdmin(src) and p.shop or MX.shopOf(P)
    if type(shop) ~= 'string' or not shopExists(shop) then return MX.fail('unknown_shop') end
    if not canManage(src, P, shop) then return MX.fail('forbidden') end
    local def = Config.StationTypes[p.type]
    if not def then return MX.fail('bad_type') end
    local count = 0
    for _, s in pairs(stations) do if s.shop == shop then count = count + 1 end end
    if count >= 24 then return MX.fail('too_many') end
    local radius = tonumber(p.radius) or def.radius
    if not MX.isFinite(radius) then return MX.fail('bad_radius') end
    radius = MX.clamp(radius, 0.8, 9.0)
    local ped = GetPlayerPed(src)
    if ped == 0 then return MX.fail('failed') end
    local pos, heading = GetEntityCoords(ped), GetEntityHeading(ped)
    local label = MX.clean(p.label, 60)
    if not label or #label < 1 then label = def.label end
    local id = MySQL.insert.await('INSERT INTO vbrp_mech_stations (shop, type, label, x, y, z, h, radius, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { shop, p.type, label, pos.x, pos.y, pos.z - 0.9, heading, radius, P.PlayerData.citizenid })
    if not id then return MX.fail('failed') end
    stations[id] = { id = id, shop = shop, type = p.type, label = label, x = pos.x, y = pos.y, z = pos.z - 0.9, h = heading, radius = radius }
    MX.audit(src, 'station_add', shop, id, { type = p.type, label = label, radius = radius })
    MX.pushStations()
    return { ok = true, id = id }
end

MX.W.station_del = function(src, p, P)
    local s = stations[tonumber(p.id)]
    if not s then return MX.fail('unknown_station') end
    if not canManage(src, P, s.shop) then return MX.fail('forbidden') end
    MySQL.update.await('DELETE FROM vbrp_mech_stations WHERE id = ?', { s.id })
    stations[s.id] = nil
    MX.audit(src, 'station_del', s.shop, s.id, { type = s.type, label = s.label })
    MX.pushStations()
    return { ok = true }
end

MX.W.station_goto = function(src, p, P)
    local s = stations[tonumber(p.id)]
    if not s then return MX.fail('unknown_station') end
    if not MX.isAdmin(src) then return MX.fail('forbidden') end
    local ped = GetPlayerPed(src)
    if ped == 0 then return MX.fail('failed') end
    SetEntityCoords(ped, s.x, s.y, s.z + 1.0, false, false, false, false)
    MX.audit(src, 'station_goto', s.shop, s.id, nil)
    return { ok = true }
end

MX.W.reset_vehicle = function(src, p, P)
    if not MX.isAdmin(src) then return MX.fail('forbidden') end
    local plate = MX.plate(p.plate)
    if not plate then return MX.fail('bad_plate') end
    local value = p.value == nil and 100 or tonumber(p.value)
    if not value or not MX.isFinite(value) or value < 0 or value > 100 then return MX.fail('bad_value') end
    local row = MX.getVehicle(plate)
    for _, s in ipairs(Config.Systems) do row[s.key] = value end
    row.scrapped = 0
    MX.saveVehicle(plate, true)
    MX.audit(src, 'vehicle_reset', nil, plate, { value = value })
    return { ok = true }
end

MX.A.audit = function(src, p, P)
    local shop = MX.shopOf(P)
    local offset = math.max(0, math.floor(tonumber(p.offset) or 0))
    local rows
    if MX.isAdmin(src) then
        rows = MySQL.query.await('SELECT actor, shop, action, target, detail, UNIX_TIMESTAMP(created_at) * 1000 AS t FROM vbrp_mech_audit ORDER BY id DESC LIMIT 40 OFFSET ?', { offset })
    elseif shop and MX.isBoss(P) then
        rows = MySQL.query.await('SELECT actor, shop, action, target, detail, UNIX_TIMESTAMP(created_at) * 1000 AS t FROM vbrp_mech_audit WHERE shop = ? ORDER BY id DESC LIMIT 40 OFFSET ?', { shop, offset })
    else
        return MX.fail('forbidden')
    end
    return { ok = true, rows = rows or {}, offset = offset, limit = 40 }
end
