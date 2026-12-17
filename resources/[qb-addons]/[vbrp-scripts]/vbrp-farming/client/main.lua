-- ============================================================================
--  vbrp-farming  -  client core
--  The client only: shows targets/menus, asks the server to START a task, plays the animation + progress bar the
--  server answered with, and reports completion. It never decides a reward, a price, a duration or a position.
--  Shared helpers are exposed through the global table FC for client/vineyard.lua and client/vendor.lua.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

FC = {}
FC.QBCore = QBCore

local busy = false
local busyToken = 0
local current = nil          -- { nonce } while the progress bar runs
local zones, peds, blips = {}, {}, {}
local zoneSeq = 0

function FC.Notify(msg, nType, ms)
    QBCore.Functions.Notify(msg, nType or 'primary', ms or 5000)
end

local function progressBusy()
    local ok, r = pcall(function() return exports['progressbar']:isDoingSomething() end)
    return ok and r == true
end

function FC.IsBusy() return busy end

--- Job + duty + alive/free check used only to hide target options (the server re-checks everything).
function FC.CanWork(jobName)
    if busy then return false end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return false end
    local pd = QBCore.Functions.GetPlayerData()
    if not pd then return false end
    if jobName and (not pd.job or pd.job.name ~= jobName or not pd.job.onduty) then return false end
    local md = pd.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return false end
    return true
end

local function release()
    busy = false
    busyToken = busyToken + 1
end

--- Ask the server to start a task. eventName is a server event taking (action, arg).
function FC.Begin(eventName, action, arg)
    if busy or progressBusy() then return end
    busy = true
    busyToken = busyToken + 1
    local token = busyToken
    TriggerServerEvent(eventName, action, arg)
    SetTimeout(7000, function()
        if busyToken == token and busy and not current then busy = false end
    end)
end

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

local function prepareAnimation(cfg)
    if not cfg then return {}, nil end
    if cfg.dict and loadAnimDict(cfg.dict, 3000) then
        return { animDict = cfg.dict, anim = cfg.clip, flags = cfg.flag or 1 }, cfg.dict
    end
    if cfg.scenario then return { task = cfg.scenario }, nil end
    return {}, nil
end

RegisterNetEvent('vbrp-farming:client:idle', function()
    if current then return end
    release()
end)

RegisterNetEvent('vbrp-farming:client:start', function(nonce, label, duration, animKey, skill)
    if type(nonce) ~= 'string' or type(duration) ~= 'number' or progressBusy() or current then
        if type(nonce) == 'string' then TriggerServerEvent('vbrp-farming:cancel', nonce) end
        if not current then release() end
        return
    end
    current = { nonce = nonce }
    local animation, dict = prepareAnimation(Config.Anims[animKey])
    local started, err = pcall(function()
        QBCore.Functions.Progressbar('vbrp_farming_task', tostring(label or 'Working...'), duration, false, true, {
            disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
        }, animation, {}, {}, function()
            if dict then RemoveAnimDict(dict) end
            local c = current
            if not c then return end
            local passed = false
            if skill and Config.SkillCheck.enabled and GetResourceState('ox_lib') == 'started' then
                local ok, res = pcall(function()
                    return exports['ox_lib']:skillCheck(Config.SkillCheck.difficulty, Config.SkillCheck.inputs)
                end)
                passed = ok and res == true
            end
            current = nil
            TriggerServerEvent('vbrp-farming:finish', c.nonce, passed)
            busyToken = busyToken + 1
            local token = busyToken
            SetTimeout(8000, function() if busyToken == token then busy = false end end)
        end, function()
            if dict then RemoveAnimDict(dict) end
            local c = current
            current = nil
            release()
            if c then TriggerServerEvent('vbrp-farming:cancel', c.nonce) end
            FC.Notify(Config.Messages.cancelled, 'error', 2500)
        end)
    end)
    if not started then
        print(('^1[vbrp-farming] progress bar failed: %s^0'):format(tostring(err)))
        if dict then RemoveAnimDict(dict) end
        current = nil
        release()
        TriggerServerEvent('vbrp-farming:cancel', nonce)
    end
end)

-- ---------------------------------------------------------------------------
--  Targets, peds, blips (all coordinates come from the configs)
-- ---------------------------------------------------------------------------
--- options = ox_target option tables (icon, label, action, canInteract)
function FC.AddZone(baseName, coords, radius, options)
    zoneSeq = zoneSeq + 1
    local name = ('vbrp_farming_%s_%d'):format(baseName, zoneSeq)
    local ok, err = pcall(function()
        exports['ox_target']:AddCircleZone(name, vector3(coords.x, coords.y, coords.z), radius,
            { name = name, useZ = true, debugPoly = Config.Debug }, { options = options, distance = math.max(2.0, radius + 0.5) })
    end)
    if ok then zones[#zones + 1] = name else print(('^1[vbrp-farming] AddCircleZone %s failed: %s^0'):format(name, tostring(err))) end
    return ok
end

function FC.AddBlip(def)
    local b = AddBlipForCoord(def.coords.x, def.coords.y, def.coords.z)
    SetBlipSprite(b, def.sprite)
    SetBlipColour(b, def.colour)
    SetBlipScale(b, def.scale or 0.8)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(def.label)
    EndTextCommandSetBlipName(b)
    blips[#blips + 1] = b
end

function FC.SpawnPed(def, coords)
    local model = joaat(def.model)
    if not IsModelInCdimage(model) then return nil end
    RequestModel(model)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(model) do
        if GetGameTimer() > deadline then return nil end
        Wait(10)
    end
    local z = coords.z
    RequestCollisionAtCoord(coords.x, coords.y, coords.z)
    local found, gz = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z + 30.0, false)
    if found then z = gz end
    local ped = CreatePed(4, model, coords.x, coords.y, z, def.heading or 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if not ped or ped == 0 then return nil end
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    peds[#peds + 1] = ped
    return ped
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, n in ipairs(zones) do pcall(function() exports['ox_target']:RemoveZone(n) end) end
    for _, p in ipairs(peds) do if DoesEntityExist(p) then DeleteEntity(p) end end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)

-- Waits for ox_target, then runs `fn` (also re-runs if ox_target is restarted: zones are wiped with it)
function FC.OnTargetReady(fn)
    CreateThread(function()
        while GetResourceState('ox_target') ~= 'started' do Wait(500) end
        Wait(500)
        fn()
    end)
end

-- ---------------------------------------------------------------------------
--  /farmpos : prints your position so the owner can correct the (unverified) config coordinates
-- ---------------------------------------------------------------------------
RegisterCommand('farmpos', function()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local h = GetEntityHeading(ped)
    local text = ('vector3(%.2f, %.2f, %.2f)  heading %.1f'):format(c.x, c.y, c.z - 1.0, h)
    print('[vbrp-farming] ' .. text)
    FC.Notify(text, 'primary', 10000)
end, false)
