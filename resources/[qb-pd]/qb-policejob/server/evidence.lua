local sharedItems = exports['qb-core']:GetShared('Items')
local sharedWeapons = exports['qb-core']:GetShared('Weapons')

local Casings = {}
local BloodDrops = {}
local FingerDrops = {}
local PlayerStatus = {}

-- Functions

local function CreateBloodId()
    if BloodDrops then
        local bloodId = math.random(10000, 99999)
        while BloodDrops[bloodId] do
            bloodId = math.random(10000, 99999)
        end
        return bloodId
    else
        local bloodId = math.random(10000, 99999)
        return bloodId
    end
end

local function CreateFingerId()
    if FingerDrops then
        local fingerId = math.random(10000, 99999)
        while FingerDrops[fingerId] do
            fingerId = math.random(10000, 99999)
        end
        return fingerId
    else
        local fingerId = math.random(10000, 99999)
        return fingerId
    end
end

local function CreateCasingId()
    if Casings then
        local caseId = math.random(10000, 99999)
        while Casings[caseId] do
            caseId = math.random(10000, 99999)
        end
        return caseId
    else
        local caseId = math.random(10000, 99999)
        return caseId
    end
end

-- Callbacks

QBCore.Functions.CreateCallback('police:GetPlayerStatus', function(source, cb, playerId)
    local Cop = exports['qb-core']:GetPlayer(source)
    if not Cop or Cop.PlayerData.job.type ~= 'leo' or not Cop.PlayerData.job.onduty then cb({}) return end
    local Player = exports['qb-core']:GetPlayer(playerId)
    local statList = {}
    if Player then
        if PlayerStatus[Player.PlayerData.source] and next(PlayerStatus[Player.PlayerData.source]) then
            for k in pairs(PlayerStatus[Player.PlayerData.source]) do
                statList[#statList + 1] = PlayerStatus[Player.PlayerData.source][k].text
            end
        end
    end
    cb(statList)
end)

-- Events

-- per-source throttle: these events broadcast to every client, so they must not be spammable
local lastCreate = {}
local function Throttled(src, key, ms)
    local now = GetGameTimer()
    local k = key .. src
    if lastCreate[k] and now - lastCreate[k] < ms then return true end
    lastCreate[k] = now
    return false
end

AddEventHandler('playerDropped', function()
    local src = source
    lastCreate['blood' .. src], lastCreate['finger' .. src], lastCreate['casing' .. src] = nil, nil, nil
end)

local function IsLeo(src)
    local P = exports['qb-core']:GetPlayer(src)
    return P and P.PlayerData.job.type == 'leo'
end

-- evidence bag info arrives from the client: only on-duty officers, whitelisted string fields, capped length
local function IsLeoOnDuty(src)
    local P = exports['qb-core']:GetPlayer(src)
    return P and P.PlayerData.job.type == 'leo' and P.PlayerData.job.onduty
end

local function CleanEvidenceInfo(info, evType, fields)
    if type(info) ~= 'table' then return nil end
    local out = { type = evType }
    for _, f in ipairs(fields) do
        local v = info[f]
        if type(v) == 'string' or type(v) == 'number' then
            out[f] = type(v) == 'string' and v:sub(1, 100) or v
        end
    end
    return out
end

RegisterNetEvent('evidence:server:UpdateStatus', function(data)
    local src = source
    PlayerStatus[src] = data
end)

RegisterNetEvent('evidence:server:CreateBloodDrop', function(citizenid, bloodtype, coords)
    if Throttled(source, 'blood', 500) then return end
    local bloodId = CreateBloodId()
    BloodDrops[bloodId] = {
        dna = citizenid,
        bloodtype = bloodtype
    }
    TriggerClientEvent('evidence:client:AddBlooddrop', -1, bloodId, citizenid, bloodtype, coords)
end)

RegisterNetEvent('evidence:server:CreateFingerDrop', function(coords)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player or Throttled(src, 'finger', 500) then return end
    local fingerId = CreateFingerId()
    FingerDrops[fingerId] = Player.PlayerData.metadata['fingerprint']
    TriggerClientEvent('evidence:client:AddFingerPrint', -1, fingerId, Player.PlayerData.metadata['fingerprint'], coords)
end)

RegisterNetEvent('evidence:server:ClearBlooddrops', function(blooddropList)
    if not IsLeo(source) or type(blooddropList) ~= 'table' then return end
    if blooddropList and next(blooddropList) then
        for _, v in pairs(blooddropList) do
            TriggerClientEvent('evidence:client:RemoveBlooddrop', -1, v)
            BloodDrops[v] = nil
        end
    end
end)

RegisterNetEvent('evidence:server:AddBlooddropToInventory', function(bloodId, bloodInfo)
    local src = source
    if not IsLeoOnDuty(src) then return end
    bloodInfo = CleanEvidenceInfo(bloodInfo, 'blood', { 'label', 'street', 'dnalabel', 'bloodtype' })
    if not bloodInfo then return end
    if BloodDrops[bloodId] and BloodDrops[bloodId].bloodtype then bloodInfo.bloodtype = BloodDrops[bloodId].bloodtype end
    if exports['qb-inventory']:RemoveItem(src, 'empty_evidence_bag', 1, false, 'evidence:server:AddBlooddropToInventory') then
        if exports['qb-inventory']:AddItem(src, 'filled_evidence_bag', 1, false, bloodInfo, 'evidence:server:AddBlooddropToInventory') then
            TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems['filled_evidence_bag'], 'add')
            TriggerClientEvent('evidence:client:RemoveBlooddrop', -1, bloodId)
            BloodDrops[bloodId] = nil
        end
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.have_evidence_bag'), 'error')
    end
end)

