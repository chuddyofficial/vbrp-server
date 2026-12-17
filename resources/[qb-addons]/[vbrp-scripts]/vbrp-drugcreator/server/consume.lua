-- Registers every recipe's finished item as a useable item that plays the
-- effect preset stamped into that specific item stack's metadata at craft
-- time (see server/recipes.lua's processAtLab). Storing the preset on the
-- item itself -- rather than looking it up from the lab's current recipe --
-- means a drug someone already crafted keeps behaving the way it did when
-- it was made, even if staff repoint that lab's recipe afterwards.
-- Re-registering the same item name with CreateUseableItem just overwrites
-- the previous handler, so this can safely run again for any reason.
local registeredItems = {}

local function registerRecipeItem(itemName)
    if registeredItems[itemName] then return end
    registeredItems[itemName] = true

    QBCore.Functions.CreateUseableItem(itemName, function(source, item)
        local src = source
        local Player = QBCore.Functions.GetPlayer(src)
        if not Player then return end

        local ok = exports['qb-inventory']:RemoveItem(src, item.name, 1, item.slot, 'vbrp-drugcreator:consume')
        if not ok then return end

        local presetName = item.info and item.info.effectPreset
        if not presetName or not Config.EffectPresets[presetName] then
            presetName = 'high' -- fallback for items crafted before effect_preset existed
        end

        TriggerClientEvent('vbrp-drugcreator:client:consumeDrug', src, presetName)
    end)
end

exports('RegisterRecipeItem', registerRecipeItem)

-- Applies a relative stress change server-side (QBCore's own hunger/thirst
-- events take an absolute value from the client, but stress has no such
-- helper here, and computing the new value server-side from the player's
-- own metadata avoids trusting a client-sent absolute number).
local lastStress = {} -- [src] = GetGameTimer() of the last accepted change

RegisterNetEvent('vbrp-drugcreator:server:adjustStress', function(delta)
    local src = source
    if type(delta) ~= 'number' or delta ~= delta then return end
    -- one drug dose moves stress by a few points; refuse bigger jumps and rapid repeats
    if delta > 20 then delta = 20 elseif delta < -20 then delta = -20 end
    local now = GetGameTimer()
    if lastStress[src] and now - lastStress[src] < 2000 then return end
    lastStress[src] = now

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local current = Player.PlayerData.metadata.stress or 0
    local newStress = math.max(0, math.min(100, current + delta))
    Player.Functions.SetMetaData('stress', newStress)
    TriggerClientEvent('hud:client:UpdateStress', src, newStress)
end)

AddEventHandler('playerDropped', function() lastStress[source] = nil end)
