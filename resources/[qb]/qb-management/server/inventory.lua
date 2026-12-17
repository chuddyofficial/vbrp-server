local function getStashName(orgType, orgName)
    return 'boss_' .. orgName
end

-- qb-inventory only populates its in-memory Inventories table once a stash has been opened this
-- session (exports.GetInventory does not lazy-load from the DB, and AddItem silently no-ops on an
-- unloaded stash). Read/write the `inventories` table directly so the dashboard and purchase-order
-- fulfillment both work even for a stash nobody has opened yet, without popping the stash UI open
-- as a side effect (which calling exports.OpenInventory server-side would do).
local function getStashItems(stashName)
    local cached = exports['qb-inventory']:GetInventory(stashName)
    if cached and cached.items then return cached.items end

    local row = MySQL.single.await('SELECT items FROM inventories WHERE identifier = ?', { stashName })
    if not row or not row.items then return {} end
    local ok, items = pcall(json.decode, row.items)
    return ok and items or {}
end

-- Adds `amount` of `itemName` to a stash's first free slot, whether or not it's currently
-- loaded in qb-inventory's memory. Mirrors the in-memory shape qb-inventory itself would produce.
local function addItemToStash(stashName, itemName, amount)
    local cached = exports['qb-inventory']:GetInventory(stashName)
    if cached then
        return exports['qb-inventory']:AddItem(stashName, itemName, amount)
    end

    local itemInfo = QBCore.Shared.Items[itemName:lower()]
    if not itemInfo then return false end

    local items = getStashItems(stashName)
    local existingSlot = nil
    local maxSlot = 0
    for slotIndex, slot in pairs(items) do
        if slotIndex > maxSlot then maxSlot = slotIndex end
        if slot and slot.name == itemName then existingSlot = slotIndex end
    end

    if existingSlot then
        items[existingSlot].amount = items[existingSlot].amount + amount
    else
        items[maxSlot + 1] = {
            name = itemInfo.name,
            amount = amount,
            info = {},
            label = itemInfo.label,
            description = itemInfo.description or '',
            weight = itemInfo.weight,
            type = itemInfo.type,
            unique = itemInfo.unique,
            useable = itemInfo.useable,
            image = itemInfo.image,
            slot = maxSlot + 1,
        }
    end

    MySQL.query.await(
        'INSERT INTO inventories (identifier, items) VALUES (?, ?) ON DUPLICATE KEY UPDATE items = ?',
        { stashName, json.encode(items), json.encode(items) })
    return true
end

QBCore.Functions.CreateCallback('qb-management:server:getInventoryOverview', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb(nil) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'inventory') then return cb(nil) end

    local stashName = getStashName(data.orgType, data.orgName)
    local stashItems = getStashItems(stashName)

    local tracked = MySQL.query.await('SELECT * FROM mgmt_inventory_items WHERE org_type = ? AND org_name = ?', { data.orgType, data.orgName })
    local trackedByName = {}
    for _, item in ipairs(tracked) do trackedByName[item.item_name] = item end

    local currentStock = {}
    local lowStock = {}
    for _, slot in pairs(stashItems) do
        if slot and slot.name then
            currentStock[#currentStock + 1] = { name = slot.name, label = slot.label, amount = slot.amount }
            local threshold = trackedByName[slot.name] and trackedByName[slot.name].low_stock_threshold or Config.Inventory.defaultLowStockThreshold
            if slot.amount <= threshold then
                lowStock[#lowStock + 1] = { name = slot.name, label = slot.label, amount = slot.amount, threshold = threshold }
            end
        end
    end

    local popular = MySQL.query.await(
        'SELECT item_name, times_sold FROM mgmt_inventory_items WHERE org_type = ? AND org_name = ? ORDER BY times_sold DESC LIMIT 5',
        { data.orgType, data.orgName })

    cb({ currentStock = currentStock, lowStock = lowStock, popular = popular })
end)

QBCore.Functions.CreateCallback('qb-management:server:setLowStockThreshold', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'inventory') then return cb({ success = false, message = Lang:t('error.access') }) end

    local threshold = tonumber(data.threshold)
    if not threshold or threshold < 0 then return cb({ success = false, message = Lang:t('error.amount') }) end

    MySQL.insert.await(
        'INSERT INTO mgmt_inventory_items (org_type, org_name, item_name, low_stock_threshold) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE low_stock_threshold = ?',
        { data.orgType, data.orgName, data.itemName, threshold, threshold })

    cb({ success = true, message = Lang:t('success.thresholdSet') })
end)

