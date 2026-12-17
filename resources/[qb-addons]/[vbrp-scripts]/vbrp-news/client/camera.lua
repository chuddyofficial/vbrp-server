-- vbrp-news client: camera / microphone equipment, viewfinder, live streaming of the camera transform
local QBCore = exports['qb-core']:GetCoreObject()

-- Shared (all client scripts of this resource share these globals)
News = News or {}
News.equipped = nil      -- 'camera' | 'mic' | 'boom' | nil
News.camActive = false
News.live = nil          -- public broadcast table when THIS player operates a live broadcast
News.watching = nil      -- broadcast id when watching (set by viewer.lua)

local prop = nil
local camHandle = nil
local busy = false
local overlayFull = true
local dialogOpen = false
local inputBlockUntil = 0
local endConfirmUntil = 0
local fov, fovTarget = Config.Cam.fovDefault, Config.Cam.fovDefault
local rot = vec3(0.0, 0.0, 0.0)
local camStartedAt = 0
local hadRadar = true

local function nui(t) SendNUIMessage(t) end
local function notify(msg, kind) QBCore.Functions.Notify(msg, kind or 'primary') end

function News.sendBar(state)
    nui({ action = 'bar:state', channel = Config.ChannelName, title = state.title, reporter = state.reporter,
        ticker = state.ticker, lowerThird = state.lowerThird, breaking = state.breaking,
        breakingText = state.breakingText, onAir = state.onAir, onAirName = state.onAirName, viewers = state.viewers })
end

local function loadModel(name)
    local h = joaat(name)
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) do
        if GetGameTimer() > t then return nil end
        Wait(0)
    end
    return h
end

local function loadDict(d)
    RequestAnimDict(d)
    local t = GetGameTimer() + 5000
    while not HasAnimDictLoaded(d) do
        if GetGameTimer() > t then return false end
        Wait(0)
    end
    return true
end

local function rotToDir(r)
    local z, x = math.rad(r.z), math.rad(r.x)
    local c = math.abs(math.cos(x))
    return vec3(-math.sin(z) * c, math.cos(z) * c, math.sin(x))
end

-- Camera view ---------------------------------------------------------------
local function stopCameraView()
    if not News.camActive and not camHandle then return end
    News.camActive = false
    if camHandle then
        RenderScriptCams(false, true, 300, true, false)
        local c = camHandle
        camHandle = nil
        SetTimeout(350, function() if DoesCamExist(c) then SetCamActive(c, false); DestroyCam(c, false) end end)
    end
    DisplayRadar(hadRadar)
    nui({ action = 'camera:show', show = false })
    nui({ action = 'camera:rec', on = false })
    nui({ action = 'bar:show', show = false })
end

local function sendCamTransform()
    if not (News.live and camHandle) then return end
    local c, r = GetCamCoord(camHandle), GetCamRot(camHandle, 2)
    TriggerServerEvent('vbrp-news:server:cam', c.x + 0.0, c.y + 0.0, c.z + 0.0, r.x + 0.0, r.y + 0.0, r.z + 0.0, GetCamFov(camHandle) + 0.0)
end

local function askGoLive()
    if dialogOpen then return end
    dialogOpen = true
    CreateThread(function()
        local input = lib.inputDialog('Go live on ' .. Config.ChannelName, {
            { type = 'input', label = 'Broadcast title', placeholder = 'Live from Los Santos', required = false, max = Config.Broadcast.titleMax },
        })
        dialogOpen = false
        inputBlockUntil = GetGameTimer() + 400
        if input then TriggerServerEvent('vbrp-news:server:start', input[1] or '') end
    end)
end

