RegisterNetEvent('qb-policejob:server:broadcastChatter', function(code)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return end

    local callsign = Player.PlayerData.metadata.callsign or 'Unit'
    for _, Other in pairs(QBCore.Functions.GetQBPlayers()) do
        if Other.PlayerData.job.type == 'leo' and Other.PlayerData.job.onduty and Other.PlayerData.source ~= src then
            TriggerClientEvent('qb-policejob:client:receiveChatter', Other.PlayerData.source, callsign, code)
        end
    end
end)
