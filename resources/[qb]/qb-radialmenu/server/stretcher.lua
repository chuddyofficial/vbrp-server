RegisterNetEvent('qb-radialmenu:server:RemoveStretcher', function(pos, stretcherObject)
    -- SECURITY: caller must be near the stretcher being removed
    local ped = GetPlayerPed(source)
    if ped == 0 or type(pos) ~= 'vector3' and type(pos) ~= 'table' and type(pos) ~= 'vector4' then return end
    if type(pos.x) ~= 'number' or type(pos.y) ~= 'number' or type(pos.z) ~= 'number' then return end
    if #(GetEntityCoords(ped) - vector3(pos.x, pos.y, pos.z)) > 30.0 then return end
    TriggerClientEvent('qb-radialmenu:client:RemoveStretcherFromArea', -1, pos, stretcherObject)
end)

RegisterNetEvent('qb-radialmenu:Stretcher:BusyCheck', function(target, type)
    local src = source
    if not IsCloseToTarget(src, target) then return end
    TriggerClientEvent('qb-radialmenu:Stretcher:client:BusyCheck', target, source, type)
end)

RegisterNetEvent('qb-radialmenu:server:BusyResult', function(isBusy, target, type)
    local src = source
    if not IsCloseToTarget(src, target) then return end
    TriggerClientEvent('qb-radialmenu:client:Result', target, isBusy, type)
end)
