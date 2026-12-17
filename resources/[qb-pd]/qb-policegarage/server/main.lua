local QBCore = exports['qb-core']:GetCoreObject()

-- Everything about who may take what, from where, and how often lives here. The client only mirrors it for the UI:
-- every callback and event below repeats the checks.

-- [plateKey] = { plate, model, entity, spawnedAt, holder = citizenid, source, offlineSince }, written only when this
-- resource spawns a fleet vehicle. plateKey is the plate with whitespace removed and upper-cased.
local OutsideVehicles = {}
-- [source] = { plate, index, expires }: a unit this officer just claimed and may spawn exactly once, in the bay `index`
local claims = {}
-- [bay index] = { src, expires }: spawn points handed out, so two officers are never given the same bay
local bayReservations = {}
local lastTakeOut = {}  -- [source] = os.time() of the last successful take-out
local limits = {}       -- [source][kind] = GetGameTimer() of the last request of that kind
local inflight = {}     -- [source] = true while a take-out is being processed
local issuing = {}      -- [lower case model] = true while a new fleet unit of that model is being registered
local missed = {}       -- [plateKey] = consecutive reconcile passes in which the unit was neither tracked nor in the world

------------------------------------------------------------
-- Config index and validation
------------------------------------------------------------

local CategoryByKey = {}
for _, category in ipairs(Config.Categories) do
    CategoryByKey[category.key] = category
end

