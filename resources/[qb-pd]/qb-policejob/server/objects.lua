local Objects = {}

local function CreateObjectId()
    if Objects then
        local objectId = math.random(10000, 99999)
        while Objects[objectId] do
            objectId = math.random(10000, 99999)
        end
        return objectId
    else
        local objectId = math.random(10000, 99999)
        return objectId
    end
end

local function IsOnDutyLeo(src)
    local P = exports['qb-core']:GetPlayer(src)
    return P and P.PlayerData.job.type == 'leo' and P.PlayerData.job.onduty
end

RegisterNetEvent('police:server:spawnObject', function(type)
    local src = source
    if not IsOnDutyLeo(src) then return end
    local objectId = CreateObjectId()
    Objects[objectId] = type
    TriggerClientEvent('police:client:spawnObject', src, objectId, type, src)
end)

RegisterNetEvent('police:server:deleteObject', function(objectId)
    if not IsOnDutyLeo(source) then return end
    TriggerClientEvent('police:client:removeObject', -1, objectId)
end)

RegisterNetEvent('police:server:SyncSpikes', function(table)
    if not IsOnDutyLeo(source) then return end
    TriggerClientEvent('police:client:SyncSpikes', -1, table)
end)
