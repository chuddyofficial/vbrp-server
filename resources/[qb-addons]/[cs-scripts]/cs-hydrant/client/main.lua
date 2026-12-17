local QBCore = exports['qb-core']:GetCoreObject()

local hydrantModeEnabled = false
local serverEpoch = nil -- from the sync event / GlobalState; bags from an older run of the resource are ignored

-- [coordsKey] = { coords, key, state, pressure, quality, districtId, rev }
-- The client's read-only mirror of server/state.lua. Only written by applyHydrant() below, which is fed by
-- the state bag, the stateChanged event and the full sync - all carry a revision so a stale one cannot
-- overwrite a newer one. Hydrants that are not in here are plain Closed.
Hydrants_Known = {}

-- ═══════════════════════════════════════════
--  STATE MIRROR
-- ═══════════════════════════════════════════

local function applyHydrant(data, force)
    if type(data) ~= "table" or type(data.state) ~= "string" or not Hydrant_ValidCoords(data.coords) then return end

    local key = Hydrant_CoordsKey(data.coords)
    local known = Hydrants_Known[key]

    if known and not force and known.rev and data.rev and data.rev < known.rev then
        return -- older than what we already have
    end

    if not known then
        known = { coords = data.coords, key = key, pressure = 100, quality = 100, districtId = "default" }
        Hydrants_Known[key] = known
    end

    known.state = data.state
    if data.rev then known.rev = data.rev end
    if data.pressure then known.pressure = data.pressure end
    if data.quality then known.quality = data.quality end
    if data.districtId then known.districtId = data.districtId end

    Effects_Refresh(known)
end

-- GlobalState keys of the form "hydrant:<coordsKey>" are written by server/state.lua. Watching the "global"
-- bag with no key filter fires for every key, so we filter down to our own prefix here.
AddStateBagChangeHandler(nil, "global", function(bagName, key, value)
    if type(key) ~= "string" or not key:find("^hydrant:") then return end
    if type(value) ~= "table" then return end

    local epoch = serverEpoch or GlobalState['cs-hydrant:epoch']
    if epoch and value.epoch ~= epoch then return end -- leftover from before the resource was restarted

    applyHydrant(value)
end)

-- Server -> client state change (sent for every state transition, with the revision).
RegisterNetEvent('cs-hydrant:client:hydrantStateChanged', function(coords, newState, rev)
    if not Hydrant_ValidCoords(coords) or type(newState) ~= "string" then return end
    applyHydrant({ coords = coords, state = newState, rev = rev })
end)

RegisterNetEvent('cs-hydrant:client:hydrantBurst', function(coords)
    if Hydrant_ValidCoords(coords) then Effects_PlayBurst(coords) end
end)

-- Full snapshot: list of non-Closed hydrants. Anything we know about that is not in the list is Closed now.
local syncRetries = 0
RegisterNetEvent('cs-hydrant:client:syncHydrants', function(list, ready, epoch)
    if epoch then serverEpoch = epoch end

    if ready == false then
        -- the server is still loading the saved hydrants; ask again shortly
        if syncRetries < 10 then
            syncRetries = syncRetries + 1
            SetTimeout(3000, function() TriggerServerEvent('cs-hydrant:server:requestSync') end)
        end
        return
    end
    syncRetries = 0

    local seen = {}
    for _, h in ipairs(type(list) == "table" and list or {}) do
        if Hydrant_ValidCoords(h.coords) then
            seen[Hydrant_CoordsKey(h.coords)] = true
            applyHydrant(h, true)
        end
    end

    for key, known in pairs(Hydrants_Known) do
        if not seen[key] and known.state ~= HydrantState.Closed then
            known.state = HydrantState.Closed
            Effects_Refresh(known)
        end
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    TriggerServerEvent('cs-hydrant:server:requestSync')
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    Effects_ResetPlayer()
end)

AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    -- covers restarting this resource while players are already in game (OnPlayerLoaded will not fire again)
    if LocalPlayer.state.isLoggedIn then
        TriggerServerEvent('cs-hydrant:server:requestSync')
    end
end)

-- ═══════════════════════════════════════════
--  TARGET OPTIONS
-- ═══════════════════════════════════════════

local function getKnown(entity)
    return Hydrants_Known[Hydrant_CoordsKey(GetEntityCoords(entity))]
end

local function knownState(entity)
    local known = getKnown(entity)
    return known and known.state or HydrantState.Closed
end

local function isFire()
    return Config.JobMatches("Fire", QBCore.Functions.GetPlayerData().job)
end

