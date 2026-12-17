-----------------------
----   Variables   ----
-----------------------
while GetResourceState('qb-core') ~= 'started' do Wait(0) end
local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' })
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' }) end
local sharedItems = exports['qb-core']:GetShared('Items')

local function Trim(value)
    return value and value:match('^%s*(.-)%s*$') or value
end

local VehicleList = {}

-----------------------
----   Threads     ----
-----------------------

-----------------------
---- Server Events ----
-----------------------

-- Event to give keys. receiver can either be a single id, or a table of ids.
-- Must already have keys to the vehicle, trigger the event from the server, or pass forcegive paramter as true.
RegisterNetEvent('qb-vehiclekeys:server:GiveVehicleKeys', function(receiver, plate)
    local giver = source
    if type(plate) ~= 'string' then return end

    if HasKeys(giver, plate) then
        TriggerClientEvent('QBCore:Notify', giver, Lang:t('notify.vgkeys'), 'success')
        -- SECURITY: receivers must be real players within 10 m of the giver
        local function giveNearby(r)
            r = tonumber(r)
            if not r or not exports['qb-core']:GetPlayer(r) then return end
            local gp, rp = GetPlayerPed(giver), GetPlayerPed(r)
            if not gp or gp == 0 or not rp or rp == 0 or #(GetEntityCoords(gp) - GetEntityCoords(rp)) > 10.0 then return end
            GiveKeys(r, plate)
        end
        if type(receiver) == 'table' then
            for _, r in ipairs(receiver) do
                giveNearby(r)
            end
        else
            giveNearby(receiver)
        end
    else
        TriggerClientEvent('QBCore:Notify', giver, Lang:t('notify.ydhk'), 'error')
    end
end)

-- SECURITY helper: if the server knows a vehicle carrying this plate, the player must be near it.
-- (Unknown plates are allowed so freshly spawned, not-yet-replicated vehicles keep working.)
local lastAcquire = {}
local function PlateReachable(src, plate)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pCoords = GetEntityCoords(ped)
    local want = Trim(plate)
    local found = false
    for _, veh in ipairs(GetAllVehicles()) do
        local vp = GetVehicleNumberPlateText(veh)
        if vp and Trim(vp) == want then
            found = true
            if #(pCoords - GetEntityCoords(veh)) <= 40.0 then return true end
        end
    end
    return not found
end

RegisterNetEvent('qb-vehiclekeys:server:AcquireVehicleKeys', function(plate)
    local src = source
    if type(plate) ~= 'string' or plate == '' or #plate > 12 then return end
    local now = GetGameTimer()
    if lastAcquire[src] and now - lastAcquire[src] < 750 then return end
    lastAcquire[src] = now
    if not PlateReachable(src, plate) then return end
    GiveKeys(src, plate)
end)

AddEventHandler('playerDropped', function() lastAcquire[source] = nil end)

RegisterNetEvent('qb-vehiclekeys:server:RemoveVehicleKeys', function(plate)
    local src = source
    local hasKey = HasKeys(src, plate)
    if not hasKey then return end

    RemoveKeys(src, plate)
end)

RegisterNetEvent('qb-vehiclekeys:server:breakLockpick', function(itemName)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return end
    if not (itemName == 'lockpick' or itemName == 'advancedlockpick') then return end
    if exports['qb-inventory']:RemoveItem(source, itemName, 1, false, 'qb-vehiclekeys:server:breakLockpick') then
        TriggerClientEvent('qb-inventory:client:ItemBox', source, sharedItems[itemName], 'remove')
    end
end)

-- Lockpicking (minigame resource: vbrp-lockpick). The server picks the difficulty, checks the item and
-- distance, and only unlocks / consumes the pick after vbrp-lockpick has validated the attempt.
local LockpickCtx = {}
local LockpickCooldown = {}
local TierOrder = { 'easy', 'medium', 'hard', 'expert' }