-- Purchase orders

QBCore.Functions.CreateCallback('qb-management:server:requestPurchase', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({ success = false, message = Lang:t('error.access') }) end

    local quantity = tonumber(data.quantity)
    if not data.itemName or not quantity or quantity <= 0 then return cb({ success = false, message = Lang:t('error.amount') }) end

    local tracked = MySQL.single.await('SELECT * FROM mgmt_inventory_items WHERE org_type = ? AND org_name = ? AND item_name = ?',
        { data.orgType, data.orgName, data.itemName })
    local unitCost = tracked and tonumber(tracked.unit_cost) or 0
    -- SECURITY: only items with a configured cost, and a sane quantity (no free/unbounded stock)
    if type(data.itemName) ~= 'string' or unitCost <= 0 then return cb({ success = false, message = Lang:t('error.error') }) end
    quantity = math.min(math.floor(quantity), 1000)
    if quantity <= 0 then return cb({ success = false, message = Lang:t('error.amount') }) end

    MySQL.insert.await(
        'INSERT INTO mgmt_purchase_orders (org_type, org_name, requested_by, item_name, quantity, unit_cost) VALUES (?, ?, ?, ?, ?, ?)',
        { data.orgType, data.orgName, Player.PlayerData.citizenid, data.itemName, quantity, unitCost })

    LogActivity(data.orgType, data.orgName, string.format('%s requested %sx %s', GetPlayerName(src), quantity, data.itemName))
    cb({ success = true, message = Lang:t('success.purchaseRequested') })
end)

QBCore.Functions.CreateCallback('qb-management:server:getPurchaseOrders', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({}) end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(created_at) * 1000 as created_ms FROM mgmt_purchase_orders WHERE org_type = ? AND org_name = ? ORDER BY created_at DESC LIMIT 50',
        { data.orgType, data.orgName })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:resolvePurchaseOrder', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'inventory') then return cb({ success = false, message = Lang:t('error.access') }) end

    local order = MySQL.single.await('SELECT * FROM mgmt_purchase_orders WHERE id = ? AND org_type = ? AND org_name = ? AND status = ?',
        { tonumber(data.orderId), data.orgType, data.orgName, 'pending' })
    if not order then return cb({ success = false, message = Lang:t('error.error') }) end

    local approve = data.approve == true
    -- SECURITY: client-supplied quantity ignored; use the quantity stored on the order
    local newQuantity = order.quantity

    if approve then
        if (tonumber(order.unit_cost) or 0) <= 0 then return cb({ success = false, message = Lang:t('error.error') }) end
        local totalCost = newQuantity * order.unit_cost
        if totalCost > 0 then
            local ok = ApplyLedgerTransaction(data.orgType, data.orgName, 'checking', -totalCost, 'purchase',
                'Supplies: ' .. order.item_name, Player.PlayerData.citizenid)
            if not ok then return cb({ success = false, message = Lang:t('error.money') }) end
        end

        local stashName = getStashName(data.orgType, data.orgName)
        addItemToStash(stashName, order.item_name, newQuantity)

        MySQL.update.await('UPDATE mgmt_purchase_orders SET status = ?, quantity = ?, resolved_by = ?, resolved_at = NOW() WHERE id = ?',
            { 'fulfilled', newQuantity, Player.PlayerData.citizenid, order.id })
        LogActivity(data.orgType, data.orgName, string.format('Purchase order approved: %sx %s', newQuantity, order.item_name))
    else
        MySQL.update.await('UPDATE mgmt_purchase_orders SET status = ?, resolved_by = ?, resolved_at = NOW() WHERE id = ?',
            { 'rejected', Player.PlayerData.citizenid, order.id })
    end

    cb({ success = true, message = Lang:t(approve and 'success.purchaseApproved' or 'success.purchaseRejected') })
end)
