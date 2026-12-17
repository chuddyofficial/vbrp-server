-- ============================================================================
--  vbrp-fishing  -  client: rod casting + reel mini-game (cosmetic), net fishing, /fishing stats
--  Flow: client asks to start -> server validates (zone, gear, level, cooldown, bait) and answers with a nonce and
--  the timings -> we play the animation / mini-game -> report "finish". The server decides the catch.
-- ============================================================================
local reelResult = nil     -- nil = running, true/false = finished (set by the NUI)

local function nearestZone(kind, pos, slack)
    local best, bestD
    for _, z in ipairs(Config.Zones) do
        if z.kind == kind then
            local d = #(vec3(pos.x, pos.y, 0.0) - vec3(z.center.x, z.center.y, 0.0))
            if d <= z.radius + (slack or 0.0) and (not bestD or d < bestD) then best, bestD = z, d end
        end
    end
    return best
end

local function nui(msg) SendNUIMessage(msg) end

-- ---------------------------------------------------------------------------
--  Rod
-- ---------------------------------------------------------------------------
function VFC.StartRod()
    if VFC.busy then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) or IsPedSwimming(ped) then return end
    local pc = GetEntityCoords(ped)
    local zone = nearestZone('shore', pc, 2.0)
    if not zone then
        return VFC.Toast('error', 'Fishing', Config.Text.notInZone, 4000)
    end
    -- cosmetic: there must be water roughly in front of us
    local f = GetEntityForwardVector(ped)
    local ahead = vec3(pc.x + f.x * 6.0, pc.y + f.y * 6.0, pc.z - 1.0)
    if not VFC.WaterNear(ahead) then
        return VFC.Toast('error', 'Fishing', 'Face the water to cast.', 3500)
    end
    VFC.busy = true
    TriggerServerEvent('vbrp-fishing:server:startRod', zone.id)
    VFC.Watchdog(6000)
end

local function stopRodVisuals()
    ClearPedTasks(PlayerPedId())
    nui({ type = 'hide' })
end

RegisterNetEvent('vbrp-fishing:client:rodStart', function(nonce, biteMs, reelMs)
    if not VFC.busy or VFC.nonce then
        if type(nonce) == 'string' then TriggerServerEvent('vbrp-fishing:server:cancel', nonce) end
        return
    end
    if type(nonce) ~= 'string' or type(biteMs) ~= 'number' or type(reelMs) ~= 'number' then return VFC.Idle() end
    VFC.nonce = nonce
    local ped = PlayerPedId()
    local start = GetEntityCoords(ped)
    local t0 = GetGameTimer()
    local total = biteMs + reelMs

    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_FISHING', 0, true)
    nui({ type = 'wait', text = 'Waiting for a bite...' })

    local function aborted()
        local p = PlayerPedId()
        if IsEntityDead(p) or IsPedInAnyVehicle(p, false) or IsPedRagdoll(p) then return true end
        if #(GetEntityCoords(p) - start) > Config.Anti.moveTolerance - 0.5 then return true end
        if IsControlJustPressed(0, 73) then return true end  -- X: reel in early
        return false
    end
    local function cancel()
        TriggerServerEvent('vbrp-fishing:server:cancel', nonce)
        stopRodVisuals()
        VFC.Idle()
    end

    -- phase 1: wait for the bite
    while GetGameTimer() - t0 < biteMs do
        DisableControlAction(0, 24, true); DisableControlAction(0, 25, true)
        if aborted() then return cancel() end
        Wait(0)
    end

    -- phase 2: reel mini-game
    reelResult = nil
    PlaySoundFrontend(-1, 'Event_Message_Purple', 'GTAO_FM_Events_Soundset', true)
    nui({ type = 'reel', ms = reelMs - 400, rounds = 3 })
    local reelStart = GetGameTimer()
    while reelResult == nil and GetGameTimer() - reelStart < reelMs + 800 do
        DisableControlAction(0, 24, true); DisableControlAction(0, 25, true)
        if IsControlJustPressed(0, 38) then nui({ type = 'press' }) end
        if aborted() then return cancel() end
        Wait(0)
    end
    local ok = reelResult == true

    -- wait out the server clock so "finish" is never early
    while GetGameTimer() - t0 < total + 150 do
        if IsEntityDead(PlayerPedId()) then return cancel() end
        Wait(50)
    end
    TriggerServerEvent('vbrp-fishing:server:finish', nonce, ok)
    SetTimeout(900, function() nui({ type = 'hide' }) end)
    ClearPedTasks(PlayerPedId())
    SetTimeout(5000, function() if VFC.nonce == nonce then VFC.Idle() end end)
end)