local function startCameraView()
    if News.camActive then return end
    local ped = PlayerPedId()
    News.camActive = true
    hadRadar = not IsRadarHidden()
    DisplayRadar(false)
    fov, fovTarget = Config.Cam.fovDefault, Config.Cam.fovDefault
    local gr = GetGameplayCamRot(2)
    rot = vec3(gr.x, 0.0, GetEntityHeading(ped))
    camHandle = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    SetCamCoord(camHandle, head.x, head.y, head.z)
    SetCamRot(camHandle, rot.x, rot.y, rot.z, 2)
    SetCamFov(camHandle, fov)
    SetCamActive(camHandle, true)
    RenderScriptCams(true, true, 400, true, false)
    camStartedAt = GetGameTimer()
    overlayFull = true
    nui({ action = 'camera:show', show = true })
    nui({ action = 'camera:overlay', full = true })
    nui({ action = 'camera:hint', show = true })
    SetTimeout(7000, function() nui({ action = 'camera:hint', show = false }) end)
    if News.live then
        nui({ action = 'camera:rec', on = true })
        News.sendBar(News.live)
        nui({ action = 'bar:show', show = true, viewer = false })
    end

    CreateThread(function()
        local lastSend, lastNui = 0, 0
        while News.camActive and camHandle do
            Wait(0)
            local p = PlayerPedId()
            HideHudAndRadarThisFrame()
            for _, c in ipairs({ 24, 25, 37, 14, 15, 16, 17, 241, 242, 44, 38, 74, 47, 200, 177, 194, 140, 141, 142, 143, 257, 263, 264, 21 }) do
                DisableControlAction(0, c, true)
            end
            local now = GetGameTimer()
            if not dialogOpen and now > inputBlockUntil then
                -- look (sensitivity scales with zoom)
                local sens = 7.0 * (fov / 70.0) + 0.6
                rot = vec3(
                    math.max(-70.0, math.min(70.0, rot.x - GetControlNormal(0, 2) * sens)),
                    0.0,
                    rot.z - GetControlNormal(0, 1) * sens)
                -- zoom
                local K = Config.Keys
                if IsDisabledControlJustPressed(0, K.zoomIn) or IsDisabledControlPressed(0, K.zoomInKey) then
                    fovTarget = math.max(Config.Cam.fovMin, fovTarget - Config.Cam.fovStep * (IsDisabledControlPressed(0, K.zoomInKey) and 0.25 or 1.0))
                end
                if IsDisabledControlJustPressed(0, K.zoomOut) or IsDisabledControlPressed(0, K.zoomOutKey) then
                    fovTarget = math.min(Config.Cam.fovMax, fovTarget + Config.Cam.fovStep * (IsDisabledControlPressed(0, K.zoomOutKey) and 0.25 or 1.0))
                end
                if IsDisabledControlJustPressed(0, K.toggleOverlay) then
                    overlayFull = not overlayFull
                    nui({ action = 'camera:overlay', full = overlayFull })
                end
                if IsDisabledControlJustPressed(0, K.golive) then
                    if News.live then
                        if now < endConfirmUntil then
                            TriggerServerEvent('vbrp-news:server:end')
                            endConfirmUntil = 0
                        else
                            endConfirmUntil = now + 3000
                            notify('Press G again to END the live broadcast.', 'primary')
                        end
                    else
                        askGoLive()
                    end
                end
                if IsDisabledControlJustPressed(0, K.exit1) or IsDisabledControlJustPressed(0, K.exit2) or IsDisabledControlJustPressed(0, 200) then
                    News.requestUnequip = true
                end
            end
            if not IsPedInAnyVehicle(p, false) then SetEntityHeading(p, rot.z % 360.0) end
            fov = fov + (fovTarget - fov) * Config.Cam.fovSmooth

            -- position at the eye line + handheld shake
            local head = GetPedBoneCoords(p, 31086, 0.0, 0.0, 0.0)
            local dir = rotToDir(rot)
            local pos = head + dir * 0.35 + vec3(0.0, 0.0, 0.06)
            local t = now / 1000.0
            local s = Config.Cam.shake * (fov / Config.Cam.fovDefault)
            local shx = (math.sin(t * 1.7) + math.sin(t * 3.3) * 0.5) * s * 0.35
            local shz = (math.sin(t * 1.3 + 1.0) + math.sin(t * 2.9) * 0.5) * s * 0.35
            SetCamCoord(camHandle, pos.x, pos.y, pos.z)
            SetCamRot(camHandle, rot.x + shx, 0.0, rot.z + shz, 2)
            SetCamFov(camHandle, fov)

            if now - lastNui > 150 then
                lastNui = now
                local elapsed = (now - camStartedAt) / 60000.0
                local batt = math.max(5.0, 100.0 - elapsed / Config.Cam.batteryMinutes * 100.0)
                local zf = (Config.Cam.fovMax - fov) / (Config.Cam.fovMax - Config.Cam.fovMin)
                nui({ action = 'camera:update', zoom = Config.Cam.fovDefault / fov, zfrac = zf, battery = batt, focus = math.abs(fovTarget - fov) < 0.2 })
            end
            if News.live and now - lastSend >= (1000 / Config.Cam.streamHz) then
                lastSend = now
                sendCamTransform()
            end
        end
    end)
