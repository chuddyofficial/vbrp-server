local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })

QBCore.Functions.CreateCallback('qb-scoreboard:server:GetScoreboardData', function(_, cb)
    local totalPlayers = 0
    local policeCount = 0
    local players = {}
    for _, v in pairs(QBCore.Functions.GetQBPlayers()) do
        if v then
            totalPlayers += 1
            if v.PlayerData.job.name == 'lspd' and v.PlayerData.job.onduty then
                policeCount += 1
            end
            players[v.PlayerData.source] = {}
            players[v.PlayerData.source].optin = QBCore.Functions.IsOptin(v.PlayerData.source)
        end
    end
    cb(totalPlayers, policeCount, players)
end)

local busyWindow = {} -- [src] = { windowStart, count }
AddEventHandler('playerDropped', function() busyWindow[source] = nil end)

RegisterNetEvent('qb-scoreboard:server:SetActivityBusy', function(activity, bool)
    -- SECURITY: rate limit (max 6 flips / 10s per player)
    local now = GetGameTimer()
    local w = busyWindow[source]
    if not w or now - w[1] > 10000 then w = { now, 0 } busyWindow[source] = w end
    w[2] = w[2] + 1
    if w[2] > 6 then return end
    if type(activity) ~= 'string' or not Config.IllegalActions[activity] or type(bool) ~= 'boolean' then return end
    Config.IllegalActions[activity].busy = bool
    TriggerClientEvent('qb-scoreboard:client:SetActivityBusy', -1, activity, bool)
end)
