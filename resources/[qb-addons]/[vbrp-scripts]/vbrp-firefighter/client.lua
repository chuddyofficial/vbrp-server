local QBCore = exports['qb-core']:GetCoreObject()
local EV = 'vbrp-firefighter:'

local incidents = {}        -- [id] = public incident
local handles = {}          -- [id] = { script fire handles } (owner only)
local lastCount = {}        -- [id] = last fire count seen
local zeroTicks = {}        -- [id] = consecutive zero readings
local claimAt = {}          -- [id] = GetGameTimer of last claim attempt
local carrying              -- { id, netId }
local rescueNet = {}        -- [netId] = incidentId
local truckModel = joaat(Config.Station.truckModel)

local function notify(msg, kind)
    lib.notify({ description = msg, type = kind or 'inform' })
end

local function jobData()
    local pd = QBCore.Functions.GetPlayerData()
    return pd and pd.job or nil
end

local function isFireDuty()
    local j = jobData()
    return j and j.name == Config.FireJob and j.onduty
end

local function isResponder()
    local j = jobData()
    return j and Config.ResponderJobs[j.name] and j.onduty
end

local function radiusFor(size) return Config.FireRadius[size] or 6.0 end

-- ------------------------------------------------------------ fire spawning
local function loadGround(c)
    local t = GetGameTimer()
    RequestCollisionAtCoord(c.x, c.y, c.z)
    while not HasCollisionLoadedAroundEntity(PlayerPedId()) and GetGameTimer() - t < 3000 do
        RequestCollisionAtCoord(c.x, c.y, c.z)
        Wait(100)
    end
end

