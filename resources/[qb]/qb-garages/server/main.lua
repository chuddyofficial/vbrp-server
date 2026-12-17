while GetResourceState('qb-core') ~= 'started' do Wait(0) end
local QBCore = exports['qb-core']:GetCoreObject()
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject() end

-- [plate] = { netID, entity, spawnedAt }. Written only by this file when it spawns a vehicle.
local OutsideVehicles = {}
-- [source] = { plate, expires }: a paid depot retrieval waiting to be spawned
local depotAuth = {}
-- [source] = { plate, expires }: opened by a successful deposit, lets the client report that vehicle's props/stats once
local depositWindow = {}

-- Handler

AddEventHandler('onResourceStart', function(resource)
    if resource == GetCurrentResourceName() then
        Wait(100)
        if Config['AutoRespawn'] then
            MySQL.update('UPDATE player_vehicles SET state = 1 WHERE state = 0', {})
        else
            MySQL.update('UPDATE player_vehicles SET depotprice = 50 WHERE state = 0', {})
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    depotAuth[src] = nil
    depositWindow[src] = nil
end)

-- Functions

local vehicleClasses = {
    compacts = 0,
    sedans = 1,
    suvs = 2,
    coupes = 3,
    muscle = 4,
    sportsclassics = 5,
    sports = 6,
    super = 7,
    motorcycles = 8,
    offroad = 9,
    industrial = 10,
    utility = 11,
    vans = 12,
    cycles = 13,
    boats = 14,
    helicopters = 15,
    planes = 16,
    service = 17,
    emergency = 18,
    military = 19,
    commercial = 20,
    trains = 21,
    openwheel = 22,
}

local function arrayToSet(array)
    local set = {}
    for _, item in ipairs(array) do
        set[item] = true
    end
    return set
end

