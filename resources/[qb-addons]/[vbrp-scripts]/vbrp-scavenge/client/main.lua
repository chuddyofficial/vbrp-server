-- ============================================================================
--  vbrp-scavenge  -  client
--  The client only: registers the ox_target options, asks the server to start a search,
--  plays the animation + progress bar the server told it to, and reports completion.
--  It never decides a reward, a duration or a cooldown.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

local busy         = false -- a request/search is in flight
local pending      = nil   -- { coords = vector3 } while waiting for the server's answer
local pendingToken = 0
local current      = nil   -- { nonce, key } while the progress bar runs
local searchedUntil = {}   -- [containerKey] = GetGameTimer() deadline (LOCAL clock; only used to hide the option)
local keyCache     = {}    -- [entity handle] = containerKey (cleared periodically)
local rats         = {}    -- spawned rat peds, removed on resource stop

local function notify(msg, nType, length)
    QBCore.Functions.Notify(msg, nType or 'primary', length or 5000)
end

-- ---------------------------------------------------------------------------
--  HELPERS
-- ---------------------------------------------------------------------------
local function progressBusy()
    local ok, result = pcall(function() return exports['progressbar']:isDoingSomething() end)
    return ok and result == true
end

local function entityKey(entity)
    local cached = keyCache[entity]
    if cached then return cached end
    local c = GetEntityCoords(entity)
    local key = Utils.ContainerKey(c.x, c.y, c.z, Config.Server.keyGrid)
    keyCache[entity] = key
    return key
end

local function faceCoords(coords)
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    SetEntityHeading(ped, GetHeadingFromVector_2d(coords.x - pc.x, coords.y - pc.y))
end

-- Requests the dict and waits (with a timeout so a bad dict name can never hang the thread).
local function loadAnimDict(dict, timeoutMs)
    if not dict or not DoesAnimDictExist(dict) then return false end
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local deadline = GetGameTimer() + (timeoutMs or 3000)
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > deadline then return false end
        Wait(10)
    end
    return true
end

-- Builds the `animation` table for QBCore.Functions.Progressbar; returns it plus the dict we loaded.
local function prepareAnimation(cfg)
    if not cfg then return {}, nil end
    if loadAnimDict(cfg.dict, Config.AnimLoadTimeoutMs) then
        return { animDict = cfg.dict, anim = cfg.clip, flags = cfg.flag or 1 }, cfg.dict
    end
    Utils.Dbg('animation dict failed to load, falling back:', tostring(cfg.dict))
    if cfg.scenario then return { task = cfg.scenario }, nil end
    return {}, nil
end

-- ---------------------------------------------------------------------------
--  TARGET VISIBILITY
-- ---------------------------------------------------------------------------
local function canSearch(entity)
    if busy then return false end
    if not entity or entity == 0 then return false end

    local ped = PlayerPedId()
    if Config.Target.hideInVehicle and IsPedInAnyVehicle(ped, false) then return false end
    if IsEntityDead(ped) then return false end

    local pd = QBCore.Functions.GetPlayerData()
    local md = pd and pd.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return false end

    if Config.Target.hideWhenSearched then
        local key = entityKey(entity)
        local deadline = searchedUntil[key]
        if deadline then
            if GetGameTimer() < deadline then return false end
            searchedUntil[key] = nil
        end
    end
    return true
end

-- ---------------------------------------------------------------------------
--  START A SEARCH
-- ---------------------------------------------------------------------------
local function startSearch(entity)
    if not canSearch(entity) then return end
    if progressBusy() then return end

    busy = true
    local coords = GetEntityCoords(entity)
    pending = { coords = coords }
    pendingToken = pendingToken + 1
    local token = pendingToken

    Utils.Dbg('request model', GetEntityModel(entity), 'key', entityKey(entity))
    TriggerServerEvent('vbrp-scavenge:server:request', GetEntityModel(entity), coords)

    -- failsafe: if the server never answers, free the client again
    SetTimeout(6000, function()
        if pendingToken == token and pending and not current then
            pending = nil
            busy = false
        end
    end)
