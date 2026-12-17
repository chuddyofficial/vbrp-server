local QBCore = exports['qb-core']:GetCoreObject()

local hackCooldowns = {}     -- [citizenid] = os.time() of last hack attempt
local jackAvailable = {}     -- [source] = true while a player is validly connected to Jack (post successful hack)
local hackPending = {}       -- [source] = os.time() the laptop hack was legitimately started (consumed by hackResult)
local stock = {}             -- [itemName] = remaining stock this restock cycle

local function ResetStock()
    stock = {}
    for item, data in pairs(Config.Items) do
        stock[item] = data.stock
    end
end
ResetStock()

if Config.RestockTime and Config.RestockTime > 0 then
    CreateThread(function()
        while true do
            Wait(Config.RestockTime * 1000)
            ResetStock()
            if Config.Debug then print('[qb-blackmarket] Stock restocked') end
        end
    end)
end

local function GetRemainingCooldown(citizenid)
    local last = hackCooldowns[citizenid]
    if not last then return 0 end
    local remaining = Config.Hacking.cooldown - (os.time() - last)
    return remaining > 0 and remaining or 0
end

-- ============================================================
--  HACKING ACCESS
-- ============================================================
QBCore.Functions.CreateUseableItem('darklaptop', function(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return end

    if not Player.Functions.GetItemByName('vpn') then
        TriggerClientEvent('QBCore:Notify', source, 'You need a VPN to connect safely', 'error')
        return
    end

    local remaining = GetRemainingCooldown(Player.PlayerData.citizenid)
    if remaining > 0 then
        TriggerClientEvent('QBCore:Notify', source, ('You need to wait %d minutes before hacking again'):format(math.ceil(remaining / 60)), 'error')
        return
    end

    hackPending[source] = os.time()
    TriggerClientEvent('qb-blackmarket:client:attemptHack', source)
end)

RegisterNetEvent('qb-blackmarket:server:hackResult', function(success)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    -- SECURITY: a result is only accepted for a hack started by using the laptop (flag is consumed here)
    local started = hackPending[src]
    hackPending[src] = nil
    if not started or os.time() - started > 900 then return end

    -- Cooldown always starts, win or lose, to prevent hack-spamming for free ped-location pings
    hackCooldowns[Player.PlayerData.citizenid] = os.time()

    local burnChance = success and Config.Hacking.vpnBurnChance or Config.Hacking.vpnBurnChanceOnFail
    local burned = math.random(1, 100) <= burnChance

    if burned and Player.Functions.GetItemByName('vpn') then
        Player.Functions.RemoveItem('vpn', 1)
        TriggerClientEvent('QBCore:Notify', src, 'Your VPN just burned :/', 'error', 5000)
    end

    if success then
        jackAvailable[src] = true

        if GetResourceState('qb-phone') == 'started' then
            exports['qb-phone']:SendMail(Player.PlayerData.citizenid, {
                sender = 'Lester',
                subject = 'Crazy Jack',
                body = 'Connection secured. Jack\'s current location has been pushed to your GPS.',
            })
            exports['qb-phone']:SendNotification(src, { app = 'mail', title = 'Lester', msg = 'Crazy Jack location sent to your GPS' })
        end

        TriggerClientEvent('qb-blackmarket:Getjacklocation', src)
        TriggerClientEvent('QBCore:Notify', src, 'Check your mail', 'success', 5000)
    else
        TriggerClientEvent('QBCore:Notify', src, 'You lost hacking', 'error', 5000)
    end
end)

-- ============================================================
--  SHOP
-- ============================================================
local MAX_BUY_QUANTITY = 20

RegisterNetEvent('qb-blackmarket:server:buyItem', function(args)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local itemName = args and args.item
    local quantity = args and args.quantity

    local function fail(msg)
        TriggerClientEvent('QBCore:Notify', src, msg, 'error')
        TriggerClientEvent('qb-blackmarket:client:purchaseResult', src, false, msg)
    end

    if not jackAvailable[src] then
        fail('You need to find Jack first')
        return
    end

    quantity = math.floor(tonumber(quantity) or 1)
    if quantity < 1 or quantity > MAX_BUY_QUANTITY then
        fail('Invalid quantity')
        return
    end

    local itemData = Config.Items[itemName]
    if not itemData then
        fail('Jack doesn\'t sell that')
        return
    end

    local itemInfo = QBCore.Shared.Items[itemName]
    if not itemInfo then
        if Config.Debug then print(('[qb-blackmarket] Config.Items references unknown item "%s"'):format(itemName)) end
        return
    end

    local hasStockLimit = itemData.stock ~= nil and itemData.stock >= 0
    if hasStockLimit and (stock[itemName] or 0) < quantity then
        fail('Jack doesn\'t have that much stock')
        return
    end

    if itemData.license and not Player.Functions.HasItem(itemData.license) then
        fail('You don\'t have the right license for that')
        return
    end

    local totalPrice = itemData.price * quantity
    if Player.Functions.GetMoney('cash') < totalPrice then
        fail('You Don\'t Have Enough Cash')
        return
    end

    if not Player.Functions.RemoveMoney('cash', totalPrice, 'blackmarket-purchase') then
        fail('You Don\'t Have Enough Cash')
        return
    end

    if not Player.Functions.AddItem(itemName, quantity) then
        Player.Functions.AddMoney('cash', totalPrice, 'blackmarket-refund')
        fail('You don\'t have space for that')
        return
    end

    if hasStockLimit then
        stock[itemName] = stock[itemName] - quantity
    end

    TriggerClientEvent('inventory:client:ItemBox', src, itemInfo, 'add')
    local msg = ('Bought %dx %s for $%d'):format(quantity, itemInfo.label, totalPrice)
    TriggerClientEvent('QBCore:Notify', src, msg, 'success')
    TriggerClientEvent('qb-blackmarket:client:purchaseResult', src, true, msg, itemName, hasStockLimit and stock[itemName] or -1, Player.Functions.GetMoney('cash'))
end)

RegisterNetEvent('qb-blackmarket:server:requestMenu', function()
    local src = source
    print(('[qb-blackmarket] [server] requestMenu received from source %s, jackAvailable = %s'):format(src, tostring(jackAvailable[src])))

    if not jackAvailable[src] then
        TriggerClientEvent('QBCore:Notify', src, 'You need to find Jack first', 'error')
        return
    end

    local menuItems = {}
    for itemName, itemData in pairs(Config.Items) do
        local itemInfo = QBCore.Shared.Items[itemName]
        if itemInfo then
            local remaining = itemData.stock
            menuItems[#menuItems + 1] = {
                name = itemName,
                label = itemInfo.label,
                description = itemInfo.description,
                image = itemInfo.image,
                weight = itemInfo.weight,
                category = itemData.category or 'Misc',
                price = itemData.price,
                stock = (remaining ~= nil and remaining >= 0) and (stock[itemName] or 0) or -1,
            }
        end
    end

    table.sort(menuItems, function(a, b) return a.label < b.label end)

    print(('[qb-blackmarket] [server] sending openMenu to source %s with %d items'):format(src, #menuItems))

    TriggerClientEvent('qb-blackmarket:client:openMenu', src, {
        header = Config.MenuHeader,
        imageResource = Config.ImageResource,
        imagePath = Config.ImagePath,
        items = menuItems,
    })
end)

AddEventHandler('playerDropped', function()
    jackAvailable[source] = nil
    hackPending[source] = nil
end)

-- ============================================================
--  ADMIN / TESTING
-- ============================================================
-- TESTING ONLY: open to everyone, no permission check. Bypasses the hack entirely.
-- Before going live, re-add a permission gate, e.g.:
--   if not QBCore.Functions.HasPermission(src, 'admin') then return end
-- and register the command with permission 'admin' instead of 'user' below.
-- Was open to every player ('user'), which skipped the whole hack. Admin only now.
QBCore.Commands.Add('adminbreach', 'Bypass the blackmarket hack and get Crazy Jack\'s location (Admin Only)', {}, false, function(source)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    jackAvailable[src] = true
    TriggerClientEvent('qb-blackmarket:Getjacklocation', src)
    TriggerClientEvent('QBCore:Notify', src, 'Breach successful. Jack\'s location has been sent.', 'success', 5000)
end, 'admin')
