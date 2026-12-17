-- Limp-home kits (anyone): get a broken car moving. They do not change the saved condition, only what the vehicle does right now.
local QBCore = exports['qb-core']:GetCoreObject()

local busy = false

local function nearestVehicle(radius)
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return nil end   -- get out first
    local pos = GetEntityCoords(ped)
    local best, bestD = nil, radius + 0.01
    for _, v in ipairs(GetGamePool('CVehicle')) do
        local d = #(GetEntityCoords(v) - pos)
        if d < bestD then best, bestD = v, d end
    end
    return best
end

RegisterNetEvent('vbrp-mechanic:client:useKit', function(kit)
    local def = Config.Kits[kit]
    if not def or busy then return end
    local veh = nearestVehicle(3.5)
    if not veh then return VM.notify('Stand next to the vehicle (outside it).', 'error') end
    busy = true
    if kit ~= Config.Items.tireKit then SetVehicleDoorOpen(veh, 4, false, false) end
    local ok = lib.progressBar({
        duration = (def.seconds or 10) * 1000, label = 'Repairing', useWhileDead = false, canCancel = true,
        disable = { move = true, car = true, combat = true }, anim = { dict = 'mini@repair', clip = 'fixing_a_player', flag = 1 },
    })
    if kit ~= Config.Items.tireKit and DoesEntityExist(veh) then SetVehicleDoorShut(veh, 4, false) end
    busy = false
    if not ok then return VM.notify('Cancelled.', 'error') end
    TriggerServerEvent('vbrp-mechanic:server:kitDone', kit, NetworkGetNetworkIdFromEntity(veh))
end)

RegisterNetEvent('vbrp-mechanic:client:kitApply', function(kit, netId, def)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    if def.engine then SetVehicleEngineHealth(veh, math.max(GetVehicleEngineHealth(veh), def.engine + 0.0)) end
    if def.body then SetVehicleBodyHealth(veh, math.max(GetVehicleBodyHealth(veh), def.body + 0.0)) end
    if kit == Config.Items.tireKit then
        for i = 0, 7 do SetVehicleTyreFixed(veh, i) end
    end
    VM.notify('Patched up. Get it to a mechanic soon.', 'success')
end)
