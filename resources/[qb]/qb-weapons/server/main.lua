while GetResourceState('qb-core') ~= 'started' do Wait(0) end
local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' })
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' }) end
local sharedItems = exports['qb-core']:GetShared('Items')
local sharedWeapons = exports['qb-core']:GetShared('Weapons')

local WeaponTypeToRepairClass = {
    ['Pistol'] = 'pistol',
    ['Submachine Gun'] = 'smg',
    ['SMG'] = 'smg',
    ['Shotgun'] = 'shotgun',
    ['Assault Rifle'] = 'rifle',
    ['Light Machine Gun'] = 'mg',
    ['Sniper Rifle'] = 'sniper',
}

local function Round(value, numDecimalPlaces)
    local mult = 10 ^ (numDecimalPlaces or 0)
    return math.floor(value * mult + 0.5) / mult
end

-- Functions

local function IsWeaponBlocked(WeaponName)
    local retval = false
    for _, name in pairs(Config.DurabilityBlockedWeapons) do
        if name == WeaponName then
            retval = true
            break
        end
    end
    return retval
end

-- Callback

QBCore.Functions.CreateCallback('qb-weapons:server:GetConfig', function(_, cb)
    cb(Config.WeaponRepairPoints)
end)

QBCore.Functions.CreateCallback('weapon:server:GetWeaponAmmo', function(source, cb, WeaponData)
    local Player = exports['qb-core']:GetPlayer(source)
    local retval = 0
    if WeaponData then
        if Player then
            local ItemData = Player.GetItemBySlot(WeaponData.slot)
            if ItemData then
                retval = ItemData.info.ammo and ItemData.info.ammo or 0
            end
        end
    end
    cb(retval, WeaponData and WeaponData.name)
end)

