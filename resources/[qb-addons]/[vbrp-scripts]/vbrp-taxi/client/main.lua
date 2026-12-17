local QBCore = exports['qb-core']:GetCoreObject()

local PlayerData = QBCore.Functions.GetPlayerData() or {}
local meterShown = false
local lastCall = nil      -- { id, name, t }
local npc = nil           -- { pickup, model, ped, state }

local function jobOk()
    local j = PlayerData.job
    return j and j.name == Config.Job
end

local function myGrade()
    local g = PlayerData.job and PlayerData.job.grade
    return tonumber(g and g.level) or 0
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() PlayerData = QBCore.Functions.GetPlayerData() end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job) PlayerData.job = job end)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(data) PlayerData = data end)

-- ---------------------------------------------------------------------------
--  Depot
-- ---------------------------------------------------------------------------
local function openGarage()
    if not jobOk() then return lib.notify({ title = 'Taxi', description = 'Taxi drivers only', type = 'error' }) end
    local opts = {}
    local g = myGrade()
    for _, v in ipairs(Config.Vehicles) do
        local ok = g >= v.grade
        opts[#opts + 1] = {
            title = v.label,
            description = ok and v.model or ('Requires grade ' .. v.grade),
            icon = 'car',
            disabled = not ok,
            onSelect = function() TriggerServerEvent('vbrp-taxi:server:takeCab', v.model) end,
        }
    end
    opts[#opts + 1] = {
        title = 'Return company cab', icon = 'rotate-left',
        onSelect = function() TriggerServerEvent('vbrp-taxi:server:returnCab') end,
    }
    lib.registerContext({ id = 'vbrp_taxi_garage', title = Config.Depot.label, options = opts })
    lib.showContext('vbrp_taxi_garage')
end

CreateThread(function()
    local d = Config.Depot
    local blip = AddBlipForCoord(d.coords.x, d.coords.y, d.coords.z)
    SetBlipSprite(blip, d.blip.sprite)
    SetBlipColour(blip, d.blip.colour)
    SetBlipScale(blip, d.blip.scale)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(d.label)
    EndTextCommandSetBlipName(blip)

    exports.ox_target:addSphereZone({
        coords = d.coords,
        radius = d.radius,
        debug = false,
        options = {
            { name = 'vbrp_taxi_garage', icon = 'fa-solid fa-taxi', label = 'Company cabs', groups = Config.Job, onSelect = openGarage },
            { name = 'vbrp_taxi_duty', icon = 'fa-solid fa-clock', label = 'Toggle duty', groups = Config.Job,
              onSelect = function() TriggerServerEvent('QBCore:ToggleDuty') end },
        },
    })
end)

RegisterNetEvent('vbrp-taxi:client:cabReady', function(netId, plate)
    local timeout = GetGameTimer() + 6000
    while not NetworkDoesNetworkIdExist(netId) and GetGameTimer() < timeout do Wait(50) end
    local veh = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
    while (veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < timeout do
        Wait(50)
        veh = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
    end
    if veh == 0 or not DoesEntityExist(veh) then return end
    pcall(function() exports['cdn-fuel']:SetFuel(veh, 100.0) end)
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    TriggerEvent('vehiclekeys:client:SetOwner', plate or QBCore.Functions.GetPlate(veh))
    SetVehicleEngineOn(veh, true, true, false)
end)

-- ---------------------------------------------------------------------------
--  Meter NUI
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-taxi:client:meter', function(state)
    if state and state.active then
        meterShown = true
        SendNUIMessage({ action = 'meter', data = state })
    else
        meterShown = false
        SendNUIMessage({ action = 'hide' })
    end
end)

RegisterCommand('taximeter', function() TriggerServerEvent('vbrp-taxi:server:toggleMeter') end, false)
RegisterKeyMapping('taximeter', 'Taxi: start / stop fare meter', 'keyboard', 'PAGEUP')