local VehicleByModel = {}  -- [lower case model] = Config.Vehicles entry
local Fleet = {}           -- the valid entries, in config order
for index, veh in ipairs(Config.Vehicles) do
    local problem
    if type(veh.model) ~= 'string' or veh.model == '' then
        problem = 'missing model'
    elseif VehicleByModel[veh.model:lower()] then
        problem = 'duplicate model'
    elseif not CategoryByKey[veh.category] then
        problem = 'unknown category "' .. tostring(veh.category) .. '"'
    elseif type(veh.minGrade) ~= 'number' then
        problem = 'minGrade must be a number'
    end

    if problem then
        print(('^3[qb-policegarage] Config.Vehicles[%d] (%s) ignored: %s^0'):format(index, tostring(veh.model), problem))
    else
        VehicleByModel[veh.model:lower()] = veh
        Fleet[#Fleet + 1] = veh
    end
end

local MenuVec = vector3(Config.MenuLocation.x, Config.MenuLocation.y, Config.MenuLocation.z)
local StoreVec = vector3(Config.StoreLocation.x, Config.StoreLocation.y, Config.StoreLocation.z)

--- true when `coords` is within Config.MaxDistance of the garage terminal or of the return (depot) zone
local function nearGarage(coords)
    return #(coords - MenuVec) <= Config.MaxDistance or #(coords - StoreVec) <= Config.MaxDistance
end

local function getVehicleConfig(model)
    if type(model) ~= 'string' or #model > 64 then return nil end
    return VehicleByModel[model:lower()]
end

local function fleetSizeFor(veh)
    return tonumber(veh.fleetSize) or Config.MaxIssuedPerModel
end

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function isFiniteNumber(n)
    return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

local function clamp(value, low, high, default)
    value = tonumber(value)
    if not isFiniteNumber(value) then return default end
    return math.max(low, math.min(high, value))
end

--- Plates are at most 8 characters of letters, digits, spaces or dashes. Anything else never reaches the database.
local function validPlate(plate)
    return type(plate) == 'string' and #plate >= 1 and #plate <= 8 and plate:match('^[%w%- ]+$') ~= nil
end

local function normalizePlate(plate)
    if type(plate) ~= 'string' then return nil end
    return (plate:gsub('%s+', ''):upper())
end

--- Per officer and per kind of request. Returns true when the request came too soon after the previous one.
local function rateLimited(src, kind, minIntervalMs)
    local now = GetGameTimer()
    local bucket = limits[src]
    if not bucket then
        bucket = {}
        limits[src] = bucket
    end
    if bucket[kind] and (now - bucket[kind]) < minIntervalMs then return true end
    bucket[kind] = now
    return false
end

local function generatePlate()
    local plate
    repeat
        plate = 'PD' .. tostring(math.random(10000, 99999))
        local exists = MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ?', { plate })
    until not exists
    return plate
end

-- Prefer a badge-based plate (e.g. officer badge "PD-142" -> plate "PD142")
-- so the unit is visually identifiable; falls back to a random plate if the
-- officer has no badge yet or that plate is somehow already taken.
local function generatePlateForOfficer(Player)
    local badge = Player.PlayerData.metadata and Player.PlayerData.metadata.badgeNumber
    if type(badge) == 'string' then
        local candidate = badge:gsub('[^%w]', ''):upper()
        if #candidate >= 1 and #candidate <= 8 then
            local exists = MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ?', { candidate })
            if not exists then return candidate end
        end
    end
    return generatePlate()
end

--- The officer behind a request: must be an on-duty LEO standing at the garage. The client already gates the panel
--- this way, but every callback here is reachable by any client, so the server repeats it.
local function getOfficer(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    local job = Player.PlayerData.job
    if not job or job.type ~= 'leo' or not job.onduty then return nil end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    if not nearGarage(GetEntityCoords(ped)) then return nil end

    return Player
end

local function entityAlive(rec)
    return rec ~= nil and rec.entity ~= nil and rec.entity ~= 0 and DoesEntityExist(rec.entity)
end

--- Server-side seat scan. When the native cannot be called the vehicle is treated as occupied, never as free.
local function isOccupied(entity)
    for seat = -1, 8 do
        local ok, ped = pcall(GetPedInVehicleSeat, entity, seat)
        if not ok then return true end
        if ped and ped ~= 0 then return true end
    end
    return false
end

--- Engine and body health as the server sees them, or nil when they cannot be read.
local function readCondition(entity)
    local okEngine, engine = pcall(GetVehicleEngineHealth, entity)
    local okBody, body = pcall(GetVehicleBodyHealth, entity)
    if okEngine and okBody and isFiniteNumber(engine) and isFiniteNumber(body) then
        return clamp(engine, 0, 1000, 1000), clamp(body, 0, 1000, 1000)
    end
    return nil, nil
end

--- Puts a unit that is flagged out back into the fleet. Engine and body are only written when they are known.
local function returnToFleet(plate, engine, body)
    if engine and body then
        MySQL.update.await('UPDATE player_vehicles SET state = 1, engine = ?, body = ? WHERE plate = ? AND garage = ? AND state = 0',
            { engine, body, plate, Config.GarageKey })
    else
        MySQL.update.await('UPDATE player_vehicles SET state = 1 WHERE plate = ? AND garage = ? AND state = 0',
            { plate, Config.GarageKey })
    end
end

------------------------------------------------------------
-- Rank and department rules
------------------------------------------------------------

local function departmentJobs(veh)
    return veh.jobs or { veh.department or Config.DefaultDepartment }
end

local function gradeLabel(jobName, level)
    local job = QBCore.Shared.Jobs[jobName]
    local grade = job and job.grades and job.grades[tostring(level)]
    return grade and grade.name or ('Grade ' .. tostring(level))
end

--- The rank text of a requirement without the trailing "+": "Sergeant I" or "Detective I to Detective III".
local function rankRequirement(veh)
    local jobName = departmentJobs(veh)[1]
    if type(veh.allowedGrades) == 'table' and #veh.allowedGrades > 0 then
        local levels = {}
        for _, level in ipairs(veh.allowedGrades) do levels[#levels + 1] = level end
        table.sort(levels)

        local consecutive = true
        for i = 2, #levels do
            if levels[i] ~= levels[i - 1] + 1 then consecutive = false break end
        end

        if #levels == 1 then return gradeLabel(jobName, levels[1]) end
        if consecutive then return gradeLabel(jobName, levels[1]) .. ' to ' .. gradeLabel(jobName, levels[#levels]) end

        local names = {}
        for _, level in ipairs(levels) do names[#names + 1] = gradeLabel(jobName, level) end
        return table.concat(names, ', ')
    end
    return gradeLabel(jobName, veh.minGrade)
end

--- What the UI shows as the rank requirement: "Sergeant I+", "All ranks", ...
local function rankLabel(veh)
    if type(veh.allowedGrades) == 'table' and #veh.allowedGrades > 0 then return rankRequirement(veh) end
    if veh.minGrade <= 0 then return Lang:t('info.all_ranks') end
    return rankRequirement(veh) .. '+'
end

--- true, or false plus the reason the officer sees. The only place that decides whether a rank may use a vehicle.
local function checkAccess(Player, veh)
    local job = Player.PlayerData.job

    if Config.EnforceDepartment then
        local allowed = false
        for _, name in ipairs(departmentJobs(veh)) do
            if name == job.name then allowed = true break end
        end
        if not allowed then return false, Lang:t('error.wrong_department') end
    end

    local level = tonumber(job.grade and job.grade.level) or 0
    if type(veh.allowedGrades) == 'table' then
        for _, grade in ipairs(veh.allowedGrades) do
            if grade == level then return true end
        end
        return false, Lang:t('error.rank_required', { rank = rankRequirement(veh) })
    end

    if level < veh.minGrade then
        return false, Lang:t('error.rank_required', { rank = rankRequirement(veh) })
    end
    return true
end

------------------------------------------------------------
-- Active units, claims and bays
------------------------------------------------------------

--- The unit this officer currently has out, if any. A unit whose vehicle is gone (destroyed, despawned) is returned to
--- the fleet on the spot so it can neither block the officer nor leak a fleet slot.
local function findActiveUnit(citizenid)
    for key, rec in pairs(OutsideVehicles) do
        if rec.holder == citizenid then
            if entityAlive(rec) or (os.time() - rec.spawnedAt) < Config.OutsideGraceSeconds then
                return key, rec
            end
            returnToFleet(rec.plate)
            OutsideVehicles[key] = nil
        end
    end
    return nil, nil
end

local function freeBay(index, src)
    local held = index and bayReservations[index]
    if held and held.src == src then bayReservations[index] = nil end
end

--- Hands out the first spawn point that is neither reserved by another officer nor physically occupied. The server
--- looks at the real vehicles, so this does not depend on anything the client says.
local function reserveBay(src)
    local now = GetGameTimer()

    local positions = {}
    for _, veh in ipairs(GetAllVehicles()) do
        positions[#positions + 1] = GetEntityCoords(veh)
    end

    for index, point in ipairs(Config.SpawnPoints) do
        local held = bayReservations[index]
        if held and held.expires <= now then
            bayReservations[index] = nil
            held = nil
        end

        if not held then
            local center = vector3(point.x, point.y, point.z)
            local occupied = false
            for _, position in ipairs(positions) do
                if #(position - center) < Config.BayClearance then
                    occupied = true
                    break
                end
            end

            if not occupied then
                bayReservations[index] = { src = src, expires = now + Config.ClaimSeconds * 1000 }
                return index
            end
        end
    end
    return nil
end

local function pointTable(index)
    local point = Config.SpawnPoints[index]
    return { x = point.x, y = point.y, z = point.z, w = point.w }
end

local function isConfiguredSpawnPoint(coords)
    if type(coords) ~= 'vector4' and type(coords) ~= 'table' then return false end
    if not (isFiniteNumber(coords.x) and isFiniteNumber(coords.y) and isFiniteNumber(coords.z)) then return false end
    for _, point in ipairs(Config.SpawnPoints) do
        if math.abs(point.x - coords.x) < 0.5 and math.abs(point.y - coords.y) < 0.5 and math.abs(point.z - coords.z) < 0.5 then
            return true
        end
    end
    return false
end

--- Gives back a claim that was never spawned: the unit returns to the fleet and the bay is freed.
local function releaseClaim(src)
    local pending = claims[src]
    claims[src] = nil
    if not pending then return end

    freeBay(pending.index, src)
    if not OutsideVehicles[normalizePlate(pending.plate)] then
        MySQL.update.await('UPDATE player_vehicles SET state = 1 WHERE plate = ? AND garage = ? AND state = 0',
            { pending.plate, Config.GarageKey })
    end
end

AddEventHandler('playerDropped', function()
    local src = source
    releaseClaim(src)
    limits[src] = nil
    lastTakeOut[src] = nil
    inflight[src] = nil
    for _, bay in pairs(bayReservations) do
        if bay.src == src then bay.expires = 0 end
    end
end)

-- Vehicles are not lost across a restart (nothing survives it), so anything flagged out goes back into the fleet.
AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    MySQL.update('UPDATE player_vehicles SET state = 1 WHERE garage = ? AND state = 0', { Config.GarageKey })
end)

------------------------------------------------------------
-- Fleet view
------------------------------------------------------------

--- Per model: how many units are in service, stored, and registered in total.
local function getCounts()
    local counts = {}
    local rows = MySQL.query.await('SELECT vehicle, state, COUNT(*) AS n FROM player_vehicles WHERE garage = ? GROUP BY vehicle, state', { Config.GarageKey }) or {}
    for _, row in ipairs(rows) do
        local key = tostring(row.vehicle):lower()
        local entry = counts[key]
        if not entry then
            entry = { out = 0, stored = 0, total = 0 }
            counts[key] = entry
        end

        local n = tonumber(row.n) or 0
        entry.total = entry.total + n
        if tonumber(row.state) == 1 then
            entry.stored = entry.stored + n
        elseif tonumber(row.state) == 0 then
            entry.out = entry.out + n
        end
    end
    return counts
end

local function conditionPercent(engine, body)
    return math.floor(clamp(((tonumber(engine) or 1000) + (tonumber(body) or 1000)) / 20, 0, 100, 100) + 0.5)
end

--- Rows the officer's rank may take out of storage.
local function getTakeableStored(Player)
    local rows = MySQL.query.await('SELECT plate, vehicle, fuel, engine, body FROM player_vehicles WHERE garage = ? AND state = 1 ORDER BY vehicle, plate LIMIT 200', { Config.GarageKey }) or {}

    local visible = {}
    for _, row in ipairs(rows) do
        local veh = getVehicleConfig(row.vehicle)
        if veh then
            if checkAccess(Player, veh) then visible[#visible + 1] = row end
        elseif Config.AllowUnlistedStored then
            visible[#visible + 1] = row
        end
    end
    return visible
end

local function buildFleet(Player)
    local job = Player.PlayerData.job
    local counts = getCounts()

    local categories = {}
    for _, category in ipairs(Config.Categories) do
        categories[#categories + 1] = { key = category.key, label = category.label, description = category.description or '' }
    end

    local vehicles = {}
    for _, veh in ipairs(Fleet) do
        local entry = counts[veh.model:lower()] or { out = 0, stored = 0, total = 0 }
        local maxService = fleetSizeFor(veh)
        local allowed, reason = checkAccess(Player, veh)

        -- a unit is available while one is stored, or while the fleet has room to register another
        local available = entry.stored > 0 or entry.total < maxService
        if allowed and not available then reason = Lang:t('error.none_available') end

        vehicles[#vehicles + 1] = {
            model = veh.model,
            label = veh.label,
            category = veh.category,
            minGrade = veh.minGrade,
            rankLabel = rankLabel(veh),
            price = tonumber(veh.price) or 0,
            seats = tonumber(veh.seats) or 4,
            description = veh.description or '',
            department = veh.department or Config.DefaultDepartment,
            allowed = allowed,
            available = available,
            reason = reason,
            inService = entry.out,
            maxService = maxService,
            stored = entry.stored,
        }
    end

    table.sort(vehicles, function(a, b)
        if a.minGrade ~= b.minGrade then return a.minGrade < b.minGrade end
        return a.label < b.label
    end)

    local stored = {}
    for _, row in ipairs(getTakeableStored(Player)) do
        local veh = getVehicleConfig(row.vehicle)
        stored[#stored + 1] = {
            plate = row.plate,
            model = row.vehicle,
            label = veh and veh.label or row.vehicle,
            category = veh and veh.category or nil,
            rankLabel = veh and rankLabel(veh) or nil,
            fuel = clamp(row.fuel, 0, 100, 100),
            engine = clamp(row.engine, 0, 1000, 1000),
            body = clamp(row.body, 0, 1000, 1000),
            condition = conditionPercent(row.engine, row.body),
        }
    end

    local active
    local _, rec = findActiveUnit(Player.PlayerData.citizenid)
    if rec then
        local veh = getVehicleConfig(rec.model)
        active = { plate = rec.plate, model = rec.model, label = veh and veh.label or rec.model }
    end

    return {
        categories = categories,
        vehicles = vehicles,
        stored = stored,
        active = active,
        playerGrade = tonumber(job.grade and job.grade.level) or 0,
        rankName = job.grade and job.grade.name or '',
    }
end

QBCore.Functions.CreateCallback('qb-policegarage:server:getFleet', function(source, cb)
    local Player = getOfficer(source)
    if not Player or rateLimited(source, 'fleet', Config.RateLimitMs.fleet) then return cb(nil) end
    cb(buildFleet(Player))
end)

-- Kept for older callers: just the stored units this officer's rank may take.
QBCore.Functions.CreateCallback('qb-policegarage:server:getStoredVehicles', function(source, cb)
    local Player = getOfficer(source)
    if not Player or rateLimited(source, 'fleet', Config.RateLimitMs.fleet) then return cb({}) end
    cb(getTakeableStored(Player))
end)

-- Lets other resources (the vehicle shop, MDT, ...) reuse the fleet definition.
exports('GetFleetConfig', function()
    return { categories = Config.Categories, vehicles = Config.Vehicles }
end)

------------------------------------------------------------
-- Take out
------------------------------------------------------------

--- Why this officer may not take another vehicle right now, or nil.
local function takeOutBlocked(src, Player)
    local pending = claims[src]
    if pending then
        if pending.expires >= os.time() then return Lang:t('error.slow_down') end
        releaseClaim(src)
    end

    local wait = (lastTakeOut[src] or 0) + Config.TakeOutCooldownSeconds - os.time()
    if wait > 0 then return Lang:t('error.cooldown', { seconds = wait }) end

    if findActiveUnit(Player.PlayerData.citizenid) then return Lang:t('error.already_out') end
    return nil
end

--- Shared path of both take-out callbacks. `pick` selects a unit and flips it to state 0 (out) with a conditional
--- UPDATE, so two officers can never get the same plate. Returns the unit, or nil and the reason.
local function runTakeOut(src, Player, pick)
    if inflight[src] then return nil, Lang:t('error.slow_down') end
    inflight[src] = true

    local ok, unit, reason = pcall(function()
        local blocked = takeOutBlocked(src, Player)
        if blocked then return nil, blocked end

        local bay = reserveBay(src)
        if not bay then return nil, Lang:t('error.no_free_bay') end

        local picked, why = pick()
        if not picked then
            freeBay(bay, src)
            return nil, why
        end

        claims[src] = { plate = picked.plate, index = bay, expires = os.time() + Config.ClaimSeconds }
        lastTakeOut[src] = os.time()
        picked.point = pointTable(bay)
        return picked
    end)

    inflight[src] = nil
    if not ok then
        print(('^1[qb-policegarage] take-out failed: %s^0'):format(tostring(unit)))
        return nil, Lang:t('error.spawn_failed')
    end
    return unit, reason
end

--- Issues a vehicle of a model. A stored vehicle of that model is reused first, a new one is only registered while
--- the fleet is under its size, so the table cannot grow every time somebody takes a car out.
local function pickByModel(Player, veh)
    local key = veh.model:lower()

    -- one officer at a time registers units of a model, so the count below cannot be raced past the fleet size
    local waited = 0
    while issuing[key] and waited < 2000 do
        Wait(25)
        waited = waited + 25
    end
    if issuing[key] then return nil, Lang:t('error.slow_down') end
    issuing[key] = true

    local ok, unit, reason = pcall(function()
        -- the stored unit in the best condition goes out first; a lost race just moves on to the next one
        for _ = 1, 3 do
            local stored = MySQL.scalar.await('SELECT plate FROM player_vehicles WHERE garage = ? AND vehicle = ? AND state = 1 ORDER BY (engine + body) DESC, plate ASC LIMIT 1',
                { Config.GarageKey, veh.model })
            if not stored then break end

            local claimed = MySQL.update.await('UPDATE player_vehicles SET state = 0 WHERE plate = ? AND garage = ? AND state = 1', { stored, Config.GarageKey })
            if claimed and claimed > 0 then return { plate = stored, model = veh.model, vehicle = veh.model } end
        end

        local total = MySQL.scalar.await('SELECT COUNT(*) FROM player_vehicles WHERE garage = ? AND vehicle = ?', { Config.GarageKey, veh.model }) or 0
        if total >= fleetSizeFor(veh) then return nil, Lang:t('error.none_available') end

        local plate = generatePlateForOfficer(Player)
        MySQL.insert.await(
            'INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, garage, fuel, engine, body, state) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { Player.PlayerData.license, Player.PlayerData.citizenid, veh.model, GetHashKey(veh.model), '{}', plate, Config.GarageKey, 100, 1000, 1000, 0 })
        return { plate = plate, model = veh.model, vehicle = veh.model }
    end)

    issuing[key] = nil
    if not ok then
        print(('^1[qb-policegarage] could not issue %s: %s^0'):format(veh.model, tostring(unit)))
        return nil, Lang:t('error.spawn_failed')
    end
    return unit, reason
end

QBCore.Functions.CreateCallback('qb-policegarage:server:spawnNewVehicle', function(source, cb, model)
    local src = source
    local Player = getOfficer(src)
    if not Player then return cb(false, Lang:t('error.not_on_duty')) end
    if rateLimited(src, 'take', Config.RateLimitMs.take) then return cb(false, Lang:t('error.slow_down')) end

    local veh = getVehicleConfig(model)
    if not veh then return cb(false, Lang:t('error.invalid_request')) end

    local allowed, reason = checkAccess(Player, veh)
    if not allowed then return cb(false, reason) end

    local unit, why = runTakeOut(src, Player, function() return pickByModel(Player, veh) end)
    if not unit then return cb(false, why) end
    cb(unit)
end)

QBCore.Functions.CreateCallback('qb-policegarage:server:takeStoredVehicle', function(source, cb, plate)
    local src = source
    local Player = getOfficer(src)
    if not Player then return cb(false, Lang:t('error.not_on_duty')) end
    if rateLimited(src, 'take', Config.RateLimitMs.take) then return cb(false, Lang:t('error.slow_down')) end
    if not validPlate(plate) then return cb(false, Lang:t('error.invalid_request')) end

    local unit, why = runTakeOut(src, Player, function()
        local row = MySQL.single.await('SELECT plate, vehicle FROM player_vehicles WHERE plate = ? AND garage = ? AND state = 1', { plate, Config.GarageKey })
        if not row then return nil, Lang:t('error.not_authorized') end

        local veh = getVehicleConfig(row.vehicle)
        if veh then
            local allowed, reason = checkAccess(Player, veh)
            if not allowed then return nil, reason end
        elseif not Config.AllowUnlistedStored then
            return nil, Lang:t('error.not_authorized')
        end

        local claimed = MySQL.update.await('UPDATE player_vehicles SET state = 0 WHERE plate = ? AND garage = ? AND state = 1', { row.plate, Config.GarageKey })
        if not claimed or claimed < 1 then return nil, Lang:t('error.not_authorized') end
        return { plate = row.plate, model = row.vehicle, vehicle = row.vehicle }
    end)

    if not unit then return cb(false, why) end
    cb(unit)
end)

--- Spawns the vehicle this officer just claimed. The model comes from the database and the position is the bay the
--- server reserved for this claim, so a client cannot use this to spawn something else somewhere else.
QBCore.Functions.CreateCallback('qb-policegarage:server:spawnvehicle', function(source, cb, plate, _, coords)
    local src = source
    local Player = getOfficer(src)
    local pending = claims[src]
    if not pending or not validPlate(plate) or normalizePlate(pending.plate) ~= normalizePlate(plate)
        or pending.expires < os.time() or not Player or not isConfiguredSpawnPoint(coords) then
        -- a claim that cannot be spawned goes straight back into the fleet instead of staying flagged out
        if pending then releaseClaim(src) end
        return cb(nil)
    end
    claims[src] = nil

    local point = Config.SpawnPoints[pending.index]
    local row = MySQL.single.await('SELECT vehicle, mods, fuel, engine, body FROM player_vehicles WHERE plate = ? AND garage = ? AND state = 0', { pending.plate, Config.GarageKey })
    if not row then
        freeBay(pending.index, src)
        return cb(nil)
    end

    local vehConfig = getVehicleConfig(row.vehicle)
    local entity = CreateVehicleServerSetter(GetHashKey(row.vehicle), vehConfig and vehConfig.type or 'automobile', point.x, point.y, point.z, point.w)

    local tries = 0
    while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 50 do
        Wait(10)
        tries = tries + 1
    end

    if not entity or entity == 0 or not DoesEntityExist(entity) then
        freeBay(pending.index, src)
        returnToFleet(pending.plate)
        return cb(nil)
    end

    SetVehicleNumberPlateText(entity, pending.plate)
    local netId = NetworkGetNetworkIdFromEntity(entity)

    local vehProps = {}
    if row.mods and row.mods ~= '{}' then
        local ok, decoded = pcall(json.decode, row.mods)
        if ok and type(decoded) == 'table' then vehProps = decoded end
    end

    OutsideVehicles[normalizePlate(pending.plate)] = {
        plate = pending.plate,
        model = row.vehicle,
        entity = entity,
        spawnedAt = os.time(),
        holder = Player.PlayerData.citizenid,
        source = src,
    }

    -- the bay stays reserved for a moment so the next officer cannot be handed the spot this vehicle is about to fill
    bayReservations[pending.index] = { src = src, expires = GetGameTimer() + Config.BayHoldMs }

    cb(netId, vehProps, {
        fuel = clamp(row.fuel, 0, 100, 100),
        engine = clamp(row.engine, 0, 1000, 1000),
        body = clamp(row.body, 0, 1000, 1000),
    })
end)

------------------------------------------------------------
-- Store and recall
------------------------------------------------------------

--- Stores the vehicle an officer is returning. Only the officer holding the unit may store it, and only a unit that is
--- currently flagged out; the DB row is flipped back with a conditional UPDATE. Returns true, or false and a reason.
local function storeUnit(Player, plate, fuel, engine, body, mods)
    if not validPlate(plate) then return false, Lang:t('error.invalid_request') end

    fuel = math.floor(clamp(fuel, 0, 100, 100))
    engine = clamp(engine, 0, 1000, 1000)
    body = clamp(body, 0, 1000, 1000)

    if type(mods) ~= 'table' then mods = {} end
    mods.plate = plate
    local encoded = json.encode(mods)
    if not encoded or #encoded > Config.MaxPropsBytes then return false, Lang:t('error.invalid_request') end

    local key = normalizePlate(plate)
    local rec = OutsideVehicles[key]
    local citizenid = Player.PlayerData.citizenid

    local row = MySQL.single.await('SELECT citizenid FROM player_vehicles WHERE plate = ? AND garage = ? AND state = 0', { plate, Config.GarageKey })
    if not row then return false, Lang:t('error.store_failed') end

    if rec then
        -- a unit this resource spawned can only be stored by the officer it was handed to, and only next to the garage
        if rec.holder ~= citizenid then return false, Lang:t('error.store_failed') end
        if entityAlive(rec) and not nearGarage(GetEntityCoords(rec.entity)) then
            return false, Lang:t('error.store_failed')
        end
    elseif row.citizenid ~= citizenid then
        -- not tracked here (e.g. bought at the vehicle shop): only the officer it is registered to may store it
        return false, Lang:t('error.store_failed')
    end

    local stored = MySQL.update.await('UPDATE player_vehicles SET state = 1, fuel = ?, engine = ?, body = ?, mods = ? WHERE plate = ? AND garage = ? AND state = 0',
        { fuel, engine, body, encoded, plate, Config.GarageKey })
    if not stored or stored < 1 then return false, Lang:t('error.store_failed') end

    if entityAlive(rec) then DeleteEntity(rec.entity) end
    OutsideVehicles[key] = nil
    missed[key] = nil
    return true
end

QBCore.Functions.CreateCallback('qb-policegarage:server:store', function(source, cb, plate, fuel, engine, body, mods)
    local Player = getOfficer(source)
    if not Player then return cb(false, Lang:t('error.not_on_duty')) end
    if rateLimited(source, 'store', Config.RateLimitMs.store) then return cb(false, Lang:t('error.slow_down')) end

    local ok, reason = storeUnit(Player, plate, fuel, engine, body, mods)
    cb(ok, reason)
end)

-- Fire-and-forget form kept for older callers; same rules, no feedback.
RegisterNetEvent('qb-policegarage:server:storeVehicle', function(plate, fuel, engine, body, mods)
    local src = source
    local Player = getOfficer(src)
    if not Player or rateLimited(src, 'store', Config.RateLimitMs.store) then return end
    storeUnit(Player, plate, fuel, engine, body, mods)
end)

--- Returns the officer's own unit to the fleet from wherever it was left, as long as nobody is inside it. Its saved
--- properties stay as they were at the last store; only the health the server can read is updated.
QBCore.Functions.CreateCallback('qb-policegarage:server:recallVehicle', function(source, cb)
    local src = source
    local Player = getOfficer(src)
    if not Player then return cb(false, Lang:t('error.not_on_duty')) end
    if rateLimited(src, 'recall', Config.RateLimitMs.recall) then return cb(false, Lang:t('error.slow_down')) end
    if claims[src] then return cb(false, Lang:t('error.slow_down')) end

    local key, rec = findActiveUnit(Player.PlayerData.citizenid)
    if not key then return cb(false, Lang:t('error.no_unit_out')) end

    local engine, body
    if entityAlive(rec) then
        if isOccupied(rec.entity) then return cb(false, Lang:t('error.unit_occupied')) end
        engine, body = readCondition(rec.entity)
        DeleteEntity(rec.entity)
    end

    returnToFleet(rec.plate, engine, body)
    OutsideVehicles[key] = nil
    missed[key] = nil
    cb(true)
end)

------------------------------------------------------------
-- Reconcile: fleet vehicles that were destroyed, abandoned or lost with a disconnect go back into the fleet
------------------------------------------------------------

local function reconcile()
    local out = MySQL.query.await('SELECT plate FROM player_vehicles WHERE garage = ? AND state = 0', { Config.GarageKey }) or {}

    local outKeys = {}
    for _, row in ipairs(out) do
        outKeys[normalizePlate(row.plate)] = row.plate
    end

    -- tracking for a unit that is no longer flagged out (stored or returned by another path) is dropped
    for key, rec in pairs(OutsideVehicles) do
        if not outKeys[key] and (os.time() - rec.spawnedAt) >= Config.OutsideGraceSeconds then
            OutsideVehicles[key] = nil
        end
    end

    if #out == 0 then
        missed = {}
        return
    end

    local world = {}
    for _, veh in ipairs(GetAllVehicles()) do
        local plate = normalizePlate(GetVehicleNumberPlateText(veh))
        if plate then world[plate] = true end
    end

    -- plates being spawned right now are never touched
    local spawning = {}
    for _, pending in pairs(claims) do spawning[normalizePlate(pending.plate)] = true end

    local now = os.time()
    for key, plate in pairs(outKeys) do
        local rec = OutsideVehicles[key]
        local recent = rec and (now - rec.spawnedAt) < Config.OutsideGraceSeconds

        if spawning[key] or recent then
            missed[key] = nil
        elseif world[key] then
            missed[key] = nil

            -- abandoned: the officer it was handed to has been offline for a long time and nobody is inside it
            if rec and entityAlive(rec) then
                if QBCore.Functions.GetPlayerByCitizenId(rec.holder) then
                    rec.offlineSince = nil
                else
                    rec.offlineSince = rec.offlineSince or now
                    if (now - rec.offlineSince) >= Config.AbandonedAfterSeconds and not isOccupied(rec.entity) then
                        local engine, body = readCondition(rec.entity)
                        DeleteEntity(rec.entity)
                        returnToFleet(plate, engine, body)
                        OutsideVehicles[key] = nil
                    end
                end
            end
        else
            -- not in the world: only returned when it is missing in two passes in a row, so a vehicle another
            -- resource is spawning right now (or one whose plate is not applied yet) is not pulled out from under it
            missed[key] = (missed[key] or 0) + 1
            if missed[key] >= 2 then
                returnToFleet(plate)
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
        Wait(Config.ReconcileIntervalSeconds * 1000)
        local ok, err = pcall(reconcile)
        if not ok then print(('^1[qb-policegarage] reconcile failed: %s^0'):format(tostring(err))) end
    end
end)

-- A claim the officer never spawned (client crashed, disconnect, refused spawn) is given back promptly.
CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()
        for src, pending in pairs(claims) do
            if pending.expires < now then releaseClaim(src) end
        end
    end
end)
