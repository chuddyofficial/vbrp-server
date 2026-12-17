local QBCore = exports['qb-core']:GetCoreObject()

local priceOverrides = {}   -- [lowercase model] = price set in game with /setvehicleprice
local catalog = {}          -- sorted list of sellable vehicles
local catalogByModel = {}   -- [lowercase model] = entry
local categoryById = {}     -- [category id] = Config.Categories entry
local categoryIndex = {}    -- [category id] = display order

local buying = {}           -- [source] = true while a purchase is being processed
local testDrives = {}       -- [source] = { entity, expires }
local lastTestDrive = {}    -- [citizenid] = os.time()

for index, category in ipairs(Config.Categories) do
    categoryById[category.id] = category
    categoryIndex[category.id] = index
end

------------------------------------------------------------
-- Database
------------------------------------------------------------

local function setupDatabase()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_dealer_prices` (
            `model` VARCHAR(50) NOT NULL,
            `price` INT NOT NULL,
            `updated_by` VARCHAR(50) DEFAULT NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`model`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_vehicle_loans` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `plate` VARCHAR(15) NOT NULL,
            `citizenid` VARCHAR(50) NOT NULL,
            `model` VARCHAR(50) NOT NULL,
            `price` INT NOT NULL,
            `down_payment` INT NOT NULL,
            `interest_rate` DECIMAL(6,4) NOT NULL,
            `total_owed` INT NOT NULL,
            `payment_amount` INT NOT NULL,
            `payments_total` INT NOT NULL,
            `payments_left` INT NOT NULL,
            `balance` INT NOT NULL,
            `next_due` INT NOT NULL,
            `missed` INT NOT NULL DEFAULT 0,
            `status` ENUM('active','paid','repossessed') NOT NULL DEFAULT 'active',
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `status_due` (`status`, `next_due`),
            KEY `citizenid` (`citizenid`),
            KEY `plate` (`plate`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
end

------------------------------------------------------------
-- Catalog and pricing
------------------------------------------------------------

local function roundTo(value, step)
    if step <= 1 then return math.floor(value + 0.5) end
    return math.floor(value / step + 0.5) * step
end

--- Price of a vehicle, see the order described in config.lua.
local function computePrice(lowerModel, shared, category)
    if priceOverrides[lowerModel] then return priceOverrides[lowerModel] end
    if Config.PriceOverrides[lowerModel] then return Config.PriceOverrides[lowerModel] end

    local price = (tonumber(shared.price) or 0)
        * (Config.ClassMultiplier[category.id] or 1.0)
        * (Config.RarityMultiplier[Config.Rarity[lowerModel] or 'common'] or 1.0)

    local bounds = Config.ClassBounds[category.id]
    if bounds then price = math.max(bounds[1], math.min(bounds[2], price)) end

    return roundTo(price, Config.PriceRounding)
end

local function buildCatalog()
    local bySource = {}
    for _, category in ipairs(Config.Categories) do
        for _, source in ipairs(category.sources) do bySource[source] = category end
    end

    local list, byModel = {}, {}
    for model, shared in pairs(QBCore.Shared.Vehicles) do
        local category = bySource[shared.category]
        local lowerModel = model:lower()
        if category and not category.hidden and not Config.HiddenModels[lowerModel] and (not Config.AddonOnly or shared.addon) then
            if shared.shop ~= 'none' or category.includeNoShop or Config.ForceInclude[lowerModel] then
                local price = computePrice(lowerModel, shared, category)
                if price and price > 0 then
                    local entry = {
                        model = model,
                        name = (shared.name and shared.name ~= '') and shared.name or model,
                        brand = shared.brand or '',
                        category = category.id,
                        price = price,
                        type = shared.type or 'automobile',
                        rarity = Config.Rarity[lowerModel],
                    }
                    list[#list + 1] = entry
                    byModel[lowerModel] = entry
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.category ~= b.category then return categoryIndex[a.category] < categoryIndex[b.category] end
        if a.price ~= b.price then return a.price < b.price end
        return a.name < b.name
    end)

    catalog, catalogByModel = list, byModel
end

local function playerCanSee(Player, categoryId)
    local category = categoryById[categoryId]
    if not category or category.hidden then return false end
    if not category.restrict then return true end

    local jobType = Player.PlayerData.job and Player.PlayerData.job.type
    for _, allowed in ipairs(category.restrict.jobTypes or {}) do
        if allowed == jobType then return true end
    end
    return false
end

local function findEntry(model)
    if type(model) ~= 'string' then return nil end
    return catalogByModel[model:lower()]
end

exports('GetVehiclePrice', function(model)
    local entry = findEntry(model)
    return entry and entry.price or nil
end)

CreateThread(function()
    setupDatabase()
    local rows = MySQL.query.await('SELECT model, price FROM vbrp_dealer_prices') or {}
    for _, row in ipairs(rows) do priceOverrides[row.model:lower()] = row.price end
    buildCatalog()
    print(('[vbrp-dealership] catalog ready: %d vehicles, %d price overrides from the database'):format(#catalog, #rows))
end)

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function nearDealer(src)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    local dealer = Config.Dealer.coords
    return #(GetEntityCoords(ped) - vector3(dealer.x, dealer.y, dealer.z)) <= Config.MaxShopDistance
end

local function normalizePlate(plate)
    if type(plate) ~= 'string' then return nil end
    return (plate:gsub('%s+', ''):upper())
end

local function generatePlate()
    while true do
        local plate = QBCore.Shared.RandomInt(1) .. QBCore.Shared.RandomStr(2) .. QBCore.Shared.RandomInt(3) .. QBCore.Shared.RandomStr(2)
        plate = plate:upper()
        if not MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ? LIMIT 1', { plate }) then
            return plate
        end
    end
end

local function validColor(id)
    for _, color in ipairs(Config.Colors) do
        if color.id == id then return true end
    end
    return false
end

local function deleteWorldVehicle(plate)
    local wanted = normalizePlate(plate)
    for _, veh in ipairs(GetAllVehicles()) do
        if normalizePlate(GetVehicleNumberPlateText(veh)) == wanted then
            DeleteEntity(veh)
        end
    end
end

local function findFreeSpawn()
    local vehicles = GetAllVehicles()
    for _, point in ipairs(Config.Delivery.spawnPoints) do
        local free = true
        for _, veh in ipairs(vehicles) do
            if #(GetEntityCoords(veh) - vector3(point.x, point.y, point.z)) < 3.5 then
                free = false
                break
            end
        end
        if free then return point end
    end
    return nil
end

local function notify(src, message, kind)
    TriggerClientEvent('QBCore:Notify', src, message, kind or 'primary')
end

------------------------------------------------------------
-- Catalog callback
------------------------------------------------------------

QBCore.Functions.CreateCallback('vbrp-dealership:server:getCatalog', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or not nearDealer(source) then return cb(nil) end

    local vehicles, used = {}, {}
    for _, entry in ipairs(catalog) do
        if playerCanSee(Player, entry.category) then
            vehicles[#vehicles + 1] = entry
            used[entry.category] = true
        end
    end

    -- only categories that have something to sell (with addon-only stock the bikes, boats, aircraft... would be empty tabs)
    local categories = {}
    for _, category in ipairs(Config.Categories) do
        if playerCanSee(Player, category.id) and used[category.id] then
            categories[#categories + 1] = { id = category.id, label = category.label }
        end
    end

    cb({
        categories = categories,
        vehicles = vehicles,
        colors = Config.Colors,
        statRefs = Config.StatRefs,
        previewTypes = Config.Showroom.previewTypes,
        testDrive = Config.TestDrive.enabled and { time = Config.TestDrive.time } or nil,
        money = { cash = Player.PlayerData.money.cash, bank = Player.PlayerData.money.bank },
        accounts = Config.PayAccounts,
        finance = Config.Finance.Enabled and {
            minPrice = Config.Finance.MinPrice,
            downOptions = Config.Finance.DownPaymentOptions,
            terms = Config.Finance.Terms,
            intervalHours = Config.Finance.PaymentIntervalHours,
            maxMissed = Config.Finance.MaxMissedPayments,
        } or nil,
    })
end)

------------------------------------------------------------
-- Purchase
------------------------------------------------------------

local function fail(cb, message)
    cb({ success = false, message = message })
end

QBCore.Functions.CreateCallback('vbrp-dealership:server:purchase', function(source, cb, data)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(data) ~= 'table' then return fail(cb, 'Something went wrong.') end
    if buying[src] then return fail(cb, 'A purchase is already in progress.') end
    if not nearDealer(src) then return fail(cb, 'You are too far from the dealership.') end

    local entry = findEntry(data.model)
    if not entry or not playerCanSee(Player, entry.category) then return fail(cb, 'That vehicle is not available.') end

    local account = data.account
    if not Config.PayAccounts[account] then return fail(cb, 'Choose how you want to pay.') end

    local color = tonumber(data.color)
    if color and not validColor(color) then color = nil end

    local citizenid = Player.PlayerData.citizenid
    if Config.MaxOwnedVehicles > 0 then
        local owned = MySQL.scalar.await('SELECT COUNT(*) FROM player_vehicles WHERE citizenid = ?', { citizenid }) or 0
        if owned >= Config.MaxOwnedVehicles then return fail(cb, 'You already own the maximum number of vehicles.') end
    end

    -- work out exactly what is charged now, and what is owed later
    local method = data.method
    local dueNow, quote
    if method == 'full' then
        dueNow = entry.price
    elseif method == 'finance' then
        if not Config.Finance.Enabled then return fail(cb, 'Financing is not available.') end
        if entry.price < Config.Finance.MinPrice then return fail(cb, 'This vehicle is too cheap to finance.') end

        local active = MySQL.scalar.await("SELECT COUNT(*) FROM vbrp_vehicle_loans WHERE citizenid = ? AND status = 'active'", { citizenid }) or 0
        if active >= Config.Finance.MaxActiveLoans then
            return fail(cb, ('You can only have %d active loans.'):format(Config.Finance.MaxActiveLoans))
        end

        quote = Finance.Quote(entry.price, tonumber(data.term), tonumber(data.down))
        if not quote then return fail(cb, 'Invalid financing option.') end
        dueNow = quote.down
    else
        return fail(cb, 'Choose how you want to pay.')
    end

    if (Player.PlayerData.money[account] or 0) < dueNow then
        return fail(cb, ('Not enough money in your %s account.'):format(account == 'cash' and 'cash' or 'bank'))
    end

    buying[src] = true
    if not Player.Functions.RemoveMoney(account, dueNow, 'vehicle-purchase-' .. entry.model) then
        buying[src] = nil
        return fail(cb, 'Payment failed.')
    end

    -- where the vehicle ends up
    local vehicleType = entry.type
    local garage = Config.Delivery.garageByType[vehicleType] or Config.Delivery.garage
    local spawnPoint
    if Config.Delivery.spawn and Config.Delivery.spawnTypes[vehicleType] then
        spawnPoint = findFreeSpawn()
    end
    local state = spawnPoint and 0 or 1

    local plate = generatePlate()
    local mods = { plate = plate }
    if color then mods.color1 = color; mods.color2 = color end

    local now = os.time()
    local nextDue = now + Config.Finance.PaymentIntervalHours * 3600

    local queries = {
        {
            'INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, state, garage, balance, paymentamount, paymentsleft, financetime) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            {
                Player.PlayerData.license, citizenid, entry.model, GetHashKey(entry.model), json.encode(mods), plate, state, garage,
                quote and quote.totalOwed or 0, quote and quote.payment or 0, quote and quote.payments or 0, quote and nextDue or 0,
            },
        },
    }
    if quote then
        queries[#queries + 1] = {
            'INSERT INTO vbrp_vehicle_loans (plate, citizenid, model, price, down_payment, interest_rate, total_owed, payment_amount, payments_total, payments_left, balance, next_due) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            { plate, citizenid, entry.model, quote.price, quote.down, quote.rate, quote.totalOwed, quote.payment, quote.payments, quote.payments, quote.totalOwed, nextDue },
        }
    end

    -- the vehicle and its loan are written together or not at all
    if not MySQL.transaction.await(queries) then
        Player.Functions.AddMoney(account, dueNow, 'vehicle-purchase-refund')
        buying[src] = nil
        return fail(cb, 'The purchase could not be completed. You were not charged.')
    end

    local delivered = false
    if spawnPoint then
        local veh = CreateVehicleServerSetter(GetHashKey(entry.model), vehicleType, spawnPoint.x, spawnPoint.y, spawnPoint.z, spawnPoint.w)
        if veh and veh ~= 0 then
            SetVehicleNumberPlateText(veh, plate)
            delivered = true
            TriggerClientEvent('vbrp-dealership:client:delivered', src, NetworkGetNetworkIdFromEntity(veh), plate, color,
                { x = spawnPoint.x, y = spawnPoint.y, z = spawnPoint.z })
        else
            -- could not spawn it: it is in the garage instead, never lost
            print(('[vbrp-dealership] could not spawn %s (%s) at the delivery point; it was placed in the %s garage instead'):format(entry.model, plate, garage))
            MySQL.update.await('UPDATE player_vehicles SET state = 1 WHERE plate = ?', { plate })
        end
    elseif Config.Delivery.spawn and Config.Delivery.spawnTypes[vehicleType] then
        print(('[vbrp-dealership] every delivery point was occupied; %s (%s) was placed in the %s garage'):format(entry.model, plate, garage))
    end

    print(('[vbrp-dealership] %s bought %s (%s) for $%d via %s, due now $%d'):format(citizenid, entry.model, plate, entry.price, method, dueNow))
    buying[src] = nil

    local label = entry.brand ~= '' and (entry.brand .. ' ' .. entry.name) or entry.name
    local message = delivered
        and ('Purchase complete: %s. It is waiting at the delivery spot (marked on your map), plate %s.'):format(label, plate)
        or ('Purchase complete: %s. It is stored in your garage, plate %s.'):format(label, plate)
    cb({ success = true, message = message, delivered = delivered, plate = plate })
end)

------------------------------------------------------------
-- Test drive
------------------------------------------------------------

local function endTestDrive(src, notifyClient)
    local drive = testDrives[src]
    if not drive then return end
    testDrives[src] = nil
    if DoesEntityExist(drive.entity) then DeleteEntity(drive.entity) end
    if notifyClient then TriggerClientEvent('vbrp-dealership:client:testDriveEnded', src) end
end

QBCore.Functions.CreateCallback('vbrp-dealership:server:testDrive', function(source, cb, model)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Config.TestDrive.enabled or not Player or not nearDealer(src) then return cb(nil) end
    if testDrives[src] then return cb({ success = false, message = 'You are already on a test drive.' }) end

    local entry = findEntry(model)
    if not entry or not playerCanSee(Player, entry.category) or not Config.Delivery.spawnTypes[entry.type] then
        return cb({ success = false, message = 'That vehicle cannot be test driven.' })
    end

    local citizenid = Player.PlayerData.citizenid
    local last = lastTestDrive[citizenid]
    if last and (os.time() - last) < Config.TestDrive.cooldown then
        return cb({ success = false, message = 'Please wait before another test drive.' })
    end

    local spot = Config.TestDrive.coords
    local veh = CreateVehicleServerSetter(GetHashKey(entry.model), entry.type, spot.x, spot.y, spot.z, spot.w)
    if not veh or veh == 0 then return cb({ success = false, message = 'The vehicle could not be prepared.' }) end

    local plate = 'TEST' .. math.random(100, 999)
    SetVehicleNumberPlateText(veh, plate)
    lastTestDrive[citizenid] = os.time()
    testDrives[src] = { entity = veh, expires = os.time() + Config.TestDrive.time + 5 }

    -- server-side backstop: the vehicle is removed even if the client never reports back
    SetTimeout((Config.TestDrive.time + 5) * 1000, function() endTestDrive(src, true) end)

    cb({ success = true, netId = NetworkGetNetworkIdFromEntity(veh), plate = plate, time = Config.TestDrive.time })
end)

RegisterNetEvent('vbrp-dealership:server:endTestDrive', function()
    endTestDrive(source, false)
end)

------------------------------------------------------------
-- Loans
------------------------------------------------------------

local function mirrorLoan(plate, balance, payment, left, nextDue)
    MySQL.update('UPDATE player_vehicles SET balance = ?, paymentamount = ?, paymentsleft = ?, financetime = ? WHERE plate = ?',
        { balance, payment, left, nextDue, plate })
end

--- Impounds a vehicle whose loan went unpaid. It is removed from the world, set to state 2 and recorded in the MDT
--- impound ledger (when ps-mdt is running) so police and the owner can see why it is gone.
local function repossess(loan)
    MySQL.update.await("UPDATE vbrp_vehicle_loans SET status = 'repossessed' WHERE id = ?", { loan.id })
    MySQL.update.await('UPDATE player_vehicles SET state = 2, depotprice = 0 WHERE plate = ? AND citizenid = ?', { loan.plate, loan.citizenid })
    deleteWorldVehicle(loan.plate)

    if GetResourceState('ps-mdt') == 'started' then
        pcall(function()
            local vehicleId = MySQL.scalar.await('SELECT id FROM player_vehicles WHERE plate = ? LIMIT 1', { loan.plate })
            if not vehicleId then return end
            local active = MySQL.scalar.await("SELECT id FROM mdt_impound WHERE vehicleid = ? AND status = 'active' LIMIT 1", { vehicleId })
            if active then return end
            MySQL.insert.await("INSERT INTO mdt_impound (vehicleid, status, plate, reason, fee, fee_paid, officer_name, time) VALUES (?, 'active', ?, ?, ?, 0, ?, ?)",
                { vehicleId, loan.plate, 'Repossessed: missed loan payments', loan.balance, 'Vehicle Finance', os.time() })
        end)
    end

    local Player = QBCore.Functions.GetPlayerByCitizenId(loan.citizenid)
    if Player then
        notify(Player.PlayerData.source, ('Your vehicle %s was repossessed for missed loan payments.'):format(loan.plate), 'error')
    end
    print(('[vbrp-dealership] repossessed %s (%s), balance $%d'):format(loan.plate, loan.citizenid, loan.balance))
end

local function processLoan(loan, now)
    local Player = QBCore.Functions.GetPlayerByCitizenId(loan.citizenid)
    if not Player then return end -- payments are only taken while the owner is online, so nobody is penalised for being away

    local src = Player.PlayerData.source
    local amount = math.min(loan.payment_amount, loan.balance)

    -- claim the payment first so two checks can never bill the same instalment twice
    local claimed = MySQL.update.await('UPDATE vbrp_vehicle_loans SET next_due = ? WHERE id = ? AND next_due = ? AND status = ?',
        { now + Config.Finance.RetryHours * 3600, loan.id, loan.next_due, 'active' })
    if not claimed or claimed < 1 then return end

    if Player.Functions.RemoveMoney(Config.Finance.PaymentAccount, amount, 'vehicle-loan-payment') then
        local balance = loan.balance - amount
        local left = loan.payments_left - 1
        if balance <= 0 or left <= 0 then
            MySQL.update.await("UPDATE vbrp_vehicle_loans SET status = 'paid', balance = 0, payments_left = 0, missed = 0 WHERE id = ?", { loan.id })
            mirrorLoan(loan.plate, 0, 0, 0, 0)
            notify(src, ('Final payment of $%d made. %s is paid off.'):format(amount, loan.plate), 'success')
        else
            local nextDue = now + Config.Finance.PaymentIntervalHours * 3600
            MySQL.update.await('UPDATE vbrp_vehicle_loans SET balance = ?, payments_left = ?, next_due = ?, missed = 0 WHERE id = ?', { balance, left, nextDue, loan.id })
            mirrorLoan(loan.plate, balance, loan.payment_amount, left, nextDue)
            notify(src, ('Loan payment of $%d made for %s. %d payment(s) left.'):format(amount, loan.plate, left), 'success')
        end
    else
        local missed = loan.missed + 1
        MySQL.update.await('UPDATE vbrp_vehicle_loans SET missed = ? WHERE id = ?', { missed, loan.id })
        if missed >= Config.Finance.MaxMissedPayments then
            loan.missed = missed
            repossess(loan)
        else
            notify(src, ('Loan payment of $%d for %s failed. Keep funds in your bank (%d of %d missed).'):format(amount, loan.plate, missed, Config.Finance.MaxMissedPayments), 'error')
        end
    end
end

CreateThread(function()
    Wait(15000) -- let the database setup finish
    while true do
        local now = os.time()
        local due = MySQL.query.await("SELECT * FROM vbrp_vehicle_loans WHERE status = 'active' AND next_due <= ? ORDER BY next_due ASC LIMIT 50", { now }) or {}
        for _, loan in ipairs(due) do
            local ok, err = pcall(processLoan, loan, now)
            if not ok then print(('[vbrp-dealership] loan %d failed to process: %s'):format(loan.id, tostring(err))) end
        end
        Wait(Config.Finance.CheckIntervalSeconds * 1000)
    end
end)

QBCore.Functions.CreateCallback('vbrp-dealership:server:getLoans', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or not nearDealer(source) then return cb({}) end

    local rows = MySQL.query.await("SELECT plate, model, price, payment_amount, payments_left, payments_total, balance, next_due, missed FROM vbrp_vehicle_loans WHERE citizenid = ? AND status = 'active' ORDER BY id DESC",
        { Player.PlayerData.citizenid }) or {}
    for _, row in ipairs(rows) do
        local shared = QBCore.Shared.Vehicles[row.model]
        row.name = shared and shared.name or row.model
    end
    cb(rows)
end)

QBCore.Functions.CreateCallback('vbrp-dealership:server:payOff', function(source, cb, plate)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(plate) ~= 'string' or not nearDealer(src) then return fail(cb, 'Something went wrong.') end

    local loan = MySQL.single.await("SELECT * FROM vbrp_vehicle_loans WHERE plate = ? AND citizenid = ? AND status = 'active'", { plate, Player.PlayerData.citizenid })
    if not loan then return fail(cb, 'No active loan for that vehicle.') end
    if (Player.PlayerData.money[Config.Finance.PaymentAccount] or 0) < loan.balance then
        return fail(cb, ('You need $%d in your %s account to pay this off.'):format(loan.balance, Config.Finance.PaymentAccount))
    end

    -- the conditional update is the lock: the loan can only be closed once
    local closed = MySQL.update.await("UPDATE vbrp_vehicle_loans SET status = 'paid', balance = 0, payments_left = 0 WHERE id = ? AND status = 'active'", { loan.id })
    if not closed or closed < 1 then return fail(cb, 'This loan was already closed.') end

    if not Player.Functions.RemoveMoney(Config.Finance.PaymentAccount, loan.balance, 'vehicle-loan-payoff') then
        MySQL.update.await("UPDATE vbrp_vehicle_loans SET status = 'active', balance = ?, payments_left = ? WHERE id = ?", { loan.balance, loan.payments_left, loan.id })
        return fail(cb, 'Payment failed.')
    end

    mirrorLoan(loan.plate, 0, 0, 0, 0)
    cb({ success = true, message = ('Loan paid off: $%d. %s is yours outright.'):format(loan.balance, loan.plate) })
end)

------------------------------------------------------------
-- Admin commands
------------------------------------------------------------

local function findShared(model)
    for key, shared in pairs(QBCore.Shared.Vehicles) do
        if key:lower() == model:lower() then return key, shared end
    end
end

QBCore.Commands.Add('setvehicleprice', 'Set a dealership vehicle price (Admin Only)', {
    { name = 'model', help = 'Vehicle spawn name' },
    { name = 'price', help = 'Price in dollars' },
}, true, function(source, args)
    local key = findShared(args[1] or '')
    local price = math.floor(tonumber(args[2]) or 0)
    if not key then return notify(source, 'Unknown vehicle model.', 'error') end
    if price < 1 or price > Config.MaxPrice then return notify(source, ('Price must be between 1 and %d.'):format(Config.MaxPrice), 'error') end

    local Player = QBCore.Functions.GetPlayer(source)
    MySQL.query.await('INSERT INTO vbrp_dealer_prices (model, price, updated_by) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE price = VALUES(price), updated_by = VALUES(updated_by)',
        { key:lower(), price, Player and Player.PlayerData.citizenid or 'console' })
    priceOverrides[key:lower()] = price
    buildCatalog()
    notify(source, ('%s is now $%d.'):format(key, price), 'success')
end, 'admin')

QBCore.Commands.Add('resetvehicleprice', 'Remove an in-game price override (Admin Only)', {
    { name = 'model', help = 'Vehicle spawn name' },
}, true, function(source, args)
    local key = findShared(args[1] or '')
    if not key then return notify(source, 'Unknown vehicle model.', 'error') end

    MySQL.query.await('DELETE FROM vbrp_dealer_prices WHERE model = ?', { key:lower() })
    priceOverrides[key:lower()] = nil
    buildCatalog()
    local entry = catalogByModel[key:lower()]
    notify(source, entry and ('%s is back to $%d.'):format(key, entry.price) or (key .. ' reset (not sold at the dealership).'), 'success')
end, 'admin')

QBCore.Commands.Add('vehicleprice', 'Show a vehicle\'s dealership price (Admin Only)', {
    { name = 'model', help = 'Vehicle spawn name' },
}, true, function(source, args)
    local key = findShared(args[1] or '')
    if not key then return notify(source, 'Unknown vehicle model.', 'error') end

    local entry = catalogByModel[key:lower()]
    if not entry then return notify(source, key .. ' is not sold at the dealership.', 'error') end
    local origin = priceOverrides[key:lower()] and 'set in game' or (Config.PriceOverrides[key:lower()] and 'config_prices.lua' or 'calculated')
    notify(source, ('%s: $%d (%s)'):format(key, entry.price, origin))
end, 'admin')

------------------------------------------------------------
-- Cleanup
------------------------------------------------------------

AddEventHandler('playerDropped', function()
    local src = source
    buying[src] = nil
    endTestDrive(src, false)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for src in pairs(testDrives) do endTestDrive(src, false) end
end)
