local QBCore = exports['qb-core']:GetCoreObject()

local tracks = {}      -- [id] = { id, name, creator, cps = { vector3 } }
local races = {}       -- [raceId] = race
local raceOf = {}      -- [src] = raceId
local nextRaceId = 1
local hostCd = {}      -- [src] = os.time
local saveCd = {}

-- ---------------------------------------------------------------- DB
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_race_tracks (
        id INT AUTO_INCREMENT PRIMARY KEY,
        name VARCHAR(40) NOT NULL,
        creator VARCHAR(60) NOT NULL,
        checkpoints LONGTEXT NOT NULL,
        created TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_race_times (
        track_id INT NOT NULL,
        citizenid VARCHAR(50) NOT NULL,
        name VARCHAR(60) NOT NULL,
        best_lap_ms INT NOT NULL,
        best_ms INT NOT NULL,
        runs INT NOT NULL DEFAULT 0,
        wins INT NOT NULL DEFAULT 0,
        PRIMARY KEY (track_id, citizenid)
    )]])
    local rows = MySQL.query.await('SELECT id, name, creator, checkpoints FROM vbrp_race_tracks') or {}
    for _, r in ipairs(rows) do
        local ok, raw = pcall(json.decode, r.checkpoints)
        if ok and type(raw) == 'table' then
            local cps = {}
            for _, c in ipairs(raw) do cps[#cps + 1] = vector3(c.x + 0.0, c.y + 0.0, c.z + 0.0) end
            tracks[r.id] = { id = r.id, name = r.name, creator = r.creator, cps = cps }
        end
    end
end)

-- ---------------------------------------------------------------- helpers
local function notify(src, msg, typ)
    TriggerClientEvent('ox_lib:notify', src, { title = 'Racing', description = msg, type = typ or 'inform' })
end

local function canCreate(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return false end
    for _, g in ipairs(Config.CreatorPermissions) do
        if QBCore.Functions.HasPermission(src, g) then return true end
    end
    for _, cid in ipairs(Config.TrustedCitizenIds) do
        if cid == Player.PlayerData.citizenid then return true end
    end
    if Config.CreatorItem and Config.CreatorItem ~= '' then
        local it = Player.Functions.GetItemByName(Config.CreatorItem)
        if it and (it.amount or 0) > 0 then return true end
    end
    return false
end

local function pedCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped), ped
end

local function trackLength(cps)
    local d = 0.0
    for i = 2, #cps do d = d + #(cps[i] - cps[i - 1]) end
    return d
end

local function classAllowed(race, vclass)
    local def = race.classDef
    if not def or not def.classes then return true end
    for _, c in ipairs(def.classes) do if c == vclass then return true end end
    return false
end

local function classByValue(v)
    for _, c in ipairs(Config.Classes) do if c.value == v then return c end end
    return Config.Classes[1]
end

local function fmt(ms)
    local m = math.floor(ms / 60000)
    local s = math.floor((ms % 60000) / 1000)
    local c = ms % 1000
    return ('%d:%02d.%03d'):format(m, s, c)
end

local function broadcast(race, event, ...)
    for src in pairs(race.racers) do TriggerClientEvent(event, src, ...) end
end

-- ---------------------------------------------------------------- race lifecycle
local function removeRacer(race, src)
    race.racers[src] = nil
    raceOf[src] = nil
end

