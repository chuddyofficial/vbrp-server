local Plates = {}

-- Callbacks

local function isOnDutyLeo(src)
    local Player = QBCore.Functions.GetPlayer(src)
    return Player and Player.PlayerData.job.type == 'leo' and Player.PlayerData.job.onduty or false, Player
end

local function clamp(value, min, max)
    value = tonumber(value) or min
    return math.max(min, math.min(max, value))
end

QBCore.Functions.CreateCallback('police:GetImpoundedVehicles', function(source, cb)
    if not isOnDutyLeo(source) then return cb({}) end
    local vehicles = {}
    MySQL.query('SELECT * FROM player_vehicles WHERE state = ?', { 2 }, function(result)
        if result[1] then
            vehicles = result
        end
        cb(vehicles)
    end)
end)

QBCore.Functions.CreateCallback('police:server:IsPlateFlagged', function(_, cb, plate)
    local retval = false
    if Plates and Plates[plate] then
        if Plates[plate].isflagged then
            retval = true
        end
    end
    cb(retval)
end)

-- On-scene vehicle inspection tool: reports registration owner + flag status.
QBCore.Functions.CreateCallback('qb-policejob:server:inspectVehicle', function(source, cb, plate)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return cb(nil) end
    if not plate then return cb(nil) end

    local row = MySQL.single.await('SELECT citizenid FROM player_vehicles WHERE plate = ?', { plate })
    local ownerName = nil
    if row and row.citizenid then
        local ownerRow = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ?', { row.citizenid })
        if ownerRow then
            local charinfo = json.decode(ownerRow.charinfo)
            ownerName = charinfo.firstname .. ' ' .. charinfo.lastname
        end
    end

    local flagged = Plates[plate] and Plates[plate].isflagged or false
    local flagReason = flagged and Plates[plate].reason or nil

    cb({ owner = ownerName, flagged = flagged, flagReason = flagReason })
end)

-- Events

RegisterNetEvent('heli:server:spotlight', function(state)
    local serverID = source
    local P = QBCore.Functions.GetPlayer(serverID)
    if not P or (P.PlayerData.job.type ~= 'leo' and P.PlayerData.job.type ~= 'ems') then return end
    TriggerClientEvent('heli:client:spotlight', -1, serverID, state)
end)

-- Keep ps-mdt's impound ledger in step with the legacy impound path. ps-mdt only adopts orphaned state-2 vehicles at
-- its own start, so without this a vehicle impounded here is missing from the MDT lot view until the next restart.
local function recordInMdt(vehicleId, plate, officerName, fee)
    if GetResourceState('ps-mdt') ~= 'started' then return end
    pcall(function()
        local active = MySQL.scalar.await("SELECT id FROM mdt_impound WHERE vehicleid = ? AND status = 'active' LIMIT 1", { vehicleId })
        if active then return end
        MySQL.insert.await("INSERT INTO mdt_impound (vehicleid, status, plate, reason, fee, fee_paid, officer_name, time) VALUES (?, 'active', ?, ?, ?, 0, ?, ?)",
            { vehicleId, plate, 'Impounded via police job menu', fee, officerName, os.time() })
    end)
end

local function closeInMdt(plate, officerName)
    if GetResourceState('ps-mdt') ~= 'started' then return end
    pcall(function()
        MySQL.update.await("UPDATE mdt_impound SET status = 'released', released_at = ?, released_by_name = ? WHERE plate = ? AND status = 'active'",
            { os.time(), officerName, plate })
    end)
end

RegisterNetEvent('police:server:Impound', function(plate, fullImpound, price, body, engine, fuel)
    local src = source
    local onDutyLeo, Player = isOnDutyLeo(src)
    if not onDutyLeo or type(plate) ~= 'string' then return end

    -- depot fee is capped server-side; it was previously whatever the client sent
    price = clamp(price, 0, Config.MaxImpoundFee or 10000)
    body = clamp(body, 0, 1000)
    engine = clamp(engine, 0, 1000)
    fuel = clamp(fuel, 0, 100)

    local vehicle = MySQL.single.await('SELECT id, state FROM player_vehicles WHERE plate = ?', { plate })
    if not vehicle then return end

    if not fullImpound then
        MySQL.update.await('UPDATE player_vehicles SET state = ?, depotprice = ?, body = ?, engine = ?, fuel = ? WHERE plate = ?', { 0, price, body, engine, fuel, plate })
        TriggerClientEvent('QBCore:Notify', src, Lang:t('info.vehicle_taken_depot', { price = price }))
    else
        MySQL.update.await('UPDATE player_vehicles SET state = ?, body = ?, engine = ?, fuel = ? WHERE plate = ?', { 2, body, engine, fuel, plate })
        recordInMdt(vehicle.id, plate, Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname, price)
        TriggerClientEvent('QBCore:Notify', src, Lang:t('info.vehicle_seized'))
    end
end)

