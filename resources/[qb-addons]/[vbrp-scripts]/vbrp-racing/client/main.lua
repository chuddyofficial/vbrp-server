local race = nil          -- active race data
local nextN = 1           -- next checkpoint number (1..total)
local blips = {}
local raceStart = 0
local running = false
local creating = false
local lastPositions = nil

local function sendNui(t) SendNUIMessage(t) end

local function notify(msg, typ)
    lib.notify({ title = 'Racing', description = msg, type = typ or 'inform' })
end

local function fmt(ms)
    ms = math.floor(ms or 0)
    return ('%d:%02d.%03d'):format(ms // 60000, (ms % 60000) // 1000, ms % 1000)
end

local function myVehicleClass()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 then return -1 end
    return GetVehicleClass(veh)
end

-- ------------------------------------------------------------ blips / markers
local function clearBlips()
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    blips = {}
end

local function cpAt(n)
    local c = race.cps[((n - 1) % #race.cps) + 1]
    return vector3(c.x, c.y, c.z)
end

local function refreshBlips()
    clearBlips()
    if not race then return end
    local total = #race.cps * race.laps
    if nextN > total then return end
    local c = cpAt(nextN)
    local b = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(b, 1)
    SetBlipColour(b, 5)
    SetBlipScale(b, 0.9)
    SetBlipRoute(b, true)
    SetBlipRouteColour(b, 5)
    BeginTextCommandSetBlipName('STRING'); AddTextComponentString('Checkpoint ' .. nextN); EndTextCommandSetBlipName(b)
    blips[#blips + 1] = b
    if nextN + 1 <= total then
        local d = cpAt(nextN + 1)
        local b2 = AddBlipForCoord(d.x, d.y, d.z)
        SetBlipSprite(b2, 1); SetBlipColour(b2, 3); SetBlipScale(b2, 0.6)
        blips[#blips + 1] = b2
    end
end

local function cleanup()
    running = false
    race = nil
    clearBlips()
    sendNui({ a = 'hud', show = false })
    lastPositions = nil
end

-- ------------------------------------------------------------ race flow
RegisterNetEvent('vbrp-racing:begin', function(data)
    race = data
    nextN = 1
    running = false
    raceStart = 0
    refreshBlips()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 then FreezeEntityPosition(veh, true) end
    CreateThread(function()
        for i = data.countdown, 1, -1 do
            if not race then return end
            sendNui({ a = 'count', n = i })
            PlaySoundFrontend(-1, '3_2_1', 'HUD_MINI_GAME_SOUNDSET', true)
            Wait(1000)
        end
        if not race then return end
        sendNui({ a = 'count', n = 'GO' })
        PlaySoundFrontend(-1, 'GO', 'HUD_MINI_GAME_SOUNDSET', true)
        local v = GetVehiclePedIsIn(PlayerPedId(), false)
        if v ~= 0 then FreezeEntityPosition(v, false) end
        raceStart = GetGameTimer()
        running = true
        Wait(900)
        sendNui({ a = 'count', n = '' })
    end)
end)

RegisterNetEvent('vbrp-racing:sync', function(n)
    if race then nextN = n + 1; refreshBlips() end
end)

RegisterNetEvent('vbrp-racing:positions', function(p)
    lastPositions = p
end)

RegisterNetEvent('vbrp-racing:lap', function(d)
    notify(('Lap %d: %s'):format(d.lap, fmt(d.time)), 'success')
end)

RegisterNetEvent('vbrp-racing:finished', function(d)
    PlaySoundFrontend(-1, 'CHECKPOINT_PERFECT', 'HUD_MINI_GAME_SOUNDSET', true)
    notify(('Finished P%d in %s (best lap %s)'):format(d.place, fmt(d.time), fmt(d.bestLap)), 'success')
end)

RegisterNetEvent('vbrp-racing:left', function()
    local v = GetVehiclePedIsIn(PlayerPedId(), false)
    if v ~= 0 then FreezeEntityPosition(v, false) end
    cleanup()
end)

RegisterNetEvent('vbrp-racing:ended', function(res)
    local v = GetVehiclePedIsIn(PlayerPedId(), false)
    if v ~= 0 then FreezeEntityPosition(v, false) end
    cleanup()
    if res.reason == 'cancelled' then return end
    sendNui({ a = 'results', data = res })
    SetNuiFocus(true, true)
end)

RegisterNetEvent('vbrp-racing:dispatch', function(c)
    pcall(function()
        exports['ps-dispatch']:CustomAlert({
            coords = vector3(c.x, c.y, c.z),
            message = 'Reports of an illegal street race forming',
            dispatchCode = 'streetrace',
            code = '10-94',
            icon = 'fas fa-flag-checkered',
            priority = 2,
            jobs = Config.DispatchJobs,
            radius = 0,
        })
    end)
end)

-- main race loop: markers + checkpoint detection + HUD
CreateThread(function()
    while true do
        if race and running then
            local total = #race.cps * race.laps
            local ped = PlayerPedId()
            if IsEntityDead(ped) then
                TriggerServerEvent('vbrp-racing:leave')
                cleanup()
            elseif nextN <= total then
                local c = cpAt(nextN)
                local pc = GetEntityCoords(ped)
                local lastOfRace = nextN == total
                local r, g, b = 47, 216, 238
                if lastOfRace then r, g, b = 255, 79, 158 end
                DrawMarker(1, c.x, c.y, c.z - 1.0, 0, 0, 0, 0, 0, 0, race.radius * 2.0, race.radius * 2.0, 6.0, r, g, b, 120, false, false, 2, false, nil, nil, false)
                DrawMarker(20, c.x, c.y, c.z + 4.5, 0, 0, 0, 180.0, 0, 0, 2.0, 2.0, 2.0, r, g, b, 200, true, false, 2, false, nil, nil, false)
                if nextN + 1 <= total then
                    local d = cpAt(nextN + 1)
                    DrawMarker(1, d.x, d.y, d.z - 1.0, 0, 0, 0, 0, 0, 0, race.radius, race.radius, 3.0, 255, 255, 255, 50, false, false, 2, false, nil, nil, false)
                end
                if #(pc - c) <= race.radius then
                    TriggerServerEvent('vbrp-racing:cp', nextN)
                    PlaySoundFrontend(-1, 'CHECKPOINT_NORMAL', 'HUD_MINI_GAME_SOUNDSET', true)
                    nextN = nextN + 1
                    refreshBlips()
                end
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

CreateThread(function()
    while true do
        if race and running then
            local per = #race.cps
            local total = per * race.laps
            local done = math.min(nextN - 1, total)
            local p = lastPositions
            sendNui({
                a = 'hud', show = true,
                track = race.track,
                pos = p and p.pos or 1, count = p and p.total or 1,
                lap = math.min(race.laps, done // per + 1), laps = race.laps,
                cp = (done % per), cps = per,
                time = fmt(GetGameTimer() - raceStart),
                pot = race.pot,
                list = p and p.list or {},
            })
            Wait(200)
        else
            Wait(500)
        end
    end
end)

-- ------------------------------------------------------------ track creator
local function rayFromCam()
    local camPos = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local dir = vector3(-math.sin(rz) * math.abs(math.cos(rx)), math.cos(rz) * math.abs(math.cos(rx)), math.sin(rx))
    local dest = camPos + dir * 120.0
    local ray = StartShapeTestRay(camPos.x, camPos.y, camPos.z, dest.x, dest.y, dest.z, 1, PlayerPedId(), 0)
    local _, hit, endC = GetShapeTestResult(ray)
    if hit == 1 then return endC + vector3(0.0, 0.0, 1.0) end
    return nil
end

local function startCreator()
    if creating then return end
    if race then return notify('Finish your race first.', 'error') end
    creating = true
    local pts = {}
    lib.showTextUI('[E] drop at my position  [Q] drop where I aim  [G] undo  [ENTER] save  [BACKSPACE] cancel')
    CreateThread(function()
        while creating do
            Wait(0)
            local ped = PlayerPedId()
            DisableControlAction(0, 44, true)
            for i, p in ipairs(pts) do
                local r, g, b = 47, 216, 238
                if i == 1 then r, g, b = 80, 255, 120 end
                DrawMarker(1, p.x, p.y, p.z - 1.0, 0, 0, 0, 0, 0, 0, Config.CheckpointRadius * 2.0, Config.CheckpointRadius * 2.0, 5.0, r, g, b, 100, false, false, 2, false, nil, nil, false)
                if i > 1 then
                    local q = pts[i - 1]
                    DrawLine(q.x, q.y, q.z, p.x, p.y, p.z, 255, 79, 158, 255)
                end
            end
            local function drop(c)
                if #pts >= Config.MaxCheckpoints then return notify('Max checkpoints reached.', 'error') end
                if #pts > 0 and #(c - pts[#pts]) < Config.MinCheckpointSpacing then
                    return notify(('Too close to the last checkpoint (min %dm).'):format(math.floor(Config.MinCheckpointSpacing)), 'error')
                end
                pts[#pts + 1] = c
                PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
            end
            if IsControlJustPressed(0, 38) then
                local veh = GetVehiclePedIsIn(ped, false)
                drop(GetEntityCoords(veh ~= 0 and veh or ped))
            elseif IsDisabledControlJustPressed(0, 44) then
                local h = rayFromCam()
                if h then drop(h) else notify('Nothing to aim at.', 'error') end
            elseif IsControlJustPressed(0, 47) then
                pts[#pts] = nil
            elseif IsControlJustPressed(0, 177) then
                creating = false
                notify('Track creation cancelled.')
            elseif IsControlJustPressed(0, 191) then
                if #pts < Config.MinCheckpoints then
                    notify(('Need at least %d checkpoints.'):format(Config.MinCheckpoints), 'error')
                else
                    lib.hideTextUI()
                    local input = lib.inputDialog('Save track', { { type = 'input', label = 'Track name', required = true, min = 3, max = 40 } })
                    if input and input[1] then
                        local out = {}
                        for i, p in ipairs(pts) do out[i] = { x = p.x, y = p.y, z = p.z } end
                        TriggerServerEvent('vbrp-racing:saveTrack', input[1], out)
                        creating = false
                    else
                        lib.showTextUI('[E] drop at my position  [Q] drop where I aim  [G] undo  [ENTER] save  [BACKSPACE] cancel')
                    end
                end
            end
        end
        lib.hideTextUI()
    end)
end

-- ------------------------------------------------------------ menus
local function openTop(trackId)
    local d = lib.callback.await('vbrp-racing:top', false, trackId)
    if not d then return notify('Unknown track.', 'error') end
    sendNui({ a = 'board', data = d })
    SetNuiFocus(true, true)
end

local function pickTrack(cb, title)
    local list = lib.callback.await('vbrp-racing:tracks', false)
    if not list or #list == 0 then return notify('No tracks saved yet.', 'error') end
    local opts = {}
    for _, t in ipairs(list) do
        opts[#opts + 1] = {
            title = t.name,
            description = ('%d checkpoints, %dm, by %s'):format(t.count, t.length, t.creator),
            onSelect = function() cb(t) end,
        }
    end
    lib.registerContext({ id = 'vbrp_race_tracks', title = title, menu = 'vbrp_race_main', options = opts })
    lib.showContext('vbrp_race_tracks')
end

local function hostFlow()
    local list = lib.callback.await('vbrp-racing:tracks', false)
    if not list or #list == 0 then return notify('No tracks saved yet.', 'error') end
    local topts, copts = {}, {}
    for _, t in ipairs(list) do topts[#topts + 1] = { value = t.id, label = ('%s (%dm)'):format(t.name, t.length) } end
    for _, c in ipairs(Config.Classes) do copts[#copts + 1] = { value = c.value, label = c.label } end
    local input = lib.inputDialog('Host a race', {
        { type = 'select', label = 'Track', options = topts, required = true },
        { type = 'number', label = 'Buy-in ($, cash)', default = 0, min = Config.MinFee, max = Config.MaxFee },
        { type = 'number', label = 'Laps', default = 1, min = Config.MinLaps, max = Config.MaxLaps },
        { type = 'select', label = 'Class limit', options = copts, default = 'any' },
        { type = 'checkbox', label = 'Illegal street race (police may be alerted)' },
    })
    if not input then return end
    TriggerServerEvent('vbrp-racing:host', {
        track = input[1], fee = input[2] or 0, laps = input[3] or 1, class = input[4] or 'any', street = input[5] and true or false,
    }, myVehicleClass())
end

local function joinFlow()
    local lobbies = lib.callback.await('vbrp-racing:lobbies', false)
    if not lobbies or #lobbies == 0 then return notify('No open races nearby.', 'error') end
    local opts = {}
    for _, l in ipairs(lobbies) do
        opts[#opts + 1] = {
            title = ('%s  -  $%d buy-in'):format(l.track, l.fee),
            description = ('Host %s | %d lap(s) | %s | %d/%d%s'):format(l.host, l.laps, l.class, l.count, l.max, l.street and ' | STREET' or ''),
            onSelect = function() TriggerServerEvent('vbrp-racing:join', l.id, myVehicleClass()) end,
        }
    end
    lib.registerContext({ id = 'vbrp_race_join', title = 'Open races nearby', menu = 'vbrp_race_main', options = opts })
    lib.showContext('vbrp_race_join')
end

local function openMain()
    if creating then return end
    local st = lib.callback.await('vbrp-racing:status', false)
    local opts = {}
    if st.role == 'host' and st.state == 'lobby' then
        opts[#opts + 1] = { title = 'Start race now', description = ('%d racer(s) in lobby on %s'):format(st.count, st.track), icon = 'flag-checkered',
            onSelect = function() TriggerServerEvent('vbrp-racing:start') end }
        opts[#opts + 1] = { title = 'Cancel lobby (refund)', icon = 'ban', onSelect = function() TriggerServerEvent('vbrp-racing:leave') end }
    elseif st.role ~= 'none' then
        opts[#opts + 1] = { title = st.state == 'lobby' and 'Leave lobby (refund)' or 'Quit race (forfeit)', icon = 'right-from-bracket',
            onSelect = function() TriggerServerEvent('vbrp-racing:leave') end }
    else
        opts[#opts + 1] = { title = 'Host a race', icon = 'flag', onSelect = hostFlow }
        opts[#opts + 1] = { title = 'Join a race nearby', icon = 'users', onSelect = joinFlow }
    end
    opts[#opts + 1] = { title = 'Leaderboards', icon = 'trophy', onSelect = function()
        pickTrack(function(t) openTop(t.id) end, 'Leaderboard - pick a track') end }
    if lib.callback.await('vbrp-racing:canCreate', false) and st.role == 'none' then
        opts[#opts + 1] = { title = 'Create a track', description = 'Drive or aim to drop checkpoints', icon = 'route', onSelect = startCreator }
        opts[#opts + 1] = { title = 'Delete a track', icon = 'trash', onSelect = function()
            pickTrack(function(t)
                local ok = lib.alertDialog({ header = 'Delete track', content = 'Delete "' .. t.name .. '" and its times?', centered = true, cancel = true })
                if ok == 'confirm' then TriggerServerEvent('vbrp-racing:deleteTrack', t.id) end
            end, 'Delete which track?') end }
    end
    lib.registerContext({ id = 'vbrp_race_main', title = 'Street Racing', options = opts })
    lib.showContext('vbrp_race_main')
end

RegisterCommand('race', openMain, false)
RegisterCommand('racetop', function()
    pickTrack(function(t) openTop(t.id) end, 'Leaderboard - pick a track')
end, false)
RegisterCommand('racecreate', function()
    if lib.callback.await('vbrp-racing:canCreate', false) then startCreator() else notify('You are not allowed to create tracks.', 'error') end
end, false)

RegisterNUICallback('close', function(_, cb)
    SetNuiFocus(false, false)
    cb('ok')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    clearBlips()
    SetNuiFocus(false, false)
    local v = GetVehiclePedIsIn(PlayerPedId(), false)
    if v ~= 0 then FreezeEntityPosition(v, false) end
end)
