-- ============================================================================
--  vbrp-cooking  -  client: station zones (ox_target), menu NUI, cooking loop, eating
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

VCC = { Stations = {}, Zones = {}, Busy = false, MenuOpen = false }

local prop = nil            -- hand prop of the current cook animation

local function toast(kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4500)
    else
        QBCore.Functions.Notify(msg, kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 4500)
    end
end
VCC.Toast = toast

-- ---------------------------------------------------------------------------
--  Animation helpers (always cleaned up)
-- ---------------------------------------------------------------------------
local function dropProp()
    if prop and DoesEntityExist(prop) then DeleteEntity(prop) end
    prop = nil
end

local function loadDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local t = GetGameTimer()
    while not HasAnimDictLoaded(dict) and GetGameTimer() - t < 3000 do Wait(20) end
    return HasAnimDictLoaded(dict)
end

local function startAnim(key)
    local ped = PlayerPedId()
    local def = Config.Anims[key] or Config.Anims.stove
    if def.scenario then
        TaskStartScenarioInPlace(ped, def.scenario, 0, true)
        return
    end
    if def.dict and loadDict(def.dict) then
        TaskPlayAnim(ped, def.dict, def.clip, 3.0, -3.0, -1, def.flag or 1, 0.0, false, false, false)
    else
        TaskStartScenarioInPlace(ped, 'PROP_HUMAN_BBQ', 0, true)
    end
    if def.prop then
        local model = joaat(def.prop.model)
        if IsModelInCdimage(model) then
            RequestModel(model)
            local t = GetGameTimer()
            while not HasModelLoaded(model) and GetGameTimer() - t < 2000 do Wait(20) end
            if HasModelLoaded(model) then
                local c = GetEntityCoords(ped)
                prop = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
                AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, def.prop.bone), def.prop.pos.x, def.prop.pos.y, def.prop.pos.z,
                    def.prop.rot.x, def.prop.rot.y, def.prop.rot.z, true, true, false, true, 1, true)
                SetModelAsNoLongerNeeded(model)
            end
        end
    end
end

local function stopAnim()
    local ped = PlayerPedId()
    dropProp()
    if not IsEntityDead(ped) then ClearPedTasks(ped) end
end

-- ---------------------------------------------------------------------------
--  Zones
-- ---------------------------------------------------------------------------
local function jobOk(st)
    if not st.job or st.job == '' then return true end
    local pd = QBCore.Functions.GetPlayerData()
    if pd.job and pd.job.name == st.job then return true end
    if pd.gang and pd.gang.name == st.job then return true end
    return false
end

local function removeZone(id)
    local z = VCC.Zones[id]
    if z then pcall(function() exports.ox_target:removeZone(z) end) end
    VCC.Zones[id] = nil
end

local function addZone(st)
    removeZone(st.id)
    VCC.Stations[st.id] = st
    local t = Config.StationTypes[st.type]
    if not t then return end
    local id = st.id
    local options = {
        {
            name = 'vbrp_cook_' .. id,
            icon = t.icon,
            label = t.action,
            distance = Config.TargetDistance,
            canInteract = function() return not VCC.Busy and jobOk(st) end,
            onSelect = function()
                if t.storage then TriggerServerEvent('vbrp-cooking:server:openStorage', id) else VCC.OpenStation(id) end
            end,
        },
    }
    if st.type == 'sink' and Config.WashHands.enabled then
        options[#options + 1] = {
            name = 'vbrp_cook_wash_' .. id,
            icon = 'fa-solid fa-soap',
            label = 'Wash hands',
            distance = Config.TargetDistance,
            canInteract = function() return not VCC.Busy end,
            onSelect = function() VCC.WashHands(id) end,
        }
    end
    VCC.Zones[id] = exports.ox_target:addSphereZone({
        coords = vec3(st.x, st.y, st.z + 0.5),
        radius = Config.TargetRadius,
        debug = false,
        options = options,
    })
end

local function clearAll()
    for id in pairs(VCC.Zones) do removeZone(id) end
    VCC.Stations = {}
end

local function loadStations()
    local list = lib.callback.await('vbrp-cooking:cb:getStations', false)
    clearAll()
    for _, st in ipairs(list or {}) do addZone(st) end
end

CreateThread(function()
    Wait(2000)
    loadStations()
end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(1500, loadStations) end)

RegisterNetEvent('vbrp-cooking:client:stationAdded', function(st) addZone(st) end)
RegisterNetEvent('vbrp-cooking:client:stationUpdated', function(st) addZone(st) end)
RegisterNetEvent('vbrp-cooking:client:stationRemoved', function(id) removeZone(id); VCC.Stations[id] = nil end)

-- ---------------------------------------------------------------------------
--  Menu (NUI)
-- ---------------------------------------------------------------------------
local menuStation = nil

function VCC.OpenStation(id)
    if VCC.Busy or VCC.MenuOpen then return end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return end
    local data = lib.callback.await('vbrp-cooking:cb:menu', false, id)
    if not data then return toast('error', 'Cooking', 'You cannot use this right now') end
    if data.error then return toast('error', 'Cooking', data.error) end
    menuStation = id
    VCC.MenuOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', data = data })
end

local function closeMenu()
    if not VCC.MenuOpen then return end
    VCC.MenuOpen = false
    menuStation = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

RegisterNUICallback('close', function(_, cb)
    closeMenu()
    cb('ok')
end)

RegisterNUICallback('cook', function(data, cb)
    cb('ok')
    local id = menuStation
    closeMenu()
    if not id or type(data) ~= 'table' then return end
    CreateThread(function() VCC.Cook(id, tostring(data.recipe or ''), tonumber(data.qty) or 1) end)
end)

