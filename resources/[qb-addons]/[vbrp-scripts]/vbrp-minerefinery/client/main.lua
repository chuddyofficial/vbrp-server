-- ============================================================================
--  vbrp-minerefinery / client  (prefix: vbrp-refinery)
--  Targets, buyer peds, blips, NUI bridge and the progress bar. The client never decides prices, rewards or durations:
--  it forwards intent (station + recipe + qty, buyer + {item=qty}, contract id) and plays what the server answers.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local uiOpen, ctx = false, nil -- ctx = { kind = 'station'|'buyer', key = '...' }
local busy, current = false, nil
local zones, peds, blips, pedDefs = {}, {}, {}, {}

local function notify(kind, title, msg, ms)
    TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4500)
end

local function canInteract()
    if busy or uiOpen then return false end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return false end
    return true
end

-- ---------------------------------------------------------------------------
--  NUI
-- ---------------------------------------------------------------------------
local function closeUI()
    if not uiOpen then return end
    uiOpen = false
    ctx = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'close' })
end

local function openUI(kind, key)
    if uiOpen or busy then return end
    local cbName = kind == 'station' and 'vbrp-refinery:cb:stationInfo' or 'vbrp-refinery:cb:buyerInfo'
    QBCore.Functions.TriggerCallback(cbName, function(data)
        if uiOpen then return end
        if type(data) ~= 'table' or not data.ok then
            notify('error', 'Refinery', (type(data) == 'table' and data.msg) or 'Unavailable right now.')
            return
        end
        uiOpen = true
        ctx = { kind = kind, key = key }
        SetNuiFocus(true, true)
        SendNUIMessage({ type = 'open', data = data })
    end, key)
end

RegisterNUICallback('close', function(_, cb) closeUI() cb({}) end)

RegisterNUICallback('start', function(d, cb)
    cb({})
    if not ctx or ctx.kind ~= 'station' or type(d) ~= 'table' then return end
    local key = ctx.key
    closeUI()
    busy = true
    SetTimeout(7000, function() if busy and not current then busy = false end end)
    TriggerServerEvent('vbrp-refinery:server:start', key, d.recipe, tonumber(d.qty))
end)

local function relay(name, cbName, argFn)
    RegisterNUICallback(name, function(d, cb)
        if not ctx then return cb({ ok = false }) end
        QBCore.Functions.TriggerCallback(cbName, function(res) cb(res or { ok = false }) end, argFn(d))
    end)
end
relay('sell', 'vbrp-refinery:cb:sell', function(d) return ctx.key, d and d.sel end)
relay('profile', 'vbrp-refinery:cb:profile', function() return ctx.key end)
relay('contracts', 'vbrp-refinery:cb:contracts', function() return nil end)
relay('contractAccept', 'vbrp-refinery:cb:contractAccept', function(d) return d and d.id end)
relay('contractAbandon', 'vbrp-refinery:cb:contractAbandon', function(d) return d and d.id end)
relay('contractTurnin', 'vbrp-refinery:cb:contractTurnin', function(d) return d and d.id end)
RegisterNUICallback('refresh', function(_, cb)
    if not ctx then return cb({ ok = false }) end
    local name = ctx.kind == 'station' and 'vbrp-refinery:cb:stationInfo' or 'vbrp-refinery:cb:buyerInfo'
    QBCore.Functions.TriggerCallback(name, function(res) cb(res or { ok = false }) end, ctx.key)
end)

-- ---------------------------------------------------------------------------
--  Timed job (server decides the duration; we only show the bar)
-- ---------------------------------------------------------------------------
local function loadDict(dict)
    if not DoesAnimDictExist(dict) then return false end
    RequestAnimDict(dict)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > t then return false end
        Wait(10)
    end
    return true
end

RegisterNetEvent('vbrp-refinery:client:idle', function()
    if current then return end
    busy = false
end)

RegisterNetEvent('vbrp-refinery:client:start', function(nonce, label, duration, animKey)
    if type(nonce) ~= 'string' or type(duration) ~= 'number' or current then
        if type(nonce) == 'string' then TriggerServerEvent('vbrp-refinery:server:cancel', nonce) end
        return
    end
    current = nonce
    busy = true
    local anim = {}
    local dict
    if animKey == 'bench' and loadDict('mini@repair') then
        dict = 'mini@repair'
        anim = { animDict = dict, anim = 'fixing_a_ped', flags = 1 }
    else
        anim = { task = 'WORLD_HUMAN_HAMMERING' }
    end
    local started = pcall(function()
        QBCore.Functions.Progressbar('vbrp_refinery_job', tostring(label or 'Working...'), duration, false, true, {
            disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
        }, anim, {}, {}, function()
            if dict then RemoveAnimDict(dict) end
            local n = current
            current = nil
            if n then TriggerServerEvent('vbrp-refinery:server:finish', n) end
            SetTimeout(8000, function() if not current then busy = false end end)
        end, function()
            if dict then RemoveAnimDict(dict) end
            local n = current
            current = nil
            busy = false
            if n then TriggerServerEvent('vbrp-refinery:server:cancel', n) end
            notify('info', 'Refinery', 'You stopped working.', 2500)
        end)
    end)
    if not started then
        current = nil
        busy = false
        TriggerServerEvent('vbrp-refinery:server:cancel', nonce)
    end
end)

