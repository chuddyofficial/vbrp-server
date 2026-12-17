local QBCore = exports['qb-core']:GetCoreObject()

math.randomseed(os.time() + GetGameTimer())

------------------------------------------------------------
-- State
------------------------------------------------------------

-- [source] = { plate, model, vehType, coords, mods, garageKey, expires }: the unit an officer has just been issued and may
-- spawn exactly once. Everything the spawn needs comes from here, never from the client.
local claims = {}
local issueBusy = {}   -- [source] = true while an issue request is being processed
local modelBusy = {}   -- [lowercase model] = true while a unit of that model is being registered
local lastIssueAt = {} -- [source] = os.time() of the last issue attempt that reached the database
local throttles = {}   -- [kind][source] = GetGameTimer() of the last request of that kind

local VEHICLE_TYPES = {
    automobile = true, bike = true, boat = true, heli = true, plane = true, submarine = true, trailer = true,
}

AddEventHandler('playerDropped', function()
    local src = source
    local claim = claims[src]
    claims[src] = nil
    issueBusy[src] = nil
    lastIssueAt[src] = nil
    for _, bucket in pairs(throttles) do bucket[src] = nil end

    -- an issued unit that never got spawned goes back into the fleet instead of staying flagged out
    if claim then
        MySQL.update('UPDATE player_vehicles SET state = 1 WHERE plate = ? AND garage = ? AND state = 0', { claim.plate, claim.garageKey })
    end
end)

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function fail(message)
    return { success = false, message = message }
end

local function toInt(value)
    local n = tonumber(value)
    if not n or n ~= n or n % 1 ~= 0 then return nil end
    return math.floor(n)
end

--- True when this officer made the same kind of request less than `ms` milliseconds ago.
local function throttled(src, kind, ms)
    local bucket = throttles[kind]
    if not bucket then
        bucket = {}
        throttles[kind] = bucket
    end
    local now = GetGameTimer()
    local last = bucket[src]
    if last and (now - last) < ms then return true end
    bucket[src] = now
    return false
end

local function normalizePlate(plate)
    if type(plate) ~= 'string' then return nil end
    return (plate:gsub('%s+', ''):upper())
end