end

-- Equipment ---------------------------------------------------------------------
local function unequip(quiet)
    local kind = News.equipped
    if not kind then return end
    News.equipped = nil
    News.requestUnequip = false
    if kind == 'camera' then
        stopCameraView()
        if News.live and not quiet then TriggerServerEvent('vbrp-news:server:end') end
    else
        if not quiet then TriggerServerEvent('vbrp-news:server:mic', false) end
    end
    local ped = PlayerPedId()
    local a = Config.Anims[kind]
    if a then StopAnimTask(ped, a.dict, a.clip, 2.0); RemoveAnimDict(a.dict) end
    if prop and DoesEntityExist(prop) then
        DetachEntity(prop, true, true)
        DeleteEntity(prop)
    end
    prop = nil
end
News.unequip = unequip

local function equip(kind)
    if busy then return end
    busy = true
    local ped = PlayerPedId()
    if News.watching then notify('Stop watching the broadcast first.', 'error'); busy = false; return end
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedCuffed(ped) then
        notify('You cannot use this right now.', 'error'); busy = false; return
    end
    if News.equipped then unequip() end
    local pc, a = Config.Props[kind], Config.Anims[kind]
    local model = loadModel(pc.model)
    if not model or not loadDict(a.dict) then
        notify('Could not load the equipment.', 'error'); busy = false; return
    end
    local c = GetEntityCoords(ped)
    prop = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityCollision(prop, false, false)
    AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, pc.bone), pc.pos.x, pc.pos.y, pc.pos.z, pc.rot.x, pc.rot.y, pc.rot.z, true, true, false, true, 1, true)
    TaskPlayAnim(ped, a.dict, a.clip, 4.0, -4.0, -1, a.flag, 0.0, false, false, false)
    News.equipped = kind
    busy = false
    if kind == 'camera' then
        startCameraView()
    else
        TriggerServerEvent('vbrp-news:server:mic', true)
        notify(kind == 'mic' and 'Microphone up. Stand near the camera to go on air.' or 'Boom mic raised.', 'success')
    end
end

RegisterNetEvent('vbrp-news:client:toggleEquip', function(kind)
    if not Config.Props[kind] then return end
    if News.equipped == kind then unequip() else equip(kind) end
end)

-- watchdog: keep anim alive, clean up on death / vehicle / ragdoll / battery of states
CreateThread(function()
    while true do
        if News.equipped then
            Wait(150)
            local ped = PlayerPedId()
            if News.requestUnequip or IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) or IsPedCuffed(ped) or IsPedRagdoll(ped) or IsPedFalling(ped) then
                unequip()
            elseif prop and not DoesEntityExist(prop) then
                unequip()
            else
                local a = Config.Anims[News.equipped]
                if a and not busy and not IsEntityPlayingAnim(ped, a.dict, a.clip, 3) then
                    if HasAnimDictLoaded(a.dict) or loadDict(a.dict) then
                        TaskPlayAnim(ped, a.dict, a.clip, 4.0, -4.0, -1, a.flag, 0.0, false, false, false)
                    end
                end
            end
        else
            Wait(1000)
        end
    end
end)

