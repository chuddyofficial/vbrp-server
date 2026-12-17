local QBCore = exports['qb-core']:GetCoreObject()

local Stock = {}      -- Stock[shopId][item] = n
local ShopById = {}
local lastBuy = {}

for _, s in ipairs(Config.Shops) do
    ShopById[s.id] = s
    Stock[s.id] = {}
    local t = Config.ShopTypes[s.type]
    if t then
        for item, d in pairs(t.items) do Stock[s.id][item] = d.max end
    end
end

local function notify(src, msg, typ)
    TriggerClientEvent('QBCore:Notify', src, msg, typ or 'primary')
end

local function isAdmin(src)
    local ok, r = pcall(function() return QBCore.Functions.HasPermission(src, Config.Permission) end)
    return ok and r == true
end

local function nearShop(src, shop)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local p = GetEntityCoords(ped)
    local dx, dy = p.x - shop.coords.x, p.y - shop.coords.y
    return (dx * dx + dy * dy) <= Config.ServerMaxDistance ^ 2 and math.abs(p.z - shop.coords.z) < 6.0
end

local function priceOf(shop, item)
    local base = Config.Prices[item]
    if not base then return nil end
    local t = Config.ShopTypes[shop.type]
    return math.max(1, math.floor(base * (t.mult or 1.0) + 0.5))
end

local function log(msg)
    if not Config.Log then return end
    print('[vbrp-grocery] ' .. msg)
    pcall(function() TriggerEvent('qb-log:server:CreateLog', 'shops', 'Grocery', 'green', msg) end)
end

local function buildShop(src, shop)
    local t = Config.ShopTypes[shop.type]
    local Items = QBCore.Shared.Items
    local list = {}
    for item, d in pairs(t.items) do
        local def = Items[item]
        local price = priceOf(shop, item)
        if def and price then
            list[#list + 1] = {
                item = item, label = def.label, image = def.image or (item .. '.png'), desc = def.description or '',
                price = price, stock = Stock[shop.id][item] or 0, max = d.max,
                cat = d.cat, catLabel = Config.Categories[d.cat] or d.cat,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.cat ~= b.cat then return a.cat < b.cat end
        return a.label < b.label
    end)
    local P = QBCore.Functions.GetPlayer(src)
    return {
        id = shop.id, label = shop.label, typeLabel = t.label, icon = t.icon,
        products = list,
        cash = P and P.PlayerData.money.cash or 0,
        bank = P and P.PlayerData.money.bank or 0,
        maxPer = Config.MaxPerItem,
    }
end

QBCore.Functions.CreateCallback('vbrp-grocery:getShop', function(src, cb, shopId)
    local shop = ShopById[shopId]
    if not shop or not nearShop(src, shop) then return cb(nil) end
    cb(buildShop(src, shop))
end)