end

RegisterNetEvent('vbrp-scavenge:client:denied', function(reason, msg, key, remaining)
    pending = nil
    current = nil
    busy = false
    if reason == 'searched' and key and tonumber(remaining) then
        searchedUntil[key] = GetGameTimer() + math.floor(tonumber(remaining) * 1000)
    end
    if msg then notify(msg, 'error') end
end)

RegisterNetEvent('vbrp-scavenge:client:start', function(nonce, duration, typeName, key)
    local ct = Config.Containers[typeName]

    -- unsolicited / unusable start: hand the nonce back so the server frees the container
    if not pending or not ct or progressBusy() then
        TriggerServerEvent('vbrp-scavenge:server:cancel', nonce)
        pending = nil
        busy = false
        return
    end

    local coords = pending.coords
    pending = nil
    current = { nonce = nonce, key = key }

    faceCoords(coords)
    local animation, loadedDict = prepareAnimation(Config.Animations[ct.anim or 'bin'])
    local label = Config.Messages.searching:format(ct.label:lower())

    local started, err = pcall(function()
        QBCore.Functions.Progressbar('vbrp_scavenge_search', label, duration, false, true, {
            disableMovement = true,
            disableCarMovement = true,
            disableMouse = false,
            disableCombat = true,
        }, animation, {}, {}, function() -- finished
            if loadedDict then RemoveAnimDict(loadedDict) end
            local c = current
            current = nil
            if c then
                TriggerServerEvent('vbrp-scavenge:server:complete', c.nonce)
                -- the server answers with a result; if it never does, free the client again
                -- (a newer search bumps pendingToken, which makes this timer a no-op)
                pendingToken = pendingToken + 1
                local token = pendingToken
                SetTimeout(8000, function()
                    if pendingToken == token then busy = false end
                end)
            end
        end, function() -- cancelled
            if loadedDict then RemoveAnimDict(loadedDict) end
            local c = current
            current = nil
            busy = false
            if c then TriggerServerEvent('vbrp-scavenge:server:cancel', c.nonce) end
            notify(Config.Messages.cancelled, 'error')
        end)
    end)

    if not started then
        print(('^1[vbrp-scavenge] progress bar failed: %s^0'):format(tostring(err)))
        if loadedDict then RemoveAnimDict(loadedDict) end
        current = nil
        busy = false
        TriggerServerEvent('vbrp-scavenge:server:cancel', nonce)
    end
end)

-- server finished the search (key/cooldown are nil when the search was aborted)
RegisterNetEvent('vbrp-scavenge:client:result', function(key, cooldownSeconds)
    busy = false
    pending = nil
    if key and tonumber(cooldownSeconds) then
        searchedUntil[key] = GetGameTimer() + math.floor(tonumber(cooldownSeconds) * 1000)
    end
end)

-- ---------------------------------------------------------------------------
--  EFFECTS DECIDED BY THE SERVER
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-scavenge:client:hurt', function(amount)
    amount = tonumber(amount)
    if not amount or amount <= 0 or amount > 50 then return end -- sanity bound; the server only ever sends small values
    local ped = PlayerPedId()
    local floorHealth = Config.Failures.cut.minHealth
    local hp = GetEntityHealth(ped)
    if hp > floorHealth then
        SetEntityHealth(ped, math.max(floorHealth, hp - math.floor(amount)))
    end
end)

RegisterNetEvent('vbrp-scavenge:client:rat', function()
    local cfg = Config.Failures.rat
    local model = joaat(cfg.model)
    RequestModel(model)
    local deadline = GetGameTimer() + 2500
    while not HasModelLoaded(model) do
        if GetGameTimer() > deadline then return end
        Wait(10)
    end

    local ped = PlayerPedId()
    local pos = GetOffsetFromEntityInWorldCoords(ped, 0.4, 0.9, -1.0)
    local rat = CreatePed(28, model, pos.x, pos.y, pos.z, GetEntityHeading(ped), false, false)
    SetModelAsNoLongerNeeded(model)
    if not rat or rat == 0 then return end

    rats[rat] = true
    SetBlockingOfNonTemporaryEvents(rat, true)
    TaskSmartFleePed(rat, ped, 40.0, -1, false, false)

    SetTimeout(cfg.lifetimeMs, function()
        rats[rat] = nil
        if DoesEntityExist(rat) then DeleteEntity(rat) end
    end)
end)