RegisterNUICallback('reelDone', function(data, cb)
    reelResult = type(data) == 'table' and data.ok == true
    cb('ok')
end)

RegisterNetEvent('vbrp-fishing:client:useRod', function()
    VFC.StartRod()
end)

-- shore targets: one circle at each pier; the rod also works from the inventory anywhere inside the zone
CreateThread(function()
    for _, z in ipairs(Config.Zones) do
        if z.kind == 'shore' then
            exports['ox_target']:AddCircleZone('vbrp_fishing_' .. z.id, z.center, 5.0, {
                name = 'vbrp_fishing_' .. z.id, debugPoly = false, useZ = false,
            }, {
                options = {
                    {
                        type = 'client', icon = 'fas fa-fish', label = 'Fish here (rod + bait)', item = 'fishing_rod',
                        action = function() VFC.StartRod() end,
                        canInteract = function() return not VFC.busy end,
                    },
                },
                distance = 3.0,
            })
        end
    end
end)

-- ---------------------------------------------------------------------------
--  Net (from the rental boat)
-- ---------------------------------------------------------------------------
function VFC.StartNet()
    if VFC.busy then return end
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then
        return VFC.Toast('error', 'Fishing', 'Get into your boat first.', 3500)
    end
    local zone = nearestZone('deep', GetEntityCoords(ped), 0.0)
    if not zone then
        return VFC.Toast('error', 'Fishing', 'You are not in a net fishing area. Check the map for the marked fishing grounds.', 5000)
    end
    VFC.busy = true
    TriggerServerEvent('vbrp-fishing:server:startNet', zone.id)
    VFC.Watchdog(6000)
end

RegisterNetEvent('vbrp-fishing:client:netStart', function(nonce, durationMs, label)
    if not VFC.busy or VFC.nonce then
        if type(nonce) == 'string' then TriggerServerEvent('vbrp-fishing:server:cancel', nonce) end
        return
    end
    if type(nonce) ~= 'string' or type(durationMs) ~= 'number' then return VFC.Idle() end
    VFC.nonce = nonce
    exports['progressbar']:Progress({
        name = 'vbrp_fishing_net',
        duration = durationMs,
        label = type(label) == 'string' and label or 'Hauling the net...',
        useWhileDead = false,
        canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = false, disableMouse = false, disableCombat = true },
        animation = { animDict = 'mini@repair', anim = 'fixing_a_player', flags = 49 },   -- VERIFY a nicer net/haul clip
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
--  /fishing stats window
-- ---------------------------------------------------------------------------
local function fmt(n) return tostring(math.floor(tonumber(n) or 0)) end

RegisterNetEvent('vbrp-fishing:client:stats', function(d)
    if type(d) ~= 'table' then return end
    local menu = {
        { header = 'Fishing', txt = ('Level %s  -  %s / %s XP'):format(fmt(d.level), fmt(d.xp), fmt(d.nextLevelXp)), isMenuHeader = true },
        { header = 'Reputation', txt = ('%s (%s)'):format(d.repTier or 'Newcomer', fmt(d.rep)), isMenuHeader = true },
        { header = 'Lifetime', txt = ('%s fish  |  %s tuna  |  %s net hauls  |  %s fillets'):format(fmt(d.fish), fmt(d.tuna), fmt(d.hauls), fmt(d.fillets)), isMenuHeader = true },
        { header = d.onDuty and 'On duty' or 'Off duty', txt = d.onDuty and 'Fisher bonuses active' or 'Clock in at the Harbourmaster for bonuses', isMenuHeader = true },
        { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } },
    }
    if GetResourceState('qb-menu') == 'started' then
        exports['qb-menu']:openMenu(menu)
    else
        VFC.Toast('info', 'Fishing', ('Level %s, %s fish caught'):format(fmt(d.level), fmt(d.fish)), 7000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    nui({ type = 'hide' })
    for _, z in ipairs(Config.Zones) do
        if z.kind == 'shore' then pcall(function() exports['ox_target']:RemoveZone('vbrp_fishing_' .. z.id) end) end
    end
end)