QBCore.Functions.CreateCallback('qb-weapons:server:RepairWeapon', function(source, cb, RepairPoint, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    local minute = 60 * 1000
    local Timeout = math.random(5 * minute, 10 * minute)

    if not Player or type(data) ~= 'table' then
        cb(false)
        return
    end

    local WeaponData = sharedWeapons[GetHashKey(data.name)]
    local WeaponClass = WeaponData and WeaponTypeToRepairClass[WeaponData.weapontype]

    if not WeaponClass or not Config.WeaponRepairCosts[WeaponClass] then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.no_weapon_in_hand'), 'error')
        cb(false)
        return
    end

    if not Player.PlayerData.items[data.slot] then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.no_weapon_in_hand'), 'error')
        TriggerClientEvent('qb-weapons:client:SetCurrentWeapon', src, {}, false)
        cb(false)
        return
    end

    -- SECURITY: valid repair point, close enough, free, and the slot really holds the named weapon
    local point = Config.WeaponRepairPoints[RepairPoint]
    local ped = GetPlayerPed(src)
    if not point or point.IsRepairing or (point.RepairingData and next(point.RepairingData)) then
        cb(false)
        return
    end
    if point.coords and (not ped or ped == 0 or #(GetEntityCoords(ped) - point.coords) > 10.0) then
        cb(false)
        return
    end
    if Player.PlayerData.items[data.slot].name ~= data.name then
        cb(false)
        return
    end

    if not Player.PlayerData.items[data.slot].info.quality or Player.PlayerData.items[data.slot].info.quality == 100 then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.no_damage_on_weapon'), 'error')
        cb(false)
        return
    end

    if not Player.RemoveMoney('cash', Config.WeaponRepairCosts[WeaponClass]) then
        cb(false)
        return
    end

    Config.WeaponRepairPoints[RepairPoint].IsRepairing = true
    Config.WeaponRepairPoints[RepairPoint].RepairingData = {
        CitizenId = Player.PlayerData.citizenid,
        WeaponData = Player.PlayerData.items[data.slot],
        Ready = false,
    }

    if not exports['qb-inventory']:RemoveItem(src, data.name, 1, data.slot, 'qb-weapons:server:RepairWeapon') then
        Player.AddMoney('cash', Config.WeaponRepairCosts[WeaponClass], 'qb-weapons:server:RepairWeapon')
        return
    end

    TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems[data.name], 'remove')
    TriggerClientEvent('qb-inventory:client:CheckWeapon', src, data.name)
    TriggerClientEvent('qb-weapons:client:SyncRepairShops', -1, Config.WeaponRepairPoints[RepairPoint], RepairPoint)

    SetTimeout(Timeout, function()
        Config.WeaponRepairPoints[RepairPoint].IsRepairing = false
        Config.WeaponRepairPoints[RepairPoint].RepairingData.Ready = true
        TriggerClientEvent('qb-weapons:client:SyncRepairShops', -1, Config.WeaponRepairPoints[RepairPoint], RepairPoint)
        if GetResourceState('qb-phone') == 'started' then
            exports['qb-phone']:SendMail(Player.PlayerData.citizenid, {
                sender = Lang:t('mail.sender'),
                subject = Lang:t('mail.subject'),
                body = (Lang:t('mail.message', { value = WeaponData.label }):gsub('<br ?/?>', '\n'):gsub('<[^>]+>', ''))
            })
        end

        SetTimeout(7 * 60000, function()
            if Config.WeaponRepairPoints[RepairPoint].RepairingData.Ready then
                Config.WeaponRepairPoints[RepairPoint].IsRepairing = false
                Config.WeaponRepairPoints[RepairPoint].RepairingData = {}
                TriggerClientEvent('qb-weapons:client:SyncRepairShops', -1, Config.WeaponRepairPoints[RepairPoint], RepairPoint)
            end
        end)
    end)

    cb(true)
end)

QBCore.Functions.CreateCallback('prison:server:checkThrowable', function(source, cb, weapon)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb(false) end
    local throwable = false
    if not sharedWeapons[weapon] then return cb(false) end
    for _, v in pairs(Config.Throwables) do
        if sharedWeapons[weapon].name == 'weapon_' .. v then
            if not exports['qb-inventory']:RemoveItem(source, 'weapon_' .. v, 1, false, 'prison:server:checkThrowable') then return cb(false) end
            throwable = true
            break
        end
    end
    cb(throwable)
end)

-- Events

local PendingAmmo = {}
AddEventHandler('playerDropped', function() PendingAmmo[source] = nil end)

RegisterNetEvent('qb-weapons:server:UpdateWeaponAmmo', function(CurrentWeaponData, amount)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    amount = tonumber(amount)
    if type(CurrentWeaponData) == 'table' and amount and amount >= 0 then
        local slotItem = Player.PlayerData.items[tonumber(CurrentWeaponData.slot)]
        if slotItem and type(slotItem.name) == 'string' and slotItem.name:sub(1, 7) == 'weapon_' then
            slotItem.info = type(slotItem.info) == 'table' and slotItem.info or {}
            -- SECURITY: ammo may only go down or stay, except for a refill the server itself started by
            -- using an ammo item (PendingAmmo); that may raise it by at most the item's ammo amount, once.
            local cur = tonumber(slotItem.info.ammo) or 0
            if amount <= cur then
                slotItem.info.ammo = amount
            else
                local pend = PendingAmmo[src]
                if pend and os.time() - pend.t <= 120 and amount <= cur + pend.amount then
                    slotItem.info.ammo = amount
                    PendingAmmo[src] = nil
                end
            end
        end
        Player.SetInventory(Player.PlayerData.items, true)
    end
end)

-- AUTO LOAD: the client asks when the weapon in hand is empty. The server takes ONE ammo item from the inventory (if the
-- player really has one for this weapon's ammo type), adds its rounds to the weapon and tells the client how many.
QBCore.Functions.CreateCallback('qb-weapons:server:AutoLoad', function(source, cb, weaponData)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Config.AutoLoad or not Config.AutoLoad.Enabled or not Player or type(weaponData) ~= 'table' then return cb(0) end

    local weapon = Player.PlayerData.items[tonumber(weaponData.slot)]
    if not weapon or type(weapon.name) ~= 'string' or weapon.name:sub(1, 7) ~= 'weapon_' or not sharedItems[weapon.name] then return cb(0) end
    local ammoType = sharedItems[weapon.name].ammotype
    if not ammoType then return cb(0) end

    -- which ammo item feeds this weapon, and does the player carry any?
    local ammoItem, props
    for name, p in pairs(Config.AmmoTypes) do
        if p.ammoType == ammoType then ammoItem, props = name, p break end
    end
    if not ammoItem then return cb(0) end

    local slot, have
    for s, item in pairs(Player.PlayerData.items) do
        if item and item.name == ammoItem and (tonumber(item.amount) or 0) > 0 then slot, have = s, tonumber(item.amount) break end
    end
    if not slot then return cb(0) end

    weapon.info = type(weapon.info) == 'table' and weapon.info or {}
    local cur = tonumber(weapon.info.ammo) or 0
    local add = tonumber(props.amount) or 0
    if add < 1 or cur + add > (Config.AutoLoad.MaxLoadedAmmo or 500) then return cb(0) end

    if not exports['qb-inventory']:RemoveItem(source, ammoItem, 1, slot, 'qb-weapons:server:AutoLoad') then return cb(0) end
    weapon.info.ammo = cur + add
    Player.SetInventory(Player.PlayerData.items, true)
    TriggerClientEvent('qb-inventory:client:ItemBox', source, sharedItems[ammoItem], 'remove')
    cb(add, have - 1, sharedItems[ammoItem].label)
end)

RegisterNetEvent('qb-weapons:server:TakeBackWeapon', function(k)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    -- SECURITY: only the owner may collect, only when ready, only near the bench
    local point = Config.WeaponRepairPoints[k]
    if not point or type(point.RepairingData) ~= 'table' then return end
    local rd = point.RepairingData
    if not rd.Ready or not rd.WeaponData or rd.CitizenId ~= Player.PlayerData.citizenid then return end
    local ped = GetPlayerPed(src)
    if point.coords and (not ped or ped == 0 or #(GetEntityCoords(ped) - point.coords) > 10.0) then return end
    local itemdata = rd.WeaponData
    itemdata.info.quality = 100
    exports['qb-inventory']:AddItem(src, itemdata.name, 1, false, itemdata.info, 'qb-weapons:server:TakeBackWeapon')
    TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems[itemdata.name], 'add')
    Config.WeaponRepairPoints[k].IsRepairing = false
    Config.WeaponRepairPoints[k].RepairingData = {}
    TriggerClientEvent('qb-weapons:client:SyncRepairShops', -1, Config.WeaponRepairPoints[k], k)
end)

RegisterNetEvent('qb-weapons:server:SetWeaponQuality', function(data, hp)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    -- SECURITY: only the /repairweapon (god) command may do this; otherwise anyone gets free instant repairs
    if not QBCore.Functions.HasPermission(src, 'god') then return end
    if type(data) ~= 'table' then return end
    hp = tonumber(hp)
    local WeaponSlot = Player.PlayerData.items[data.slot]
    if not WeaponSlot or not hp or not WeaponSlot.info then return end
    WeaponSlot.info.quality = math.max(0, math.min(100, hp))
    Player.SetInventory(Player.PlayerData.items, true)
end)

RegisterNetEvent('qb-weapons:server:UpdateWeaponQuality', function(data, RepeatAmount)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player or type(data) ~= 'table' or type(data.name) ~= 'string' then return end
    RepeatAmount = tonumber(RepeatAmount)
    if not RepeatAmount or RepeatAmount < 1 then return end
    RepeatAmount = math.min(math.floor(RepeatAmount), 100)
    local WeaponData = sharedWeapons[GetHashKey(data.name)]
    local WeaponSlot = Player.PlayerData.items[data.slot]
    local DecreaseAmount = Config.DurabilityMultiplier[data.name]
    if not WeaponData or not DecreaseAmount then return end
    if WeaponSlot then
        if not IsWeaponBlocked(WeaponData.name) then
            if WeaponSlot.info.quality then
                for _ = 1, RepeatAmount, 1 do
                    if WeaponSlot.info.quality - DecreaseAmount > 0 then
                        WeaponSlot.info.quality = Round(WeaponSlot.info.quality - DecreaseAmount, 2)
                    else
                        WeaponSlot.info.quality = 0
                        TriggerClientEvent('qb-weapons:client:UseWeapon', src, data, false)
                        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.weapon_broken_need_repair'), 'error')
                        break
                    end
                end
            else
                WeaponSlot.info.quality = 100
                for _ = 1, RepeatAmount, 1 do
                    if WeaponSlot.info.quality - DecreaseAmount > 0 then
                        WeaponSlot.info.quality = Round(WeaponSlot.info.quality - DecreaseAmount, 2)
                    else
                        WeaponSlot.info.quality = 0
                        TriggerClientEvent('qb-weapons:client:UseWeapon', src, data, false)
                        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.weapon_broken_need_repair'), 'error')
                        break
                    end
                end
            end
        end
    end
    Player.SetInventory(Player.PlayerData.items, true)
end)

RegisterNetEvent('qb-weapons:server:removeWeaponAmmoItem', function(item)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player or type(item) ~= 'table' or not item.name or not item.slot then return end
    exports['qb-inventory']:RemoveItem(source, item.name, 1, item.slot, 'qb-weapons:server:removeWeaponAmmoItem')
end)

-- Commands

QBCore.Commands.Add('repairweapon', 'Repair Weapon (God Only)', { { name = 'hp', help = Lang:t('info.hp_of_weapon') } }, true, function(source, args)
    TriggerClientEvent('qb-weapons:client:SetWeaponQuality', source, tonumber(args[1]))
end, 'god')

-- Items

-- AMMO
for ammoItem, properties in pairs(Config.AmmoTypes) do
    QBCore.Functions.CreateUseableItem(ammoItem, function(source, item)
        PendingAmmo[source] = { amount = tonumber(properties.amount) or 0, t = os.time() }
        TriggerClientEvent('qb-weapons:client:AddAmmo', source, properties.ammoType, properties.amount, item)
    end)
end

-- TINTS

local function GetWeaponSlotByName(items, weaponName)
    for index, item in pairs(items) do
        if item.name == weaponName then
            return item, index
        end
    end
    return nil, nil
end

local function IsMK2Weapon(weaponHash)
    local weaponName = sharedWeapons[weaponHash]['name']
    return string.find(weaponName, 'mk2') ~= nil
end

local function EquipWeaponTint(source, tintIndex, item, isMK2)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return end

    local ped = GetPlayerPed(source)
    local selectedWeaponHash = GetSelectedPedWeapon(ped)

    if selectedWeaponHash == `WEAPON_UNARMED` then
        TriggerClientEvent('QBCore:Notify', source, 'You have no weapon selected.', 'error')
        return
    end

    local weaponName = sharedWeapons[selectedWeaponHash].name
    if not weaponName then return end

    if isMK2 and not IsMK2Weapon(selectedWeaponHash) then
        TriggerClientEvent('QBCore:Notify', source, 'This tint is only for MK2 weapons', 'error')
        return
    end

    local weaponSlot, weaponSlotIndex = GetWeaponSlotByName(Player.PlayerData.items, weaponName)
    if not weaponSlot then return end

    if weaponSlot.info.tint == tintIndex then
        TriggerClientEvent('QBCore:Notify', source, 'This tint is already applied to your weapon.', 'error')
        return
    end

    weaponSlot.info.tint = tintIndex
    Player.PlayerData.items[weaponSlotIndex] = weaponSlot
    Player.SetInventory(Player.PlayerData.items, true)
    exports['qb-inventory']:RemoveItem(source, item, 1, false, 'qb-weapon:EquipWeaponTint')
    TriggerClientEvent('qb-inventory:client:ItemBox', source, sharedItems[item], 'remove')
    TriggerClientEvent('qb-weapons:client:EquipTint', source, selectedWeaponHash, tintIndex)
end

for i = 0, 7 do
    QBCore.Functions.CreateUseableItem('weapontint_' .. i, function(source, item)
        EquipWeaponTint(source, i, item.name, false)
    end)
end

for i = 0, 32 do
    QBCore.Functions.CreateUseableItem('weapontint_mk2_' .. i, function(source, item)
        EquipWeaponTint(source, i, item.name, true)
    end)
end

-- Attachments

local function HasAttachment(component, attachments)
    for k, v in pairs(attachments) do
        if v.component == component then
            return true, k
        end
    end
    return false, nil
end

local function DoesWeaponTakeWeaponComponent(item, weaponName)
    if WeaponAttachments[item] and WeaponAttachments[item][weaponName] then
        return WeaponAttachments[item][weaponName]
    end
    return false
end

local function EquipWeaponAttachment(src, item)
    local shouldRemove = false
    local ped = GetPlayerPed(src)
    local selectedWeaponHash = GetSelectedPedWeapon(ped)
    if selectedWeaponHash == `WEAPON_UNARMED` then return end
    local weaponName = sharedWeapons[selectedWeaponHash].name
    if not weaponName then return end
    local attachmentComponent = DoesWeaponTakeWeaponComponent(item, weaponName)
    if not attachmentComponent then
        TriggerClientEvent('QBCore:Notify', src, 'This attachment is not valid for the selected weapon.', 'error')
        return
    end
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    local weaponSlot, weaponSlotIndex = GetWeaponSlotByName(Player.PlayerData.items, weaponName)
    if not weaponSlot then return end
    weaponSlot.info.attachments = weaponSlot.info.attachments or {}
    local hasAttach, attachIndex = HasAttachment(attachmentComponent, weaponSlot.info.attachments)
    if hasAttach then
        RemoveWeaponComponentFromPed(ped, selectedWeaponHash, attachmentComponent)
        table.remove(weaponSlot.info.attachments, attachIndex)
    else
        weaponSlot.info.attachments[#weaponSlot.info.attachments + 1] = {
            component = attachmentComponent,
        }
        GiveWeaponComponentToPed(ped, selectedWeaponHash, attachmentComponent)
        shouldRemove = true
    end
    Player.PlayerData.items[weaponSlotIndex] = weaponSlot
    Player.SetInventory(Player.PlayerData.items, true)
    if shouldRemove then
        exports['qb-inventory']:RemoveItem(src, item, 1, false, 'qb-weapons:EquipWeaponAttachment')
        TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems[item], 'remove')
    end
end

for attachmentItem in pairs(WeaponAttachments) do
    QBCore.Functions.CreateUseableItem(attachmentItem, function(source, item)
        EquipWeaponAttachment(source, item.name)
    end)
end

QBCore.Functions.CreateCallback('qb-weapons:server:RemoveAttachment', function(source, cb, AttachmentData, WeaponData)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player or type(AttachmentData) ~= 'table' or type(WeaponData) ~= 'table' then return cb(false) end
    local Inventory = Player.PlayerData.items
    local allAttachments = WeaponAttachments
    if not allAttachments[AttachmentData.attachment] then return cb(false) end
    local AttachmentComponent = allAttachments[AttachmentData.attachment][WeaponData.name]
    if not AttachmentComponent then return cb(false) end
    if Inventory[WeaponData.slot] and Inventory[WeaponData.slot].name == WeaponData.name then
        if Inventory[WeaponData.slot].info.attachments and next(Inventory[WeaponData.slot].info.attachments) then
            local HasAttach, key = HasAttachment(AttachmentComponent, Inventory[WeaponData.slot].info.attachments)
            if HasAttach then
                table.remove(Inventory[WeaponData.slot].info.attachments, key)
                Player.SetInventory(Player.PlayerData.items, true)
                exports['qb-inventory']:AddItem(src, AttachmentData.attachment, 1, false, false, 'qb-weapons:server:RemoveAttachment')
                TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems[AttachmentData.attachment], 'add')
                TriggerClientEvent('QBCore:Notify', src, Lang:t('info.removed_attachment', { value = sharedItems[AttachmentData.attachment].label }), 'error')
                cb(Inventory[WeaponData.slot].info.attachments)
            else
                cb(false)
            end
        else
            cb(false)
        end
    else
        cb(false)
    end
end)
