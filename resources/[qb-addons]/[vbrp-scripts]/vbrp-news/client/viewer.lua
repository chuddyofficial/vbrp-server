-- vbrp-news client: watching a live broadcast (scripted camera driven by the relayed operator camera)
local QBCore = exports['qb-core']:GetCoreObject()
News = News or {}

local viewCam = nil
local target = nil          -- latest relayed transform {x,y,z,rx,ry,rz,fov}
local cur = nil             -- smoothed transform
local confirmed = false
local wasFrozen = false
local hadRadar = true
local startHealth = 200

local function notify(msg, kind) QBCore.Functions.Notify(msg, kind or 'primary') end
local function nui(t) SendNUIMessage(t) end

local function lerp(a, b, t) return a + (b - a) * t end
local function lerpAngle(a, b, t)
    local d = ((b - a + 180.0) % 360.0) - 180.0
    return a + d * t
end

local function stopWatching(tellServer, reason)
    local id = News.watching
    if not id then return end
    News.watching = nil
    confirmed = false
    if tellServer then TriggerServerEvent('vbrp-news:server:viewer', id, false) end
    if viewCam then
        RenderScriptCams(false, true, 400, true, false)
        local c = viewCam
        viewCam = nil
        SetTimeout(450, function() if DoesCamExist(c) then SetCamActive(c, false); DestroyCam(c, false) end end)
    end
    ClearFocus()
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, wasFrozen)
    DisplayRadar(hadRadar)
    nui({ action = 'bar:letterbox', show = false })
    nui({ action = 'bar:show', show = false })
    target, cur = nil, nil
    if reason then notify(reason, 'primary') end
end

local function startWatching(id)
    if News.watching then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedCuffed(ped) then
        notify('You cannot watch TV right now.', 'error'); return
    end
    if News.camActive then notify('Put your camera away first.', 'error'); return end
    if News.equipped and News.unequip then News.unequip() end
    News.watching = id
    confirmed = false
    target, cur = nil, nil
    wasFrozen = IsEntityPositionFrozen(ped)
    startHealth = GetEntityHealth(ped)
    hadRadar = not IsRadarHidden()
    DisplayRadar(false)
    FreezeEntityPosition(ped, true)
    local gc, gr = GetGameplayCamCoord(), GetGameplayCamRot(2)
    viewCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(viewCam, gc.x, gc.y, gc.z)
    SetCamRot(viewCam, gr.x, gr.y, gr.z, 2)
    SetCamFov(viewCam, 50.0)
    SetCamActive(viewCam, true)
    RenderScriptCams(true, true, 500, true, false)
    nui({ action = 'bar:letterbox', show = true })
    TriggerServerEvent('vbrp-news:server:viewer', id, true)
    local began = GetGameTimer()

    CreateThread(function()
        local last = GetGameTimer()
        while News.watching == id do
            Wait(0)
            local now = GetGameTimer()
            local dt = math.min(0.1, (now - last) / 1000.0)
            last = now
            local p = PlayerPedId()
            HideHudAndRadarThisFrame()
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true) -- push to talk
            if IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 194) or IsDisabledControlJustPressed(0, 200) then
                stopWatching(true, nil); return
            end
            if IsEntityDead(p) or GetEntityHealth(p) < startHealth - 2 or IsPedInAnyVehicle(p, false) then
                stopWatching(true, 'You stopped watching.'); return
            end
            if not confirmed and now - began > 4000 then
                stopWatching(true, 'Could not connect to the broadcast.'); return
            end
            if target and viewCam then
                if not cur then
                    cur = { x = target.x, y = target.y, z = target.z, rx = target.rx, ry = target.ry, rz = target.rz, fov = target.fov }
                else
                    local k = math.min(1.0, dt * 9.0)
                    cur.x, cur.y, cur.z = lerp(cur.x, target.x, k), lerp(cur.y, target.y, k), lerp(cur.z, target.z, k)
                    cur.rx, cur.ry, cur.rz = lerpAngle(cur.rx, target.rx, k), lerpAngle(cur.ry, target.ry, k), lerpAngle(cur.rz, target.rz, k)
                    cur.fov = lerp(cur.fov, target.fov, k)
                end
                SetFocusPosAndVel(cur.x, cur.y, cur.z, 0.0, 0.0, 0.0)
                SetCamCoord(viewCam, cur.x, cur.y, cur.z)
                SetCamRot(viewCam, cur.rx, cur.ry, cur.rz, 2)
                SetCamFov(viewCam, cur.fov)
            end
        end
    end)
end

RegisterNetEvent('vbrp-news:client:watch', function(broadcastId)
    if type(broadcastId) == 'number' then startWatching(broadcastId); return end
    QBCore.Functions.TriggerCallback('vbrp-news:server:getLive', function(list)
        if list and list[1] then startWatching(list[1].id) else notify('Nobody is live right now.', 'error') end
    end)
end)

RegisterNetEvent('vbrp-news:client:stopWatching', function() stopWatching(true, nil) end)

RegisterNetEvent('vbrp-news:client:cam', function(id, c)
    if News.watching ~= id or type(c) ~= 'table' then return end
    target = c
end)

RegisterNetEvent('vbrp-news:client:state', function(id, state)
    if News.watching ~= id then return end
    confirmed = true
    News.sendBar(state)
    nui({ action = 'bar:show', show = true, viewer = true })
end)

RegisterNetEvent('vbrp-news:client:ended', function(id)
    if News.watching == id then stopWatching(false, 'The broadcast has ended.') end
end)

exports('IsWatching', function() return News.watching ~= nil end)

-- Fixed TVs ---------------------------------------------------------------------
local function openLivePicker()
    QBCore.Functions.TriggerCallback('vbrp-news:server:getLive', function(list)
        if not list or #list == 0 then notify('No live broadcast right now.', 'error'); return end
        if #list == 1 then startWatching(list[1].id); return end
        local opts = {}
        for _, b in ipairs(list) do
            opts[#opts + 1] = {
                title = b.title, description = b.reporter .. '  -  ' .. b.viewers .. ' watching',
                onSelect = function() startWatching(b.id) end,
            }
        end
        lib.registerContext({ id = 'vbrp_news_live', title = Config.ChannelName .. ' - LIVE', options = opts })
        lib.showContext('vbrp_news_live')
    end)
end

local zones = {}
CreateThread(function()
    if #Config.Screens == 0 or GetResourceState('ox_target') ~= 'started' then return end
    for i, s in ipairs(Config.Screens) do
        zones[#zones + 1] = exports.ox_target:addSphereZone({
            coords = s.coords, radius = s.radius or 2.0, debug = Config.Debug,
            options = { {
                name = 'vbrp_news_tv_' .. i, icon = 'fa-solid fa-tv', label = s.label or ('Watch ' .. Config.ChannelName),
                distance = 2.5, onSelect = openLivePicker,
            } },
        })
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local was = News.watching ~= nil
    stopWatching(false, nil)
    for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    if was then ClearFocus() end
end)