local function ShiftTier(tier, shift)
    local idx = 2
    for i, t in ipairs(TierOrder) do if t == tier then idx = i end end
    idx = math.max(1, math.min(#TierOrder, idx + (shift or 0)))
    return TierOrder[idx]
end

QBCore.Functions.CreateCallback('qb-vehiclekeys:server:lockpickStart', function(source, cb, netId, advanced, vehClass)
    local src = source
    if GetResourceState('vbrp-lockpick') ~= 'started' then return cb({ ok = false, msg = 'lpmissing' }) end
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ ok = false }) end
    netId, vehClass = tonumber(netId), tonumber(vehClass)
    if not netId then return cb({ ok = false }) end

    local now = GetGameTimer()
    if LockpickCooldown[src] and now < LockpickCooldown[src] then return cb({ ok = false, msg = 'lpcooldown' }) end

    local item = advanced and 'advancedlockpick' or 'lockpick'
    if (exports['qb-inventory']:GetItemCount(src, item) or 0) < 1 then return cb({ ok = false, msg = 'lpnoitem' }) end

    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return cb({ ok = false }) end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(veh)) > (Config.LockpickDistance or 3.0) + 4.0 then
        return cb({ ok = false, msg = 'lpfar' })
    end

    local tier = Config.ClassTiers[vehClass] or Config.DefaultVehicleTier or 'medium'
    if advanced then tier = ShiftTier(tier, Config.AdvancedTierShift or -1) end

    LockpickCtx[src] = { netId = netId, item = item, tier = tier, t = now }
    cb({ ok = true, tier = tier })
end)

RegisterNetEvent('qb-vehiclekeys:server:lockpickDone', function(netId)
    local src = source
    local ctx = LockpickCtx[src]
    LockpickCtx[src] = nil
    if not ctx or ctx.netId ~= tonumber(netId) then return end
    local now = GetGameTimer()
    LockpickCooldown[src] = now + (Config.LockpickCooldown or 2500)

    local last = exports['vbrp-lockpick']:GetLastResult(src)
    local fresh = last and last.ageMs <= (now - ctx.t)
    local success = fresh and exports['vbrp-lockpick']:ConsumeSuccess(src, ctx.tier) or false
    local reason = success and 'success' or ((fresh and last.reason) or 'cancel')

    if success then
        local veh = NetworkGetEntityFromNetworkId(ctx.netId)
        if veh and veh ~= 0 and DoesEntityExist(veh) then SetVehicleDoorsLocked(veh, 1) end
    end

    local advanced = ctx.item == 'advancedlockpick'
    local chance = 0.0
    if success then
        chance = advanced and Config.WearLockpickAdvanced or Config.WearLockpickNormal
    elseif reason == 'snap' then
        chance = advanced and Config.RemoveLockpickAdvanced or Config.RemoveLockpickNormal
    elseif reason == 'too_fast' or reason == 'bad_token' then
        chance = 1.0 -- rejected (suspicious) attempt always costs the pick
    end

    local broke = false
    if chance > 0 and math.random() <= chance then
        if exports['qb-inventory']:RemoveItem(src, ctx.item, 1, false, 'qb-vehiclekeys:lockpick') then
            TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems[ctx.item], 'remove')
            broke = true
        end
    end

    TriggerClientEvent('qb-vehiclekeys:client:lockpickOutcome', src, ctx.netId, success, reason, broke)
end)

AddEventHandler('playerDropped', function()
    LockpickCtx[source], LockpickCooldown[source] = nil, nil
end)

RegisterNetEvent('qb-vehiclekeys:server:setVehLockState', function(vehNetId, state)
    local src = source
    -- SECURITY: valid networked vehicle, near the player, sane lock state (no remote unlocking / lock-state griefing)
    vehNetId, state = tonumber(vehNetId), tonumber(state)
    if not vehNetId or not state or state < 0 or state > 10 or state ~= math.floor(state) then return end
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(veh)) > 40.0 then return end
    SetVehicleDoorsLocked(veh, state)
end)

QBCore.Functions.CreateCallback('qb-vehiclekeys:server:GetVehicleKeys', function(source, cb)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local citizenid = Player.PlayerData.citizenid
    local keysList = {}

    if GetResourceState('qb-inventory') == 'started' then
        -- item-based: the physical vehiclekeys items are authoritative
        local items = exports['qb-inventory']:GetItemsByName(source, 'vehiclekeys')
        if items then
            for _, item in pairs(items) do
                if item.info and item.info.plate then
                    keysList[item.info.plate] = true
                end
            end
        end
        return cb(keysList)
    end

    for plate, citizenids in pairs(VehicleList) do
        if citizenids[citizenid] then
            keysList[plate] = true
        end
    end
    if Player.PlayerData.metadata['vehicleKeys'] and Config.PersistentKeys then
        for plate in pairs(Player.PlayerData.metadata['vehicleKeys']) do
            keysList[plate] = true
        end
    end
    cb(keysList)
end)

QBCore.Functions.CreateCallback('qb-vehiclekeys:server:checkPlayerOwned', function(_, cb, plate)
    local playerOwned = false
    if VehicleList[plate] then
        playerOwned = true
    end
    cb(playerOwned)
end)

-----------------------
----   Functions   ----
-----------------------