local function registerTargets()
    return Target.AddTargetModel(Config.HydrantModels, {
        {
            icon = "fas fa-screwdriver-wrench",
            label = Loc('target_unscrew'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                if not hydrantModeEnabled then return false end
                local state = knownState(entity)
                return state == HydrantState.Closed or state == HydrantState.Jammed
            end,
            action = function(entity)
                Interactions_Unscrew(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-tint",
            label = Loc('target_drink'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                return hydrantModeEnabled and Hydrant_IsFlowing(knownState(entity))
            end,
            action = function(entity)
                Interactions_Drink(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-flask",
            label = Loc('target_fillBottle'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                return hydrantModeEnabled and Config.BottleFilling.enabled and Hydrant_IsFlowing(knownState(entity))
            end,
            action = function(entity)
                Interactions_FillBottle(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-xmark",
            label = Loc('target_closeCap'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                return hydrantModeEnabled and knownState(entity) == HydrantState.Open
            end,
            action = function(entity)
                Interactions_CloseCap(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-magnifying-glass",
            label = Loc('target_inspect'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                if not hydrantModeEnabled then return false end
                local state = knownState(entity)
                return Hydrant_IsFlowing(state) or state == HydrantState.Contaminated
            end,
            action = function(entity)
                Interactions_Inspect(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-lock",
            label = Loc('target_lock'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                if not hydrantModeEnabled or not Config.FireCanLock or not isFire() then return false end
                local state = knownState(entity)
                return state ~= HydrantState.Locked and state ~= HydrantState.Burst
            end,
            action = function(entity)
                Interactions_Lock(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-lock-open",
            label = Loc('target_unlock'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                if not hydrantModeEnabled or not Config.FireCanLock or not isFire() then return false end
                return knownState(entity) == HydrantState.Locked
            end,
            action = function(entity)
                Interactions_Unlock(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-wrench",
            label = Loc('target_repair'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                if not hydrantModeEnabled or not Config.FireCanRepair or not isFire() then return false end
                local state = knownState(entity)
                return state == HydrantState.Burst or state == HydrantState.Jammed
            end,
            action = function(entity)
                Interactions_Repair(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-shower",
            label = Loc('target_flush'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                if not hydrantModeEnabled or not Config.FireCanFlush or not isFire() then return false end
                return knownState(entity) == HydrantState.Contaminated
            end,
            action = function(entity)
                Interactions_Flush(GetEntityCoords(entity))
            end,
        },
        {
            icon = "fas fa-fire-flame-simple",
            label = Loc('target_thaw'),
            distance = Config.MaxDistance,
            canInteract = function(entity)
                return hydrantModeEnabled and knownState(entity) == HydrantState.Frozen
            end,
            action = function(entity)
                Interactions_Thaw(GetEntityCoords(entity))
            end,
        },
    })
end

local function removeTargets()
    Target.RemoveTargetModel(Config.HydrantModels)
end

-- ═══════════════════════════════════════════
--  COMMAND TOGGLE
-- ═══════════════════════════════════════════

RegisterCommand(Config.Command, function()
    local enable = not hydrantModeEnabled

    local ok, result = pcall(function()
        if enable then
            return registerTargets()
        end
        removeTargets()
        return true
    end)

    if not ok or not result then
        print(("^1[cs-hydrant] /%s failed: %s^0"):format(Config.Command, tostring(result)))
        hydrantModeEnabled = false
        return
    end

    hydrantModeEnabled = enable
    Notify.Send(enable and Loc('enabled') or Loc('disabled'), enable and "success" or "primary")
end, false)

-- ═══════════════════════════════════════════
--  VEHICLE IMPACT DETECTION
-- ═══════════════════════════════════════════
-- The server has no entity-collision event, so impacts are observed client-side and reported; the server
-- re-checks the vehicle, its speed and distance itself before it rolls the burst chance.
-- Idle cost: one native call per second while on foot. In a vehicle: 250 ms ticks, and the (cheap)
-- prop lookups only run while the vehicle has been moving fast.
CreateThread(function()
    local lastReport = {} -- [hydrantKey] = GetGameTimer ms
    local previousSpeed = 0.0

    while true do
        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped, false)

        if vehicle == 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then
            previousSpeed = 0.0
            Wait(1000)
        else
            Wait(250)

            -- the speed the car had just BEFORE the crash is what matters; by the time we sample, the impact
            -- has already scrubbed most of it
            local speed = GetEntitySpeed(vehicle)
            local peak = math.max(speed, previousSpeed)
            previousSpeed = speed

            -- "collided" OR "lost over 40% of its speed since the last tick" (some collisions do not set the flag)
            if peak >= Config.Burst.VehicleImpactMinSpeed and (HasEntityCollidedWithAnything(vehicle) or speed < peak * 0.6) then
                local vc = GetEntityCoords(vehicle)
                for _, model in ipairs(Config.HydrantModels) do
                    local obj = GetClosestObjectOfType(vc.x, vc.y, vc.z, 3.0, model, false, false, false)
                    if obj ~= 0 then
                        local hc = GetEntityCoords(obj)
                        local key = Hydrant_CoordsKey(hc)
                        local nowMs = GetGameTimer()
                        if not lastReport[key] or nowMs - lastReport[key] > 10000 then
                            lastReport[key] = nowMs
                            TriggerServerEvent('cs-hydrant:server:reportVehicleImpact', hc, peak)
                        end
                    end
                end
            end
        end
    end
end)

-- ═══════════════════════════════════════════
--  LIFECYCLE
-- ═══════════════════════════════════════════

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    if hydrantModeEnabled then
        removeTargets()
    end

    Effects_Cleanup()
    Interactions_Cleanup()
end)
