local lastTackle = {}
RegisterNetEvent('tackle:server:TacklePlayer', function(playerId)
    local src = source
    -- SECURITY: target must be a real player within tackle range (was: ragdoll anyone, anywhere)
    playerId = tonumber(playerId)
    if not playerId or playerId == src or not DoesPlayerExist(playerId) then return end
    local now = GetGameTimer()
    if lastTackle[src] and now - lastTackle[src] < 1500 then return end
    lastTackle[src] = now
    local a, b = GetPlayerPed(src), GetPlayerPed(playerId)
    if not a or a == 0 or not b or b == 0 or #(GetEntityCoords(a) - GetEntityCoords(b)) > 8.0 then return end
    TriggerClientEvent('tackle:client:GetTackled', playerId)
end)

QBCore.Commands.Add('id', 'Check Your ID #', {}, false, function(source)
    TriggerClientEvent('QBCore:Notify', source, 'ID: ' .. source)
end)

QBCore.Functions.CreateUseableItem('harness', function(source, item)
    TriggerClientEvent('seatbelt:client:UseHarness', source, item)
end)

RegisterNetEvent('equip:harness', function(item)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if type(item) ~= 'table' or not Player.PlayerData.items[item.slot] or not Player.PlayerData.items[item.slot].info then return end
    if Player.PlayerData.items[item.slot].name ~= 'harness' then return end
    if not Player.PlayerData.items[item.slot].info.uses then
        Player.PlayerData.items[item.slot].info.uses = Config.HarnessUses - 1
        Player.SetInventory(Player.PlayerData.items)
    elseif Player.PlayerData.items[item.slot].info.uses == 1 then
        exports['qb-inventory']:RemoveItem(src, 'harness', 1, false, 'equip:harness')
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items['harness'], 'remove')
    else
        Player.PlayerData.items[item.slot].info.uses -= 1
        Player.SetInventory(Player.PlayerData.items)
    end
end)

RegisterNetEvent('seatbelt:DoHarnessDamage', function(hp, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if type(data) ~= 'table' then return end
    if hp == 0 then
        exports['qb-inventory']:RemoveItem(src, 'harness', 1, data.slot, 'seatbelt:DoHarnessDamage')
    else
        local slotItem = Player.PlayerData.items[data.slot]
        if not slotItem or slotItem.name ~= 'harness' or not slotItem.info or not slotItem.info.uses then return end
        slotItem.info.uses -= 1
        Player.SetInventory(Player.PlayerData.items)
    end
end)

RegisterNetEvent('qb-carwash:server:washCar', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)

    if not Player then return end

    if Player.RemoveMoney('cash', Config.CarWash.defaultPrice, 'car-washed') then
        TriggerClientEvent('qb-carwash:client:washCar', src)
    elseif Player.RemoveMoney('bank', Config.CarWash.defaultPrice, 'car-washed') then
        TriggerClientEvent('qb-carwash:client:washCar', src)
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.dont_have_enough_money'), 'error')
    end
end)

QBCore.Functions.CreateCallback('smallresources:server:GetCurrentPlayers', function(_, cb)
    cb(#GetPlayers())
end)