local function spawnRescue(id, c, size)
    local models = { 'a_m_m_business_01', 'a_f_y_business_01', 'a_m_y_stbla_01', 'a_f_m_downtown_01' }
    local hash = joaat(models[math.random(1, #models)])
    lib.requestModel(hash, 5000)
    local ox, oy = c.x + 1.5, c.y + 1.0
    local ok, gz = GetGroundZFor_3dCoord(ox, oy, c.z + 3.0, false)
    local ped = CreatePed(4, hash, ox, oy, ok and gz or c.z, math.random(0, 359) + 0.0, true, true)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped == 0 then return end
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedKeepTask(ped, true)
    lib.requestAnimDict('combat@damage@writhe', 3000)
    TaskPlayAnim(ped, 'combat@damage@writhe', 'writhe_loop', 8.0, -8.0, -1, 1, 0.0, false, false, false)
    TriggerServerEvent(EV .. 'server:rescueSpawned', id, NetworkGetNetworkIdFromEntity(ped))
end

RegisterNetEvent(EV .. 'client:spawn', function(id, coords, size, needRescue)
    if handles[id] then return end
    local c = vector3(coords.x, coords.y, coords.z)
    loadGround(c)
    handles[id] = {}
    local n = Config.FireCount[size] or 6
    local rad = radiusFor(size)
    for i = 1, n do
        local ang = math.random() * 6.2831
        local r = (i == 1) and 0.0 or math.random() * rad
        local x, y = c.x + math.cos(ang) * r, c.y + math.sin(ang) * r
        local ok, gz = GetGroundZFor_3dCoord(x, y, c.z + 4.0, false)
        local h = StartScriptFire(x, y, ok and gz or c.z, 3, false)
        handles[id][#handles[id] + 1] = h
        Wait(60)
    end
    if needRescue then spawnRescue(id, c, size) end
end)

local function clearFires(id, coords, size)
    local list = handles[id]
    if list then
        for _, h in ipairs(list) do RemoveScriptFire(h) end
        handles[id] = nil
    end
    if coords then
        StopFireInRange(coords.x, coords.y, coords.z, radiusFor(size or 3) + 10.0)
    end
    lastCount[id], zeroTicks[id] = nil, nil
end

RegisterNetEvent(EV .. 'client:stopFiresAt', function(id, coords, size)
    clearFires(id, coords, size)
end)

RegisterNetEvent(EV .. 'client:fireOut', function(id)
    local list = handles[id]
    if list then
        for _, h in ipairs(list) do RemoveScriptFire(h) end
        handles[id] = nil
    end
    lastCount[id], zeroTicks[id] = nil, nil
end)

RegisterNetEvent(EV .. 'client:cleanup', function(id, coords, size, rescueNetId)
    clearFires(id, coords, size)
    if rescueNetId and NetworkDoesNetworkIdExist(rescueNetId) then
        local ent = NetworkGetEntityFromNetworkId(rescueNetId)
        if ent and ent ~= 0 and DoesEntityExist(ent) then
            if carrying and carrying.id == id then
                DetachEntity(ent, true, true)
                ClearPedTasks(PlayerPedId())
                carrying = nil
            end
            if NetworkHasControlOfEntity(ent) then DeleteEntity(ent) end
        end
    end
end)

RegisterNetEvent(EV .. 'client:sync', function(list)
    incidents = {}
    rescueNet = {}
    for _, inc in ipairs(list) do
        incidents[inc.id] = inc
        if inc.rescue and inc.rescue.netId and inc.rescue.state ~= 'saved' then
            rescueNet[inc.rescue.netId] = inc.id
        end
    end
end)

CreateThread(function()
    Wait(4000)
    TriggerServerEvent(EV .. 'server:requestSync')
end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    Wait(3000)
    TriggerServerEvent(EV .. 'server:requestSync')
end)

-- ------------------------------------------------------------ claim + monitor
CreateThread(function()
    while true do
        Wait(2000)
        local pc = GetEntityCoords(PlayerPedId())
        for id, inc in pairs(incidents) do
            if inc.status == 'pending' and #(pc - vector3(inc.x, inc.y, inc.z)) <= Config.ClaimRange then
                local t = GetGameTimer()
                if not claimAt[id] or t - claimAt[id] > 8000 then
                    claimAt[id] = t
                    TriggerServerEvent(EV .. 'server:claim', id)
                end
            end
        end
    end
end)

local function creditActive(ped)
    if IsPedShooting(ped) then return true end
    local veh = GetVehiclePedIsIn(ped, false)
    return veh ~= 0 and GetEntityModel(veh) == truckModel
end

CreateThread(function()
    while true do
        local sleep = 1500
        local ped = PlayerPedId()
        local pc = GetEntityCoords(ped)
        for id, inc in pairs(incidents) do
            if inc.status == 'active' then
                local d = #(pc - vector3(inc.x, inc.y, inc.z))
                if d <= 75.0 then
                    sleep = 500
                    local n = GetNumberOfFiresInRange(inc.x, inc.y, inc.z, radiusFor(inc.size) + 8.0)
                    local prev = lastCount[id]
                    if prev and n < prev and creditActive(ped) then
                        TriggerServerEvent(EV .. 'server:credit', id, prev - n)
                    end
                    lastCount[id] = n
                    if n == 0 and prev ~= nil then
                        zeroTicks[id] = (zeroTicks[id] or 0) + 1
                        if zeroTicks[id] >= 4 then
                            zeroTicks[id] = 0
                            TriggerServerEvent(EV .. 'server:cleared', id)
                        end
                    else
                        zeroTicks[id] = 0
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- ------------------------------------------------------------ rescue carry
exports.ox_target:addGlobalPed({
    {
        name = 'vbrp_ff_carry',
        icon = 'fas fa-person-walking',
        label = 'Carry victim to ambulance',
        distance = 2.5,
        canInteract = function(entity)
            if carrying or not isResponder() then return false end
            if not NetworkGetEntityIsNetworked(entity) then return false end
            return rescueNet[NetworkGetNetworkIdFromEntity(entity)] ~= nil
        end,
        onSelect = function(data)
            local id = rescueNet[NetworkGetNetworkIdFromEntity(data.entity)]
            if id then TriggerServerEvent(EV .. 'server:rescuePickup', id) end
        end,
    },
})

local function dropVictim(id, ent)
    if ent and DoesEntityExist(ent) then
        DetachEntity(ent, true, true)
        lib.requestAnimDict('combat@damage@writhe', 3000)
        TaskPlayAnim(ent, 'combat@damage@writhe', 'writhe_loop', 8.0, -8.0, -1, 1, 0.0, false, false, false)
    end
    ClearPedTasks(PlayerPedId())
end

RegisterNetEvent(EV .. 'client:carryGranted', function(id, netId)
    if not netId or not NetworkDoesNetworkIdExist(netId) then return end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 then return end
    local t = GetGameTimer()
    NetworkRequestControlOfEntity(ent)
    while not NetworkHasControlOfEntity(ent) and GetGameTimer() - t < 2000 do Wait(50) end
    carrying = { id = id, netId = netId }
    local ped = PlayerPedId()
    lib.requestAnimDict('missfinale_c2mcs_1', 3000)
    lib.requestAnimDict('nm', 3000)
    ClearPedTasksImmediately(ent)
    TaskPlayAnim(ped, 'missfinale_c2mcs_1', 'fin_c2_mcs_1_camman', 8.0, -8.0, -1, 49, 0.0, false, false, false)
    TaskPlayAnim(ent, 'nm', 'firemans_carry', 8.0, -8.0, -1, 33, 0.0, false, false, false)
    AttachEntityToEntity(ent, ped, 0, 0.27, 0.15, 0.63, 0.5, 0.5, 180.0, false, false, false, false, 2, false)
    notify('Carrying victim. Bring them to the ambulance bay. [X] to put down.', 'inform')

    local shown = false
    while carrying and carrying.id == id do
        Wait(0)
        local pc = GetEntityCoords(ped)
        if IsEntityDead(ped) or not DoesEntityExist(ent) or not IsEntityAttachedToEntity(ent, ped) then
            if shown then lib.hideTextUI() end
            TriggerServerEvent(EV .. 'server:rescueDropped', id)
            if DoesEntityExist(ent) then dropVictim(id, ent) end
            carrying = nil
            break
        end
        DisableControlAction(0, 21, true)   -- no sprint while carrying
        if IsControlJustPressed(0, 73) then
            if shown then lib.hideTextUI() end
            TriggerServerEvent(EV .. 'server:rescueDropped', id)
            dropVictim(id, ent)
            carrying = nil
            break
        end
        if #(pc - Config.DropZone) <= Config.DropRadius then
            if not shown then lib.showTextUI('[E] Hand victim to paramedics'); shown = true end
            if IsControlJustPressed(0, 38) then
                lib.hideTextUI()
                DetachEntity(ent, true, true)
                ClearPedTasks(ped)
                TriggerServerEvent(EV .. 'server:rescueDeliver', id)
                carrying = nil
                -- local clean-up in case the server delete races ownership
                SetTimeout(1500, function()
                    if DoesEntityExist(ent) and NetworkHasControlOfEntity(ent) then DeleteEntity(ent) end
                end)
                break
            end
        elseif shown then
            lib.hideTextUI(); shown = false
        end
    end
end)

-- ------------------------------------------------------------ station
RegisterNetEvent(EV .. 'client:truckOut', function(netId, plate)
    local t = GetGameTimer()
    while not NetworkDoesNetworkIdExist(netId) and GetGameTimer() - t < 4000 do Wait(100) end
    if not NetworkDoesNetworkIdExist(netId) then return end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if plate then TriggerEvent('vehiclekeys:client:SetOwner', plate) end
    if veh and veh ~= 0 then
        local p = QBCore.Functions.GetPlate and QBCore.Functions.GetPlate(veh)
        if p and p ~= plate then TriggerEvent('vehiclekeys:client:SetOwner', p) end
    end
    notify('Fire truck ready. Keys received.', 'success')
end)

CreateThread(function()
    exports.ox_target:addSphereZone({
        coords = Config.Station.menu,
        radius = 2.2,
        debug = false,
        options = {
            {
                name = 'vbrp_ff_truck', icon = 'fas fa-truck-fast', label = 'Take fire truck', distance = 3.0,
                canInteract = isFireDuty,
                onSelect = function() TriggerServerEvent(EV .. 'server:takeTruck') end,
            },
            {
                name = 'vbrp_ff_return', icon = 'fas fa-rotate-left', label = 'Return fire truck', distance = 3.0,
                canInteract = isFireDuty,
                onSelect = function() TriggerServerEvent(EV .. 'server:returnTruck') end,
            },
            {
                name = 'vbrp_ff_gear', icon = 'fas fa-fire-extinguisher', label = 'Take fire extinguisher', distance = 3.0,
                canInteract = isFireDuty,
                onSelect = function() TriggerServerEvent(EV .. 'server:getGear') end,
            },
        },
    })
    local b = AddBlipForCoord(Config.Station.menu.x, Config.Station.menu.y, Config.Station.menu.z)
    SetBlipSprite(b, 436)
    SetBlipColour(b, 1)
    SetBlipScale(b, 0.7)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Fire Station')
    EndTextCommandSetBlipName(b)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(handles) do clearFires(id, nil) end
    pcall(function() lib.hideTextUI() end)
end)
