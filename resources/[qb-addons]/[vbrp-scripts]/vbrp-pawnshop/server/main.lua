local QBCore = exports['qb-core']:GetCoreObject()

-- ----------------------------------------------------------------------------
--  Helpers
-- ----------------------------------------------------------------------------

local function logSale(src, title, description)
    if not Config.Logging or not Config.Logging.enabled or not Config.Logging.webhook or Config.Logging.webhook == '' then
        return
    end

    PerformHttpRequest(Config.Logging.webhook, function() end, 'POST', json.encode({
        username = Config.Logging.username or 'Pawn Shop',
        embeds = {{
            title = title,
            description = description,
            color = 5793266,
        }},
    }), { ['Content-Type'] = 'application/json' })
end

--- Build the list of items the player currently holds that the pawn shop buys.
--- Returns a sorted array ready for the NUI.
local function getSellable(Player)
    local result = {}
    if not Player or not Config.Items then return result end

    for name, cfg in pairs(Config.Items) do
        local item = Player.Functions.GetItemByName(name)
        local amount = item and (item.amount or 0) or 0
        if amount > 0 then
            result[#result + 1] = {
                item     = name,
                label    = cfg.label or name,
                amount   = amount,
                price    = math.floor(tonumber(cfg.price) or 0),
                category = cfg.category or 'Other',
            }
        end
    end

    table.sort(result, function(a, b)
        return (a.label or a.item) < (b.label or b.item)
    end)

    return result
end

--- Validate a single-item sale. Returns ok, dataOrMessage
local function validateSale(Player, itemName, amount)
    if type(itemName) ~= 'string' or itemName == '' then
        return false, 'Invalid item.'
    end

    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then
        return false, 'Quantity must be at least 1.'
    end

    local maxQty = (Config.Shop and Config.Shop.maxSellQuantity) or 100
    if amount > maxQty then
        return false, 'That quantity is too high.'
    end

    local cfg = Config.Items and Config.Items[itemName]
    if not cfg then
        return false, 'That item cannot be sold here.'
    end

    local price = math.floor(tonumber(cfg.price) or 0)
    if price <= 0 then
        return false, 'Invalid item price.'
    end

    local item = Player.Functions.GetItemByName(itemName)
    local held = item and (item.amount or 0) or 0
    if held < amount then
        return false, 'You do not have enough of that item.'
    end

    return true, {
        amount = amount,
        price  = price,
        total  = amount * price,
        cfg    = cfg,
        label  = cfg.label or itemName,
    }
end

--- SECURITY: the seller must be standing at the pawn shop ped (Config.Ped.coords)
local function nearPawnShop(src)
    local c = Config.Ped and Config.Ped.coords
    if not c then return true end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - vector3(c.x, c.y, c.z)) <= 15.0
end

-- ----------------------------------------------------------------------------
--  Callbacks (called from client)
-- ----------------------------------------------------------------------------

--- Return the player's current sellable inventory for the NUI.
QBCore.Functions.CreateCallback('vbrp-pawnshop:server:getInventory', function(src, cb)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then
        cb({})
        return
    end
    cb(getSellable(Player))
end)

--- Sell one item type (partial or full stack).
QBCore.Functions.CreateCallback('vbrp-pawnshop:server:sellItem', function(src, cb, itemName, amount)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then
        cb({ ok = false, message = 'Player not found.' })
        return
    end
    if not nearPawnShop(src) then
        cb({ ok = false, message = 'You are too far from the pawn shop.' })
        return
    end

    local ok, sale = validateSale(Player, itemName, amount)
    if not ok then
        cb({ ok = false, message = sale })
        return
    end

    -- Re-check right before removal (anti-dupe race)
    local live = Player.Functions.GetItemByName(itemName)
    if not live or (live.amount or 0) < sale.amount then
        cb({ ok = false, message = 'You do not have enough of that item.' })
        return
    end

    if not Player.Functions.RemoveItem(itemName, sale.amount) then
        cb({ ok = false, message = 'Could not remove the item.' })
        return
    end

    local account = (Config.Shop and Config.Shop.payoutAccount) or 'cash'
    Player.Functions.AddMoney(account, sale.total, 'pawn-shop-sale')

    TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[itemName], 'remove', sale.amount)

    logSale(src, 'Pawn Shop Sale',
        ('Player: %s\nCitizenID: %s\nItem: %s\nQuantity: %s\nUnit Price: $%s\nPayout: $%s'):format(
            GetPlayerName(src) or 'Unknown',
            Player.PlayerData.citizenid or 'Unknown',
            sale.label,
            sale.amount,
            sale.price,
            sale.total
        )
    )

    cb({
        ok      = true,
        message = ('Sold %sx %s for $%s.'):format(sale.amount, sale.label, sale.total),
        payout  = sale.total,
    })
end)

--- Sell every sellable item the player is carrying.
QBCore.Functions.CreateCallback('vbrp-pawnshop:server:sellAll', function(src, cb)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then
        cb({ ok = false, message = 'Player not found.' })
        return
    end
    if not nearPawnShop(src) then
        cb({ ok = false, message = 'You are too far from the pawn shop.' })
        return
    end

    local entries = getSellable(Player)
    if #entries == 0 then
        cb({ ok = false, message = 'You have nothing to sell.' })
        return
    end

    local total = 0
    local soldTypes = 0
    local lines = {}
    local maxQty = (Config.Shop and Config.Shop.maxSellQuantity) or 100
    local account = (Config.Shop and Config.Shop.payoutAccount) or 'cash'

    for _, entry in ipairs(entries) do
        local live = Player.Functions.GetItemByName(entry.item)
        if live and (live.amount or 0) > 0 then
            local amount = math.min(math.floor(live.amount), maxQty)
            local price  = math.floor(tonumber(Config.Items[entry.item].price) or 0)

            if amount > 0 and price > 0 then
                if Player.Functions.RemoveItem(entry.item, amount) then
                    local value = amount * price
                    total = total + value
                    soldTypes = soldTypes + 1
                    lines[#lines + 1] = ('%sx %s = $%s'):format(amount, entry.label, value)

                    TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[entry.item], 'remove', amount)
                end
            end
        end
    end

    if total <= 0 then
        cb({ ok = false, message = 'You have nothing to sell.' })
        return
    end

    Player.Functions.AddMoney(account, total, 'pawn-shop-sell-all')

    logSale(src, 'Pawn Shop Sell All',
        ('Player: %s\nCitizenID: %s\n%s\nTotal: $%s'):format(
            GetPlayerName(src) or 'Unknown',
            Player.PlayerData.citizenid or 'Unknown',
            table.concat(lines, '\n'),
            total
        )
    )

    cb({
        ok      = true,
        message = ('Sold %s item type(s) for $%s.'):format(soldTypes, total),
        payout  = total,
    })
end)
