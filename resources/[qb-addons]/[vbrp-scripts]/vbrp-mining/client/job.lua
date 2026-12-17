-- ============================================================================
--  vbrp-mining  -  client: Miner job layer (foreman ped + menu, tool shop, haul truck, load / unload)
--  Everything here is intent only. The server checks distance, job, duty, level, money, truck state and pays.
-- ============================================================================
local F = Config.Job.foreman
local foremanPed = nil
local truckEntity, truckBlip = nil, nil

-- ---------------------------------------------------------------------------
--  Foreman ped (spawned only when the player is near)
-- ---------------------------------------------------------------------------
local function openForemanMenu()
    QBCore.Functions.TriggerCallback('vbrp-mining:cb:foreman', function(d)
        if type(d) ~= 'table' then
            return VMC.Toast('error', 'Foreman', 'The foreman is busy. Try again in a moment.', 3000)
        end
        local m = {
            { header = 'Mining Foreman', txt = ('Mining level %d  |  %s'):format(d.level or 0, d.shift or ''), isMenuHeader = true },
        }
        if d.canSignOn and not d.onDuty then
            m[#m + 1] = { header = d.isMiner and 'Clock in' or 'Sign on as a Miner', txt = d.isMiner and 'Start your shift' or ('Start as ' .. (d.gradeName ~= '' and d.gradeName or 'Miner')), params = { event = 'vbrp-mining:client:foremanAction', args = 'duty_on' } }
        elseif not d.canSignOn and not d.isMiner then
            m[#m + 1] = { header = 'You have another job', txt = 'Leave it before you join the mining crew', isMenuHeader = true }
        end
        if d.onDuty then
            m[#m + 1] = { header = 'Clock out', txt = 'End your shift and see the summary', params = { event = 'vbrp-mining:client:foremanAction', args = 'duty_off' } }
        end
        if d.haulEnabled and d.onDuty then
            if d.hasTruck then
                m[#m + 1] = { header = 'Return haul truck', txt = ('Carrying %d / %d ore. Empty it at the depot first. Refunds your deposit.'):format(d.truckUnits or 0, d.truckCapacity or 0), params = { event = 'vbrp-mining:client:foremanAction', args = 'return' } }
            else
                m[#m + 1] = { header = 'Rent haul truck', txt = ('Deposit $%d (refunded). Needs mining level %d.'):format(d.deposit or 0, d.haulMinLevel or 0), params = { event = 'vbrp-mining:client:foremanAction', args = 'rent' } }
            end
        end
        if d.buyer then
            m[#m + 1] = { header = 'Sell ore', txt = 'The mine office buys common and uncommon ore', params = { event = 'vbrp-mining:client:sellMenu' } }
        end
        m[#m + 1] = { header = 'Buy gear', txt = 'Pickaxe, jackhammer, helmet, gloves, lantern', params = { event = 'vbrp-mining:client:shopMenu' } }
        if d.isMiner then
            m[#m + 1] = { header = 'Quit mining job', txt = 'Hand in your hard hat', params = { event = 'vbrp-mining:client:foremanAction', args = 'quit' } }
        end
        m[#m + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        exports['qb-menu']:openMenu(m)
    end)
end

local ALLOWED_ACTIONS = { duty_on = true, duty_off = true, quit = true, rent = true, ['return'] = true }

RegisterNetEvent('vbrp-mining:client:foremanAction', function(action)
    if type(action) ~= 'string' or not ALLOWED_ACTIONS[action] then return end
    TriggerServerEvent('vbrp-mining:server:foreman', action)
end)

RegisterNetEvent('vbrp-mining:client:shopMenu', function()
    local m = { { header = 'Mining gear', txt = 'Paid in cash. Tools wear down with use.', isMenuHeader = true } }
    for _, entry in ipairs(Config.ToolShop or {}) do
        local def = QBCore.Shared.Items[entry.item]
        m[#m + 1] = {
            header = (def and def.label or entry.item) .. ('  -  $%d'):format(entry.price),
            txt = entry.desc or '',
            params = { event = 'vbrp-mining:client:buy', args = entry.item },
        }
    end
    m[#m + 1] = { header = 'Back', params = { event = 'vbrp-mining:client:foremanMenu' } }
    exports['qb-menu']:openMenu(m)
end)

RegisterNetEvent('vbrp-mining:client:foremanMenu', function() openForemanMenu() end)

-- sell menu: the inventory view is display only; the server re-counts and prices everything
RegisterNetEvent('vbrp-mining:client:sellMenu', function()
    local have = {}
    local data = QBCore.Functions.GetPlayerData()
    for _, it in pairs(data and data.items or {}) do
        if it and Config.BasicBuyer.prices[it.name] then have[it.name] = (have[it.name] or 0) + (it.amount or 0) end
    end
    local m = { { header = 'Ore buyer', txt = 'Modest prices. Refined goods pay far more.', isMenuHeader = true } }
    local sum, any = 0, false
    local names = {}
    for name in pairs(have) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local n, price = have[name], Config.BasicBuyer.prices[name]
        local def = QBCore.Shared.Items[name]
        any = true
        sum = sum + n * price
        m[#m + 1] = { header = ('Sell %dx %s'):format(n, def and def.label or name), txt = ('$%d each  -  $%d'):format(price, n * price), params = { event = 'vbrp-mining:client:sell', args = name } }
    end
    if any then
        table.insert(m, 2, { header = 'Sell everything', txt = ('About $%d'):format(sum), params = { event = 'vbrp-mining:client:sell', args = 'all' } })
    else
        m[#m + 1] = { header = 'Nothing to sell', txt = 'Mine some ore first.', isMenuHeader = true }
    end
    m[#m + 1] = { header = 'Back', params = { event = 'vbrp-mining:client:foremanMenu' } }
    exports['qb-menu']:openMenu(m)
end)

RegisterNetEvent('vbrp-mining:client:sell', function(which)
    if type(which) ~= 'string' then return end
    TriggerServerEvent('vbrp-mining:server:sell', which)
end)

RegisterNetEvent('vbrp-mining:client:buy', function(item)
    if type(item) ~= 'string' then return end
    TriggerServerEvent('vbrp-mining:server:buy', item)
end)

local function spawnForeman()
    local hash = VMC.LoadModel(F.model)
    if not hash then return end
    local ped = CreatePed(4, hash, F.coords.x, F.coords.y, F.coords.z - 1.0, F.coords.w, false, false)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(hash)
    foremanPed = ped
    exports['ox_target']:AddTargetEntity(ped, {
        options = {
            { type = 'client', icon = 'fas fa-helmet-safety', label = 'Talk to the Foreman', action = function() openForemanMenu() end },
        },
        distance = F.interactDistance,
    })
end

local function removeForeman()
    if foremanPed and DoesEntityExist(foremanPed) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(foremanPed) end)
        DeleteEntity(foremanPed)
    end
    foremanPed = nil
end

CreateThread(function()
    local lim = 90.0
    while true do
        local pc = GetEntityCoords(PlayerPedId())
        local d = #(pc - vec3(F.coords.x, F.coords.y, F.coords.z))
        if d < lim and not (foremanPed and DoesEntityExist(foremanPed)) then
            foremanPed = nil
            spawnForeman()
        elseif d >= lim + 20.0 and foremanPed then
            removeForeman()
        end
        Wait(d < lim and 2000 or 4000)
    end
end)

-- ---------------------------------------------------------------------------
--  Haul truck
-- ---------------------------------------------------------------------------
local function requestHaul(kind)
    if VMC.busy then return end
    VMC.busy = true
    VMC.pendingNode = nil
    TriggerServerEvent('vbrp-mining:server:haul', kind)
    VMC.Watchdog(6000)
end

local function clearTruck()
    if truckEntity and DoesEntityExist(truckEntity) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(truckEntity) end)
    end
    if truckBlip and DoesBlipExist(truckBlip) then RemoveBlip(truckBlip) end
    truckEntity, truckBlip = nil, nil
    VMC.truckNet, VMC.truckPlate = nil, nil
end

RegisterNetEvent('vbrp-mining:client:truck', function(netId, plate)
    clearTruck()
    if type(netId) ~= 'number' then return end
    CreateThread(function()
        local t = GetGameTimer()
        while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() - t < 8000 do Wait(100) end
        if not NetworkDoesEntityExistWithNetworkId(netId) then return end
        local veh = NetToVeh(netId)
        if not veh or veh == 0 then return end
        truckEntity = veh
        VMC.truckNet, VMC.truckPlate = netId, plate
        if type(plate) == 'string' then
            TriggerEvent('vehiclekeys:client:SetOwner', plate)
        end
        truckBlip = AddBlipForEntity(veh)
        SetBlipSprite(truckBlip, 477)
        SetBlipColour(truckBlip, 47)
        SetBlipScale(truckBlip, 0.8)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Haul Truck')
        EndTextCommandSetBlipName(truckBlip)
        exports['ox_target']:AddTargetEntity(veh, {
            options = {
                { type = 'client', icon = 'fas fa-dolly', label = 'Load ore into the truck', canInteract = function() return not VMC.busy end, action = function() requestHaul('load') end },
                { type = 'client', icon = 'fas fa-truck-ramp-box', label = 'Unload ore (ore depot)', canInteract = function() return not VMC.busy end, action = function() requestHaul('unload') end },
            },
            distance = 3.0,
        })
    end)
end)

RegisterNetEvent('vbrp-mining:client:haulStart', function(nonce, durationMs, kind)
    if not VMC.busy or VMC.nonce or VMC.pendingNode then
        if type(nonce) == 'string' then TriggerServerEvent('vbrp-mining:server:cancel', nonce) end
        return
    end
    if type(nonce) ~= 'string' or type(durationMs) ~= 'number' or (kind ~= 'load' and kind ~= 'unload') then
        return VMC.Idle()
    end
    VMC.nonce = nonce
    local ped = PlayerPedId()
    if truckEntity and DoesEntityExist(truckEntity) then
        local c = GetEntityCoords(truckEntity)
        TaskTurnPedToFaceCoord(ped, c.x, c.y, c.z, 500)
        Wait(520)
    end
    exports['progressbar']:Progress({
        name = 'vbrp_mining_haul',
        duration = durationMs,
        label = kind == 'load' and 'Loading ore...' or 'Unloading ore...',
        useWhileDead = false,
        canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        animation = { animDict = 'anim@heists@box_carry@', anim = 'idle', flags = 49 },
        prop = { model = 'prop_cs_cardbox_01', bone = 60309, coords = vec3(0.05, 0.05, -0.1), rotation = vec3(0.0, 0.0, 0.0) },
    }, function(cancelled)
        local n = VMC.nonce
        if not n then return end
        if cancelled then
            TriggerServerEvent('vbrp-mining:server:cancel', n)
            VMC.Idle()
        else
            TriggerServerEvent('vbrp-mining:server:haulDone', n)
            SetTimeout(5000, function() if VMC.nonce == n then VMC.Idle() end end)
        end
    end)
end)

-- the truck vanished (destroyed / deleted): forget it locally (the server reconciles its own record)
CreateThread(function()
    while true do
        Wait(5000)
        if truckEntity and not DoesEntityExist(truckEntity) then clearTruck() end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeForeman()
    clearTruck()
end)
