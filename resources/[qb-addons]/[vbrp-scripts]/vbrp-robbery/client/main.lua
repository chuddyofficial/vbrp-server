local busy = false
local hotUntil = 0

local ANIMS = {
    force = { dict = 'anim@heists@ornate_bank@grab_cash', clip = 'grab', label = 'Emptying the register...' },
    pick  = { dict = 'mini@repair', clip = 'fixing_a_ped', label = 'Picking the till...' },
    safe  = { dict = 'anim@gangops@facility@servers@bodysearch@', clip = 'player_search', label = 'Cracking the safe...' },
}

-- ---------------------------------------------------------------------------------------------
-- minigame (vbrp-lockpick contract, with ox_lib fallback)
-- ---------------------------------------------------------------------------------------------
local function runMinigame(tier)
    if GetResourceState('vbrp-lockpick') == 'started' then
        local ok, res = pcall(function() return exports['vbrp-lockpick']:StartAsync(tier) end)
        if ok and type(res) == 'boolean' then return res end
    end
    local ok, res = pcall(function() return lib.skillCheck({ 'easy', 'medium' }) end)
    return ok and res == true
end

-- ---------------------------------------------------------------------------------------------
-- clerk
-- ---------------------------------------------------------------------------------------------
local function findClerk(coords)
    if not Config.Clerk.Enabled then return nil end
    local best, bestD = nil, Config.Clerk.Radius
    for _, ped in ipairs(GetGamePool('CPed')) do
        if DoesEntityExist(ped) and not IsPedAPlayer(ped) and not IsPedDeadOrDying(ped, true)
            and not IsPedInAnyVehicle(ped, false) and not IsPedAnimal(ped) then
            local d = #(GetEntityCoords(ped) - coords)
            if d < bestD then best, bestD = ped, d end
        end
    end
    return best
end

local function clerkHandsUp(clerk)
    if clerk and DoesEntityExist(clerk) then
        pcall(function() TaskHandsUp(clerk, 6000, cache.ped, -1, false) end)
    end
end

-- ---------------------------------------------------------------------------------------------
-- attempt
-- ---------------------------------------------------------------------------------------------
local function attempt(loc)
    if busy then return end
    busy = true

    local ped = cache.ped
    local heldUp, clerk = false, nil
    if loc.kind == 'register' then
        clerk = findClerk(loc.coords)
        if clerk and IsPlayerFreeAimingAtEntity(PlayerId(), clerk) then heldUp = true end
    end

    local res = lib.callback.await('vbrp-robbery:start', false, loc.store, loc.kind, loc.index, heldUp)
    if not res or not res.ok then
        lib.notify({ title = 'Robbery', description = (res and res.msg) or 'Not possible right now.', type = 'error' })
        busy = false
        return
    end

    if heldUp then clerkHandsUp(clerk) end

    if res.tier then
        local ok = runMinigame(res.tier)
        if not ok then
            TriggerServerEvent('vbrp-robbery:server:fail', res.token)
            lib.notify({ title = 'Robbery', description = 'You failed to crack it.', type = 'error' })
            busy = false
            return
        end
    end

    local a = ANIMS[res.method] or ANIMS.force
    local done = lib.progressBar({
        duration = res.duration,
        label = a.label,
        useWhileDead = false,
        canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { dict = a.dict, clip = a.clip, flag = 1 },
    })
    ClearPedTasks(cache.ped)

    if done then
        TriggerServerEvent('vbrp-robbery:server:finish', res.token)
    else
        TriggerServerEvent('vbrp-robbery:server:cancel', res.token)
        lib.notify({ title = 'Robbery', description = 'You gave up.', type = 'inform' })
    end
    busy = false
end

-- ---------------------------------------------------------------------------------------------
-- ox_target zones
-- ---------------------------------------------------------------------------------------------
CreateThread(function()
    for _, loc in ipairs(Config.Locations()) do
        local isSafe = loc.kind == 'safe'
        exports.ox_target:addSphereZone({
            coords = loc.coords,
            radius = isSafe and 1.0 or 1.1,
            debug = Config.Debug,
            options = {
                {
                    name = ('vbrp_robbery_%s_%s_%d'):format(loc.store, loc.kind, loc.index),
                    icon = isSafe and 'fa-solid fa-vault' or 'fa-solid fa-cash-register',
                    label = isSafe and 'Crack the safe' or 'Rob register',
                    distance = 1.8,
                    canInteract = function() return not busy end,
                    onSelect = function() CreateThread(function() attempt(loc) end) end,
                },
            },
        })
    end
end)

-- ---------------------------------------------------------------------------------------------
-- server events
-- ---------------------------------------------------------------------------------------------
RegisterNetEvent('vbrp-robbery:client:dispatch', function(silent)
    pcall(function() exports['ps-dispatch']:StoreRobbery() end)
    if silent == false then
        lib.notify({ title = 'Robbery', description = 'The alarm is ringing! Police are on the way.', type = 'warning' })
    end
end)

RegisterNetEvent('vbrp-robbery:client:policeAlert', function(label, coords, seconds)
    lib.notify({ title = '10-90 Store robbery', description = tostring(label), type = 'warning', duration = 8000 })
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, Config.Alert.BlipSprite)
    SetBlipColour(blip, Config.Alert.BlipColour)
    SetBlipScale(blip, 1.0)
    SetBlipFlashes(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Store robbery: ' .. tostring(label))
    EndTextCommandSetBlipName(blip)
    SetTimeout((seconds or 90) * 1000, function() if DoesBlipExist(blip) then RemoveBlip(blip) end end)
end)

RegisterNetEvent('vbrp-robbery:client:getaway', function(seconds)
    hotUntil = GetGameTimer() + (seconds or 60) * 1000
    lib.notify({ title = 'Getaway', description = ('The money is hot. Get clear within %d seconds.'):format(seconds or 60), type = 'inform' })
end)

RegisterNetEvent('vbrp-robbery:client:tp', function(c)
    if not c then return end
    SetEntityCoords(cache.ped, c.x, c.y, c.z + 0.5, false, false, false, false)
end)