RegisterNetEvent('police:server:TakeOutImpound', function(plate, garage)
    local src = source
    local onDutyLeo, Player = isOnDutyLeo(src)
    if not onDutyLeo or type(plate) ~= 'string' then return end

    local targetCoords = Config.Locations['impound'][garage]
    if not targetCoords then return end
    if #(GetEntityCoords(GetPlayerPed(src)) - targetCoords) > 10.0 then return end

    -- only vehicles that are actually impounded; this must not be a way to flip any plate back to "out"
    local changed = MySQL.update.await('UPDATE player_vehicles SET state = ? WHERE plate = ? AND state = ?', { 0, plate, 2 })
    if not changed or changed < 1 then return end

    closeInMdt(plate, Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname)
    TriggerClientEvent('QBCore:Notify', src, Lang:t('success.impound_vehicle_removed'), 'success')
end)

RegisterNetEvent('police:server:FlaggedPlateTriggered', function(coords, plate)
    local Caller = QBCore.Functions.GetPlayer(source)
    if not Caller or Caller.PlayerData.job.type ~= 'leo' or type(plate) ~= 'string' or #plate > 12 then return end
    for _, Player in pairs(QBCore.Functions.GetQBPlayers()) do
        if Player then
            if (Player.PlayerData.job.name == 'lspd' and Player.PlayerData.job.onduty) then
                local veh_plate = plate:upper()
                local message = Lang:t('info.flagged_vehicle_radar', { plate = veh_plate })
                TriggerClientEvent('police:client:policeAlert', Player.PlayerData.source, coords, message)
            end
        end
    end
end)

-- Commands

QBCore.Commands.Add('flagplate', Lang:t('commands.flagplate'), { { name = 'plate', help = Lang:t('info.plate_number') }, { name = 'reason', help = Lang:t('info.flag_reason') } }, true, function(source, args)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if Player.PlayerData.job.type == 'leo' and Player.PlayerData.job.onduty then
        local reason = {}
        for i = 2, #args, 1 do
            reason[#reason + 1] = args[i]
        end
        Plates[args[1]:upper()] = {
            isflagged = true,
            reason = table.concat(reason, ' ')
        }
        TriggerClientEvent('QBCore:Notify', src, Lang:t('info.vehicle_flagged', { vehicle = args[1]:upper(), reason = table.concat(reason, ' ') }))
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.on_duty_police_only'), 'error')
    end
end)

QBCore.Commands.Add('unflagplate', Lang:t('commands.unflagplate'), { { name = 'plate', help = Lang:t('info.plate_number') } }, true, function(source, args)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if Player.PlayerData.job.type == 'leo' and Player.PlayerData.job.onduty then
        if Plates and Plates[args[1]:upper()] then
            if Plates[args[1]:upper()].isflagged then
                Plates[args[1]:upper()].isflagged = false
                TriggerClientEvent('QBCore:Notify', src, Lang:t('info.unflag_vehicle', { vehicle = args[1]:upper() }))
            else
                TriggerClientEvent('QBCore:Notify', src, Lang:t('error.vehicle_not_flag'), 'error')
            end
        else
            TriggerClientEvent('QBCore:Notify', src, Lang:t('error.vehicle_not_flag'), 'error')
        end
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.on_duty_police_only'), 'error')
    end
end)

QBCore.Commands.Add('plateinfo', Lang:t('commands.plateinfo'), { { name = 'plate', help = Lang:t('info.plate_number') } }, true, function(source, args)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if Player.PlayerData.job.type == 'leo' and Player.PlayerData.job.onduty then
        if Plates and Plates[args[1]:upper()] then
            if Plates[args[1]:upper()].isflagged then
                TriggerClientEvent('QBCore:Notify', src, Lang:t('success.vehicle_flagged', { plate = args[1]:upper(), reason = Plates[args[1]:upper()].reason }), 'success')
            else
                TriggerClientEvent('QBCore:Notify', src, Lang:t('error.vehicle_not_flag'), 'error')
            end
        else
            TriggerClientEvent('QBCore:Notify', src, Lang:t('error.vehicle_not_flag'), 'error')
        end
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.on_duty_police_only'), 'error')
    end
end)
