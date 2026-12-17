local QBCore = exports['qb-core']:GetCoreObject()

-- Dedicated relationship groups so this minigame's peds are hostile only to the player
-- who's fighting them, without touching the server's real AMBIENT_GANG_BALLAS relationship
-- (that group is set to Respect the player here, so ambient Grove Street Ballas stay neutral).
-- Ballas hate the player and the backup group; backup hates the Ballas group and likes the player.
local shootoutGroup = nil
local backupGroup = nil

local function ensureRelationshipGroups()
    if shootoutGroup and backupGroup then return shootoutGroup, backupGroup end

    shootoutGroup = AddRelationshipGroup('qb_shootout_ballas')
    backupGroup = AddRelationshipGroup('qb_shootout_lspd')

    SetRelationshipBetweenGroups(5, shootoutGroup, `PLAYER`) -- 5 = Hate
    SetRelationshipBetweenGroups(5, `PLAYER`, shootoutGroup)

    SetRelationshipBetweenGroups(5, shootoutGroup, backupGroup)
    SetRelationshipBetweenGroups(5, backupGroup, shootoutGroup)

    SetRelationshipBetweenGroups(0, backupGroup, `PLAYER`) -- 0 = Companion (friendly, won't shoot you)
    SetRelationshipBetweenGroups(0, `PLAYER`, backupGroup)

    return shootoutGroup, backupGroup
end

local inSession = false
local currentBucket = nil
local currentWave = 0
local spawnedPeds = {}
local spawnedBackup = {}
local leashThread = nil

local function destroyPedList(list)
    for _, ped in ipairs(list) do
        if DoesEntityExist(ped) then
            SetEntityAsMissionEntity(ped, true, true)
            DeleteEntity(ped)
        end
    end
end

local function cleanupPeds()
    destroyPedList(spawnedPeds)
    destroyPedList(spawnedBackup)
    spawnedPeds = {}
    spawnedBackup = {}
end

local function teleportToArena()
    local ped = PlayerPedId()
    DoScreenFadeOut(300)
    Wait(350)
    SetEntityCoords(ped, Config.ArenaCenter.x, Config.ArenaCenter.y, Config.ArenaCenter.z, false, false, false, true)
    Wait(200)
    DoScreenFadeIn(300)
end

local function teleportOut(originalCoords)
    local ped = PlayerPedId()
    DoScreenFadeOut(300)
    Wait(350)
    SetEntityCoords(ped, originalCoords.x, originalCoords.y, originalCoords.z, false, false, false, true)
    Wait(200)
    DoScreenFadeIn(300)
end

local returnCoords = nil

local function stopLeashThread()
    leashThread = nil
end

local function startLeashThread()
    leashThread = true
    CreateThread(function()
        local myThread = leashThread
        while leashThread == myThread and inSession do
            Wait(1000)
            local ped = PlayerPedId()
            local dist = #(GetEntityCoords(ped) - Config.ArenaCenter)
            if dist > Config.ArenaRadius then
                TriggerServerEvent('qb-shootout:server:stop')
                break
            end
        end
    end)
end

-- combatMode: 'player' tasks the ped to fight the player directly (Ballas).
-- 'hated' tasks it to engage whatever hated relationship group is nearest (LSPD backup,
-- so they fight the Ballas rather than the player they're friendly with).
local function spawnCombatPed(model, spawnPoint, group, weapon, health, armor, accuracy, combatMode)
    RequestModel(model)
    local timeout = 0
    while not HasModelLoaded(model) and timeout < 5000 do
        Wait(50)
        timeout = timeout + 50
    end
    if not HasModelLoaded(model) then return nil end

    local ped = CreatePed(4, model, spawnPoint.x, spawnPoint.y, spawnPoint.z, spawnPoint.w, true, true)
    SetModelAsNoLongerNeeded(model)

    SetEntityAsMissionEntity(ped, true, true)
    SetPedFleeAttributes(ped, 0, false)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCombatAttributes(ped, 46, true) -- BF_CanFightArmedPedsWhenNotArmed
    SetPedCombatAttributes(ped, 5, true) -- BF_AlwaysFight
    SetPedCombatRange(ped, 2) -- far
    SetPedAccuracy(ped, accuracy)
    SetPedArmour(ped, armor)
    SetEntityHealth(ped, health)
    SetPedRelationshipGroupHash(ped, group)

    GiveWeaponToPed(ped, weapon, 250, false, true)

    if combatMode == 'hated' then
        TaskCombatHatedTargetsAroundPed(ped, 100.0, 0)
    else
        TaskCombatPed(ped, PlayerPedId(), 0, 16)
    end

    return ped
end

local function spawnWavePeds(wave, pedCount, backupCount, accuracy)
    cleanupPeds()
    local group, backup = ensureRelationshipGroups()

    for i = 1, pedCount do
        local spawnPoint = Config.SpawnPoints[((i - 1) % #Config.SpawnPoints) + 1]
        local model = Config.PedModels[math.random(1, #Config.PedModels)]
        local weapon = Config.Weapons[math.random(1, #Config.Weapons)]

        local ped = spawnCombatPed(model, spawnPoint, group, weapon, Config.PedHealth, Config.PedArmor, accuracy, 'player')
        if ped then
            spawnedPeds[#spawnedPeds + 1] = ped

            CreateThread(function()
                local netId = NetworkGetNetworkIdFromEntity(ped)
                while DoesEntityExist(ped) do
                    Wait(300)
                    if IsEntityDead(ped) then
                        TriggerServerEvent('qb-shootout:server:pedKilled', netId, wave)
                        break
                    end
                end
            end)
        end
    end

    for i = 1, backupCount do
        -- offset into the spawn point list so backup doesn't land on top of the Ballas
        local spawnPoint = Config.SpawnPoints[((pedCount + i - 1) % #Config.SpawnPoints) + 1]
        local model = Config.BackupPedModels[math.random(1, #Config.BackupPedModels)]

        local ped = spawnCombatPed(model, spawnPoint, backup, Config.BackupWeapon, Config.BackupHealth, Config.BackupArmor, Config.BackupAccuracy, 'hated')
        if ped then
            spawnedBackup[#spawnedBackup + 1] = ped
        end
    end

    currentWave = wave
    QBCore.Functions.Notify(Lang:t('info.wave_start', { wave = wave, count = pedCount }), 'primary', 4000)
end

RegisterNetEvent('qb-shootout:client:start', function(bucket)
    inSession = true
    currentBucket = bucket
    currentWave = 0
    returnCoords = GetEntityCoords(PlayerPedId())

    teleportToArena()
    QBCore.Functions.Notify(Lang:t('info.session_start'), 'primary', 4000)
    startLeashThread()

    TriggerServerEvent('qb-shootout:server:requestWave')
end)

RegisterNetEvent('qb-shootout:client:spawnWave', function(wave, pedCount, backupCount, accuracy, bucket)
    if not inSession or bucket ~= currentBucket then return end
    spawnWavePeds(wave, pedCount, backupCount, accuracy)
end)

RegisterNetEvent('qb-shootout:client:waveCleared', function(wave, reward)
    QBCore.Functions.Notify(Lang:t('info.wave_cleared', { wave = wave, reward = reward }), 'success', 4000)
    cleanupPeds()

    CreateThread(function()
        Wait(Config.NextWaveDelay)
        if inSession then
            TriggerServerEvent('qb-shootout:server:requestWave')
        end
    end)
end)

RegisterNetEvent('qb-shootout:client:sessionEnded', function(reason)
    if not inSession then return end
    inSession = false
    stopLeashThread()
    cleanupPeds()

    -- Skip the teleport-back on death: qb-ambulancejob owns positioning during its own
    -- revive/respawn flow, so we just drop the bucket and stay out of its way.
    if returnCoords and reason ~= 'died' then
        teleportOut(returnCoords)
    end
    returnCoords = nil

    currentBucket = nil
    currentWave = 0

    if reason == 'disconnected' or reason == 'died' then return end
    QBCore.Functions.Notify(Lang:t('info.session_end_stopped'), 'primary', 4000)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    cleanupPeds()
end)

AddEventHandler('baseevents:onPlayerDied', function()
    if inSession then
        TriggerServerEvent('qb-shootout:server:stop', 'died')
    end
end)