-- finds the inventory slot (if any) holding the physical vehiclekeys item for this plate
local function FindKeyItem(id, plate)
    if GetResourceState('qb-inventory') ~= 'started' then return nil end
    local items = exports['qb-inventory']:GetItemsByName(id, 'vehiclekeys')
    if not items then return nil end
    for _, item in pairs(items) do
        if item.info and item.info.plate == plate then
            return item
        end
    end
    return nil
end

function GiveKeys(id, plate)
    local Player = exports['qb-core']:GetPlayer(id)
    if not Player then return end
    local citizenid = Player.PlayerData.citizenid

    if not plate then
        if GetVehiclePedIsIn(GetPlayerPed(id), false) ~= 0 then
            plate = Trim(GetVehicleNumberPlateText(GetVehiclePedIsIn(GetPlayerPed(id), false)))
        else
            return
        end
    end

    if not VehicleList[plate] then VehicleList[plate] = {} end
    VehicleList[plate][citizenid] = true

    local oldKeys = Player.PlayerData.metadata['vehicleKeys'] or {}
    oldKeys[plate] = true
    Player.SetMetaData('vehicleKeys', oldKeys)

    if GetResourceState('qb-inventory') == 'started' and not FindKeyItem(id, plate) then
        exports['qb-inventory']:AddItem(id, 'vehiclekeys', 1, nil, { plate = plate, label = 'Keys - ' .. plate }, 'qb-vehiclekeys:givekeys')
    end

    TriggerClientEvent('QBCore:Notify', id, Lang:t('notify.vgetkeys'))
    TriggerClientEvent('qb-vehiclekeys:client:AddKeys', id, plate)
end

exports('GiveKeys', GiveKeys)

function RemoveKeys(id, plate)
    local Player = exports['qb-core']:GetPlayer(id)
    if not Player then return end
    local citizenid = Player.PlayerData.citizenid

    if VehicleList[plate] and VehicleList[plate][citizenid] then
        VehicleList[plate][citizenid] = nil
    end

    local oldKeys = Player.PlayerData.metadata['vehicleKeys'] or {}
    oldKeys[plate] = nil
    Player.SetMetaData('vehicleKeys', oldKeys)

    local keyItem = FindKeyItem(id, plate)
    if keyItem then
        exports['qb-inventory']:RemoveItem(id, 'vehiclekeys', 1, keyItem.slot, 'qb-vehiclekeys:removekeys')
    end

    TriggerClientEvent('qb-vehiclekeys:client:RemoveKeys', id, plate)
end

exports('RemoveKeys', RemoveKeys)

function HasKeys(id, plate)
    local Player = exports['qb-core']:GetPlayer(id)
    if not Player then return false end
    local citizenid = Player.PlayerData.citizenid

    -- item-based access: if qb-inventory is running, the physical key item is authoritative
    if GetResourceState('qb-inventory') == 'started' then
        return FindKeyItem(id, plate) ~= nil
    end

    if VehicleList[plate] and VehicleList[plate][citizenid] then
        return true
    end

    if Player.PlayerData.metadata['vehicleKeys'] and Config.PersistentKeys and Player.PlayerData.metadata['vehicleKeys'][plate] then
        return true
    end

    return false
end

exports('HasKeys', HasKeys)

QBCore.Commands.Add('givekeys', Lang:t('addcom.givekeys'), { { name = Lang:t('addcom.givekeys_id'), help = Lang:t('addcom.givekeys_id_help') } }, false, function(source, args)
    local src = source
    TriggerClientEvent('qb-vehiclekeys:client:GiveKeys', src, tonumber(args[1]))
end)

QBCore.Commands.Add('addkeys', Lang:t('addcom.addkeys'), { { name = Lang:t('addcom.addkeys_id'), help = Lang:t('addcom.addkeys_id_help') }, { name = Lang:t('addcom.addkeys_plate'), help = Lang:t('addcom.addkeys_plate_help') } }, true, function(source, args)
    local src = source
    if not args[1] or not args[2] then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('notify.fpid'))
        return
    end
    GiveKeys(tonumber(args[1]), args[2])
end, 'admin')

QBCore.Commands.Add('removekeys', Lang:t('addcom.rkeys'), { { name = Lang:t('addcom.rkeys_id'), help = Lang:t('addcom.rkeys_id_help') }, { name = Lang:t('addcom.rkeys_plate'), help = Lang:t('addcom.rkeys_plate_help') } }, true, function(source, args)
    local src = source
    if not args[1] or not args[2] then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('notify.fpid'))
        return
    end
    RemoveKeys(tonumber(args[1]), args[2])
end, 'admin')
