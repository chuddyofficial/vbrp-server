local QBCore = exports['qb-core']:GetCoreObject()
local active = nil       -- { veh, netId, plate }
local panelOpen = false

local function isLeoOnDuty()
    local pd = QBCore.Functions.GetPlayerData()
    return pd and pd.job and pd.job.type == 'leo' and pd.job.onduty
end

local function sirenCarNearby()
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    local cur = GetVehiclePedIsIn(ped, false)
    if cur ~= 0 and GetVehicleClass(cur) == 18 and IsVehicleSirenOn(cur) then return true end
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if GetVehicleClass(v) == 18 and IsVehicleSirenOn(v) and #(GetEntityCoords(v) - pc) < 40.0 then return true end
    end
    return false
end

local function closeUi()
    panelOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function startStop(veh)
    if panelOpen or not veh or veh == 0 or not DoesEntityExist(veh) then return end
    if not isLeoOnDuty() then return QBCore.Functions.Notify('On-duty police only.', 'error') end
    if GetVehicleClass(veh) == 18 then return QBCore.Functions.Notify('That is an emergency vehicle.', 'error') end
    if not sirenCarNearby() then return QBCore.Functions.Notify('Turn on your emergency lights first.', 'error') end
    if not NetworkGetEntityIsNetworked(veh) then return QBCore.Functions.Notify('Cannot stop this vehicle.', 'error') end
    local netId = NetworkGetNetworkIdFromEntity(veh)
    QBCore.Functions.TriggerCallback('vbrp-trafficstop:begin', function(data)
        if not data or data.error then return QBCore.Functions.Notify(data and data.error or 'Failed.', 'error') end
        data.vehName = GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(veh)))
        active = { veh = veh, netId = netId, plate = data.plate }
        panelOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', data = data })
    end, netId)
end

-- Raycast the vehicle ahead (for the key / command when sitting in the police car).
local function vehicleAhead()
    local ped = PlayerPedId()
    local from = GetEntityCoords(ped)
    local base = GetVehiclePedIsIn(ped, false)
    local fwd = GetEntityForwardVector(base ~= 0 and base or ped)
    local to = from + fwd * 35.0
    local ray = StartShapeTestCapsule(from.x, from.y, from.z, to.x, to.y, to.z, 3.0, 10, base ~= 0 and base or ped, 7)
    local _, hit, _, _, ent = GetShapeTestResult(ray)
    if hit == 1 and IsEntityAVehicle(ent) then return ent end
    return 0
end

RegisterCommand('vbrp_pullover', function()
    if not isLeoOnDuty() then return end
    local v = vehicleAhead()
    if v == 0 then return QBCore.Functions.Notify('No vehicle ahead to pull over.', 'error') end
    startStop(v)
end, false)
RegisterKeyMapping('vbrp_pullover', 'Police: pull over vehicle ahead', 'keyboard', Config.PullOverKey)

RegisterCommand('trafficlog', function()
    if not isLeoOnDuty() then return QBCore.Functions.Notify('On-duty police only.', 'error') end
    QBCore.Functions.TriggerCallback('vbrp-trafficstop:log', function(res)
        panelOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'log', rows = res.rows or {}, supervisor = res.supervisor })
    end)
end, false)

CreateThread(function()
    exports.ox_target:addGlobalVehicle({
        {
            name = 'vbrp_trafficstop',
            icon = 'fa-solid fa-traffic-light',
            label = 'Pull over / traffic stop',
            distance = 6.0,
            canInteract = function(entity)
                return isLeoOnDuty() and GetVehicleClass(entity) ~= 18
            end,
            onSelect = function(data) startStop(data.entity) end,
        },
    })
end)

-- NUI
RegisterNUICallback('close', function(_, cb)
    TriggerServerEvent('vbrp-trafficstop:cancel')
    closeUi()
    if active and active.keep then active.keep = nil end
    active = nil
    cb('ok')
end)

RegisterNUICallback('keepOpenLog', function(_, cb)
    ExecuteCommand('trafficlog')
    cb('ok')
end)

RegisterNUICallback('outcome', function(d, cb)
    cb('ok')
    if not active then return end
    local kind = d.kind
    local detail = tostring(d.detail or ''):sub(1, 180)
    local a = active
    if kind == 'citation' then
        if type(d.codes) ~= 'table' then return end
        QBCore.Functions.TriggerCallback('vbrp-trafficstop:authCitation', function(auth)
            if not auth or not auth.ok then return QBCore.Functions.Notify('Citation was not authorised.', 'error') end
            local issued, pending = 0, #auth.codes
            for _, code in ipairs(auth.codes) do
                QBCore.Functions.TriggerCallback('qb-policejob:server:issueCitation', function(res)
                    pending = pending - 1
                    if res and res.success then issued = issued + 1 else QBCore.Functions.Notify(res and res.message or 'Citation failed.', 'error') end
                    if pending == 0 then
                        if issued > 0 then
                            TriggerServerEvent('vbrp-trafficstop:finish', 'citation', detail)
                            QBCore.Functions.Notify(('%d citation(s) issued.'):format(issued), 'success')
                            closeUi(); active = nil
                        end
                    end
                end, { targetServerId = auth.targetServerId, code = code })
            end
        end, d.codes)
        return
    end
    TriggerServerEvent('vbrp-trafficstop:finish', kind, detail)
    closeUi()
    active = nil
    if kind == 'impound' then
        QBCore.Functions.Notify('Step out and stand next to the vehicle to complete the impound.', 'primary', 6000)
        SetTimeout(500, function() TriggerEvent('police:client:ImpoundVehicle', false, Config.ImpoundPrice) end)
    elseif kind == 'arrest' then
        QBCore.Functions.Notify('Use the cuff / escort options on the driver.', 'primary', 6000)
        SetTimeout(500, function() TriggerEvent('police:client:CuffPlayer') end)
    end
end)

-- Fleeing check
CreateThread(function()
    local away = 0
    while true do
        Wait(1000)
        if active and active.veh and DoesEntityExist(active.veh) then
            local d = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(active.veh))
            if d > Config.FleeDistance and GetEntitySpeed(active.veh) > 3.0 then away = away + 1 else away = 0 end
            if away >= 3 then
                away = 0
                local pos = GetEntityCoords(active.veh)
                local plate = active.plate
                TriggerServerEvent('vbrp-trafficstop:fled')
                if Config.FleeDispatch and GetResourceState('ps-dispatch') == 'started' then
                    pcall(function()
                        exports['ps-dispatch']:CustomAlert({
                            coords = pos, message = 'Vehicle fleeing traffic stop', dispatchCode = 'trafficflee',
                            code = '10-80', icon = 'fas fa-car', priority = 1, plate = plate,
                            radius = 0, sprite = 225, color = 1, scale = 1.0, length = 3, jobs = { 'leo' },
                        })
                    end)
                end
                closeUi()
                active = nil
            end
        else
            away = 0
        end
    end
end)
