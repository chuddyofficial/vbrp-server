-- Gang fleet: player_vehicles rows with garage = gang_<name>. Follows the qb-policegarage pattern: conditional UPDATEs
-- flip state (1 stored / 0 out) so two members can never take the same plate, the server spawns the entity at a
-- configured bay and tracks it, and storing is validated against that tracking, not against what the client claims.
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

local OutsideVehicles = {}  -- [plateKey] = { plate, gang, model, entity, spawnedAt, holder, holderName, offlineSince }
local bayHold = {}          -- [gang:index] = GetGameTimer() until which the bay is reserved
local lastTake = {}         -- [citizenid] = os.time()
local inflight = {}         -- [source] = true while a take-out runs
local missed = {}           -- [plateKey] = consecutive reconcile passes with the vehicle neither tracked nor in the world

local function garageKey(gang) return 'gang_' .. gang end
local function ownerId(gang) return (Config.Vehicles.ownerPrefix .. gang:upper()):sub(1, 11) end
local function plateKey(plate) return (tostring(plate):gsub('%s+', ''):upper()) end

local function validPlate(plate)
    return type(plate) == 'string' and #plate >= 1 and #plate <= 8 and plate:match('^[%w%- ]+$') ~= nil
end

local function clamp(v, lo, hi, default)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return default end
    return math.max(lo, math.min(hi, v))
end

------------------------------------------------------------
-- Catalog and garage config
------------------------------------------------------------

local categoryKeys = {}
for _, c in ipairs(Config.Vehicles.categories) do categoryKeys[c.key] = true end

local catalogs = {}

