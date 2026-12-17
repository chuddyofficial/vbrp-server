-- Vehicle condition per plate: stored, worn by driving (reports from the driver, formulas here), repaired by orders.
local QBCore = MX.QB

local cache = {}          -- plate -> row
local dirty = {}          -- plate -> true, flushed every few seconds

local SYS = {}
for _, s in ipairs(Config.Systems) do SYS[s.key] = s end
MX.SYS = SYS

local function defaultRow(plate)
    local r = { plate = plate, mileage = 0.0, km_safe = 0.0, tune = '{}', handling = '{}', swap = 'stock', scrapped = 0 }
    for _, s in ipairs(Config.Systems) do r[s.key] = 100.0 end
    return r
end

function MX.getVehicle(plate)
    local row = cache[plate]
    if row then return row end
    MX.WaitReady()
    row = MySQL.single.await('SELECT *, UNIX_TIMESTAMP(last_service) * 1000 AS svc FROM vbrp_mech_vehicles WHERE plate = ?', { plate })
    if not row then
        row = defaultRow(plate)
        local cols, qs, vals = { 'plate' }, { '?' }, { plate }
        for _, s in ipairs(Config.Systems) do cols[#cols + 1] = ('`%s`'):format(s.key); qs[#qs + 1] = '?'; vals[#vals + 1] = 100.0 end
        MySQL.insert.await(('INSERT IGNORE INTO vbrp_mech_vehicles (%s) VALUES (%s)'):format(table.concat(cols, ','), table.concat(qs, ',')), vals)
    end
    row.tune = row.tune or '{}'
    row.handling = row.handling or '{}'
    row.swap = row.swap or 'stock'
    cache[plate] = row
    return row
end

local function flush(plate)
    local row = cache[plate]
    if not row then return end
    local sets, vals = {}, {}
    for _, s in ipairs(Config.Systems) do sets[#sets + 1] = ('`%s` = ?'):format(s.key); vals[#vals + 1] = row[s.key] end
    sets[#sets + 1] = 'mileage = ?, km_safe = ?, tune = ?, handling = ?, swap = ?, scrapped = ?'
    vals[#vals + 1] = row.mileage; vals[#vals + 1] = row.km_safe; vals[#vals + 1] = row.tune; vals[#vals + 1] = row.handling
    vals[#vals + 1] = row.swap; vals[#vals + 1] = row.scrapped or 0
    vals[#vals + 1] = plate
    MySQL.update(('UPDATE vbrp_mech_vehicles SET %s WHERE plate = ?'):format(table.concat(sets, ', ')), vals)
end

function MX.saveVehicle(plate, now)
    if now then flush(plate) dirty[plate] = nil else dirty[plate] = true end
end

CreateThread(function()
    while true do
        Wait(15000)
        for plate in pairs(dirty) do
            dirty[plate] = nil
            flush(plate)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for plate in pairs(dirty) do flush(plate) end
end)

--- average condition and a few verdicts
function MX.summary(row)
    local total, n, lowest = 0, 0, 100
    for _, s in ipairs(Config.Systems) do
        total = total + (row[s.key] or 100)
        n = n + 1
        if (row[s.key] or 100) < lowest then lowest = row[s.key] or 100 end
    end
    local avg = total / n
    return {
        average = avg,
        roadworthy = avg >= Config.RoadworthyMin and lowest >= 20,
        beyondRepair = avg <= Config.BeyondRepair or (row.scrapped or 0) == 1,
    }
end

function MX.conditionOf(row)
    local c = {}
    for _, s in ipairs(Config.Systems) do c[s.key] = MX.round((row[s.key] or 100) * 10) / 10 end
    return c
end

local function decode(s)
    local ok, t = pcall(json.decode, s or '{}')
    return ok and type(t) == 'table' and t or {}
end
MX.decode = decode

-- ---------------------------------------------------------------------------
--  who owns it
-- ---------------------------------------------------------------------------
function MX.ownerOf(plate)
    local cid = MySQL.scalar.await("SELECT citizenid FROM player_vehicles WHERE REPLACE(UPPER(plate), ' ', '') = ? LIMIT 1", { plate })
    if not cid then return nil end
    local ci = MySQL.scalar.await('SELECT charinfo FROM players WHERE citizenid = ? COLLATE utf8mb4_unicode_ci LIMIT 1', { cid })
    local name = cid
    if ci then
        local info = decode(ci)
        if info.firstname then name = info.firstname .. ' ' .. (info.lastname or '') end
    end
    return { cid = cid, name = name }
end

-- ---------------------------------------------------------------------------
--  the driver's own client: effects + wear reports
-- ---------------------------------------------------------------------------
local function drivesPlate(src, plate)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return false end
    return MX.plate(GetVehicleNumberPlateText(veh) or '') == plate
end

QBCore.Functions.CreateCallback('vbrp-mechanic:cb:condition', function(src, cb, rawPlate)
    local plate = MX.plate(rawPlate)
    if not plate or not drivesPlate(src, plate) then return cb(nil) end
    local row = MX.getVehicle(plate)
    cb({ condition = MX.conditionOf(row), tune = decode(row.tune), handling = decode(row.handling), swap = row.swap, effects = Config.Effects,
         scrapped = (row.scrapped or 0) == 1 })
end)

local lastReport = {}
RegisterNetEvent('vbrp-mechanic:server:report', function(rawPlate, data)
    local src = source
    local plate = MX.plate(rawPlate)
    if not plate or type(data) ~= 'table' or not drivesPlate(src, plate) then return end
    local now = GetGameTimer()
    if lastReport[src] and now - lastReport[src] < (Config.Wear.reportEverySeconds * 1000) * 0.6 then return end
    lastReport[src] = now

    local W = Config.Wear
    local km = tonumber(data.km) or 0
    local avg = tonumber(data.avg) or 0
    local brakes = math.floor(tonumber(data.hardBrakes) or 0)
    local engLost = tonumber(data.engineLost) or 0
    local bodyLost = tonumber(data.bodyLost) or 0
    if not (MX.isFinite(km) and MX.isFinite(avg) and MX.isFinite(engLost) and MX.isFinite(bodyLost)) then return end
    km = MX.clamp(km, 0, W.maxKmPerReport)
    avg = MX.clamp(avg, 0, 500)
    brakes = MX.clamp(brakes, 0, W.maxHardBrakes)
    engLost = MX.clamp(engLost, 0, 1000) / 10      -- percent of the native engine health
    bodyLost = MX.clamp(bodyLost, 0, 1000) / 10

    local row = MX.getVehicle(plate)
    if (row.scrapped or 0) == 1 then return end

    if km > 0 then
        row.mileage = row.mileage + km
        if (row.km_safe or 0) > 0 then
            row.km_safe = math.max(0, row.km_safe - km)
        else
            local mult = 1.0
            for _, step in ipairs(W.speedFactor) do
                if avg <= step[1] then mult = step[2] break end
            end
            local base = km * W.perKm * mult
            for _, s in ipairs(Config.Systems) do
                if s.wear > 0 then row[s.key] = MX.clamp((row[s.key] or 100) - base * s.wear, 0, 100) end
            end
        end
    end
    if brakes > 0 then
        row.brakes = MX.clamp(row.brakes - brakes * W.hardBrakePenalty, 0, 100)
        row.tires = MX.clamp(row.tires - brakes * W.hardBrakePenalty * 0.6, 0, 100)
    end
    if engLost > 0 then row.engine = MX.clamp(row.engine - engLost * W.crashEngine, 0, 100) end
    if bodyLost > 0 then
        row.body = MX.clamp(row.body - bodyLost * W.crashBody, 0, 100)
        row.suspension = MX.clamp(row.suspension - bodyLost * W.crashSuspension, 0, 100)
        row.radiator = MX.clamp(row.radiator - bodyLost * W.crashRadiator, 0, 100)
        row.electrical = MX.clamp(row.electrical - bodyLost * W.crashElectrical, 0, 100)
    end
    MX.saveVehicle(plate)
    TriggerClientEvent('vbrp-mechanic:client:condition', src, plate, MX.conditionOf(row))
end)

AddEventHandler('playerDropped', function() lastReport[source] = nil end)

-- ---------------------------------------------------------------------------
--  tablet: the vehicle in the bay
-- ---------------------------------------------------------------------------
function MX.vehicleView(plate)
    local row = MX.getVehicle(plate)
    local s = MX.summary(row)
    return {
        plate = plate, condition = MX.conditionOf(row), average = MX.round(s.average * 10) / 10, roadworthy = s.roadworthy, beyondRepair = s.beyondRepair,
        mileage = MX.round((row.mileage or 0) * 10) / 10, tune = decode(row.tune), handling = decode(row.handling), swap = row.swap,
        lastService = tonumber(row.svc), kmSafe = MX.round((row.km_safe or 0) * 10) / 10,
    }
end

MX.A.vehicle = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    local plate = MX.plate(p.plate)
    if not plate then return MX.fail('bad_plate') end
    if not MX.vehicleNear(src, p.netId, plate, 14.0) then return MX.fail('vehicle_not_here') end
    local view = MX.vehicleView(plate)
    view.owner = MX.ownerOf(plate)
    view.label = MX.clean(p.label, 40)
    return { ok = true, vehicle = view }
end

-- ---------------------------------------------------------------------------
--  exports for other resources (impound, towing, dealership ...)
-- ---------------------------------------------------------------------------
exports('GetCondition', function(plate)
    plate = MX.plate(plate)
    if not plate then return nil end
    return MX.conditionOf(MX.getVehicle(plate))
end)

--- SetCondition(plate, 'engine' | 'all', value 0..100)
exports('SetCondition', function(plate, system, value)
    plate = MX.plate(plate)
    value = tonumber(value)
    if not plate or not value or not MX.isFinite(value) then return false end
    value = MX.clamp(value, 0, 100)
    local row = MX.getVehicle(plate)
    if system == 'all' then
        for _, s in ipairs(Config.Systems) do row[s.key] = value end
    elseif SYS[system] then
        row[system] = value
    else
        return false
    end
    MX.saveVehicle(plate, true)
    return true
end)

--- marks a service: the vehicle does not wear for the first km afterwards
function MX.markServiced(plate)
    local row = MX.getVehicle(plate)
    row.km_safe = Config.Wear.safeKm
    row.svc = os.time() * 1000
    MySQL.update('UPDATE vbrp_mech_vehicles SET last_service = NOW() WHERE plate = ?', { plate })
    MX.saveVehicle(plate)
end