-- Server pushes ----------------------------------------------------------------
RegisterNetEvent('vbrp-news:client:started', function(state)
    News.live = state
    if News.camActive then
        nui({ action = 'camera:rec', on = true })
        News.sendBar(state)
        nui({ action = 'bar:show', show = true, viewer = false })
        sendCamTransform()
    else
        notify('You are live. Take out your news camera so viewers can see.', 'success')
    end
end)

RegisterNetEvent('vbrp-news:client:state', function(id, state)
    if News.live and News.live.id == id then
        News.live = state
        if News.camActive then
            News.sendBar(state)
            nui({ action = 'camera:air', on = state.onAir, name = state.onAirName })
        end
    end
end)

RegisterNetEvent('vbrp-news:client:ended', function(id)
    if News.live and News.live.id == id then
        News.live = nil
        nui({ action = 'camera:rec', on = false })
        nui({ action = 'camera:air', on = false })
        if News.camActive then nui({ action = 'bar:show', show = false }) end
        notify('Your broadcast has ended.', 'primary')
    end
end)

RegisterNetEvent('vbrp-news:client:alert', function(data)
    if type(data) ~= 'table' then return end
    nui({ action = 'bar:alert', headline = data.headline, body = data.body, duration = data.duration, channel = data.channel })
    PlaySoundFrontend(-1, 'CONFIRM_BEEP', 'HUD_MINI_GAME_SOUNDSET', true)
end)

-- Staff test commands (no item needed, access checked by the server)
for cmd, kind in pairs({ newscam = 'camera', newsmic = 'mic', newsboom = 'boom' }) do
    RegisterCommand(cmd, function()
        QBCore.Functions.TriggerCallback('vbrp-news:server:canUse', function(ok)
            if not ok then notify('You are not part of the media team.', 'error'); return end
            TriggerEvent('vbrp-news:client:toggleEquip', kind)
        end)
    end, false)
end

exports('IsCameraActive', function() return News.camActive end)
exports('GetOwnBroadcast', function() return News.live end)
exports('PutAwayEquipment', function() unequip() end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local wasCam = News.camActive or camHandle ~= nil
    unequip(true)
    SendNUIMessage({ action = 'bar:show', show = false })
    if wasCam then
        DisplayRadar(true)
        RenderScriptCams(false, false, 0, true, false)
        if camHandle and DoesCamExist(camHandle) then DestroyCam(camHandle, false) end
    end
end)

-- /micprop [left|right] [x y z rx ry rz]  : move the equipped prop in the hand while you look at it, then copy the printed line
-- into shared/config.lua (Config.Props). With no numbers it just prints the current values.
RegisterCommand('micprop', function(_, args)
    local kind = News.equipped
    if not kind or not Config.Props[kind] or not prop or not DoesEntityExist(prop) then
        return notify('Take the microphone out first (use the item), then run /micprop.', 'error')
    end
    local pc = Config.Props[kind]
    local i = 1
    if args[1] == 'left' then pc.bone = 60309; i = 2 elseif args[1] == 'right' then pc.bone = 28422; i = 2 end
    local n = {}
    for j = 0, 5 do n[j + 1] = tonumber(args[i + j]) end
    if n[1] and n[2] and n[3] then
        pc.pos = vec3(n[1] + 0.0, n[2] + 0.0, n[3] + 0.0)
        if n[4] and n[5] and n[6] then pc.rot = vec3(n[4] + 0.0, n[5] + 0.0, n[6] + 0.0) end
    end
    local ped = PlayerPedId()
    AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, pc.bone), pc.pos.x, pc.pos.y, pc.pos.z, pc.rot.x, pc.rot.y, pc.rot.z, true, true, false, true, 1, true)
    local line = ('%s = { model = %q, bone = %d, pos = vec3(%.3f, %.3f, %.3f), rot = vec3(%.1f, %.1f, %.1f) },'):format(kind, pc.model, pc.bone, pc.pos.x, pc.pos.y, pc.pos.z, pc.rot.x, pc.rot.y, pc.rot.z)
    print('[vbrp-news] ' .. line)
    TriggerEvent('chat:addMessage', { args = { 'vbrp-news', line } })
end, false)