-- ---------------------------------------------------------------------------
--  Passenger payment + rating
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-taxi:client:pay', function(d)
    if type(d) ~= 'table' then return end
    local tipOpts = {}
    for _, p in ipairs(d.tips or { 0 }) do
        tipOpts[#tipOpts + 1] = { value = tostring(p), label = p == 0 and 'No tip' or (tostring(p) .. '%') }
    end
    local fields = {
        { type = 'select', label = 'Tip', options = tipOpts, default = tostring((d.tips or { 0 })[1]), required = true },
    }
    if d.canRate then
        fields[#fields + 1] = { type = 'slider', label = 'Rate your driver', min = 1, max = 5, step = 1, default = 5 }
    end
    local avgTxt = d.avg and (' | driver %.1f/5'):format(d.avg) or ''
    local res = lib.inputDialog(('Taxi fare $%d - %s%s'):format(d.fare, d.driverName or 'driver', avgTxt), fields)
    if res then
        TriggerServerEvent('vbrp-taxi:server:payResponse', tonumber(res[1]) or 0, d.canRate and res[2] or nil)
    else
        TriggerServerEvent('vbrp-taxi:server:payResponse', 0, nil)
    end
end)

-- ---------------------------------------------------------------------------
--  Calls
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-taxi:client:newCall', function(c)
    if not jobOk() or type(c) ~= 'table' then return end
    lastCall = { id = c.id, name = c.name, t = GetGameTimer() }
    lib.notify({ title = 'Taxi call', description = (tostring(c.name) .. ' needs a taxi. PageDown to accept, or /taxicalls'), type = 'inform', duration = 10000 })
    PlaySoundFrontend(-1, 'Menu_Accept', 'Phone_SoundSet_Default', true)
end)

RegisterCommand('taxiaccept', function()
    if not lastCall or GetGameTimer() - lastCall.t > 30000 then
        return lib.notify({ title = 'Taxi', description = 'No recent call (use /taxicalls)', type = 'error' })
    end
    TriggerServerEvent('vbrp-taxi:server:callAccept', lastCall.id)
    lastCall = nil
end, false)
RegisterKeyMapping('taxiaccept', 'Taxi: accept latest call', 'keyboard', 'PAGEDOWN')

RegisterNetEvent('vbrp-taxi:client:callAssigned', function(c)
    if type(c) ~= 'table' or not c.coords then return end
    SetNewWaypoint(c.coords.x + 0.0, c.coords.y + 0.0)
    lib.notify({ title = 'Taxi', description = ('Pickup %s, ETA ~%d min. Waypoint set%s'):format(c.name or '?', c.eta or 0, c.dispatched and ' (dispatched)' or ''), type = 'success', duration = 8000 })
end)

local function fmtDist(m)
    if not m then return '?' end
    if m >= 1000 then return ('%.1f km'):format(m / 1000) end
    return ('%d m'):format(m)
end

local function stars(avg, n)
    if not avg then return 'no ratings' end
    return ('%.2f / 5 (%d)'):format(avg, n or 0)
end

