local function getPlayerCount()
    return #GetPlayers()
end

local function sendPlayerCount(target)
    TriggerClientEvent('mirp_rpc:updatePlayerCount', target, getPlayerCount())
end

RegisterNetEvent('mirp_rpc:requestPlayerCount', function()
    sendPlayerCount(source)
end)

AddEventHandler('playerJoining', function()
    local count = getPlayerCount()
    TriggerClientEvent('mirp_rpc:updatePlayerCount', -1, count)
end)

AddEventHandler('playerDropped', function()
    local count = getPlayerCount()
    TriggerClientEvent('mirp_rpc:updatePlayerCount', -1, count)
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then
        return
    end

    TriggerClientEvent('mirp_rpc:updatePlayerCount', -1, getPlayerCount())
end)