RegisterNetEvent('evidence:server:AddFingerprintToInventory', function(fingerId, fingerInfo)
    local src = source
    if not IsLeoOnDuty(src) then return end
    fingerInfo = CleanEvidenceInfo(fingerInfo, 'fingerprint', { 'label', 'street', 'fingerprint' })
    if not fingerInfo then return end
    if FingerDrops[fingerId] then fingerInfo.fingerprint = FingerDrops[fingerId] end
    if exports['qb-inventory']:RemoveItem(src, 'empty_evidence_bag', 1, false, 'evidence:server:AddFingerprintToInventory') then
        if exports['qb-inventory']:AddItem(src, 'filled_evidence_bag', 1, false, fingerInfo, 'evidence:server:AddFingerprintToInventory') then
            TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems['filled_evidence_bag'], 'add')
            TriggerClientEvent('evidence:client:RemoveFingerprint', -1, fingerId)
            FingerDrops[fingerId] = nil
        end
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.have_evidence_bag'), 'error')
    end
end)

RegisterNetEvent('evidence:server:CreateCasing', function(weapon, coords)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player or Throttled(src, 'casing', 100) then return end
    local casingId = CreateCasingId()
    local weaponInfo = sharedWeapons[weapon]
    local serieNumber = nil
    if weaponInfo then
        local weaponItem = Player.GetItemByName(weaponInfo['name'])
        if weaponItem then
            if weaponItem.info and weaponItem.info ~= '' then
                serieNumber = weaponItem.info.serie
            end
        end
    end
    TriggerClientEvent('evidence:client:AddCasing', -1, casingId, weapon, coords, serieNumber)
end)

RegisterNetEvent('evidence:server:ClearCasings', function(casingList)
    if not IsLeo(source) or type(casingList) ~= 'table' then return end
    if casingList and next(casingList) then
        for _, v in pairs(casingList) do
            TriggerClientEvent('evidence:client:RemoveCasing', -1, v)
            Casings[v] = nil
        end
    end
end)

RegisterNetEvent('evidence:server:AddCasingToInventory', function(casingId, casingInfo)
    local src = source
    if not IsLeoOnDuty(src) then return end
    casingInfo = CleanEvidenceInfo(casingInfo, 'casing', { 'label', 'street', 'ammolabel', 'ammotype', 'serie' })
    if not casingInfo then return end
    if exports['qb-inventory']:RemoveItem(src, 'empty_evidence_bag', 1, false, 'evidence:server:AddCasingToInventory') then
        if exports['qb-inventory']:AddItem(src, 'filled_evidence_bag', 1, false, casingInfo, 'evidence:server:AddCasingToInventory') then
            TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems['filled_evidence_bag'], 'add')
            TriggerClientEvent('evidence:client:RemoveCasing', -1, casingId)
            Casings[casingId] = nil
        end
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.have_evidence_bag'), 'error')
    end
end)
