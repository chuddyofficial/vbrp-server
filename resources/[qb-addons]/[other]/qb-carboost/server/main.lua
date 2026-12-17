local QBCore = exports['qb-core']:GetCoreObject()

local cooldowns = {} -- [citizenid] = os.time()
local boostedPlates = {} -- [citizenid] = { [plate] = true } -- in-memory cache of carboost_plates, loaded at boot
local activeBoosts = {} -- [source] = os.time() the boost terminal was opened via the item; consumed by completeBoost

AddEventHandler('playerDropped', function()
    activeBoosts[source] = nil
end)

local function loadBoostedPlates()
    local rows = MySQL.query.await('SELECT citizenid, plate FROM carboost_plates')
    if not rows then return end
    for _, row in ipairs(rows) do
        boostedPlates[row.citizenid] = boostedPlates[row.citizenid] or {}
        boostedPlates[row.citizenid][row.plate] = true
    end
end

CreateThread(function()
    loadBoostedPlates()
end)

QBCore.Functions.CreateUseableItem('boostkit', function(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return end

    local now = os.time()
    local last = cooldowns[Player.PlayerData.citizenid]
    if last and (now - last) < Config.Cooldown then
        Player.Functions.Notify('You need to lay low before boosting again.', 'error')
        return
    end

    activeBoosts[source] = now
    TriggerClientEvent('qb-carboost:client:use', source)
end)

QBCore.Functions.CreateUseableItem('keyforger', function(source)
    TriggerClientEvent('qb-carboost:client:useForger', source)
end)

QBCore.Commands.Add('giveboostkit', 'Give a boosting tablet + keyforger set (Admin Only)', { { name = 'id', help = 'Player ID' } }, false, function(source, args)
    local id = tonumber(args[1])
    local player = QBCore.Functions.GetPlayer(id)
    if not player then
        QBCore.Functions.Notify(source, 'Player not found.', 'error')
        return
    end

    exports['qb-inventory']:AddItem(id, 'boostkit', 1, nil, {}, 'giveboostkit')
    exports['qb-inventory']:AddItem(id, 'keyforger', 1, nil, {}, 'giveboostkit')
    QBCore.Functions.Notify(id, 'You received a boosting tablet and a keyforger.', 'success')
end, 'admin')

QBCore.Commands.Add('checkboosted', 'List all currently boosted (unclaimed) vehicles (Admin Only)', {}, false, function(source)
    CreateThread(function()
        local rows = MySQL.query.await('SELECT citizenid, plate, boosted_at FROM carboost_plates ORDER BY boosted_at DESC')
        if not rows or #rows == 0 then
            QBCore.Functions.Notify(source, 'No boosted vehicles on record.', 'primary')
            return
        end
        for _, row in ipairs(rows) do
            local age = os.time() - row.boosted_at
            QBCore.Functions.Notify(source, ('%s - CID %s - %ds ago'):format(row.plate, row.citizenid, age), 'primary', 8000)
        end
    end)
end, 'admin')

RegisterNetEvent('qb-carboost:server:completeBoost', function(netId, plate)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    if type(netId) ~= 'number' or type(plate) ~= 'string' then return end

    -- a boost only counts if this player opened the terminal via the kit, and not impossibly fast or stale
    local startedAt = activeBoosts[src]
    activeBoosts[src] = nil -- single use, even if a later check below rejects it
    local citizenid = Player.PlayerData.citizenid
    local now = os.time()
    if not startedAt then return end
    local elapsed = now - startedAt
    if elapsed < Config.MinBoostSeconds or elapsed > Config.MaxBoostSeconds then return end

    if (exports['qb-inventory']:GetItemCount(src, 'boostkit') or 0) < 1 then return end

    if cooldowns[citizenid] and (now - cooldowns[citizenid]) < Config.Cooldown then
        Player.Functions.Notify('You need to lay low before boosting again.', 'error')
        return
    end

    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return end
    if QBCore.Functions.GetPlate(vehicle) ~= plate then return end

    -- only unoccupied-by-players cars, and never one the player owns
    local driver = GetPedInVehicleSeat(vehicle, -1)
    if driver ~= 0 and IsPedAPlayer(driver) then return end
    if MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ? AND citizenid = ? LIMIT 1', { plate, citizenid }) then
        Player.Functions.Notify('You can\'t boost your own car.', 'error')
        return
    end

    local pos = GetEntityCoords(GetPlayerPed(src))
    local vehPos = GetEntityCoords(vehicle)
    if #(pos - vehPos) > (Config.MaxDistance + 5.0) then return end -- server-side sanity check with slack for latency

    cooldowns[citizenid] = now

    local amount = math.random(Config.PayoutMin, Config.PayoutMax)
    Player.Functions.AddMoney('cash', amount, 'car-boost')
    Player.Functions.Notify(('You boosted the car and cleared $%d before ditching it.'):format(amount), 'success')

    -- unlock the car so it can be driven off once a key is forged for it
    SetVehicleDoorsLocked(vehicle, 1)

    boostedPlates[citizenid] = boostedPlates[citizenid] or {}
    boostedPlates[citizenid][plate] = true
    MySQL.query.await(
        'INSERT INTO carboost_plates (citizenid, plate, boosted_at) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE boosted_at = VALUES(boosted_at)',
        { citizenid, plate, now }
    )

    if math.random(1, 100) <= Config.DispatchChance and GetResourceState('ps-dispatch') == 'started' then
        TriggerClientEvent('qb-carboost:client:triggerDispatch', src)
    end
end)

RegisterNetEvent('qb-carboost:server:forgeKey', function(netId, plate)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local citizenid = Player.PlayerData.citizenid
    if not (boostedPlates[citizenid] and boostedPlates[citizenid][plate]) then
        Player.Functions.Notify('This isn\'t a car you\'ve boosted.', 'error')
        return
    end

    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return end
    if QBCore.Functions.GetPlate(vehicle) ~= plate then return end

    local pos = GetEntityCoords(GetPlayerPed(src))
    local vehPos = GetEntityCoords(vehicle)
    if #(pos - vehPos) > (Config.MaxDistance + 5.0) then return end

    if GetResourceState('qb-vehiclekeys') ~= 'started' then
        Player.Functions.Notify('The key system is unavailable right now.', 'error')
        return
    end

    if not exports['qb-inventory']:RemoveItem(src, 'keyforger', 1, nil, 'qb-carboost:forgekey') then
        Player.Functions.Notify('You don\'t have a keyforger.', 'error')
        return
    end

    boostedPlates[citizenid][plate] = nil
    MySQL.rawExecute.await('DELETE FROM carboost_plates WHERE citizenid = ? AND plate = ?', { citizenid, plate })

    exports['qb-vehiclekeys']:GiveKeys(src, plate)
    Player.Functions.Notify('You forged a working key for the car.', 'success')
end)