local function openCalls(forceDispatch)
    local data = lib.callback.await('vbrp-taxi:overview', false)
    if not data then return lib.notify({ title = 'Taxi', description = 'You must be on duty as a taxi driver', type = 'error' }) end
    local isDisp = data.dispatcher and forceDispatch

    local opts = {}
    for _, c in ipairs(data.calls) do
        local callId = c.id
        local desc = ('%s | %s | %ds ago'):format(c.state == 'open' and 'Open' or ('Assigned: ' .. tostring(c.driverName)), fmtDist(c.dist), c.age)
        opts[#opts + 1] = {
            title = c.name, description = desc, icon = 'location-dot',
            onSelect = function()
                if not isDisp then
                    TriggerServerEvent('vbrp-taxi:server:callAccept', callId)
                    return
                end
                local sub = {}
                if c.state == 'open' then
                    for _, cab in ipairs(data.cabs) do
                        if cab.free then
                            local cabSrc = cab.src
                            sub[#sub + 1] = {
                                title = ('Assign: %s'):format(cab.name),
                                description = ('%s | %s | %s'):format(cab.plate, fmtDist(cab.dist), stars(cab.avg, cab.ratings)),
                                icon = 'taxi',
                                onSelect = function() TriggerServerEvent('vbrp-taxi:server:dispatchAssign', callId, cabSrc) end,
                            }
                        end
                    end
                    if #sub == 0 then sub[1] = { title = 'No free cab with a company vehicle', disabled = true } end
                end
                sub[#sub + 1] = {
                    title = 'Cancel this call', icon = 'ban',
                    onSelect = function() TriggerServerEvent('vbrp-taxi:server:dispatchCancel', callId) end,
                }
                lib.registerContext({ id = 'vbrp_taxi_call', title = 'Call: ' .. tostring(c.name), menu = 'vbrp_taxi_dispatch', options = sub })
                lib.showContext('vbrp_taxi_call')
            end,
        }
    end
    if #opts == 0 then opts[1] = { title = 'No calls right now', disabled = true } end

    if isDisp then
        opts[#opts + 1] = { title = 'On-duty cabs', description = tostring(#data.cabs) .. ' on duty', icon = 'taxi', readOnly = true }
        for _, cab in ipairs(data.cabs) do
            opts[#opts + 1] = {
                title = cab.name,
                description = ('%s | %s | %s | %s'):format(cab.plate, cab.state, fmtDist(cab.dist), stars(cab.avg, cab.ratings)),
                icon = 'user', readOnly = true,
            }
        end
    end
    lib.registerContext({ id = 'vbrp_taxi_dispatch', title = isDisp and 'Taxi dispatch' or 'Open taxi calls', options = opts })
    lib.showContext('vbrp_taxi_dispatch')
end

RegisterCommand('taxicalls', function() openCalls(false) end, false)
RegisterCommand('taxidispatch', function() openCalls(true) end, false)

local function showStats()
    local s = lib.callback.await('vbrp-taxi:myStats', false)
    if not s then return end
    lib.alertDialog({
        header = 'Taxi record',
        content = ('Level: **%s** (%d XP)  \nTrips: **%d**  \nEarned: **$%d**  \nRating: **%s**'):format(s.title, s.xp, s.trips, s.earned, stars(s.avg, s.ratings)),
        centered = true,
    })
end
RegisterCommand('taxistats', showStats, false)

RegisterCommand('taxinpc', function()
    if npc then
        TriggerServerEvent('vbrp-taxi:server:npcCancel')
    else
        TriggerServerEvent('vbrp-taxi:server:npcRequest')
    end
end, false)

RegisterCommand('taximenu', function()
    if not jobOk() then return lib.notify({ title = 'Taxi', description = 'Taxi drivers only', type = 'error' }) end
    lib.registerContext({
        id = 'vbrp_taxi_menu', title = 'Taxi',
        options = {
            { title = 'Start / stop meter', icon = 'gauge', onSelect = function() TriggerServerEvent('vbrp-taxi:server:toggleMeter') end },
            { title = 'Open calls', icon = 'phone', onSelect = function() openCalls(false) end },
            { title = 'Dispatcher view', icon = 'tower-broadcast', onSelect = function() openCalls(true) end },
            { title = 'NPC fare (start / cancel)', icon = 'person', onSelect = function() ExecuteCommand('taxinpc') end },
            { title = 'My record', icon = 'star', onSelect = showStats },
            { title = 'Return cab (at depot)', icon = 'rotate-left', onSelect = function() TriggerServerEvent('vbrp-taxi:server:returnCab') end },
        },
    })
    lib.showContext('vbrp_taxi_menu')
end, false)

-- ---------------------------------------------------------------------------
--  NPC fares
-- ---------------------------------------------------------------------------
local function cleanNpc(arrived)
    local n = npc
    npc = nil
    if not n then return end
    if n.blip and DoesBlipExist(n.blip) then RemoveBlip(n.blip) end
    if n.ped and DoesEntityExist(n.ped) then
        local ped = n.ped
        CreateThread(function()
            if arrived then
                TaskLeaveVehicle(ped, GetVehiclePedIsIn(ped, false), 0)
                Wait(3500)
                TaskWanderStandard(ped, 10.0, 10)
                Wait(6000)
            end
            if DoesEntityExist(ped) then DeleteEntity(ped) end
        end)
    end
end

RegisterNetEvent('vbrp-taxi:client:npcAssigned', function(d)
    if type(d) ~= 'table' or not d.pickup then return end
    cleanNpc(false)
    local blip = AddBlipForCoord(d.pickup.x, d.pickup.y, d.pickup.z)
    SetBlipSprite(blip, 280)
    SetBlipColour(blip, 5)
    SetBlipRoute(blip, true)
    npc = { pickup = d.pickup, model = d.model, state = 'pickup', blip = blip }
    SetNewWaypoint(d.pickup.x + 0.0, d.pickup.y + 0.0)
    lib.notify({ title = 'Taxi', description = 'A customer is waiting. Drive to the marked pickup', type = 'inform' })

    CreateThread(function()
        local me = npc
        while npc == me and me.state == 'pickup' do
            Wait(500)
            local pc = GetEntityCoords(PlayerPedId())
            local dist = #(pc - vec3(me.pickup.x, me.pickup.y, me.pickup.z))
            if dist < 120.0 and not me.ped then
                local hash = joaat(me.model)
                lib.requestModel(hash, 5000)
                if npc ~= me then break end
                local ped = CreatePed(4, hash, me.pickup.x, me.pickup.y, me.pickup.z - 1.0, me.pickup.w, true, true)
                SetEntityAsMissionEntity(ped, true, true)
                SetBlockingOfNonTemporaryEvents(ped, true)
                SetPedFleeAttributes(ped, 0, false)
                SetPedCanBeDraggedOut(ped, false)
                SetEntityInvincible(ped, true)
                TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
                me.ped = ped
                SetModelAsNoLongerNeeded(hash)
            end
            if me.ped and dist < 14.0 then
                local veh = GetVehiclePedIsIn(PlayerPedId(), false)
                if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == PlayerPedId() and GetEntitySpeed(veh) < 3.0 then
                    ClearPedTasks(me.ped)
                    TaskEnterVehicle(me.ped, veh, 8000, 2, 1.0, 1, 0)
                    local limit = GetGameTimer() + 9000
                    while npc == me and GetGameTimer() < limit and not IsPedInVehicle(me.ped, veh, false) do Wait(200) end
                    if npc == me and IsPedInVehicle(me.ped, veh, false) then
                        me.state = 'drive'
                        if me.blip and DoesBlipExist(me.blip) then RemoveBlip(me.blip); me.blip = nil end
                        TriggerServerEvent('vbrp-taxi:server:npcBoarded')
                        return
                    else
                        TaskStartScenarioInPlace(me.ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
                    end
                end
            end
        end
    end)
end)

RegisterNetEvent('vbrp-taxi:client:npcDrive', function(d)
    if not npc or type(d) ~= 'table' or not d.dest then return end
    local blip = AddBlipForCoord(d.dest.x, d.dest.y, d.dest.z)
    SetBlipSprite(blip, 1)
    SetBlipColour(blip, 2)
    SetBlipRoute(blip, true)
    npc.blip = blip
    SetNewWaypoint(d.dest.x + 0.0, d.dest.y + 0.0)
    lib.notify({ title = 'Taxi', description = 'Customer on board. Take them to the destination', type = 'success' })
end)

RegisterNetEvent('vbrp-taxi:client:npcEnd', function(arrived)
    cleanNpc(arrived == true)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if npc and npc.ped and DoesEntityExist(npc.ped) then DeleteEntity(npc.ped) end
    if npc and npc.blip and DoesBlipExist(npc.blip) then RemoveBlip(npc.blip) end
end)

-- chat hints
CreateThread(function()
    Wait(2000)
    TriggerEvent('chat:addSuggestion', '/taxi', 'Call a taxi to your location')
    TriggerEvent('chat:addSuggestion', '/taxicancel', 'Cancel your taxi request')
    TriggerEvent('chat:addSuggestion', '/taximenu', 'Taxi job menu (drivers)')
    TriggerEvent('chat:addSuggestion', '/taxicalls', 'Open taxi calls (drivers)')
    TriggerEvent('chat:addSuggestion', '/taxidispatch', 'Dispatcher view (dispatcher grade)')
    TriggerEvent('chat:addSuggestion', '/taxinpc', 'Start / cancel an NPC fare (drivers)')
    TriggerEvent('chat:addSuggestion', '/taximeter', 'Start / stop the fare meter (drivers)')
    TriggerEvent('chat:addSuggestion', '/taxistats', 'Your taxi level and rating')
end)
