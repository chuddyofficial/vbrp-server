local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })
local sharedItems = exports['qb-core']:GetShared('Items')
local GotItems = {}
local AlarmActivated = false

RegisterNetEvent('prison:server:SetJailStatus', function(jailTime)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    jailTime = tonumber(jailTime)
    if not jailTime or jailTime ~= jailTime or jailTime < 0 or jailTime > 100000 then return end
    jailTime = math.floor(jailTime)
    -- the sentence is set server-side (police/MDT); a client may only keep it or count it down, never raise it or self-jail
    if jailTime > (tonumber(Player.PlayerData.metadata['injail']) or 0) then return end
    Player.SetMetaData('injail', jailTime)
    if jailTime > 0 then
        if Player.PlayerData.job.name ~= 'unemployed' then
            Player.SetJob('unemployed')
            TriggerClientEvent('QBCore:Notify', src, Lang:t('info.lost_job'))
        end
    else
        GotItems[source] = nil
    end
end)

RegisterNetEvent('prison:server:SaveJailItems', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    -- only a player who is actually serving a sentence can have their items taken, and only once per sentence
    if (tonumber(Player.PlayerData.metadata['injail']) or 0) <= 0 then return end
    if not Player.PlayerData.metadata['jailitems'] or table.type(Player.PlayerData.metadata['jailitems']) == 'empty' then
        Player.SetMetaData('jailitems', Player.PlayerData.items)
        Player.AddMoney('cash', 80, 'jail money')
        Wait(2000)
        Player.ClearInventory()
    end
end)

RegisterNetEvent('prison:server:GiveJailItems', function(escaped)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if escaped then
        Player.SetMetaData('jailitems', {})
        return
    end
    -- items are only handed back once the sentence is cleared (client sends SetJailStatus(0) first)
    if (tonumber(Player.PlayerData.metadata['injail']) or 0) > 0 then return end
    for _, v in pairs(Player.PlayerData.metadata['jailitems'] or {}) do
        exports['qb-inventory']:AddItem(src, v.name, v.amount, false, v.info, 'prison:server:GiveJailItems')
    end
    Player.SetMetaData('jailitems', {})
end)

RegisterNetEvent('prison:server:ResetJailItems', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    Player.SetMetaData('jailitems', {})
end)

local lastLockdown = 0
RegisterNetEvent('prison:server:SecurityLockdown', function()
    -- global cooldown: every call broadcasts to all clients and pages all on-duty police
    local nowMs = GetGameTimer()
    if nowMs - lastLockdown < 30000 then return end
    lastLockdown = nowMs
    TriggerClientEvent('prison:client:SetLockDown', -1, true)
    for _, v in pairs(QBCore.Functions.GetPlayers()) do
        local Player = exports['qb-core']:GetPlayer(v)
        if Player then
            if Player.PlayerData.job.name == 'lspd' and Player.PlayerData.job.onduty then
                TriggerClientEvent('prison:client:PrisonBreakAlert', v)
            end
        end
    end
end)

local lastGateHit = {}
RegisterNetEvent('prison:server:SetGateHit', function(key)
    local gateSrc = source
    key = tonumber(key)
    if not key then return end
    local nowMs = GetGameTimer()
    if lastGateHit[gateSrc] and nowMs - lastGateHit[gateSrc] < 5000 then return end
    lastGateHit[gateSrc] = nowMs
    TriggerClientEvent('prison:client:SetGateHit', -1, key, true)
    if math.random(1, 100) <= 50 then
        for _, v in pairs(QBCore.Functions.GetPlayers()) do
            local Player = exports['qb-core']:GetPlayer(v)
            if Player then
                if Player.PlayerData.job.name == 'lspd' and Player.PlayerData.job.onduty then
                    TriggerClientEvent('prison:client:PrisonBreakAlert', v)
                end
            end
        end
    end
end)

RegisterNetEvent('prison:server:CheckRecordStatus', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    local CriminalRecord = Player.PlayerData.metadata['criminalrecord']
    local currentDate = os.date('*t')

    if (CriminalRecord['date'].month + 1) == 13 then
        CriminalRecord['date'].month = 0
    end

    if CriminalRecord['hasRecord'] then
        if currentDate.month == (CriminalRecord['date'].month + 1) or currentDate.day == (CriminalRecord['date'].day - 1) then
            CriminalRecord['hasRecord'] = false
            CriminalRecord['date'] = nil
        end
    end
end)

RegisterNetEvent('prison:server:JailAlarm', function()
    if AlarmActivated then return end
    -- only police (who receive the prison-break alert and trigger this) may raise the jail alarm
    local AlarmPlayer = exports['qb-core']:GetPlayer(source)
    if not AlarmPlayer or AlarmPlayer.PlayerData.job.type ~= 'leo' then return end
    local playerPed = GetPlayerPed(source)
    local coords = GetEntityCoords(playerPed)
    local middle = vec2(Config.Locations['middle'].x, Config.Locations['middle'].y)
    if #(coords.xy - middle) < 200 then return error('"prison:server:JailAlarm" triggered whilst the player was too close to the prison, cancelled event') end
    AlarmActivated = true
    TriggerClientEvent('prison:client:JailAlarm', -1, true)
    SetTimeout(5 * 60000, function()
        AlarmActivated = false
        TriggerClientEvent('prison:client:JailAlarm', -1, false)
    end)
end)

RegisterNetEvent('prison:server:CheckChance', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player or Player.PlayerData.metadata.injail == 0 or GotItems[src] then return end
    local chance = math.random(100)
    local odd = math.random(100)
    if chance ~= odd then return end
    if not exports['qb-inventory']:AddItem(src, 'phone', 1, false, false, 'prison:server:CheckChance') then return end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems['phone'], 'add')
    TriggerClientEvent('QBCore:Notify', src, Lang:t('success.found_phone'), 'success')
    GotItems[src] = true
end)

QBCore.Functions.CreateCallback('prison:server:IsAlarmActive', function(_, cb)
    cb(AlarmActivated)
end)