local function endRace(race, reason)
    if race.ended then return end
    race.ended = true
    local results = {}
    for src, rc in pairs(race.racers) do
        results[#results + 1] = { place = rc.place or 99, name = rc.name, time = rc.time, bestLap = rc.bestLap, dnf = not rc.finished }
    end
    for _, d in ipairs(race.dnfList or {}) do results[#results + 1] = d end
    table.sort(results, function(a, b)
        if a.place ~= b.place then return a.place < b.place end
        return (a.name or '') < (b.name or '')
    end)
    local payload = { track = race.track.name, pot = race.pot, reason = reason, results = results }
    for src in pairs(race.racers) do
        TriggerClientEvent('vbrp-racing:ended', src, payload)
        raceOf[src] = nil
    end
    races[race.id] = nil
end

local function refundAll(race)
    for src, rc in pairs(race.racers) do
        if rc.paid and rc.paid > 0 then
            local P = QBCore.Functions.GetPlayer(src)
            if P then P.Functions.AddMoney('cash', rc.paid, 'race-refund') end
            rc.paid = 0
        end
    end
end

local function cancelLobby(race, why)
    refundAll(race)
    broadcast(race, 'ox_lib:notify', { title = 'Racing', description = why, type = 'error' })
    endRace(race, 'cancelled')
end

local function dnf(race, src, why)
    local rc = race.racers[src]
    if not rc then return end
    if race.state == 'lobby' then
        -- leave lobby with refund
        if rc.paid > 0 then
            local P = QBCore.Functions.GetPlayer(src)
            if P then P.Functions.AddMoney('cash', rc.paid, 'race-refund') end
        end
        TriggerClientEvent('vbrp-racing:left', src)
        removeRacer(race, src)
        if race.host == src then
            cancelLobby(race, 'The host left, race cancelled (fees refunded).')
        end
        return
    end
    if not rc.finished then
        race.dnfList = race.dnfList or {}
        race.dnfList[#race.dnfList + 1] = { place = 98, name = rc.name, dnf = true }
        if src then notify(src, why or 'You left the race.', 'error') end
    end
    TriggerClientEvent('vbrp-racing:left', src)
    removeRacer(race, src)
    if next(race.racers) == nil then endRace(race, 'empty') end
end

local function payWinner(race, src, rc)
    local cut = math.floor(race.pot * Config.HouseCut)
    local prize = race.pot - cut
    local P = QBCore.Functions.GetPlayer(src)
    if P and prize > 0 then
        P.Functions.AddMoney('cash', prize, 'race-win')
        rc.prize = prize
        notify(src, ('You won $%d (pot $%d, house cut $%d).'):format(prize, race.pot, cut), 'success')
    end
    print(('[vbrp-racing] race %d pot=%d prize=%d house_cut=%d (sink)'):format(race.id, race.pot, prize, cut))
end

local function savePB(race, rc)
    if not rc.cid or not rc.bestLap then return end
    local win = rc.place == 1 and 1 or 0
    MySQL.query([[INSERT INTO vbrp_race_times (track_id, citizenid, name, best_lap_ms, best_ms, runs, wins)
        VALUES (?, ?, ?, ?, ?, 1, ?)
        ON DUPLICATE KEY UPDATE best_lap_ms = LEAST(best_lap_ms, VALUES(best_lap_ms)),
        best_ms = LEAST(best_ms, VALUES(best_ms)), runs = runs + 1, wins = wins + VALUES(wins), name = VALUES(name)]],
        { race.track.id, rc.cid, rc.name, rc.bestLap, rc.time, win })
end

local function startRace(race)
    if race.state ~= 'lobby' then return end
    race.state = 'countdown'
    -- lock participants: those no longer valid are refunded and removed
    for src, rc in pairs(race.racers) do
        local c = pedCoords(src)
        if not c then dnf(race, src) end
    end
    if next(race.racers) == nil or race.ended then return end
    local count = 0
    for _ in pairs(race.racers) do count = count + 1 end
    if count < Config.MinRacers then
        race.state = 'lobby'
        notify(race.host, ('Need at least %d racers.'):format(Config.MinRacers), 'error')
        return
    end
    race.pot = 0
    for _, rc in pairs(race.racers) do race.pot = race.pot + (rc.paid or 0) end
    local data = {
        id = race.id, track = race.track.name, cps = {}, laps = race.laps,
        radius = Config.CheckpointRadius, countdown = Config.Countdown,
        pot = race.pot, street = race.street,
    }
    for i, c in ipairs(race.cps) do data.cps[i] = { x = c.x, y = c.y, z = c.z } end
    for src, rc in pairs(race.racers) do
        rc.lastPos = pedCoords(src)
        TriggerClientEvent('vbrp-racing:begin', src, data)
    end
    if race.street and math.random(100) <= Config.StreetDispatchChance then
        local o = race.origin
        TriggerClientEvent('vbrp-racing:dispatch', race.host, { x = o.x, y = o.y, z = o.z })
    end
    SetTimeout(Config.Countdown * 1000, function()
        if race.ended then return end
        race.state = 'running'
        race.startMs = GetGameTimer()
        for _, rc in pairs(race.racers) do rc.lapStart = race.startMs; rc.lastCpMs = race.startMs end
    end)
end

-- positions broadcast + housekeeping
local function rank(race)
    local list = {}
    for src, rc in pairs(race.racers) do
        local dist = 0.0
        if not rc.finished then
            local c = pedCoords(src)
            local nxt = race.cps[(rc.n % #race.cps) + 1]
            if c and nxt then dist = #(c - nxt) end
        end
        list[#list + 1] = { src = src, rc = rc, dist = dist }
    end
    table.sort(list, function(a, b)
        if a.rc.finished ~= b.rc.finished then return a.rc.finished end
        if a.rc.finished then return a.rc.place < b.rc.place end
        if a.rc.n ~= b.rc.n then return a.rc.n > b.rc.n end
        return a.dist < b.dist
    end)
    return list
end

CreateThread(function()
    while true do
        Wait(1000)
        local now = GetGameTimer()
        for _, race in pairs(races) do
            if race.state == 'lobby' then
                if os.time() - race.created > Config.LobbyTime then
                    cancelLobby(race, 'Lobby timed out, race cancelled (fees refunded).')
                end
            elseif race.state == 'running' then
                -- death / vehicle checks
                for src in pairs(race.racers) do
                    local rc = race.racers[src]
                    local _, ped = pedCoords(src)
                    if rc and not rc.finished and ped and ped ~= 0 and GetEntityHealth(ped) <= 105 then
                        dnf(race, src, 'You went down and were removed from the race.')
                    end
                end
                if not race.ended then
                    local list = rank(race)
                    local view = {}
                    for i, e in ipairs(list) do
                        view[i] = { name = e.rc.name, lap = math.min(race.laps, math.floor(e.rc.n / #race.cps) + 1),
                            fin = e.rc.finished and true or false, time = e.rc.time }
                    end
                    for i, e in ipairs(list) do
                        TriggerClientEvent('vbrp-racing:positions', e.src, { pos = i, total = #list, list = view })
                    end
                    -- timeouts
                    local allDone = true
                    for _, rc in pairs(race.racers) do if not rc.finished then allDone = false end end
                    if allDone or (race.firstFinish and now - race.firstFinish > Config.FinishTimeout * 1000) then
                        endRace(race, 'finished')
                    end
                end
            end
        end
    end
end)

-- ---------------------------------------------------------------- callbacks
lib.callback.register('vbrp-racing:canCreate', function(src) return canCreate(src) end)

lib.callback.register('vbrp-racing:tracks', function(src)
    local out = {}
    for id, t in pairs(tracks) do
        out[#out + 1] = { id = id, name = t.name, creator = t.creator, count = #t.cps, length = math.floor(trackLength(t.cps)) }
    end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end)

lib.callback.register('vbrp-racing:status', function(src)
    local rid = raceOf[src]
    local race = rid and races[rid]
    if not race then return { role = 'none' } end
    local n = 0
    for _ in pairs(race.racers) do n = n + 1 end
    return { role = race.host == src and 'host' or 'racer', state = race.state, count = n, track = race.track.name }
end)

lib.callback.register('vbrp-racing:lobbies', function(src)
    local out = {}
    local c = pedCoords(src)
    if not c then return out end
    for id, race in pairs(races) do
        if race.state == 'lobby' and #(c - race.origin) <= Config.JoinRadius then
            local n = 0
            for _ in pairs(race.racers) do n = n + 1 end
            out[#out + 1] = { id = id, track = race.track.name, host = race.hostName, fee = race.fee, laps = race.laps,
                class = race.classDef.label, street = race.street, count = n, max = Config.MaxRacers }
        end
    end
    return out
end)

lib.callback.register('vbrp-racing:top', function(src, trackId)
    trackId = tonumber(trackId)
    if not trackId or not tracks[trackId] then return nil end
    local rows = MySQL.query.await('SELECT name, best_lap_ms, best_ms, runs, wins FROM vbrp_race_times WHERE track_id = ? ORDER BY best_lap_ms ASC LIMIT 10', { trackId }) or {}
    local out = {}
    for i, r in ipairs(rows) do
        out[i] = { pos = i, name = r.name, lap = fmt(r.best_lap_ms), total = fmt(r.best_ms), runs = r.runs, wins = r.wins }
    end
    return { track = tracks[trackId].name, rows = out }
end)

-- ---------------------------------------------------------------- track management
RegisterNetEvent('vbrp-racing:saveTrack', function(name, cps)
    local src = source
    if not canCreate(src) then return notify(src, 'You are not allowed to create tracks.', 'error') end
    if saveCd[src] and os.time() - saveCd[src] < 5 then return end
    saveCd[src] = os.time()
    if type(name) ~= 'string' or type(cps) ~= 'table' then return end
    name = name:gsub('[^%w%s%-_#\'.]', ''):sub(1, 40)
    if #name < 3 then return notify(src, 'Track name too short.', 'error') end
    if #cps < Config.MinCheckpoints or #cps > Config.MaxCheckpoints then
        return notify(src, ('Tracks need %d to %d checkpoints.'):format(Config.MinCheckpoints, Config.MaxCheckpoints), 'error')
    end
    local clean, vecs = {}, {}
    for i, c in ipairs(cps) do
        if type(c) ~= 'table' or type(c.x) ~= 'number' or type(c.y) ~= 'number' or type(c.z) ~= 'number' then return end
        if math.abs(c.x) > 10000 or math.abs(c.y) > 10000 or math.abs(c.z) > 2000 then return end
        local v = vector3(c.x, c.y, c.z)
        if i > 1 and #(v - vecs[i - 1]) < Config.MinCheckpointSpacing then
            return notify(src, ('Checkpoints %d and %d are too close together.'):format(i - 1, i), 'error')
        end
        vecs[i] = v
        clean[i] = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100 }
    end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local cname = (P.PlayerData.charinfo.firstname or '?') .. ' ' .. (P.PlayerData.charinfo.lastname or '')
    local owned = 0
    for _, t in pairs(tracks) do if t.creator == cname then owned = owned + 1 end end
    if owned >= Config.MaxTracksPerCreator then return notify(src, 'Track limit reached.', 'error') end
    local id = MySQL.insert.await('INSERT INTO vbrp_race_tracks (name, creator, checkpoints) VALUES (?, ?, ?)', { name, cname, json.encode(clean) })
    if not id then return notify(src, 'Could not save the track.', 'error') end
    tracks[id] = { id = id, name = name, creator = cname, cps = vecs }
    notify(src, ('Track "%s" saved (%d checkpoints, %dm).'):format(name, #vecs, math.floor(trackLength(vecs))), 'success')
end)

RegisterNetEvent('vbrp-racing:deleteTrack', function(id)
    local src = source
    if not canCreate(src) then return end
    id = tonumber(id)
    if not id or not tracks[id] then return end
    for _, r in pairs(races) do
        if r.track.id == id then return notify(src, 'That track is in use right now.', 'error') end
    end
    tracks[id] = nil
    MySQL.query('DELETE FROM vbrp_race_tracks WHERE id = ?', { id })
    MySQL.query('DELETE FROM vbrp_race_times WHERE track_id = ?', { id })
    notify(src, 'Track deleted.', 'success')
end)

-- ---------------------------------------------------------------- hosting / joining
local function addRacer(race, src, vclass)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false end
    local fee = race.fee
    if fee > 0 then
        if (P.PlayerData.money.cash or 0) < fee then notify(src, 'Not enough cash for the buy-in.', 'error') return false end
        if not P.Functions.RemoveMoney('cash', fee, 'race-buyin') then return false end
        race.pot = race.pot + fee
    end
    race.racers[src] = {
        cid = P.PlayerData.citizenid,
        name = (P.PlayerData.charinfo.firstname or '?') .. ' ' .. (P.PlayerData.charinfo.lastname or ''),
        paid = fee, n = 0, strikes = 0, lastEvt = 0, lapNo = 1, vclass = vclass,
    }
    raceOf[src] = race.id
    return true
end

RegisterNetEvent('vbrp-racing:host', function(opts, vclass)
    local src = source
    if raceOf[src] then return notify(src, 'You are already in a race.', 'error') end
    if hostCd[src] and os.time() - hostCd[src] < Config.HostCooldown then return notify(src, 'Slow down, wait a moment before hosting again.', 'error') end
    if type(opts) ~= 'table' then return end
    local track = tracks[tonumber(opts.track) or -1]
    if not track then return notify(src, 'Unknown track.', 'error') end
    local fee = math.floor(tonumber(opts.fee) or 0)
    if fee < Config.MinFee or fee > Config.MaxFee then return notify(src, ('Entry fee must be $%d to $%d.'):format(Config.MinFee, Config.MaxFee), 'error') end
    local laps = math.floor(tonumber(opts.laps) or 1)
    if laps < Config.MinLaps or laps > Config.MaxLaps then return end
    local origin, ped = pedCoords(src)
    if not origin then return end
    if Config.RequireVehicle and GetVehiclePedIsIn(ped, false) == 0 then return notify(src, 'You need to be in a vehicle.', 'error') end
    hostCd[src] = os.time()
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local race = {
        id = nextRaceId, host = src, track = track, cps = track.cps, fee = fee, laps = laps,
        classDef = classByValue(opts.class), street = opts.street == true, state = 'lobby',
        pot = 0, racers = {}, created = os.time(), origin = origin,
        hostName = (P.PlayerData.charinfo.firstname or '?') .. ' ' .. (P.PlayerData.charinfo.lastname or ''),
    }
    if not classAllowed(race, tonumber(vclass) or -1) then return notify(src, 'Your vehicle does not fit the class limit.', 'error') end
    nextRaceId = nextRaceId + 1
    if not addRacer(race, src, tonumber(vclass)) then return end
    races[race.id] = race
    notify(src, ('Lobby open on "%s". Racers near you can join with /race. Use /race to start.'):format(track.name), 'success')
end)

RegisterNetEvent('vbrp-racing:join', function(raceId, vclass)
    local src = source
    if raceOf[src] then return notify(src, 'You are already in a race.', 'error') end
    local race = races[tonumber(raceId) or -1]
    if not race or race.state ~= 'lobby' then return notify(src, 'That lobby is no longer open.', 'error') end
    local c, ped = pedCoords(src)
    if not c or #(c - race.origin) > Config.JoinRadius + 10.0 then return notify(src, 'You are too far from the start.', 'error') end
    if GetVehiclePedIsIn(ped, false) == 0 and Config.RequireVehicle then return notify(src, 'You need to be in a vehicle.', 'error') end
    if not classAllowed(race, tonumber(vclass) or -1) then return notify(src, 'Your vehicle does not fit the class limit.', 'error') end
    local n = 0
    for _ in pairs(race.racers) do n = n + 1 end
    if n >= Config.MaxRacers then return notify(src, 'Race is full.', 'error') end
    if addRacer(race, src, tonumber(vclass)) then
        notify(src, ('Joined "%s". Buy-in $%d paid.'):format(race.track.name, race.fee), 'success')
        notify(race.host, 'A racer joined the lobby.', 'inform')
    end
end)

RegisterNetEvent('vbrp-racing:start', function()
    local src = source
    local race = races[raceOf[src] or -1]
    if not race or race.host ~= src or race.state ~= 'lobby' then return end
    startRace(race)
end)

RegisterNetEvent('vbrp-racing:leave', function()
    local src = source
    local race = races[raceOf[src] or -1]
    if race then dnf(race, src, 'You left the race.') end
end)

AddEventHandler('playerDropped', function()
    local src = source
    hostCd[src] = nil
    saveCd[src] = nil
    local race = races[raceOf[src] or -1]
    if race then dnf(race, src) end
end)

-- ---------------------------------------------------------------- checkpoint reports (anti cheat)
local function sync(src, rc)
    TriggerClientEvent('vbrp-racing:sync', src, rc.n)
end

RegisterNetEvent('vbrp-racing:cp', function(n)
    local src = source
    local race = races[raceOf[src] or -1]
    if not race or race.state ~= 'running' then return end
    local rc = race.racers[src]
    if not rc or rc.finished then return end
    local now = GetGameTimer()
    if now - rc.lastEvt < 250 then return end
    rc.lastEvt = now
    if type(n) ~= 'number' or n ~= rc.n + 1 then return sync(src, rc) end

    local total = #race.cps * race.laps
    local cp = race.cps[((n - 1) % #race.cps) + 1]
    local c, ped = pedCoords(src)
    local function reject()
        rc.strikes = rc.strikes + 1
        if rc.strikes >= Config.MaxStrikes then
            print(('[vbrp-racing] DQ %s (%s) too many rejected checkpoints'):format(rc.name, rc.cid))
            dnf(race, src, 'Disqualified for suspicious checkpoint activity.')
        else
            sync(src, rc)
        end
    end
    if not c or #(c - cp) > Config.CheckpointRadius * Config.ServerRadiusMult then return reject() end
    if Config.RequireVehicle and GetVehiclePedIsIn(ped, false) == 0 then return reject() end
    local prev = rc.lastPos or c
    local minMs = (#(cp - prev) - Config.CheckpointRadius * 2.0) / Config.MaxSpeed * 1000.0
    if minMs > 0 and now - rc.lastCpMs < minMs then return reject() end

    rc.n = n
    rc.lastPos = cp
    rc.lastCpMs = now

    if n % #race.cps == 0 then
        local lapTime = now - rc.lapStart
        rc.lapStart = now
        if not rc.bestLap or lapTime < rc.bestLap then rc.bestLap = lapTime end
        TriggerClientEvent('vbrp-racing:lap', src, { lap = n // #race.cps, time = lapTime })
    end

    if n >= total then
        rc.finished = true
        rc.time = now - race.startMs
        race.finishCount = (race.finishCount or 0) + 1
        rc.place = race.finishCount
        if rc.place == 1 then
            race.firstFinish = now
            payWinner(race, src, rc)
        end
        savePB(race, rc)
        TriggerClientEvent('vbrp-racing:finished', src, { place = rc.place, time = rc.time, bestLap = rc.bestLap, prize = rc.prize })
        broadcast(race, 'ox_lib:notify', { title = 'Racing',
            description = ('%s finished P%d in %s'):format(rc.name, rc.place, fmt(rc.time)), type = 'inform' })
    end
end)
