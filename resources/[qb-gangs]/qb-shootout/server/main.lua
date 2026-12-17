local QBCore = exports['qb-core']:GetCoreObject()

-- src -> { bucket, wave, expectedKills, killedNetIds = { [netId] = true }, killCount, active }
local Sessions = {}
local usedBuckets = {}
local PaidWaves = {} -- [src] = { since, count }: paid waves in the current hour

local function getFreeBucket()
    local bucket = Config.BucketRangeStart
    while usedBuckets[bucket] do
        bucket = bucket + 1
    end
    usedBuckets[bucket] = true
    return bucket
end

local function pedCountForWave(wave)
    local count = Config.BasePedsPerWave + (wave - 1) * Config.ExtraPedsPerWave
    return math.min(count, Config.MaxPedsPerWave)
end

local function backupCountForWave(wave)
    if not Config.EnableBackup then return 0 end
    local count = Config.BaseBackupPerWave + (wave - 1) * Config.ExtraBackupPerWave
    return math.min(count, Config.MaxBackupPerWave)
end

local function accuracyForWave(wave)
    local accuracy = Config.PedAccuracy + (wave - 1) * 2
    return math.min(accuracy, Config.MaxPedAccuracy)
end

local function endSession(src, reason)
    local session = Sessions[src]
    if not session then return end
    Sessions[src] = nil
    usedBuckets[session.bucket] = nil
    TriggerClientEvent('qb-shootout:client:sessionEnded', src, reason)
end

local function startSession(src)
    if Sessions[src] then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('info.already_active'), 'error')
        return
    end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local bucket = getFreeBucket()
    Sessions[src] = {
        bucket = bucket,
        wave = 0,
        expectedKills = 0,
        killedNetIds = {},
        killCount = 0,
        active = true,
    }

    QBCore.Functions.SetPlayerBucket(src, bucket)
    TriggerClientEvent('qb-shootout:client:start', src, bucket)
end

local function stopSession(src, reason)
    if not Sessions[src] then return end
    QBCore.Functions.SetPlayerBucket(src, 0)
    endSession(src, reason or 'stopped')
end

AddEventHandler('playerDropped', function()
    local src = source
    PaidWaves[src] = nil
    if Sessions[src] then
        endSession(src, 'disconnected')
    end
end)

RegisterNetEvent('qb-shootout:server:stop', function(reason)
    local src = source
    if reason ~= 'died' then reason = 'stopped' end
    stopSession(src, reason)
end)

RegisterNetEvent('qb-shootout:server:requestWave', function()
    local src = source
    local session = Sessions[src]
    if not session or not session.active then return end

    session.wave = session.wave + 1
    session.killedNetIds = {}
    session.killCount = 0
    session.waveStartedAt = os.time()

    local pedCount = pedCountForWave(session.wave)
    local backupCount = backupCountForWave(session.wave)
    session.expectedKills = pedCount
    local accuracy = accuracyForWave(session.wave)

    TriggerClientEvent('qb-shootout:client:spawnWave', src, session.wave, pedCount, backupCount, accuracy, session.bucket)
end)

RegisterNetEvent('qb-shootout:server:pedKilled', function(netId, wave)
    local src = source
    local session = Sessions[src]
    if not session then return end
    if wave ~= session.wave then return end -- stale kill from a previous/aborted wave
    if type(netId) ~= 'number' or session.killedNetIds[netId] then return end -- bad value or already counted
    if session.killCount >= session.expectedKills then return end -- the wave is already cleared

    -- the kill must be a real dead ped inside this player's own arena bucket; made-up network ids no longer count
    local ped = NetworkGetEntityFromNetworkId(netId)
    if not ped or ped == 0 or not DoesEntityExist(ped) or GetEntityType(ped) ~= 1 or IsPedAPlayer(ped) then return end
    if GetEntityRoutingBucket(ped) ~= session.bucket then return end
    if GetEntityHealth(ped) > 0 then return end

    session.killedNetIds[netId] = true
    session.killCount = session.killCount + 1

    if session.killCount >= session.expectedKills then
        local Player = QBCore.Functions.GetPlayer(src)
        local now = os.time()

        -- a wave cannot be cleared faster than it can really be played, and paid waves are capped per hour
        local tooFast = session.waveStartedAt and (now - session.waveStartedAt) < (Config.MinWaveSeconds or 20)
        local paid = PaidWaves[src]
        if not paid or now - paid.since >= 3600 then
            paid = { since = now, count = 0 }
            PaidWaves[src] = paid
        end
        local capped = paid.count >= (Config.MaxPaidWavesPerHour or 12)

        local reward = 0
        if Player and not tooFast and not capped then
            reward = Config.RewardPerWave
            paid.count = paid.count + 1
            Player.Functions.AddMoney(Config.RewardMoneyType, reward, 'qb-shootout wave clear')
        elseif capped then
            TriggerClientEvent('QBCore:Notify', src, 'No more cash rewards from this range for now. Come back later.', 'primary')
        end
        TriggerClientEvent('qb-shootout:client:waveCleared', src, session.wave, reward)
    end
end)

QBCore.Commands.Add('startballas', Lang:t('commands.start_description'), {}, false, function(source)
    startSession(source)
end)

QBCore.Commands.Add('stopballas', Lang:t('commands.stop_description'), {}, false, function(source)
    stopSession(source)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for src in pairs(Sessions) do
        QBCore.Functions.SetPlayerBucket(src, 0)
        TriggerClientEvent('qb-shootout:client:sessionEnded', src, 'resource_stopped')
    end
end)