-- ---------------------------------------------------------------------------
--  Cooking
-- ---------------------------------------------------------------------------
local function walkToStand(stand, face)
    local ped = PlayerPedId()
    local target = vec3(stand.x, stand.y, stand.z)
    if #(GetEntityCoords(ped) - target) > 0.35 then
        TaskGoStraightToCoord(ped, stand.x, stand.y, stand.z, 1.0, 3000, stand.h, 0.05)
        local t = GetGameTimer()
        while GetGameTimer() - t < 3000 and #(GetEntityCoords(ped) - target) > 0.35 do Wait(50) end
        ClearPedTasks(ped)
    end
    local px = GetEntityCoords(ped)
    local heading = GetHeadingFromVector_2d(face.x - px.x, face.y - px.y)
    SetEntityHeading(ped, heading)
    Wait(100)
end

function VCC.Cook(stationId, recipeId, qty)
    if VCC.Busy then return end
    local res = lib.callback.await('vbrp-cooking:cb:start', false, stationId, recipeId, qty)
    if not res or not res.ok then
        return toast('error', 'Cooking', (res and res.msg) or 'Could not start cooking')
    end
    VCC.Busy = true
    local token = res.token

    -- watchdog: death / ragdoll / vehicle cancels whatever is running
    CreateThread(function()
        while VCC.Busy do
            local ped = PlayerPedId()
            if IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedInAnyVehicle(ped, false) then
                pcall(lib.cancelProgress)
                pcall(lib.cancelSkillCheck)
                break
            end
            Wait(250)
        end
    end)

    walkToStand(res.stand, res.face)
    startAnim(res.anim)

    for i = 1, res.qty do
        local label = ('Cooking %d/%d...'):format(i, res.qty)
        local ok = lib.progressBar({
            duration = res.time, label = label, useWhileDead = false, canCancel = true,
            disable = { move = true, car = true, combat = true },
        })
        if not ok then
            toast('primary', 'Cooking', 'You stopped cooking')
            break
        end
        local passed = true
        if res.skill then
            passed = lib.skillCheck(res.skill, { 'w', 'a', 's', 'd' }) == true
        end
        if IsEntityDead(PlayerPedId()) then break end
        local r = lib.callback.await('vbrp-cooking:cb:unit', false, token, passed)
        if not r or not r.ok then
            toast('error', 'Cooking', (r and r.msg) or 'Cooking was interrupted')
            break
        end
        if r.burnt then
            toast('error', 'Burnt!', ('You burnt the dish. You got %s.'):format(r.label), 4500)
        elseif r.quality then
            local q = r.quality >= 85 and 'Perfect' or (r.quality >= 60 and 'Good' or 'Sloppy')
            toast('success', 'Cooked', ('%s x%d  -  %s (%d%%)'):format(r.label, r.amount, q, r.quality), 3500)
        else
            toast('success', 'Cooked', ('%s x%d'):format(r.label, r.amount), 3500)
        end
        if r.finished then break end
    end

    TriggerServerEvent('vbrp-cooking:server:cancel', token)
    stopAnim()
    VCC.Busy = false
end

function VCC.WashHands(id)
    if VCC.Busy then return end
    VCC.Busy = true
    local ok = lib.progressBar({
        duration = Config.WashHands.time, label = 'Washing hands...', useWhileDead = false, canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'missheist_agency3aig_23', clip = 'urinal_sink_loop', flag = 1 },
    })
    VCC.Busy = false
    if ok and Config.WashHands.stress > 0 then
        TriggerServerEvent('hud:server:RelieveStress', Config.WashHands.stress)
    end
end

-- ---------------------------------------------------------------------------
--  Eating
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-cooking:client:eat', function(item, time, label, drink)
    if VCC.Busy then TriggerServerEvent('vbrp-cooking:server:eatCancel'); return end
    VCC.Busy = true
    local anim = drink and { dict = 'mp_player_intdrink', clip = 'loop_bottle', flag = 49 }
        or { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger', flag = 49 }
    local pr = drink and { model = joaat('vw_prop_casino_water_bottle_01a'), bone = 60309, pos = vec3(0.0, 0.0, -0.05), rot = vec3(0.0, 0.0, -40.0) }
        or { model = joaat('prop_cs_burger_01'), bone = 60309, pos = vec3(0.0, 0.0, -0.02), rot = vec3(30.0, 0.0, 0.0) }
    local ok = lib.progressBar({
        duration = time, label = label, useWhileDead = false, canCancel = true,
        disable = { move = false, car = false, combat = true },
        anim = anim, prop = pr,
    })
    VCC.Busy = false
    if ok then
        TriggerServerEvent('vbrp-cooking:server:eatDone')
    else
        TriggerServerEvent('vbrp-cooking:server:eatCancel')
    end
end)

RegisterNetEvent('vbrp-cooking:client:relieve', function(n)
    n = tonumber(n)
    if n and n > 0 and n <= 20 then TriggerServerEvent('hud:server:RelieveStress', math.floor(n)) end
end)

-- ---------------------------------------------------------------------------
--  Cleanup
-- ---------------------------------------------------------------------------
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    dropProp()
    if VCC.Busy then ClearPedTasks(PlayerPedId()) end
    if VCC.MenuOpen then SetNuiFocus(false, false) end
    for id in pairs(VCC.Zones) do removeZone(id) end
    if VCC.PlaceCleanup then VCC.PlaceCleanup() end
end)
