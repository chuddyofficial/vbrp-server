-- ============================================================================
--  vbrp-fishing  -  client: Harbourmaster, fillet station, fish market, rental boat
--  Menus are qb-menu; every button only sends intent to the server, which re-validates everything.
-- ============================================================================
local masterPed, marketPed
local boatEntity, boatBlip
local M, MK, F = Config.Job.master, Config.Job.market, Config.Job.fillet

local function openMenu(m)
    if GetResourceState('qb-menu') == 'started' then exports['qb-menu']:openMenu(m) end
end

local function describe(t)
    local parts = {}
    for item, n in pairs(t) do
        local d = QBCore.Shared.Items[item]
        parts[#parts + 1] = ('%dx %s'):format(n, d and d.label or item)
    end
    table.sort(parts)
    return table.concat(parts, ', ')
end

-- ---------------------------------------------------------------------------
--  Harbourmaster
-- ---------------------------------------------------------------------------
local function openMaster()
    QBCore.Functions.TriggerCallback('vbrp-fishing:cb:master', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Harbourmaster', txt = ('Fishing level %d%s'):format(d.level or 0, d.gradeName ~= '' and (' - ' .. d.gradeName) or ''), isMenuHeader = true } }
        if d.onDuty then
            m[#m + 1] = { header = 'Clock out', txt = 'End your shift', params = { event = 'vbrp-fishing:client:masterDo', args = { 'duty_off' } } }
        elseif d.canSignOn then
            m[#m + 1] = { header = d.isFisher and 'Clock in' or 'Sign on as a Fisher', txt = 'Bonus XP and better market prices while on duty', params = { event = 'vbrp-fishing:client:masterDo', args = { 'duty_on' } } }
        end
        m[#m + 1] = { header = 'Fishing gear', txt = 'Rods, bait and nets (cash)', params = { event = 'vbrp-fishing:client:gearMenu' } }
        m[#m + 1] = { header = 'Rent a boat', txt = d.hasBoat and 'You already have a boat out' or 'Needed for net fishing', params = { event = 'vbrp-fishing:client:boatMenu' } }
        if d.hasBoat then
            m[#m + 1] = { header = 'Return boat', txt = 'Deposit refunded minus damage', params = { event = 'vbrp-fishing:client:masterDo', args = { 'return' } } }
        end
        if d.isFisher then
            m[#m + 1] = { header = 'Quit the job', params = { event = 'vbrp-fishing:client:masterDo', args = { 'quit' } } }
        end
        m[#m + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        openMenu(m)
    end)
end

RegisterNetEvent('vbrp-fishing:client:masterDo', function(args)
    if type(args) ~= 'table' or type(args[1]) ~= 'string' then return end
    TriggerServerEvent('vbrp-fishing:server:master', args[1], args[2])
end)

RegisterNetEvent('vbrp-fishing:client:gearMenu', function()
    QBCore.Functions.TriggerCallback('vbrp-fishing:cb:master', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Fishing gear', txt = 'Paid in cash. Rods wear down with use.', isMenuHeader = true } }
        for _, g in ipairs(d.shop or {}) do
            local def = QBCore.Shared.Items[g.item]
            for _, amt in ipairs(g.amounts or { 1 }) do
                local head = ('%dx %s  -  $%d'):format(amt, def and def.label or g.item, g.price * amt)
                if g.locked then
                    m[#m + 1] = { header = head, txt = ('Needs fishing level %d'):format(g.minLevel or 0), isMenuHeader = true }
                else
                    m[#m + 1] = { header = head, txt = g.desc or '', params = { event = 'vbrp-fishing:client:buy', args = { g.item, amt } } }
                end
            end
        end
        m[#m + 1] = { header = 'Back', params = { event = 'vbrp-fishing:client:masterMenu' } }
        openMenu(m)
    end)
end)

RegisterNetEvent('vbrp-fishing:client:buy', function(args)
    if type(args) ~= 'table' or type(args[1]) ~= 'string' or type(args[2]) ~= 'number' then return end
    TriggerServerEvent('vbrp-fishing:server:buy', args[1], args[2])
end)

RegisterNetEvent('vbrp-fishing:client:boatMenu', function()
    QBCore.Functions.TriggerCallback('vbrp-fishing:cb:master', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Rental boats', txt = 'Deposit in cash, refunded on return', isMenuHeader = true } }
        for _, b in ipairs(d.boats or {}) do
            local head = ('%s  -  $%d deposit'):format(b.label, b.deposit)
            if b.locked then
                m[#m + 1] = { header = head, txt = ('Needs fishing level %d'):format(b.minLevel), isMenuHeader = true }
            else
                m[#m + 1] = { header = head, params = { event = 'vbrp-fishing:client:masterDo', args = { 'rent', b.model } } }
            end
        end
        m[#m + 1] = { header = 'Back', params = { event = 'vbrp-fishing:client:masterMenu' } }
        openMenu(m)
    end)
end)

RegisterNetEvent('vbrp-fishing:client:masterMenu', function() openMaster() end)

-- ---------------------------------------------------------------------------
--  Market
-- ---------------------------------------------------------------------------
local function openMarket()
    QBCore.Functions.TriggerCallback('vbrp-fishing:cb:market', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Fish market', txt = 'Prices drop when the market is flooded and recover over time.', isMenuHeader = true } }
        if #(d.sellable or {}) > 0 then
            m[#m + 1] = { header = 'Sell everything', txt = ('About $%d'):format(d.estimate or 0), params = { event = 'vbrp-fishing:client:sell', args = 'all' } }
            for _, s in ipairs(d.sellable) do
                local def = QBCore.Shared.Items[s.item]
                m[#m + 1] = { header = ('Sell %dx %s'):format(s.count, def and def.label or s.item), txt = ('$%d each'):format(s.price), params = { event = 'vbrp-fishing:client:sell', args = s.item } }
            end
        else
            m[#m + 1] = { header = 'Nothing to sell', isMenuHeader = true }
        end
        m[#m + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        openMenu(m)
    end)
end

RegisterNetEvent('vbrp-fishing:client:sell', function(which)
    if type(which) ~= 'string' then return end
    TriggerServerEvent('vbrp-fishing:server:sell', which)
end)

-- ---------------------------------------------------------------------------
--  Fillet station
-- ---------------------------------------------------------------------------
local function requestFillet()
    if VFC.busy then return end
    VFC.busy = true
    TriggerServerEvent('vbrp-fishing:server:fillet')
    VFC.Watchdog(6000)
end

RegisterNetEvent('vbrp-fishing:client:filletStart', function(nonce, durationMs, label)
    if not VFC.busy or VFC.nonce then
        if type(nonce) == 'string' then TriggerServerEvent('vbrp-fishing:server:cancel', nonce) end
        return
    end
    if type(nonce) ~= 'string' or type(durationMs) ~= 'number' then return VFC.Idle() end
    VFC.nonce = nonce
    exports['progressbar']:Progress({
        name = 'vbrp_fishing_fillet',
        duration = durationMs,
        label = type(label) == 'string' and label or 'Filleting fish...',
        useWhileDead = false,
        canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        animation = { animDict = 'anim@amb@business@coc@coc_unpack_cut_left@', anim = 'coke_cut_v1_coccutter', flags = 49 },   -- VERIFY clip
    }, function(cancelled)
        local n = VFC.nonce
        if not n then return end
        if cancelled then
            TriggerServerEvent('vbrp-fishing:server:cancel', n)
            VFC.Idle()
        else
            TriggerServerEvent('vbrp-fishing:server:finish', n, true)
            SetTimeout(5000, function() if VFC.nonce == n then VFC.Idle() end end)
        end
    end)
end)

-- ---------------------------------------------------------------------------
--  Rental boat (keys + blip)
-- ---------------------------------------------------------------------------
local function clearBoat()
    if boatBlip and DoesBlipExist(boatBlip) then RemoveBlip(boatBlip) end
    boatEntity, boatBlip = nil, nil
    VFC.boatNet, VFC.boatPlate = nil, nil
end

RegisterNetEvent('vbrp-fishing:client:boat', function(netId, plate)
    clearBoat()
    if type(netId) ~= 'number' then return end
    CreateThread(function()
        local t = GetGameTimer()
        while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() - t < 8000 do Wait(100) end
        if not NetworkDoesEntityExistWithNetworkId(netId) then return end
        local veh = NetToVeh(netId)
        if not veh or veh == 0 then return end
        boatEntity = veh
        VFC.boatNet, VFC.boatPlate = netId, plate
        boatBlip = AddBlipForEntity(veh)
        SetBlipSprite(boatBlip, 427)
        SetBlipColour(boatBlip, 3)
        SetBlipScale(boatBlip, 0.8)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Rental Boat')
        EndTextCommandSetBlipName(boatBlip)
    end)
end)

-- ---------------------------------------------------------------------------
--  Peds + fillet zone (streamed by distance)
-- ---------------------------------------------------------------------------
local function spawnPed(def, icon, label, fn, scenario)
    local hash = VFC.LoadModel(def.model)
    if not hash then return nil end
    local ped = CreatePed(4, hash, def.coords.x, def.coords.y, def.coords.z - 1.0, def.coords.w, false, false)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, scenario or 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(hash)
    exports['ox_target']:AddTargetEntity(ped, {
        options = { { type = 'client', icon = icon, label = label, action = function() fn() end } },
        distance = def.interactDistance,
    })
    return ped
end

local function removePed(ped)
    if ped and DoesEntityExist(ped) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(ped) end)
        DeleteEntity(ped)
    end
end

CreateThread(function()
    exports['ox_target']:AddBoxZone('vbrp_fishing_fillet', F.coords, F.size.x, F.size.y, {
        name = 'vbrp_fishing_fillet', heading = F.heading, debugPoly = false,
        minZ = F.coords.z - 1.0, maxZ = F.coords.z + F.size.z,
    }, {
        options = { { type = 'client', icon = 'fas fa-fish', label = 'Fillet fish', action = function() requestFillet() end,
            canInteract = function() return not VFC.busy end } },
        distance = F.interactDistance,
    })
    local lim = 90.0
    while true do
        local pc = GetEntityCoords(PlayerPedId())
        local dm = #(pc - vec3(M.coords.x, M.coords.y, M.coords.z))
        if dm < lim and not (masterPed and DoesEntityExist(masterPed)) then
            masterPed = spawnPed(M, 'fas fa-anchor', 'Talk to the Harbourmaster', openMaster)
        elseif dm >= lim + 20.0 and masterPed then
            removePed(masterPed) masterPed = nil
        end
        local dk = #(pc - vec3(MK.coords.x, MK.coords.y, MK.coords.z))
        if dk < lim and not (marketPed and DoesEntityExist(marketPed)) then
            marketPed = spawnPed(MK, 'fas fa-store', 'Sell fish', openMarket, 'WORLD_HUMAN_STAND_IMPATIENT')
        elseif dk >= lim + 20.0 and marketPed then
            removePed(marketPed) marketPed = nil
        end
        Wait((dm < lim or dk < lim) and 2000 or 4000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removePed(masterPed) removePed(marketPed)
    pcall(function() exports['ox_target']:RemoveZone('vbrp_fishing_fillet') end)
    clearBoat()
end)
