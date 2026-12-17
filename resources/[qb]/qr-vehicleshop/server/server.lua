local QBCore = exports['qb-core']:GetCoreObject()

local buying = {} -- [source] = true while a purchase is being processed
local pendingProps = {} -- [source] = { plate, expires }: the one props upload a fresh purchase is allowed to make

AddEventHandler('playerDropped', function()
    local src = source
    buying[src] = nil
    pendingProps[src] = nil
end)

-- Generate unique plate
local function GeneratePlate()
    local plate = QBCore.Shared.RandomInt(1) ..
        QBCore.Shared.RandomStr(2) .. QBCore.Shared.RandomInt(3) .. QBCore.Shared.RandomStr(2)
    local result = MySQL.scalar.await('SELECT plate FROM player_vehicles WHERE plate = ?', { plate })
    if result then
        return GeneratePlate()
    else
        return plate:upper()
    end
end

--- The only place a price comes from. The client's price is never used.
--- A model listed in Config.Vehicles is sold at that price; otherwise it must be a qb-core shared vehicle that is
--- marked for sale (shop ~= 'none') with a positive price.
---@return number|nil price
local function GetSalePrice(model)
    for key, entry in pairs(Config.Vehicles) do
        if type(entry) == 'table' and (entry.model or key) == model then
            local price = math.floor(tonumber(entry.price) or 0)
            return price > 0 and price or nil
        end
    end

    local shared = QBCore.Shared.Vehicles[model]
    if shared and shared.shop ~= 'none' then
        local price = math.floor(tonumber(shared.price) or 0)
        return price > 0 and price or nil
    end
    return nil
end

-- Buy vehicle
RegisterNetEvent('qr-vehicleshop:server:buyVehicle', function(model)
    if not Config.Enabled then return end
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(model) ~= 'string' then return end
    if buying[src] then return end

    model = model:lower()
    local vehiclePrice = GetSalePrice(model)
    if not vehiclePrice then return end

    -- must actually be at the dealership
    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    if #(GetEntityCoords(ped) - vector3(Config.PedLocation.x, Config.PedLocation.y, Config.PedLocation.z)) > Config.MaxShopDistance then return end

    if Player.PlayerData.money.cash < vehiclePrice then
        TriggerClientEvent('QBCore:Notify', src, 'Not enough money!', 'error')
        return
    end

    buying[src] = true

    if not Player.Functions.RemoveMoney('cash', vehiclePrice, 'vehicle-purchase-' .. model) then
        buying[src] = nil
        TriggerClientEvent('QBCore:Notify', src, 'Not enough money!', 'error')
        return
    end

    local plate = GeneratePlate()

    -- The vehicle is handed over outside the dealership, so it is recorded as out (state 0). Recording it as stored (1)
    -- would let the owner also take a second copy out of the garage.
    local id = MySQL.insert.await(
        'INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, state, garage) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        {
            Player.PlayerData.license,
            Player.PlayerData.citizenid,
            model,
            GetHashKey(model),
            '{}',
            plate,
            0,
            Config.DefaultGarage
        })

    if not id then
        -- nothing was delivered, so give the money back
        Player.Functions.AddMoney('cash', vehiclePrice, 'vehicle-purchase-refund')
        buying[src] = nil
        TriggerClientEvent('QBCore:Notify', src, 'The purchase could not be completed. You were not charged.', 'error')
        return
    end

    pendingProps[src] = { plate = plate, expires = os.time() + 60 }
    buying[src] = nil
    TriggerClientEvent('qr-vehicleshop:client:successfulBuy', src, model, plate)
end)


-- Generate plate callback
RegisterNetEvent('qr-vehicleshop:server:generatePlate', function()
    local src = source
    local plate = GeneratePlate()
    TriggerClientEvent('qr-vehicleshop:client:receivePlate', src, plate)
end)

-- Saves the delivered vehicle's properties. Only accepted once, for the plate that was just bought.
RegisterNetEvent('qr-vehicleshop:server:setVehicleOwned', function(plate, props)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(props) ~= 'table' then return end

    local pending = pendingProps[src]
    if not pending or pending.plate ~= plate or pending.expires < os.time() then return end
    pendingProps[src] = nil

    local encoded = json.encode(props)
    if not encoded or #encoded > Config.MaxPropsBytes then return end

    MySQL.update('UPDATE player_vehicles SET mods = ? WHERE plate = ? AND citizenid = ?', {
        encoded,
        plate,
        Player.PlayerData.citizenid
    })
end)
