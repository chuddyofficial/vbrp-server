-- ============================================================================
--  vbrp-trucking  -  client: dispatcher menu, rig (truck + trailer) handling, delivery sign-off
-- ============================================================================
local D = Config.Depot
local dispatcherPed
local rig = { truck = nil, trailer = nil, dest = nil, blips = {}, plate = nil }

local function openMenu(m)
    if GetResourceState('qb-menu') == 'started' then exports['qb-menu']:openMenu(m) end
end

-- ---------------------------------------------------------------------------
--  Dispatcher menu
-- ---------------------------------------------------------------------------
local function openDispatcher()
    QBCore.Functions.TriggerCallback('vbrp-trucking:cb:depot', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Freight Dispatcher', txt = ('Trucking level %d%s'):format(d.level or 0, d.gradeName ~= '' and (' - ' .. d.gradeName) or ''), isMenuHeader = true } }
        if not d.onDuty then
            if d.canSignOn then
                m[#m + 1] = { header = d.isTrucker and 'Clock in' or 'Sign on as a Trucker', txt = 'Take freight contracts for cash and XP', params = { event = 'vbrp-trucking:client:depotDo', args = { 'duty_on' } } }
            else
                m[#m + 1] = { header = 'Leave your current job first', isMenuHeader = true }
            end
        else
            if d.contract then
                m[#m + 1] = { header = 'Current contract', txt = ('%s to %s - about $%d - %d min left'):format(d.contract.class, d.contract.dest, d.contract.pay, d.contract.minutes), isMenuHeader = true }
                m[#m + 1] = { header = 'Cancel contract', txt = ('Truck must be at the depot. Costs %d%% of the deposit.'):format(math.floor(Config.Truck.cancelFeePct * 100)), params = { event = 'vbrp-trucking:client:depotDo', args = { 'cancel' } } }
            else
                if not d.hasRig then
                    m[#m + 1] = { header = 'Company truck', txt = ('$%d cash deposit, refunded on return'):format(d.deposit), isMenuHeader = true }
                end
                for _, o in ipairs(d.offers or {}) do
                    m[#m + 1] = { header = ('%s  -  about $%d'):format(o.class, o.pay), txt = ('%s  (%.1f km)'):format(o.dest, o.km), icon = o.icon, params = { event = 'vbrp-trucking:client:depotDo', args = { 'take', o.id } } }
                end
                if #(d.offers or {}) == 0 then m[#m + 1] = { header = 'No contracts available', isMenuHeader = true } end
            end
            if d.hasRig and not d.contract then
                m[#m + 1] = { header = 'Return truck', txt = 'Refund minus damage and fuel fees', params = { event = 'vbrp-trucking:client:depotDo', args = { 'return' } } }
            end
            if not d.hasRig then
                m[#m + 1] = { header = 'Clock out', params = { event = 'vbrp-trucking:client:depotDo', args = { 'duty_off' } } }
            end
        end
        if d.isTrucker and not d.hasRig then
            m[#m + 1] = { header = 'Quit the job', params = { event = 'vbrp-trucking:client:depotDo', args = { 'quit' } } }
        end
        m[#m + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        openMenu(m)
    end)
end

RegisterNetEvent('vbrp-trucking:client:depotDo', function(args)
    if type(args) ~= 'table' or type(args[1]) ~= 'string' then return end
    TriggerServerEvent('vbrp-trucking:server:depot', args[1], args[2])
end)

-- ---------------------------------------------------------------------------
--  Rig
-- ---------------------------------------------------------------------------
local function clearBlips()
    for _, b in pairs(rig.blips) do if b and DoesBlipExist(b) then RemoveBlip(b) end end
    rig.blips = {}
end

local function clearTrailerTarget()
    if rig.trailer and DoesEntityExist(rig.trailer) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(rig.trailer) end)
    end
end

local function clearRig(keepTruck)
    clearTrailerTarget()
    if rig.blips.dest and DoesBlipExist(rig.blips.dest) then RemoveBlip(rig.blips.dest) end
    if rig.blips.trailer and DoesBlipExist(rig.blips.trailer) then RemoveBlip(rig.blips.trailer) end
    rig.blips.dest, rig.blips.trailer = nil, nil
    rig.trailer, rig.dest = nil, nil
    if not keepTruck then
        if rig.blips.truck and DoesBlipExist(rig.blips.truck) then RemoveBlip(rig.blips.truck) end
        rig.blips.truck = nil
        rig.truck, rig.plate = nil, nil
    end
end

local function entityBlip(e, sprite, colour, name)
    local b = AddBlipForEntity(e)
    SetBlipSprite(b, sprite)
    SetBlipColour(b, colour)
    SetBlipScale(b, 0.8)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(name)
    EndTextCommandSetBlipName(b)
    return b
end

local function setTruck(netId, plate, fuel)
    local veh = VTC.WaitNet(netId)
    if not veh then return end
    rig.truck, rig.plate = veh, plate
    if type(plate) == 'string' then TriggerEvent('vehiclekeys:client:SetOwner', plate) end
    if type(fuel) == 'number' then pcall(function() SetVehicleFuelLevel(veh, fuel + 0.0) end) end
    if rig.blips.truck and DoesBlipExist(rig.blips.truck) then RemoveBlip(rig.blips.truck) end
    rig.blips.truck = entityBlip(veh, 477, 47, 'Company Truck')
end

local function requestUnload()
    if VTC.busy then return end
    VTC.busy = true
    TriggerServerEvent('vbrp-trucking:server:startUnload')
    VTC.Watchdog(6000)
end

RegisterNetEvent('vbrp-trucking:client:rig', function(data)
    if type(data) ~= 'table' then
        clearRig(false)
        return
    end
    clearRig(true)
    CreateThread(function()
        if data.newRig or not (rig.truck and DoesEntityExist(rig.truck)) then
            setTruck(data.truckNet, data.plate, data.fuel)
        end
        local trailer = VTC.WaitNet(data.trailerNet)
        if not trailer then return end
        rig.trailer = trailer
        rig.dest = data.dest
        rig.blips.trailer = entityBlip(trailer, 479, 3, 'Your Trailer')
        local d = data.dest
        local b = AddBlipForCoord(d.x, d.y, d.z)
        SetBlipSprite(b, 478)
        SetBlipColour(b, 5)
        SetBlipScale(b, 0.9)
        SetBlipRoute(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Delivery: ' .. tostring(d.label))
        EndTextCommandSetBlipName(b)
        rig.blips.dest = b
        exports['ox_target']:AddTargetEntity(trailer, {
            options = { {
                type = 'client', icon = 'fas fa-clipboard-check', label = 'Sign off delivery',
                canInteract = function() return not VTC.busy end,
                action = function() requestUnload() end,
            } },
            distance = 5.0,
        })
        -- couple the trailer once the cab is close (the player can also reverse onto it)
        local tried = 0
        while rig.trailer == trailer and DoesEntityExist(trailer) and rig.truck and DoesEntityExist(rig.truck) and tried < 60 do
            if IsVehicleAttachedToTrailer(rig.truck) then break end
            local d2 = #(GetEntityCoords(rig.truck) - GetEntityCoords(trailer))
            if d2 < 14.0 and GetPedInVehicleSeat(rig.truck, -1) == PlayerPedId() then
                AttachVehicleToTrailer(rig.truck, trailer, 12.0)    -- VERIFY: auto-couple works with this truck/trailer pair
            end
            tried = tried + 1
            Wait(1000)
        end
    end)
end)

RegisterNetEvent('vbrp-trucking:client:truckOnly', function(netId, plate)
    CreateThread(function() setTruck(netId, plate) end)
end)

RegisterNetEvent('vbrp-trucking:client:unloadStart', function(nonce, durationMs)
    if not VTC.busy or VTC.nonce then
        if type(nonce) == 'string' then TriggerServerEvent('vbrp-trucking:server:cancel', nonce) end
        return
    end
    if type(nonce) ~= 'string' or type(durationMs) ~= 'number' then return VTC.Idle() end
    VTC.nonce = nonce
    exports['progressbar']:Progress({
        name = 'vbrp_trucking_unload',
        duration = durationMs,
        label = 'Signing off and unloading...',
        useWhileDead = false,
        canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        animation = { animDict = 'missheistdockssetup1clipboard@base', anim = 'base', flags = 49 },   -- VERIFY clip
        prop = { model = 'prop_notepad_01', bone = 18905, coords = vec3(0.1, 0.02, 0.05), rotation = vec3(10.0, 0.0, 0.0) },
    }, function(cancelled)
        local n = VTC.nonce
        if not n then return end
        if cancelled then
            TriggerServerEvent('vbrp-trucking:server:cancel', n)
            VTC.Idle()
        else
            TriggerServerEvent('vbrp-trucking:server:finishUnload', n)
            SetTimeout(5000, function() if VTC.nonce == n then VTC.Idle() end end)
        end
    end)
end)

-- ---------------------------------------------------------------------------
--  Dispatcher ped (streamed by distance)
-- ---------------------------------------------------------------------------
local function spawnDispatcher()
    local def = D.dispatcher
    local hash = VTC.LoadModel(def.model)
    if not hash then return end
    local ped = CreatePed(4, hash, def.coords.x, def.coords.y, def.coords.z - 1.0, def.coords.w, false, false)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(hash)
    dispatcherPed = ped
    exports['ox_target']:AddTargetEntity(ped, {
        options = { { type = 'client', icon = 'fas fa-truck-moving', label = 'Talk to the Dispatcher', action = function() openDispatcher() end } },
        distance = def.interactDistance,
    })
end

local function removeDispatcher()
    if dispatcherPed and DoesEntityExist(dispatcherPed) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(dispatcherPed) end)
        DeleteEntity(dispatcherPed)
    end
    dispatcherPed = nil
end

CreateThread(function()
    local c = D.dispatcher.coords
    local lim = 90.0
    while true do
        local d = #(GetEntityCoords(PlayerPedId()) - vec3(c.x, c.y, c.z))
        if d < lim and not (dispatcherPed and DoesEntityExist(dispatcherPed)) then
            dispatcherPed = nil
            spawnDispatcher()
        elseif d >= lim + 20.0 and dispatcherPed then
            removeDispatcher()
        end
        Wait(d < lim and 2000 or 4000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeDispatcher()
    clearTrailerTarget()
    clearBlips()
end)
