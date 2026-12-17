
RegisterNetEvent('ulc:setBlackout', function(netId, state)
    print("[ULC] Setting blackout to " .. tostring(state) .. " on vehicle " .. tostring(netId))
    -- SECURITY: valid netId, boolean state, and the vehicle must be near the caller
    if type(netId) ~= 'number' or type(state) ~= 'boolean' then return end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) or GetEntityType(vehicle) ~= 2 then return end
    local ped = GetPlayerPed(source)
    if ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) > 30.0 then return end
    Entity(vehicle).state.ulc_blackout = state
end)