-- ---------------------------------------------------------------------------
--  LEFTOVER FOOD
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-scavenge:client:eat', function(nonce, duration)
    if progressBusy() then return end

    local dict = 'mp_player_inteat@burger'
    local animation = {}
    if loadAnimDict(dict, Config.AnimLoadTimeoutMs) then
        animation = { animDict = dict, anim = 'mp_player_int_eat_burger', flags = 49 }
    end

    local ok, err = pcall(function()
        QBCore.Functions.Progressbar('vbrp_scavenge_eat', Config.Messages.eating, duration, false, true, {
            disableMovement = false,
            disableCarMovement = false,
            disableMouse = false,
            disableCombat = true,
        }, animation, {
            model = 'prop_cs_burger_01',
            bone = 60309,
            coords = vec3(0.0, 0.0, -0.02),
            rotation = vec3(30.0, 0.0, 0.0),
        }, {}, function()
            if animation.animDict then RemoveAnimDict(animation.animDict) end
            TriggerServerEvent('vbrp-scavenge:server:finishEat', nonce)
        end, function()
            if animation.animDict then RemoveAnimDict(animation.animDict) end
            notify(Config.Messages.cancelled, 'error')
        end)
    end)
    if not ok then
        print(('^1[vbrp-scavenge] progress bar failed: %s^0'):format(tostring(err)))
    end
end)

-- ---------------------------------------------------------------------------
--  TARGET REGISTRATION
-- ---------------------------------------------------------------------------
local function registerTargets()
    local count = 0
    for typeName, ct in pairs(Config.Containers) do
        if ct.enabled ~= false and ct.models and #ct.models > 0 then
            local ok, err = pcall(function()
                exports['ox_target']:AddTargetModel(ct.models, {
                    options = {
                        {
                            icon = ct.icon or 'fas fa-trash',
                            label = ct.targetLabel or 'Search',
                            action = function(entity)
                                startSearch(entity)
                            end,
                            canInteract = function(entity)
                                return canSearch(entity)
                            end,
                        },
                    },
                    distance = Config.Target.distance,
                })
            end)
            if ok then
                count = count + #ct.models
            else
                print(('^1[vbrp-scavenge] ox_target:AddTargetModel failed for "%s": %s^0'):format(typeName, tostring(err)))
            end
        end
    end
    Utils.Dbg('registered target models:', count)
end

local function removeTargets()
    for _, ct in pairs(Config.Containers) do
        if ct.models and #ct.models > 0 then
            -- remove only our own option (keyed by label) so other resources' options on the same models survive
            pcall(function() exports['ox_target']:RemoveTargetModel(ct.models, ct.targetLabel or 'Search') end)
        end
    end
end

CreateThread(function()
    while GetResourceState('ox_target') ~= 'started' do Wait(500) end
    registerTargets()
end)

-- if ox_target is restarted while we are running, its model table is wiped: register again
AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName ~= 'ox_target' then return end
    Wait(1000)
    registerTargets()
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    removeTargets()
    for rat in pairs(rats) do
        if DoesEntityExist(rat) then DeleteEntity(rat) end
    end
    rats = {}
end)

-- memory hygiene: drop expired local cooldown marks and the entity->key cache
CreateThread(function()
    while true do
        Wait(30000)
        keyCache = {}
        local t = GetGameTimer()
        for key, deadline in pairs(searchedUntil) do
            if t >= deadline then searchedUntil[key] = nil end
        end
    end
end)
