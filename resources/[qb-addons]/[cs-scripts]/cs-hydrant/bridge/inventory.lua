-- ═══════════════════════════════════════════
--  INVENTORY BRIDGE (server-only)
-- ═══════════════════════════════════════════
if not IsDuplicityVersion() then return end

Inventory = {}

local function resolveInventory()
    if Config.Inventory ~= "auto" then return Config.Inventory end
    if GetResourceState("ox_inventory") == "started" then return "ox_inventory" end
    if GetResourceState("ps-inventory") == "started" then return "ps-inventory" end
    return "qb-inventory"
end

Inventory.System = resolveInventory()

-- Returns the item table (with .metadata) or nil if the player doesn't have it.
function Inventory.GetItem(src, itemName)
    local ok, result = pcall(function()
        if Inventory.System == "ox_inventory" then
            -- 'count' returns a number (the old code did #number and always errored); 'slots' returns the stacks
            local items = exports.ox_inventory:Search(src, 'slots', itemName)
            if type(items) ~= 'table' or #items == 0 then return nil end
            local item = items[1]
            return { name = itemName, metadata = item.metadata or {}, slot = item.slot }
        elseif Inventory.System == "ps-inventory" then
            local item = exports['ps-inventory']:GetItemByName(src, itemName)
            if not item then return nil end
            return { name = itemName, metadata = item.metadata or item.info or {}, slot = item.slot }
        else
            -- This qb-core has no Player.Functions inventory methods; qb-inventory owns the inventory.
            local item = exports['qb-inventory']:GetItemByName(src, itemName)
            if not item or (item.amount or 1) < 1 then return nil end
            -- info can be a non-table on corrupt rows; callers index .durability, so always hand back a table
            return { name = itemName, metadata = type(item.info) == 'table' and item.info or {}, slot = item.slot }
        end
    end)

    if not ok then
        print(("^1[cs-hydrant] Inventory.GetItem('%s') failed on system '%s': %s^0"):format(itemName, Inventory.System, result))
        return nil
    end

    return result
end

function Inventory.HasItem(src, itemName)
    return Inventory.GetItem(src, itemName) ~= nil
end

-- durability: 0-100, stored in item metadata as "durability"
function Inventory.GetDurability(src, itemName)
    local item = Inventory.GetItem(src, itemName)
    if not item then return nil end
    return item.metadata.durability or 100
end

function Inventory.SetDurability(src, itemName, slot, durability)
    local ok, err = pcall(function()
        if Inventory.System == "ox_inventory" then
            exports.ox_inventory:SetMetadata(src, slot, { durability = durability })
        elseif Inventory.System == "ps-inventory" then
            exports['ps-inventory']:SetItemMetadata(src, slot, { durability = durability })
        else
            local item = exports['qb-inventory']:GetItemBySlot(src, slot)
            if not item or item.name ~= itemName then return end
            local info = item.info or {}
            info.durability = durability
            exports['qb-inventory']:SetItemData(src, itemName, 'info', info, slot)
        end
    end)
    if not ok then
        print(("^1[cs-hydrant] Inventory.SetDurability('%s') failed on system '%s': %s^0"):format(itemName, Inventory.System, err))
    end
end

function Inventory.RemoveItem(src, itemName, slot, count)
    count = count or 1
    local ok, result = pcall(function()
        if Inventory.System == "ox_inventory" then
            return exports.ox_inventory:RemoveItem(src, itemName, count, nil, slot)
        elseif Inventory.System == "ps-inventory" then
            return exports['ps-inventory']:RemoveItem(src, itemName, count, slot)
        else
            return exports['qb-inventory']:RemoveItem(src, itemName, count, slot, 'cs-hydrant')
        end
    end)
    if not ok then
        print(("^1[cs-hydrant] Inventory.RemoveItem('%s') failed on system '%s': %s^0"):format(itemName, Inventory.System, result))
        return false
    end
    return result
end

function Inventory.AddItem(src, itemName, count, metadata)
    count = count or 1
    local ok, result = pcall(function()
        if Inventory.System == "ox_inventory" then
            return exports.ox_inventory:AddItem(src, itemName, count, metadata)
        elseif Inventory.System == "ps-inventory" then
            return exports['ps-inventory']:AddItem(src, itemName, count, metadata)
        else
            return exports['qb-inventory']:AddItem(src, itemName, count, nil, metadata or {}, 'cs-hydrant')
        end
    end)
    if not ok then
        print(("^1[cs-hydrant] Inventory.AddItem('%s') failed on system '%s': %s^0"):format(itemName, Inventory.System, result))
        return false
    end
    return result
end