RegisterNetEvent('vbrp-grocery:buy', function(shopId, cart, account)
    local src = source
    local shop = ShopById[shopId]
    local Player = QBCore.Functions.GetPlayer(src)
    if not shop or not Player or type(cart) ~= 'table' then return end
    if account ~= 'cash' and account ~= 'bank' then return end

    local now = GetGameTimer()
    if lastBuy[src] and now - lastBuy[src] < Config.BuyGapMs then return end
    lastBuy[src] = now

    local function fail(msg)
        notify(src, msg, 'error')
        TriggerClientEvent('vbrp-grocery:refresh', src, buildShop(src, shop), false, msg)
    end

    if not nearShop(src, shop) then return fail('You are too far from the clerk') end
    local t = Config.ShopTypes[shop.type]

    -- normalise cart: array of { item, qty }
    local lines, total, n = {}, 0, 0
    for _, line in ipairs(cart) do
        if type(line) ~= 'table' then return end
        local item, qty = line.item, math.floor(tonumber(line.qty) or 0)
        if type(item) ~= 'string' or qty < 1 then return end
        if not t.items[item] then return fail('That product is not sold here') end
        if qty > Config.MaxPerItem then return fail('Too many of one product') end
        n = n + 1
        if n > Config.MaxLines then return fail('Too many different products') end
        for _, l in ipairs(lines) do if l.item == item then return end end -- duplicate line
        if qty > (Stock[shop.id][item] or 0) then return fail(('Not enough %s in stock'):format(QBCore.Shared.Items[item] and QBCore.Shared.Items[item].label or item)) end
        local price = priceOf(shop, item)
        if not price or not QBCore.Shared.Items[item] then return fail('Product unavailable') end
        lines[#lines + 1] = { item = item, qty = qty, price = price }
        total = total + price * qty
    end
    if #lines == 0 then return end

    local have = Player.PlayerData.money[account] or 0
    if have < total then return fail(('Not enough %s ($%d needed)'):format(account, total)) end

    -- space check (cumulative adds are verified by AddItem itself, with rollback)
    for _, l in ipairs(lines) do
        local okc, can = pcall(function() return exports['qb-inventory']:CanAddItem(src, l.item, l.qty) end)
        if not okc or not can then return fail('Not enough space in your inventory') end
    end

    if not Player.Functions.RemoveMoney(account, total, 'grocery:' .. shop.id) then
        return fail('Payment failed')
    end

    local added = {}
    local good = true
    for _, l in ipairs(lines) do
        Stock[shop.id][l.item] = Stock[shop.id][l.item] - l.qty
        local ok, res = pcall(function() return exports['qb-inventory']:AddItem(src, l.item, l.qty, false, false, 'vbrp-grocery:' .. shop.id) end)
        if ok and res then
            added[#added + 1] = l
        else
            Stock[shop.id][l.item] = Stock[shop.id][l.item] + l.qty
            good = false
            break
        end
    end

    if not good then
        for _, l in ipairs(added) do
            pcall(function() exports['qb-inventory']:RemoveItem(src, l.item, l.qty, false, 'vbrp-grocery:rollback') end)
            Stock[shop.id][l.item] = Stock[shop.id][l.item] + l.qty
        end
        Player.Functions.AddMoney(account, total, 'grocery:refund')
        return fail('Not enough space in your inventory')
    end

    local parts = {}
    for _, l in ipairs(lines) do parts[#parts + 1] = ('%dx %s'):format(l.qty, l.item) end
    log(('%s (%s) bought %s for $%d [%s] at %s'):format(GetPlayerName(src), Player.PlayerData.citizenid, table.concat(parts, ', '), total, account, shop.id))
    notify(src, ('Purchase complete: $%d paid by %s'):format(total, account), 'success')
    TriggerClientEvent('vbrp-grocery:refresh', src, buildShop(src, shop), true, ('Paid $%d'):format(total))
end)

-- restock loop
CreateThread(function()
    while true do
        Wait(Config.RestockEveryMin * 60000)
        for _, s in ipairs(Config.Shops) do
            local t = Config.ShopTypes[s.type]
            for item, d in pairs(t.items) do
                Stock[s.id][item] = math.min(d.max, (Stock[s.id][item] or 0) + d.restock)
            end
        end
    end
end)

AddEventHandler('playerDropped', function() lastBuy[source] = nil end)

-- ---------------------------------------------------------------------------
--  Staff
-- ---------------------------------------------------------------------------
RegisterCommand(Config.Command, function(src)
    if src == 0 then return end
    if not isAdmin(src) then return notify(src, 'No permission', 'error') end
    local out = {}
    for _, s in ipairs(Config.Shops) do
        local total, cur = 0, 0
        for item, d in pairs(Config.ShopTypes[s.type].items) do total = total + d.max; cur = cur + (Stock[s.id][item] or 0) end
        out[#out + 1] = { id = s.id, label = s.label, type = Config.ShopTypes[s.type].label, pct = total > 0 and math.floor(cur * 100 / total) or 0 }
    end
    TriggerClientEvent('vbrp-grocery:admin', src, out)
end, false)

RegisterNetEvent('vbrp-grocery:adminTp', function(shopId)
    local src = source
    local shop = ShopById[shopId]
    if not shop or not isAdmin(src) then return end
    local ped = GetPlayerPed(src)
    SetEntityCoords(ped, shop.coords.x, shop.coords.y, shop.coords.z + 0.5, false, false, false, false)
end)

RegisterNetEvent('vbrp-grocery:adminRestock', function(shopId)
    local src = source
    local shop = ShopById[shopId]
    if not shop or not isAdmin(src) then return end
    for item, d in pairs(Config.ShopTypes[shop.type].items) do Stock[shop.id][item] = d.max end
    notify(src, shop.label .. ' restocked', 'success')
end)