-- ---------------------------------------------------------------------------
--  Targets, blips, peds
-- ---------------------------------------------------------------------------
local function addTarget(name, coords, size, heading, options, dist)
    local ok = pcall(function()
        exports['ox_target']:AddBoxZone(name, vector3(coords.x, coords.y, coords.z), size.x, size.y,
            { name = name, heading = heading or 0.0, debugPoly = Config.Debug, minZ = coords.z - 1.5, maxZ = coords.z + (size.z or 2.5) },
            { options = options, distance = dist or 2.5 })
    end)
    if ok then zones[#zones + 1] = name end
end

local function addBlip(coords, sprite, colour, label)
    local b = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(b, sprite)
    SetBlipColour(b, colour)
    SetBlipScale(b, 0.75)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(b)
    blips[#blips + 1] = b
end

local function setup()
    for _, n in ipairs(zones) do pcall(function() exports['ox_target']:RemoveZone(n) end) end
    zones = {}
    for key, st in pairs(Config.Stations) do
        addTarget('vbrp_refinery_st_' .. key, st.coords, st.size, st.heading, {
            { icon = st.icon, label = st.label, canInteract = canInteract, action = function() openUI('station', key) end },
        })
    end
    for key, b in pairs(Config.Buyers) do
        local opts = { { icon = b.icon, label = b.label .. ' - sell', canInteract = canInteract, action = function() openUI('buyer', key) end } }
        addTarget('vbrp_refinery_by_' .. key, b.coords, vec3(1.6, 1.6, 2.5), b.coords.w, opts, 2.5)
    end
end

CreateThread(function()
    while GetResourceState('ox_target') ~= 'started' do Wait(500) end
    Wait(800)
    setup()
    for key, st in pairs(Config.Stations) do
        if key == 'smelter' then addBlip(st.coords, 566, 47, 'Foundry Smelter')
        elseif key == 'gemcutter' then addBlip(st.coords, 617, 3, 'Gem Cutter')
        elseif key == 'workshop' then addBlip(st.coords, 566, 5, 'Mining Workshop') end
    end
    for key, b in pairs(Config.Buyers) do
        pedDefs[#pedDefs + 1] = { key = key, def = b }
        if key == 'office' then addBlip(b.coords, 618, 5, 'Mine Office') end
    end
end)

AddEventHandler('onClientResourceStart', function(res)
    if res ~= 'ox_target' then return end
    Wait(1500)
    setup()
end)

-- buyer peds stream in near the player and are removed when far
CreateThread(function()
    while true do
        Wait(2000)
        local pc = GetEntityCoords(PlayerPedId())
        for _, p in ipairs(pedDefs) do
            local c = p.def.coords
            local near = #(pc - vector3(c.x, c.y, c.z)) < 70.0
            if near and not (p.ped and DoesEntityExist(p.ped)) then
                local model = joaat(p.def.model)
                if IsModelInCdimage(model) then
                    RequestModel(model)
                    local t = GetGameTimer() + 4000
                    while not HasModelLoaded(model) and GetGameTimer() < t do Wait(10) end
                    if HasModelLoaded(model) then
                        local z = c.z
                        local found, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 5.0, false)
                        if found then z = gz end
                        local ped = CreatePed(4, model, c.x, c.y, z, c.w, false, false)
                        SetModelAsNoLongerNeeded(model)
                        if ped and ped ~= 0 then
                            SetEntityInvincible(ped, true)
                            SetBlockingOfNonTemporaryEvents(ped, true)
                            FreezeEntityPosition(ped, true)
                            TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
                            p.ped = ped
                            peds[#peds + 1] = ped
                        end
                    end
                end
            elseif not near and p.ped then
                if DoesEntityExist(p.ped) then DeleteEntity(p.ped) end
                p.ped = nil
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if uiOpen then SetNuiFocus(false, false) end
    for _, n in ipairs(zones) do pcall(function() exports['ox_target']:RemoveZone(n) end) end
    for _, p in ipairs(peds) do if DoesEntityExist(p) then DeleteEntity(p) end end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)

--- /refinerypos: print position so the owner can correct the VERIFY coordinates
RegisterCommand('refinerypos', function()
    local ped = PlayerPedId()
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local text = ('vector3(%.2f, %.2f, %.2f)  heading %.1f'):format(c.x, c.y, c.z - 1.0, h)
    print('[vbrp-refinery] ' .. text)
    notify('info', 'Position', text, 10000)
end, false)