local function catalogFor(gang)
    if catalogs[gang] then return catalogs[gang] end
    local cfg = Config.Gangs[gang]
    local source = cfg and cfg.vehicles or Config.Vehicles.default
    local list, by = {}, {}
    for i, v in ipairs(source) do
        local model = type(v.model) == 'string' and v.model:lower() or nil
        local shared = model and QBCore.Shared.Vehicles[model]
        local problem
        if not model or model == '' or #model > 32 then problem = 'missing model'
        elseif not shared then problem = 'model is not in qb-core shared vehicles'
        elseif by[model] then problem = 'duplicate model'
        elseif not categoryKeys[v.category] then problem = 'unknown category'
        elseif type(v.minGrade) ~= 'number' then problem = 'minGrade must be a number' end

        if problem then
            print(('^3[vbrp-gangmenu] vehicle #%d of %s (%s) ignored: %s^0'):format(i, gang, tostring(v.model), problem))
        else
            local liveries = {}
            if type(v.liveries) == 'table' then
                for _, l in ipairs(v.liveries) do
                    local n = VG.ToInt(l)
                    if n and n >= 0 and n <= 255 then liveries[#liveries + 1] = n end
                end
            end
            local entry = {
                model = model, label = v.label or shared.name or model, category = v.category, minGrade = v.minGrade,
                minLevel = tonumber(v.minLevel) or 1, fleetSize = tonumber(v.fleetSize) or Config.Vehicles.defaultFleetSize,
                price = math.max(0, math.floor(tonumber(v.price) or ((tonumber(shared.price) or 0) * (Config.Vehicles.priceFactor or 0)))),
                liveries = liveries, vtype = shared.type or 'automobile',
            }
            by[model] = entry
            list[#list + 1] = entry
        end
    end
    catalogs[gang] = { list = list, by = by }
    return catalogs[gang]
end

local function garageFor(gang)
    local cfg = Config.Gangs[gang]
    local g = cfg and cfg.garage
    if not g or not g.menu or not g.spawns or #g.spawns == 0 then return nil end
    return { menu = vector3(g.menu.x, g.menu.y, g.menu.z), spawns = g.spawns }
end

local function nearGarage(src, garage)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    return #(GetEntityCoords(ped) - garage.menu) <= Config.Vehicles.maxDistance
end

local function checkAccess(ctx, veh, stats)
    if ctx.level < veh.minGrade then return false, 'rank_required' end
    if (stats and stats.level or 1) < veh.minLevel then return false, 'level_required' end
    return true
end

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function entityAlive(rec)
    return rec ~= nil and rec.entity ~= nil and rec.entity ~= 0 and DoesEntityExist(rec.entity)
end

local function isOccupied(entity)
    for seat = -1, 8 do
        local ok, ped = pcall(GetPedInVehicleSeat, entity, seat)
        if not ok then return true end
        if ped and ped ~= 0 then return true end
    end
    return false
end

local function returnToFleet(plate, gang)
    MySQL.update.await('UPDATE player_vehicles SET state = 1 WHERE plate = ? AND garage = ? AND state = 0', { plate, garageKey(gang) })
end

local function generatePlate(gang)
    local letters = gang:upper():gsub('[^A-Z]', '')
    local prefix = (letters .. 'GNG'):sub(1, 3)
    local plate
    repeat
        plate = prefix .. tostring(math.random(10000, 99999))
        local exists = MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ?', { plate })
    until not exists
    return plate
end

local function reserveBay(gang, garage)
    local now = GetGameTimer()
    local positions = {}
    for _, veh in ipairs(GetAllVehicles()) do positions[#positions + 1] = GetEntityCoords(veh) end

    for index, point in ipairs(garage.spawns) do
        local key = gang .. ':' .. index
        if not bayHold[key] or bayHold[key] <= now then
            local center = vector3(point.x, point.y, point.z)
            local occupied = false
            for _, p in ipairs(positions) do
                if #(p - center) < Config.Vehicles.bayClearance then occupied = true break end
            end
            if not occupied then
                bayHold[key] = now + Config.Vehicles.bayHoldMs
                return index
            end
        end
    end
    return nil
end

local function activeUnitOf(cid)
    for key, rec in pairs(OutsideVehicles) do
        if rec.holder == cid then
            if entityAlive(rec) or (os.time() - rec.spawnedAt) < Config.Vehicles.outsideGraceSeconds then return key, rec end
            returnToFleet(rec.plate, rec.gang)
            OutsideVehicles[key] = nil
        end
    end
    return nil
end

local function decodeMods(raw)
    if type(raw) ~= 'string' or raw == '' or raw == '{}' then return {} end
    local ok, t = pcall(json.decode, raw)
    if ok and type(t) == 'table' then return t end
    return {}
end

------------------------------------------------------------
-- List
------------------------------------------------------------

VG.Register('vehicles.list', {}, function(ctx)
    local garage = garageFor(ctx.gang)
    local catalog = catalogFor(ctx.gang)
    local stats = VG.GetStats(ctx.gang)
    local cats = {}
    for _, c in ipairs(Config.Vehicles.categories) do cats[#cats + 1] = { key = c.key, label = c.label } end

    local result = {
        configured = garage ~= nil, categories = cats, canManage = ctx.perms.manage_vehicles == true,
        isBoss = ctx.isboss, near = garage ~= nil and nearGarage(ctx.src, garage) or false,
        gangLevel = stats and stats.level or 1, catalog = {}, stored = {}, out = {},
    }
    if not garage then return VG.Ok(result) end

    local counts = {}
    local rows = MySQL.query.await('SELECT plate, vehicle, fuel, engine, body, state FROM player_vehicles WHERE garage = ? ORDER BY vehicle, plate LIMIT 200', { garageKey(ctx.gang) }) or {}
    for _, row in ipairs(rows) do
        local model = tostring(row.vehicle):lower()
        local c = counts[model] or { stored = 0, out = 0, total = 0 }
        counts[model] = c
        c.total = c.total + 1
        local veh = catalog.by[model]
        local entry = {
            plate = row.plate, model = model, label = veh and veh.label or model, fuel = clamp(row.fuel, 0, 100, 100),
            condition = math.floor(clamp(((tonumber(row.engine) or 1000) + (tonumber(row.body) or 1000)) / 20, 0, 100, 100) + 0.5),
        }
        if tonumber(row.state) == 1 then
            c.stored = c.stored + 1
            if veh then
                local ok, why = checkAccess(ctx, veh, stats)
                entry.allowed = ok
                entry.reason = why
                result.stored[#result.stored + 1] = entry
            end
        elseif tonumber(row.state) == 0 then
            c.out = c.out + 1
            local rec = OutsideVehicles[plateKey(row.plate)]
            entry.holder = rec and rec.holderName or nil
            entry.mine = rec ~= nil and rec.holder == ctx.cid
            if ctx.perms.manage_vehicles or entry.mine then result.out[#result.out + 1] = entry end
        end
    end

    for _, veh in ipairs(catalog.list) do
        local c = counts[veh.model] or { stored = 0, out = 0, total = 0 }
        local ok, why = checkAccess(ctx, veh, stats)
        local rankName
        local info = VG.RankInfo(ctx.gang, veh.minGrade)
        if info then rankName = info.name else rankName = 'Grade ' .. veh.minGrade end
        result.catalog[#result.catalog + 1] = {
            model = veh.model, label = veh.label, category = veh.category, minGrade = veh.minGrade, rankLabel = rankName,
            minLevel = veh.minLevel, allowed = ok, reason = why, stored = c.stored, out = c.out, total = c.total,
            fleetSize = veh.fleetSize, price = veh.price, liveries = veh.liveries,
            canAdd = ok and c.total < veh.fleetSize,
        }
    end
    return VG.Ok(result)
end)

------------------------------------------------------------
-- Fleet management
------------------------------------------------------------

VG.Register('vehicles.issue', { mutating = true }, function(ctx, data)
    if not ctx.perms.manage_vehicles then return VG.Fail('no_permission') end
    if type(data) ~= 'table' or type(data.model) ~= 'string' then return VG.Fail('invalid_request') end
    local garage = garageFor(ctx.gang)
    if not garage then return VG.Fail('no_garage') end
    if not nearGarage(ctx.src, garage) then return VG.Fail('too_far') end

    local catalog = catalogFor(ctx.gang)
    local veh = catalog.by[data.model:lower()]
    if not veh then return VG.Fail('invalid_vehicle') end
    local stats = VG.GetStats(ctx.gang)
    local ok, why = checkAccess(ctx, veh, stats)
    if not ok then return VG.Fail(why) end

    local livery
    if data.livery ~= nil then
        livery = VG.ToInt(data.livery)
        local valid = false
        for _, l in ipairs(veh.liveries) do
            if l == livery then valid = true end
        end
        if not valid then return VG.Fail('invalid_livery') end
    end

    if veh.price > 0 and not ctx.isboss then return VG.Fail('boss_only_purchase') end

    return VG.Lock('fleet:' .. ctx.gang, function()
        local total = MySQL.scalar.await('SELECT COUNT(*) FROM player_vehicles WHERE garage = ? AND vehicle = ?', { garageKey(ctx.gang), veh.model }) or 0
        if total >= veh.fleetSize then return VG.Fail('fleet_full') end

        local charged = false
        if veh.price > 0 then
            if GetResourceState('qb-management') ~= 'started' then return VG.Fail('bank_unavailable') end
            local called, paid = pcall(function()
                return exports['qb-management']:ApplyLedgerTransaction('gang', ctx.gang, Config.Funds.ledger, -veh.price, 'purchase', ('Vehicle: %s'):format(veh.label):sub(1, 150), ctx.cid)
            end)
            if not called or not paid then return VG.Fail('insufficient_funds') end
            charged = true
        end

        local plate = generatePlate(ctx.gang)
        local mods = {}
        if livery then mods.vbrpLivery = livery end
        local id = MySQL.insert.await(
            'INSERT INTO player_vehicles (citizenid, vehicle, hash, mods, plate, garage, fuel, engine, body, state) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { ownerId(ctx.gang), veh.model, GetHashKey(veh.model), next(mods) and json.encode(mods) or '{}', plate, garageKey(ctx.gang), 100, 1000, 1000, 1 })
        if not id then
            if charged then
                pcall(function() exports['qb-management']:ApplyLedgerTransaction('gang', ctx.gang, Config.Funds.ledger, veh.price, 'refund', 'Vehicle purchase reversed', ctx.cid) end)
            end
            return VG.Fail('failed')
        end
        VG.Log(ctx.gang, ctx.cid, 'vehicle_added', { model = veh.model, plate = plate, price = veh.price })
        return VG.Ok({ plate = plate })
    end)
end)

VG.Register('vehicles.remove', { mutating = true }, function(ctx, data)
    if not ctx.perms.manage_vehicles then return VG.Fail('no_permission') end
    if type(data) ~= 'table' or not validPlate(data.plate) then return VG.Fail('invalid_request') end
    return VG.Lock('fleet:' .. ctx.gang, function()
        -- only a stored unit can be struck off, and only from this gang's garage
        local removed = MySQL.update.await('DELETE FROM player_vehicles WHERE plate = ? AND garage = ? AND state = 1', { data.plate, garageKey(ctx.gang) })
        if not removed or removed < 1 then return VG.Fail('not_available') end
        VG.Log(ctx.gang, ctx.cid, 'vehicle_removed', { plate = data.plate })
        return VG.Ok({})
    end)
end)

VG.Register('vehicles.recall', { mutating = true }, function(ctx, data)
    if type(data) ~= 'table' or not validPlate(data.plate) then return VG.Fail('invalid_request') end
    local key = plateKey(data.plate)
    local rec = OutsideVehicles[key]
    local row = MySQL.single.await('SELECT plate FROM player_vehicles WHERE plate = ? AND garage = ? AND state = 0', { data.plate, garageKey(ctx.gang) })
    if not row then return VG.Fail('not_available') end
    if not (ctx.perms.manage_vehicles or (rec and rec.holder == ctx.cid)) then return VG.Fail('no_permission') end

    if rec and rec.gang ~= ctx.gang then return VG.Fail('not_available') end
    if entityAlive(rec) then
        if isOccupied(rec.entity) then return VG.Fail('vehicle_occupied') end
        DeleteEntity(rec.entity)
    end
    returnToFleet(row.plate, ctx.gang)
    OutsideVehicles[key] = nil
    missed[key] = nil
    VG.Log(ctx.gang, ctx.cid, 'vehicle_recalled', { plate = row.plate })
    return VG.Ok({})
end)

------------------------------------------------------------
-- Take out (claims the unit with a conditional UPDATE, then spawns it server side)
------------------------------------------------------------

VG.Register('vehicles.takeOut', { mutating = true }, function(ctx, data)
    if type(data) ~= 'table' or not validPlate(data.plate) then return VG.Fail('invalid_request') end
    local garage = garageFor(ctx.gang)
    if not garage then return VG.Fail('no_garage') end
    if not nearGarage(ctx.src, garage) then return VG.Fail('too_far') end
    if inflight[ctx.src] then return VG.Fail('slow_down') end

    local wait = (lastTake[ctx.cid] or 0) + Config.Vehicles.takeOutCooldownSeconds - os.time()
    if wait > 0 then return VG.Fail('cooldown', { seconds = wait }) end
    if activeUnitOf(ctx.cid) then return VG.Fail('already_out') end

    inflight[ctx.src] = true
    local ok, result = pcall(function()
        local row = MySQL.single.await('SELECT plate, vehicle, mods, fuel, engine, body FROM player_vehicles WHERE plate = ? AND garage = ? AND state = 1', { data.plate, garageKey(ctx.gang) })
        if not row then return VG.Fail('not_available') end

        local veh = catalogFor(ctx.gang).by[tostring(row.vehicle):lower()]
        if not veh then return VG.Fail('not_available') end
        local allowed, why = checkAccess(ctx, veh, VG.GetStats(ctx.gang))
        if not allowed then return VG.Fail(why) end

        local bay = reserveBay(ctx.gang, garage)
        if not bay then return VG.Fail('no_free_bay') end

        local claimed = MySQL.update.await('UPDATE player_vehicles SET state = 0 WHERE plate = ? AND garage = ? AND state = 1', { row.plate, garageKey(ctx.gang) })
        if not claimed or claimed < 1 then
            bayHold[ctx.gang .. ':' .. bay] = nil
            return VG.Fail('not_available')
        end

        local point = garage.spawns[bay]
        local entity = CreateVehicleServerSetter(GetHashKey(veh.model), veh.vtype, point.x, point.y, point.z, point.w or 0.0)
        local tries = 0
        while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 50 do
            Wait(10)
            tries = tries + 1
        end
        if not entity or entity == 0 or not DoesEntityExist(entity) then
            bayHold[ctx.gang .. ':' .. bay] = nil
            returnToFleet(row.plate, ctx.gang)
            return VG.Fail('spawn_failed')
        end

        SetVehicleNumberPlateText(entity, row.plate)
        local mods = decodeMods(row.mods)
        OutsideVehicles[plateKey(row.plate)] = {
            plate = row.plate, gang = ctx.gang, model = veh.model, entity = entity, spawnedAt = os.time(),
            holder = ctx.cid, holderName = ctx.name,
        }
        lastTake[ctx.cid] = os.time()
        VG.Log(ctx.gang, ctx.cid, 'vehicle_taken', { model = veh.model, plate = row.plate })

        return VG.Ok({
            netId = NetworkGetNetworkIdFromEntity(entity), plate = row.plate, model = veh.model,
            props = mods, livery = tonumber(mods.vbrpLivery), fuel = clamp(row.fuel, 0, 100, 100),
            engine = clamp(row.engine, 0, 1000, 1000), body = clamp(row.body, 0, 1000, 1000),
            heading = point.w or 0.0,
        })
    end)
    inflight[ctx.src] = nil

    if not ok then
        print(('^1[vbrp-gangmenu] take-out failed: %s^0'):format(tostring(result)))
        return VG.Fail('spawn_failed')
    end
    return result
end)

------------------------------------------------------------
-- Store
------------------------------------------------------------

VG.Register('vehicles.store', { mutating = true }, function(ctx, data)
    if type(data) ~= 'table' or not validPlate(data.plate) then return VG.Fail('invalid_request') end
    local garage = garageFor(ctx.gang)
    if not garage then return VG.Fail('no_garage') end
    if not nearGarage(ctx.src, garage) then return VG.Fail('too_far') end

    local key = plateKey(data.plate)
    local rec = OutsideVehicles[key]
    if not rec or rec.gang ~= ctx.gang then return VG.Fail('not_available') end
    if rec.holder ~= ctx.cid and not ctx.perms.manage_vehicles then return VG.Fail('no_permission') end
    if entityAlive(rec) and #(GetEntityCoords(rec.entity) - garage.menu) > Config.Vehicles.maxDistance then return VG.Fail('vehicle_too_far') end

    local fuel = math.floor(clamp(data.fuel, 0, 100, 100))
    local engine = clamp(data.engine, 0, 1000, 1000)
    local body = clamp(data.body, 0, 1000, 1000)
    local props = type(data.props) == 'table' and data.props or {}
    props.plate = rec.plate

    local row = MySQL.single.await('SELECT mods FROM player_vehicles WHERE plate = ? AND garage = ? AND state = 0', { rec.plate, garageKey(ctx.gang) })
    if not row then return VG.Fail('not_available') end
    local previous = decodeMods(row.mods)
    props.vbrpLivery = previous.vbrpLivery   -- the registered livery cannot be overwritten from the client

    local encoded = json.encode(props)
    if not encoded or #encoded > Config.Vehicles.maxPropsBytes then return VG.Fail('invalid_request') end

    local stored = MySQL.update.await('UPDATE player_vehicles SET state = 1, fuel = ?, engine = ?, body = ?, mods = ? WHERE plate = ? AND garage = ? AND state = 0',
        { fuel, engine, body, encoded, rec.plate, garageKey(ctx.gang) })
    if not stored or stored < 1 then return VG.Fail('not_available') end

    if entityAlive(rec) then DeleteEntity(rec.entity) end
    OutsideVehicles[key] = nil
    missed[key] = nil
    VG.Log(ctx.gang, ctx.cid, 'vehicle_stored', { plate = rec.plate })
    return VG.Ok({})
end)

------------------------------------------------------------
-- Reconcile: units that were destroyed, abandoned or lost with a disconnect go back into the fleet
------------------------------------------------------------

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    MySQL.update('UPDATE player_vehicles SET state = 1 WHERE garage LIKE ? AND state = 0', { 'gang\\_%' })
end)

local function reconcile()
    local out = MySQL.query.await('SELECT plate, garage FROM player_vehicles WHERE garage LIKE ? AND state = 0', { 'gang\\_%' }) or {}
    local outKeys = {}
    for _, row in ipairs(out) do outKeys[plateKey(row.plate)] = row end

    for key, rec in pairs(OutsideVehicles) do
        if not outKeys[key] and (os.time() - rec.spawnedAt) >= Config.Vehicles.outsideGraceSeconds then OutsideVehicles[key] = nil end
    end
    if #out == 0 then missed = {} return end

    local world = {}
    for _, veh in ipairs(GetAllVehicles()) do world[plateKey(GetVehicleNumberPlateText(veh))] = true end

    local now = os.time()
    for key, row in pairs(outKeys) do
        local rec = OutsideVehicles[key]
        local gang = tostring(row.garage):sub(6)
        if rec and (now - rec.spawnedAt) < Config.Vehicles.outsideGraceSeconds then
            missed[key] = nil
        elseif world[key] then
            missed[key] = nil
            if rec and entityAlive(rec) then
                if QBCore.Functions.GetPlayerByCitizenId(rec.holder) then
                    rec.offlineSince = nil
                else
                    rec.offlineSince = rec.offlineSince or now
                    if (now - rec.offlineSince) >= Config.Vehicles.abandonedAfterSeconds and not isOccupied(rec.entity) then
                        DeleteEntity(rec.entity)
                        returnToFleet(row.plate, gang)
                        OutsideVehicles[key] = nil
                    end
                end
            end
        else
            missed[key] = (missed[key] or 0) + 1
            if missed[key] >= 2 then
                returnToFleet(row.plate, gang)
                OutsideVehicles[key] = nil
                missed[key] = nil
            end
        end
    end
    for key in pairs(missed) do
        if not outKeys[key] then missed[key] = nil end
    end
end

CreateThread(function()
    while true do
        Wait(Config.Vehicles.reconcileIntervalSeconds * 1000)
        if VG.Ready then
            local ok, err = pcall(reconcile)
            if not ok then print(('^1[vbrp-gangmenu] reconcile failed: %s^0'):format(tostring(err))) end
        end
    end
end)

AddEventHandler('playerDropped', function()
    inflight[source] = nil
end)