--- The officer behind a request: an on-duty LEO standing at the fleet desk. The client already gates the shop this way,
--- but every callback below is reachable by any client, so the server repeats it. Returns nil and a message otherwise.
local function getOfficer(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, Lang:t('error.access') end

    local job = Player.PlayerData.job
    if job.type ~= 'leo' or not job.onduty then return nil, Lang:t('error.access') end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil, Lang:t('error.too_far') end
    local desk = Config.Ped.coords
    if #(GetEntityCoords(ped) - vector3(desk.x, desk.y, desk.z)) > Config.MaxDistance then
        return nil, Lang:t('error.too_far')
    end

    return Player
end

local function rankLabel(department, grade)
    local job = QBCore.Shared.Jobs[department] or QBCore.Shared.Jobs.lspd
    local entry = job and job.grades and job.grades[tostring(grade)]
    return entry and entry.name or ('Rank ' .. tostring(grade))
end

--- True when no vehicle is closer than Config.SpawnClearRadius to the point.
local function bayIsFree(coords)
    local point = vector3(coords.x, coords.y, coords.z)
    for _, veh in ipairs(GetAllVehicles()) do
        if #(GetEntityCoords(veh) - point) < Config.SpawnClearRadius then return false end
    end
    return true
end

------------------------------------------------------------
-- Fleet definition: qb-policegarage is the source of truth, this resource's own config is the fallback
------------------------------------------------------------

-- [lowercase model] = Config.Vehicles entry. Shop-only fields (price, vehType, ulc) are always read from here.
local shopEntries = {}
for _, entry in ipairs(Config.Vehicles) do
    if type(entry.model) == 'string' then shopEntries[entry.model:lower()] = entry end
end

local function normalizeCategories(list)
    local out, seen = {}, {}
    if type(list) ~= 'table' then return out, seen end
    for _, category in ipairs(list) do
        if type(category) == 'table' and type(category.key) == 'string' and not seen[category.key] then
            seen[category.key] = true
            out[#out + 1] = {
                key = category.key,
                label = type(category.label) == 'string' and category.label or category.key,
                description = type(category.description) == 'string' and category.description or '',
            }
        end
    end
    return out, seen
end

--- Which extras presets a vehicle may offer and which one is selected first.
local function resolvePresets(vehicle)
    local rule = vehicle.ulc and Config.FactoryExtras or Config.ExtrasByCategory[vehicle.category] or Config.FactoryExtras
    local list, defaultFound = {}, false
    for _, key in ipairs(rule.options or {}) do
        if Config.ExtrasPresets[key] then
            list[#list + 1] = key
            if key == rule.default then defaultFound = true end
        end
    end
    if #list == 0 then list[1] = 'factory' end
    return list, defaultFound and rule.default or list[1]
end

--- One fleet entry in the shared schema, merged with the shop-only fields kept in Config.Vehicles. Returns nil for an
--- entry that cannot be used.
local function normalizeVehicle(raw)
    if type(raw) ~= 'table' or type(raw.model) ~= 'string' or raw.model == '' then return nil end

    local key = raw.model:lower()
    local shop = shopEntries[key]

    -- a price set in this resource replaces the garage's, the shop is the one that charges
    local shopPrice = shop and tonumber(shop.price) or 0
    local price = shopPrice > 0 and shopPrice or (tonumber(raw.price) or 0)

    local vehType = shop and shop.vehType or Config.VehicleTypes[key] or 'automobile'
    if not VEHICLE_TYPES[vehType] then vehType = 'automobile' end

    local vehicle = {
        model = raw.model,
        key = key,
        label = type(raw.label) == 'string' and raw.label or raw.model,
        category = type(raw.category) == 'string' and raw.category or 'patrol',
        department = type(raw.department) == 'string' and raw.department or 'lspd',
        minGrade = math.max(0, toInt(raw.minGrade) or 0),
        price = math.max(0, math.floor(price)),
        seats = toInt(raw.seats) or (shop and toInt(shop.seats)) or nil,
        description = type(raw.description) == 'string' and raw.description or (shop and type(shop.description) == 'string' and shop.description) or '',
        vehType = vehType,
        ulc = (shop and shop.ulc == true) or raw.ulc == true,
    }
    vehicle.presets, vehicle.defaultPreset = resolvePresets(vehicle)
    return vehicle
end

local function buildFleet()
    local rawCategories, rawVehicles = Config.Categories, Config.Vehicles
    local garageKey = Config.GarageKey
    local source = 'fallback'

    local ok, remote = pcall(function() return exports['qb-policegarage']:GetFleetConfig() end)
    if ok and type(remote) == 'table' and type(remote.vehicles) == 'table' and #remote.vehicles > 0 then
        source = 'garage'
        rawVehicles = remote.vehicles
        if type(remote.categories) == 'table' and #remote.categories > 0 then rawCategories = remote.categories end
        if type(remote.garageKey) == 'string' and remote.garageKey ~= '' then garageKey = remote.garageKey end
    end

    local categories, knownCategory = normalizeCategories(rawCategories)
    local vehicles, byModel = {}, {}
    for _, raw in ipairs(rawVehicles) do
        local vehicle = normalizeVehicle(raw)
        if vehicle and not byModel[vehicle.key] then
            byModel[vehicle.key] = vehicle
            vehicles[#vehicles + 1] = vehicle

            -- a category the definition forgot to declare still gets a tab
            if not knownCategory[vehicle.category] then
                knownCategory[vehicle.category] = true
                categories[#categories + 1] = {
                    key = vehicle.category,
                    label = (vehicle.category:gsub('^%l', string.upper)),
                    description = '',
                }
            end
        end
    end

    return { source = source, garageKey = garageKey, categories = categories, vehicles = vehicles, byModel = byModel }
end

local fleetCache, fleetCachedAt = nil, 0

local function getFleet()
    local now = GetGameTimer()
    if fleetCache and (now - fleetCachedAt) < Config.FleetCacheSeconds * 1000 then return fleetCache end
    fleetCache = buildFleet()
    fleetCachedAt = now
    return fleetCache
end

-- pick up a garage that starts, restarts or stops after this resource did
AddEventHandler('onResourceStart', function(resource)
    if resource == 'qb-policegarage' then fleetCache = nil end
end)
AddEventHandler('onResourceStop', function(resource)
    if resource == 'qb-policegarage' then fleetCache = nil end
end)

------------------------------------------------------------
-- Validation of the officer's choices
------------------------------------------------------------

--- nil -> 0, an integer 0..Config.MaxLivery -> itself, anything else -> false.
local function sanitizeLivery(raw)
    if raw == nil then return 0 end
    local index = toInt(raw)
    if not index or index < 0 or index > Config.MaxLivery then return false end
    return index
end

--- A fresh { ["id"] = boolean } table rebuilt from the client's extras: integer ids 0..Config.MaxExtraId, boolean values,
--- never more than MaxExtraId + 1 entries. nil -> {}, anything malformed -> false. Nothing from the input table is kept.
local function sanitizeExtras(raw)
    if raw == nil then return {} end
    if type(raw) ~= 'table' then return false end

    local clean, count = {}, 0
    for key, enabled in pairs(raw) do
        count = count + 1
        if count > Config.MaxExtraId + 1 then return false end

        local id = toInt(key)
        if not id or id < 0 or id > Config.MaxExtraId or type(enabled) ~= 'boolean' then return false end
        clean[tostring(id)] = enabled
    end
    return clean
end

------------------------------------------------------------
-- Plates
------------------------------------------------------------

local function plateExists(plate)
    return MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ?', { plate }) ~= nil
end

local function generatePlate()
    for _ = 1, 25 do
        local plate = 'PD' .. tostring(math.random(10000, 99999))
        if not plateExists(plate) then return plate end
    end
    return nil
end

-- Prefer a badge-based plate so the unit is visually identifiable; falls
-- back to a random plate if the officer has no badge yet or it's taken.
local function generatePlateForOfficer(Player)
    local metadata = Player.PlayerData.metadata
    local badge = metadata and metadata.badgeNumber
    if badge ~= nil then
        local candidate = (tostring(badge):upper():gsub('[^A-Z0-9]', ''))
        if #candidate >= 1 and #candidate <= 8 and not plateExists(candidate) then return candidate end
    end
    return generatePlate()
end

------------------------------------------------------------
-- Fleet accounting
------------------------------------------------------------

local function countModel(garageKey, key)
    return MySQL.scalar.await('SELECT COUNT(*) FROM player_vehicles WHERE garage = ? AND LOWER(vehicle) = ?', { garageKey, key }) or 0
end

local function countOut(garageKey, citizenid)
    return MySQL.scalar.await('SELECT COUNT(*) FROM player_vehicles WHERE garage = ? AND citizenid = ? AND state = 0', { garageKey, citizenid }) or 0
end

--- [lowercase model] = number of fleet units registered in the garage, whatever state they are in.
local function countAllModels(garageKey)
    local rows = MySQL.query.await('SELECT vehicle FROM player_vehicles WHERE garage = ?', { garageKey }) or {}
    local counts = {}
    for _, row in ipairs(rows) do
        local key = tostring(row.vehicle):lower()
        counts[key] = (counts[key] or 0) + 1
    end
    return counts
end

--- An issued unit that will not be spawned goes straight into the fleet, it is never left flagged out.
local function releaseClaim(claim)
    MySQL.update.await('UPDATE player_vehicles SET state = 1 WHERE plate = ? AND garage = ? AND state = 0', { claim.plate, claim.garageKey })
end

------------------------------------------------------------
-- Catalog
------------------------------------------------------------

local function buildCatalog(Player)
    local job = Player.PlayerData.job
    local grade = job.grade.level
    local fleet = getFleet()
    local counts = countAllModels(fleet.garageKey)

    local vehicles, usedCategory = {}, {}
    for _, vehicle in ipairs(fleet.vehicles) do
        if vehicle.department == job.name then
            local inFleet = counts[vehicle.key] or 0
            usedCategory[vehicle.category] = true
            vehicles[#vehicles + 1] = {
                model = vehicle.model,
                label = vehicle.label,
                category = vehicle.category,
                department = vehicle.department,
                description = vehicle.description,
                seats = vehicle.seats,
                price = vehicle.price,
                minGrade = vehicle.minGrade,
                rankLabel = rankLabel(vehicle.department, vehicle.minGrade),
                allowed = grade >= vehicle.minGrade,
                presets = vehicle.presets,
                defaultPreset = vehicle.defaultPreset,
                fleetCount = inFleet,
                fleetMax = Config.MaxFleetPerModel,
                fleetFull = inFleet >= Config.MaxFleetPerModel,
            }
        end
    end

    if #vehicles == 0 then return fail(Lang:t('error.no_fleet')) end

    local categories = {}
    for _, category in ipairs(fleet.categories) do
        if usedCategory[category.key] then categories[#categories + 1] = category end
    end

    local presets = {}
    for key, preset in pairs(Config.ExtrasPresets) do
        presets[key] = { label = preset.label, description = preset.description }
    end

    -- the client only ever learns the id and label of a bay, the coordinates stay on the server
    local spawnLocations = {}
    for index, location in ipairs(Config.SpawnLocations) do
        spawnLocations[#spawnLocations + 1] = { id = index, label = location.label }
    end

    return {
        success = true,
        categories = categories,
        vehicles = vehicles,
        presets = presets,
        spawnLocations = spawnLocations,
        player = { grade = grade, rank = job.grade.name, department = job.label },
        limits = {
            maxOut = Config.MaxOutPerOfficer,
            outCount = countOut(fleet.garageKey, Player.PlayerData.citizenid),
        },
    }
end

QBCore.Functions.CreateCallback('qb-policevehicleshop:server:getCatalog', function(source, cb)
    local src = source
    if throttled(src, 'catalog', Config.RequestCooldownMs) then return cb(fail(Lang:t('error.busy'))) end

    local Player, reason = getOfficer(src)
    if not Player then return cb(fail(reason)) end

    local ok, result = pcall(buildCatalog, Player)
    if not ok then
        print(('[qb-policevehicleshop] catalog failed for %s: %s'):format(tostring(src), tostring(result)))
        return cb(fail(Lang:t('error.generic')))
    end
    cb(result)
end)

------------------------------------------------------------
-- Issuing a vehicle
------------------------------------------------------------

--- Validates the request, charges the officer, registers the unit and stores a claim to spawn it. `ctx` lets the caller
--- undo the charge and release the per-model lock if anything below throws.
local function issueVehicle(src, data, ctx)
    if type(data) ~= 'table' then return fail(Lang:t('error.invalid_vehicle')) end

    local Player, reason = getOfficer(src)
    if not Player then return fail(reason) end

    -- model: a string that names a fleet vehicle of this officer's department
    if type(data.model) ~= 'string' or #data.model > 64 then return fail(Lang:t('error.invalid_vehicle')) end
    local fleet = getFleet()
    local vehicle = fleet.byModel[data.model:lower()]
    local job = Player.PlayerData.job
    if not vehicle or vehicle.department ~= job.name then return fail(Lang:t('error.invalid_vehicle')) end

    if job.grade.level < vehicle.minGrade then
        return fail(Lang:t('error.rank', { rank = rankLabel(vehicle.department, vehicle.minGrade) }))
    end

    -- spawn location: an integer index into Config.SpawnLocations
    local spawnIndex = toInt(data.spawnIndex)
    local spawn = spawnIndex and Config.SpawnLocations[spawnIndex] or nil
    if not spawn then return fail(Lang:t('error.invalid_location')) end

    -- preset: one of the keys this vehicle offers, or the vehicle's default
    local presetKey = vehicle.defaultPreset
    if data.preset ~= nil then
        local offered = false
        if type(data.preset) == 'string' then
            for _, key in ipairs(vehicle.presets) do
                if key == data.preset then offered = true end
            end
        end
        if not offered then return fail(Lang:t('error.invalid_options')) end
        presetKey = data.preset
    end

    local livery = sanitizeLivery(data.livery)
    local overrides = sanitizeExtras(data.extras)
    if livery == false or overrides == false then return fail(Lang:t('error.invalid_options')) end

    -- cooldown, only attempts that reach the checks below start it
    local now = os.time()
    local last = lastIssueAt[src]
    if last and (now - last) < Config.PurchaseCooldownSeconds then
        return fail(Lang:t('error.cooldown', { seconds = Config.PurchaseCooldownSeconds - (now - last) }))
    end

    -- one registration per model at a time, so two officers cannot both pass the fleet cap check
    if modelBusy[vehicle.key] then return fail(Lang:t('error.busy')) end
    modelBusy[vehicle.key] = true
    ctx.modelKey = vehicle.key

    -- a unit that was issued earlier and never spawned is returned before another one is registered
    local pending = claims[src]
    if pending then
        claims[src] = nil
        releaseClaim(pending)
    end

    local garageKey = fleet.garageKey
    local citizenid = Player.PlayerData.citizenid

    if countOut(garageKey, citizenid) >= Config.MaxOutPerOfficer then return fail(Lang:t('error.max_out')) end
    if countModel(garageKey, vehicle.key) >= Config.MaxFleetPerModel then return fail(Lang:t('error.fleet_full')) end
    if not bayIsFree(spawn.coords) then return fail(Lang:t('error.bay_blocked')) end

    local account = Config.PaymentAccount
    if vehicle.price > 0 and (Player.Functions.GetMoney(account) or 0) < vehicle.price then
        return fail(Lang:t('error.no_funds'))
    end

    -- everything the unit is registered with is built before any money moves
    local extras = Config.ResolvePresetExtras(presetKey) or {}
    for id, enabled in pairs(overrides) do extras[id] = enabled end
    local mods = { modLivery = livery }
    if next(extras) ~= nil then mods.extras = extras end

    local plate = generatePlateForOfficer(Player)
    if not plate then return fail(Lang:t('error.purchase_failed')) end
    local encodedMods = json.encode(mods)

    lastIssueAt[src] = now

    -- charge first, register second, and give the money back if the registration does not go through
    if vehicle.price > 0 then
        if not Player.Functions.RemoveMoney(account, vehicle.price, 'police-vehicle-purchase') then
            return fail(Lang:t('error.no_funds'))
        end
        ctx.refund = function()
            Player.Functions.AddMoney(account, vehicle.price, 'police-vehicle-refund')
        end
    end

    local registered = false
    local ok, result = pcall(function()
        return MySQL.transaction.await({
            {
                'INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, garage, fuel, engine, body, state) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                { Player.PlayerData.license, citizenid, vehicle.model, GetHashKey(vehicle.model), encodedMods, plate, garageKey, 100, 1000, 1000, 0 },
            },
        })
    end)
    registered = ok and result == true

    if not registered then
        print(('[qb-policevehicleshop] could not register %s (%s) for %s: %s'):format(vehicle.model, plate, citizenid, tostring(result)))
        if ctx.refund then
            ctx.refund()
            ctx.refund = nil
        end
        return fail(Lang:t('error.purchase_failed'))
    end

    -- the unit is registered and paid for from here on, so nothing below may take the money back
    local paid = ctx.refund
    ctx.refund = nil

    -- the garage can register a unit of the same model at the same moment; whoever ends up over the cap undoes theirs
    if countModel(garageKey, vehicle.key) > Config.MaxFleetPerModel then
        MySQL.update.await('DELETE FROM player_vehicles WHERE plate = ? AND garage = ? AND state = 0', { plate, garageKey })
        if paid then paid() end
        return fail(Lang:t('error.fleet_full'))
    end

    claims[src] = {
        plate = plate,
        model = vehicle.model,
        vehType = vehicle.vehType,
        coords = spawn.coords,
        mods = mods,
        garageKey = garageKey,
        expires = os.time() + Config.ClaimSeconds,
    }

    print(('[qb-policevehicleshop] %s was issued %s [%s] for $%d'):format(citizenid, vehicle.model, plate, vehicle.price))

    local message = vehicle.price > 0
        and Lang:t('success.purchased_paid', { price = vehicle.price })
        or Lang:t('success.purchased')
    return { success = true, message = message, plate = plate }
end

QBCore.Functions.CreateCallback('qb-policevehicleshop:server:purchase', function(source, cb, data)
    local src = source
    if issueBusy[src] or throttled(src, 'issue', Config.RequestCooldownMs) then
        return cb(fail(Lang:t('error.busy')))
    end

    issueBusy[src] = true
    local ctx = {}
    local ok, result = pcall(issueVehicle, src, data, ctx)
    issueBusy[src] = nil
    if ctx.modelKey then modelBusy[ctx.modelKey] = nil end

    if not ok then
        print(('[qb-policevehicleshop] issue failed for %s: %s'):format(tostring(src), tostring(result)))
        if ctx.refund then ctx.refund() end
        return cb(fail(Lang:t('error.generic')))
    end
    cb(result)
end)

------------------------------------------------------------
-- Delivery
------------------------------------------------------------

--- Spawns the unit this officer was just issued. The model, plate, mods and position all come from the claim, the only
--- thing the client sends is the plate it expects. Returns the network id and the mods, or false and a message (the
--- unit then waits in the garage).
local function deliverClaim(src, claim)
    if claim.expires < os.time() then
        releaseClaim(claim)
        return false, Lang:t('error.spawn_failed')
    end

    local Player = getOfficer(src)
    if not Player or not bayIsFree(claim.coords) then
        releaseClaim(claim)
        return false, Lang:t('error.spawn_failed')
    end

    local spot = claim.coords
    local veh = CreateVehicleServerSetter(GetHashKey(claim.model), claim.vehType, spot.x, spot.y, spot.z, spot.w)
    if not veh or veh == 0 then
        releaseClaim(claim)
        return false, Lang:t('error.spawn_failed')
    end

    SetVehicleNumberPlateText(veh, claim.plate)
    return NetworkGetNetworkIdFromEntity(veh), claim.mods
end

QBCore.Functions.CreateCallback('qb-policevehicleshop:server:spawnPurchased', function(source, cb, plate)
    local src = source
    local claim = claims[src]
    if not claim or normalizePlate(plate) ~= normalizePlate(claim.plate) then
        return cb(false, Lang:t('error.no_claim'))
    end
    claims[src] = nil -- a claim can be spawned exactly once

    local ok, netId, mods = pcall(deliverClaim, src, claim)
    if not ok then
        print(('[qb-policevehicleshop] delivery failed for %s: %s'):format(tostring(src), tostring(netId)))
        releaseClaim(claim)
        return cb(false, Lang:t('error.spawn_failed'))
    end

    -- on a failed delivery deliverClaim returns false and the message in the second slot
    if not netId then return cb(false, mods) end
    cb(netId, mods)
end)

-- A claim the client never used (crash, closed game, a tampered client) is returned to the fleet.
CreateThread(function()
    while true do
        Wait(10000)
        local now = os.time()
        local expired = {}
        for src, claim in pairs(claims) do
            if claim.expires < now then expired[#expired + 1] = { src = src, claim = claim } end
        end
        for _, item in ipairs(expired) do
            if claims[item.src] == item.claim then
                claims[item.src] = nil
                releaseClaim(item.claim)
            end
        end
    end
end)