local function filterVehiclesByCategory(vehicles, category)
    local filtered = {}
    local categorySet = arrayToSet(category)

    for _, vehicle in pairs(vehicles) do
        local vehicleData = QBCore.Shared.Vehicles[vehicle.vehicle]
        local vehicleCategoryString = vehicleData and vehicleData.category or 'compacts'
        local vehicleCategoryNumber = vehicleClasses[vehicleCategoryString]

        if vehicleCategoryNumber and categorySet[vehicleCategoryNumber] then
            filtered[#filtered + 1] = vehicle
        end
    end

    return filtered
end

local function normalizePlate(plate)
    if type(plate) ~= 'string' then return nil end
    return (plate:gsub('%s+', ''):upper())
end

-- House garages only exist client-side in Config.Garages (built from qb-houses). The server resolves them itself
-- from houselocations instead of trusting a table uploaded by the client.
local houseCache, houseCacheAt = {}, 0

local function getHouseGarage(key)
    if not houseCache[key] and (os.time() - houseCacheAt) > 30 then
        houseCacheAt = os.time()
        houseCache = {}
        local rows = MySQL.query.await('SELECT name, garage FROM houselocations') or {}
        for _, row in ipairs(rows) do
            local coords
            if row.garage then
                local ok, decoded = pcall(json.decode, row.garage)
                if ok and type(decoded) == 'table' and decoded.x and decoded.y and decoded.z then
                    coords = vector3(decoded.x, decoded.y, decoded.z)
                end
            end
            houseCache[(row.name:lower():gsub(' ', ''))] = { houseName = row.name, coords = coords }
        end
    end
    return houseCache[key]
end

--- Resolves a client-supplied garage index into a server-side garage definition the player may use right now.
--- Checks the garage exists, the player's job/gang/house key allows it, and the player is physically near it.
---@return table|nil garage { type, coords, spawnPoint, label }
local function resolveGarage(src, Player, index)
    if type(index) ~= 'string' then return nil end

    local garage
    local cfg = Config.Garages[index]
    if cfg then
        if cfg.type == 'job' then
            local job = Player.PlayerData.job
            if not (job.name == cfg.job or (cfg.jobType and job.type == cfg.jobType)) then return nil end
        elseif cfg.type == 'gang' then
            if Player.PlayerData.gang.name ~= cfg.job then return nil end
        end
        garage = { type = cfg.type, coords = cfg.takeVehicle, spawnPoint = cfg.spawnPoint, label = cfg.label }
    else
        local house = getHouseGarage(index)
        if not house then return nil end
        if not exports['qb-houses']:hasKey(Player.PlayerData.license, Player.PlayerData.citizenid, house.houseName) then return nil end
        garage = { type = 'house', coords = house.coords, spawnPoint = nil, label = house.houseName .. ' Garage' }
    end

    local ped = GetPlayerPed(src)
    if ped == 0 then return nil end
    if garage.coords and #(GetEntityCoords(ped) - garage.coords) > Config.MaxGarageDistance then return nil end

    return garage
end

local function isValidSpawnPoint(garage, coords)
    if type(coords) ~= 'vector4' and type(coords) ~= 'table' then return false end
    if not (coords.x and coords.y and coords.z) then return false end

    if garage.spawnPoint then
        for _, point in ipairs(garage.spawnPoint) do
            if math.abs(point.x - coords.x) < 0.5 and math.abs(point.y - coords.y) < 0.5 and math.abs(point.z - coords.z) < 0.5 then
                return true
            end
        end
        return false
    end

    -- house garage: the spawn point is client-derived from the same garage coordinates
    return garage.coords ~= nil and #(vector3(coords.x, coords.y, coords.z) - garage.coords) <= 15.0
end

local function appendLog(plate, citizenid, entryType, label)
    local raw = MySQL.scalar.await('SELECT logs FROM player_vehicles WHERE plate = ? AND citizenid = ?', { plate, citizenid })
    local ok, logs = pcall(json.decode, raw or '[]')
    if not ok or type(logs) ~= 'table' then logs = {} end

    logs[#logs + 1] = { time = os.date('%Y-%m-%d-%H:%M'), type = entryType, garage = label }
    while #logs > Config.MaxLogEntries do table.remove(logs, 1) end

    MySQL.update('UPDATE player_vehicles SET logs = ? WHERE plate = ? AND citizenid = ?', { json.encode(logs), plate, citizenid })
end

local function getWorldPlates()
    local plates = {}
    for _, veh in ipairs(GetAllVehicles()) do
        local plate = normalizePlate(GetVehicleNumberPlateText(veh))
        if plate then plates[plate] = true end
    end
    return plates
end

--- A vehicle flagged 'out' (state 0) that no longer exists in the world can never be parked again, so it would be stuck
--- until the next resource start. Flag it with a depot fee so the owner can retrieve it from the depot.
local function flagLostVehicles(vehicles)
    if (Config.LostVehicleFee or 0) <= 0 then return end

    local worldPlates
    local now = os.time()
    for _, v in ipairs(vehicles) do
        if v.state == 0 and (v.depotprice or 0) == 0 then
            local spawned = OutsideVehicles[v.plate]
            if not (spawned and (now - spawned.spawnedAt) < Config.OutsideGraceSeconds) then
                worldPlates = worldPlates or getWorldPlates()
                local plate, fake = normalizePlate(v.plate), normalizePlate(v.fakeplate)
                if not worldPlates[plate] and not (fake and worldPlates[fake]) then
                    local changed = MySQL.update.await('UPDATE player_vehicles SET depotprice = ? WHERE plate = ? AND state = 0 AND depotprice = 0',
                        { Config.LostVehicleFee, v.plate })
                    if changed and changed > 0 then
                        v.depotprice = Config.LostVehicleFee
                        OutsideVehicles[v.plate] = nil
                    end
                end
            end
        end
    end
end

-- Callbacks

QBCore.Functions.CreateCallback('qb-garages:server:getHouseGarage', function(_, cb, house)
    if type(house) ~= 'string' then return cb(nil) end
    local houseInfo = MySQL.single.await('SELECT * FROM houselocations WHERE name = ?', { house })
    cb(houseInfo)
end)

QBCore.Functions.CreateCallback('qb-garages:server:GetGarageVehicles', function(source, cb, garageIndex, _, category)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(nil) end

    local garage = resolveGarage(source, Player, garageIndex)
    if not garage then return cb(nil) end

    local citizenId = Player.PlayerData.citizenid
    local columns = 'id, vehicle, plate, fakeplate, garage, state, fuel, engine, body, drivingdistance, depotprice, balance, COALESCE(logs, \'[]\') AS logs'

    -- reconcile first so vehicles lost from the world are flagged for the depot before the list is built
    local out = MySQL.rawExecute.await('SELECT ' .. columns .. ' FROM player_vehicles WHERE citizenid = ? AND state = 0 AND depotprice = 0', { citizenId })
    if out and #out > 0 then flagLostVehicles(out) end

    local vehicles
    if garage.type == 'depot' then
        vehicles = MySQL.rawExecute.await('SELECT ' .. columns .. ' FROM player_vehicles WHERE citizenid = ? AND depotprice > 0 AND state <> 2', { citizenId })
    elseif Config.SharedGarages then
        vehicles = MySQL.rawExecute.await('SELECT ' .. columns .. ' FROM player_vehicles WHERE citizenid = ?', { citizenId })
    else
        vehicles = MySQL.rawExecute.await('SELECT ' .. columns .. ' FROM player_vehicles WHERE citizenid = ? AND garage = ?', { citizenId, garageIndex })
    end

    if not vehicles or #vehicles == 0 then return cb(nil) end

    if Config.ClassSystem and type(category) == 'table' then
        cb(filterVehiclesByCategory(vehicles, category))
    else
        cb(vehicles)
    end
end)

-- Showroom preview: the owner's saved paint and mods for one of their own plates (nothing else is returned)
QBCore.Functions.CreateCallback('qb-garages:server:getVehicleMods', function(source, cb, plate)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or type(plate) ~= 'string' or plate == '' then return cb(nil) end
    local row = MySQL.single.await('SELECT mods FROM player_vehicles WHERE plate = ? AND citizenid = ?', { plate, Player.PlayerData.citizenid })
    if not row or not row.mods then return cb(nil) end
    local ok, decoded = pcall(json.decode, row.mods)
    cb(ok and type(decoded) == 'table' and decoded or nil)
end)

-- Backwards Compat
local vehicleTypes = { -- https://docs.fivem.net/natives/?_0xA273060E
    motorcycles = 'bike',
    boats = 'boat',
    helicopters = 'heli',
    planes = 'plane',
    submarines = 'submarine',
    trailer = 'trailer',
    train = 'train'
}

local function GetVehicleTypeByModel(model)
    local vehicleData = QBCore.Shared.Vehicles[model]
    if not vehicleData then return 'automobile' end
    local category = vehicleData.category
    local vehicleType = vehicleTypes[category]
    return vehicleType or 'automobile'
end
-- Backwards Compat

--- Spawns the player's own vehicle. Everything is decided here: which vehicle, whether it may leave this garage,
--- where it spawns, and the state change. The client only says which plate and which garage it is standing at.
QBCore.Functions.CreateCallback('qb-garages:server:spawnvehicle', function(source, cb, plate, garageIndex, coords)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(plate) ~= 'string' then return cb(nil, nil, nil, 'You can\'t take this vehicle out here.') end
    local citizenid = Player.PlayerData.citizenid

    local garage = resolveGarage(src, Player, garageIndex)
    if not garage then return cb(nil, nil, nil, 'You can\'t take this vehicle out here.') end
    if not isValidSpawnPoint(garage, coords) then return cb(nil) end

    local row = MySQL.single.await('SELECT vehicle, plate, mods, garage, state, depotprice FROM player_vehicles WHERE plate = ? AND citizenid = ?', { plate, citizenid })
    if not row then return cb(nil, nil, nil, 'You can\'t take this vehicle out here.') end

    if row.state == 2 then return cb(nil, nil, nil, 'This vehicle is impounded.') end

    if garage.type == 'depot' then
        -- depot retrievals need a paid, unexpired authorisation for exactly this plate
        local auth = depotAuth[src]
        if row.depotprice <= 0 or not auth or auth.plate ~= row.plate or auth.expires < os.time() then
            return cb(nil, nil, nil, 'This vehicle is not available right now.')
        end
    else
        -- a normal garage only releases vehicles that are stored in it and not flagged for the depot
        if row.state ~= 1 or row.depotprice > 0 then return cb(nil, nil, nil, 'This vehicle is not available right now.') end
        if not Config.SharedGarages and row.garage ~= garageIndex then return cb(nil, nil, nil, 'You can\'t take this vehicle out here.') end
    end

    local outside = OutsideVehicles[row.plate]
    if outside and DoesEntityExist(outside.entity) then return cb(nil, nil, nil, 'This vehicle is not available right now.') end

    -- claim the vehicle in the DB first: the conditional update is what stops two simultaneous requests spawning it twice
    local claimed = MySQL.update.await('UPDATE player_vehicles SET state = 0, depotprice = 0 WHERE plate = ? AND citizenid = ? AND state = ? AND depotprice = ?',
        { row.plate, citizenid, row.state, row.depotprice })
    if not claimed or claimed < 1 then return cb(nil) end

    local vehType = QBCore.Shared.Vehicles[row.vehicle] and QBCore.Shared.Vehicles[row.vehicle].type or GetVehicleTypeByModel(row.vehicle)
    local veh = CreateVehicleServerSetter(GetHashKey(row.vehicle), vehType, coords.x, coords.y, coords.z, coords.w)
    if not veh or veh == 0 then
        MySQL.update.await('UPDATE player_vehicles SET state = ?, depotprice = ? WHERE plate = ? AND citizenid = ?', { row.state, row.depotprice, row.plate, citizenid })
        return cb(nil, nil, nil, 'The vehicle could not be spawned.')
    end

    if garage.type == 'depot' then depotAuth[src] = nil end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    SetVehicleNumberPlateText(veh, row.plate)
    OutsideVehicles[row.plate] = { netID = netId, entity = veh, spawnedAt = os.time() }

    local vehProps = {}
    if row.mods then
        local ok, decoded = pcall(json.decode, row.mods)
        if ok and type(decoded) == 'table' then vehProps = decoded end
    end

    appendLog(row.plate, citizenid, garage.type == 'depot' and 'Take Depot' or 'Take Out', garage.label)
    cb(netId, vehProps, row.plate)
end)

-- Checks if a vehicle can be spawned based on its type and location. Advisory only: spawnvehicle repeats every check.
QBCore.Functions.CreateCallback('qb-garages:server:IsSpawnOk', function(_, cb, plate)
    if OutsideVehicles[plate] and DoesEntityExist(OutsideVehicles[plate].entity) then
        cb(false)
        return
    end
    cb(true)
end)

QBCore.Functions.CreateCallback('qb-garages:server:canDeposit', function(source, cb, plate, _, garageIndex, state)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(plate) ~= 'string' or state ~= 1 then return cb(false) end
    local citizenid = Player.PlayerData.citizenid

    local garage = resolveGarage(src, Player, garageIndex)
    if not garage or garage.type == 'depot' then return cb(false) end

    local row = MySQL.single.await('SELECT plate, state FROM player_vehicles WHERE plate = ? AND citizenid = ?', { plate, citizenid })
    -- an impounded vehicle cannot be parked back into a garage, that would be a free release
    if not row or row.state == 2 then return cb(false) end

    MySQL.update.await('UPDATE player_vehicles SET state = 1, garage = ? WHERE plate = ? AND citizenid = ?', { garageIndex, row.plate, citizenid })
    OutsideVehicles[row.plate] = nil
    depositWindow[src] = { plate = row.plate, expires = os.time() + 30 }
    appendLog(row.plate, citizenid, 'Store', garage.label)
    cb(true)
end)

-- Events

--- Fuel/engine/body as reported by the client at parking time. Only accepted inside the window a successful deposit opens,
--- so a player cannot spam it to repair or refuel a vehicle for free.
RegisterNetEvent('qb-garages:server:updateVehicleStats', function(plate, fuel, engine, body)
    local src = source
    local window = depositWindow[src]
    if not window or window.plate ~= plate or window.expires < os.time() then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    if type(fuel) ~= 'number' or type(engine) ~= 'number' or type(body) ~= 'number' then return end

    fuel = math.max(0, math.min(100, math.floor(fuel)))
    engine = math.max(0, math.min(1000, engine))
    body = math.max(0, math.min(1000, body))
    MySQL.update('UPDATE player_vehicles SET fuel = ?, engine = ?, body = ? WHERE plate = ? AND citizenid = ?', { fuel, engine, body, plate, Player.PlayerData.citizenid })
end)

--- Saves the vehicle's current properties (paint, performance mods, extras, ...) when it is parked, so
--- mechanic work and customisation survive the trip through the garage.
RegisterNetEvent('qb-garages:server:saveVehicleProps', function(plate, props)
    local src = source
    local window = depositWindow[src]
    if not window or window.plate ~= plate or window.expires < os.time() then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(props) ~= 'table' then return end

    local encoded = json.encode(props)
    if not encoded or #encoded > Config.MaxPropsBytes then return end
    MySQL.update('UPDATE player_vehicles SET mods = ? WHERE plate = ? AND citizenid = ?', { encoded, plate, Player.PlayerData.citizenid })
end)

RegisterNetEvent('qb-garages:server:trackVehicle', function(plate)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(plate) ~= 'string' then return end

    -- you can only track a vehicle you own
    local owned = MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ? AND citizenid = ? LIMIT 1', { plate, Player.PlayerData.citizenid })
    local vehicleData = owned and OutsideVehicles[plate]
    if vehicleData and DoesEntityExist(vehicleData.entity) then
        TriggerClientEvent('qb-garages:client:trackVehicle', src, GetEntityCoords(vehicleData.entity))
        TriggerClientEvent('QBCore:Notify', src, Lang:t('success.vehicle_tracked'), 'success')
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.vehicle_not_tracked'), 'error')
    end
end)

--- Charges the depot fee stored on the vehicle (never a client value) and authorises exactly one spawn of that plate.
RegisterNetEvent('qb-garages:server:PayDepotPrice', function(data)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(data) ~= 'table' or type(data.plate) ~= 'string' then return end

    local garage = resolveGarage(src, Player, data.index)
    if not garage or garage.type ~= 'depot' then return end

    local row = MySQL.single.await('SELECT plate, depotprice, state FROM player_vehicles WHERE plate = ? AND citizenid = ?', { data.plate, Player.PlayerData.citizenid })
    if not row or row.state == 2 or row.depotprice <= 0 then return end

    -- already paid and still valid (e.g. the spawn point was blocked): do not charge again
    local auth = depotAuth[src]
    if auth and auth.plate == row.plate and auth.expires >= os.time() then
        TriggerClientEvent('qb-garages:client:takeOutGarage', src, data)
        return
    end

    local price = row.depotprice
    local paid = false
    if Player.PlayerData.money.cash >= price then
        paid = Player.Functions.RemoveMoney('cash', price, 'paid-depot')
    elseif Player.PlayerData.money.bank >= price then
        paid = Player.Functions.RemoveMoney('bank', price, 'paid-depot')
    end

    if not paid then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_enough'), 'error')
        return
    end

    depotAuth[src] = { plate = row.plate, expires = os.time() + Config.DepotAuthSeconds }
    TriggerClientEvent('qb-garages:client:takeOutGarage', src, data)
end)

--Call from qb-phone

QBCore.Functions.CreateCallback('qb-garages:server:GetPlayerVehicles', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then cb({}) return end
    local Vehicles = {}

    MySQL.rawExecute('SELECT * FROM player_vehicles WHERE citizenid = ?', { Player.PlayerData.citizenid }, function(result)
        if result and result[1] then
            for _, v in pairs(result) do
                local VehicleData = QBCore.Shared.Vehicles[v.vehicle]

                local VehicleGarage = Lang:t('error.no_garage')
                if v.garage ~= nil then
                    if Config.Garages[v.garage] ~= nil then
                        VehicleGarage = Config.Garages[v.garage].label
                    else
                        VehicleGarage = Lang:t('info.house')
                    end
                end

                local stateTranslation
                if v.state == 0 then
                    stateTranslation = Lang:t('status.out')
                elseif v.state == 1 then
                    stateTranslation = Lang:t('status.garaged')
                elseif v.state == 2 then
                    stateTranslation = Lang:t('status.impound')
                end

                local fullname
                if VehicleData and VehicleData['brand'] then
                    fullname = VehicleData['brand'] .. ' ' .. VehicleData['name']
                else
                    fullname = VehicleData and VehicleData['name'] or 'Unknown Vehicle'
                end

                Vehicles[#Vehicles + 1] = {
                    fullname = fullname,
                    brand = VehicleData and VehicleData['brand'] or '',
                    model = VehicleData and VehicleData['name'] or '',
                    plate = v.plate,
                    garage = VehicleGarage,
                    state = stateTranslation,
                    fuel = v.fuel,
                    engine = v.engine,
                    body = v.body
                }
            end
            cb(Vehicles)
        else
            cb(nil)
        end
    end)
end)

local function getAllGarages()
    local garages = {}
    for k, v in pairs(Config.Garages) do
        garages[#garages + 1] = {
            name = k,
            label = v.label,
            type = v.type,
            takeVehicle = v.takeVehicle,
            putVehicle = v.putVehicle,
            spawnPoint = v.spawnPoint,
            showBlip = v.showBlip,
            blipName = v.blipName,
            blipNumber = v.blipNumber,
            blipColor = v.blipColor,
            vehicle = v.vehicle
        }
    end
    return garages
end

exports('getAllGarages', getAllGarages)

-- Removed on purpose (they let any client rewrite server state): qb-garages:server:syncGarage,
-- qb-garages:server:updateVehicleState, qb-garages:server:UpdateOutsideVehicle, qb-garages:addGarageLog:server.
-- The server now derives all of that itself.
