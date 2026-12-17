-- ============================================================================
--  vbrp-careers  -  server / job session engine shared by Sanitation and Courier
--
--  The server owns everything: the route, the stops, the timers, the vehicle and the pay.
--  The client only asks "may I start task X" (gets a one-time nonce and a duration), runs the
--  progress bar and reports "finished" with that nonce. A report is accepted only when
--    - the nonce matches the task the server started for this player,
--    - at least (duration * minElapsedFactor) has passed on the SERVER clock,
--    - the player's SERVER position is still at the stop,
--    - the player still has the right job and is on duty.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

Careers = Careers or {}
Careers.Sessions = {}   -- [src] = session
Careers.Handlers = {}   -- [career key] = handler (see sanitation.lua / courier.lua)
Careers.Streaks  = {}   -- [citizenid] = consecutive completed routes (memory only)

local Sessions   = Careers.Sessions
local lastEnd    = {}   -- [src] = os.time() of the last session end
local payouts    = {}   -- [citizenid][career] = { { t = os.time(), a = amount }, ... }
local rate       = {}   -- [src][kind] = GetGameTimer()
local nonceSeq   = 0

local function dbg(...)
    if Config.Debug then print('^3[vbrp-careers]^0', ...) end
end

local function notify(src, msg, nType, ms)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', ms or 6000)
end

local function finite(n)
    return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

-- ---------------------------------------------------------------------------
--  Small helpers
-- ---------------------------------------------------------------------------
function Careers.RateLimited(src, kind, ms)
    local now = GetGameTimer()
    local bucket = rate[src]
    if not bucket then bucket = {}; rate[src] = bucket end
    if bucket[kind] and now - bucket[kind] < ms then return true end
    bucket[kind] = now
    return false
end

function Careers.Dist2D(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

function Careers.PedCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped), ped
end

--- Player must hold `jobName`, be on duty and be alive/free.
function Careers.GetWorker(src, jobName)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, Config.Messages.notOnDuty end
    local job = Player.PlayerData.job
    if not job or job.name ~= jobName or not job.onduty then return nil, Config.Messages.notOnDuty end
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return nil, Config.Messages.notOnDuty end
    return Player
end

function Careers.NearPoint(src, point, radius, zTol)
    local c = Careers.PedCoords(src)
    if not c then return false end
    if Careers.Dist2D(c, point) > radius then return false end
    return math.abs(c.z - point.z) <= (zTol or Config.Jobs.stopZTolerance)
end

function Careers.OnFoot(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return GetVehiclePedIsIn(ped, false) == 0
end

local function newNonce()
    nonceSeq = nonceSeq + 1
    return ('%x%06x%06x'):format(nonceSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end

--- Body/engine health as the server sees them (nil when unreadable).
function Careers.ReadHealth(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil, nil end
    local okE, engine = pcall(GetVehicleEngineHealth, entity)
    local okB, body = pcall(GetVehicleBodyHealth, entity)
    if okE and okB and finite(engine) and finite(body) then return engine, body end
    return nil, nil
end

-- ---------------------------------------------------------------------------
--  Money: hourly cap, pay and fines
-- ---------------------------------------------------------------------------
local function capRemaining(cid, career, cap)
    local byCareer = payouts[cid]
    local list = byCareer and byCareer[career]
    local used = 0
    if list then
        local cutoff = os.time() - 3600
        local keep = {}
        for _, row in ipairs(list) do
            if row.t >= cutoff then
                keep[#keep + 1] = row
                used = used + row.a
            end
        end
        byCareer[career] = keep
    end
    return cap - used
end

local function recordPayout(cid, career, amount)
    local byCareer = payouts[cid]
    if not byCareer then byCareer = {}; payouts[cid] = byCareer end
    local list = byCareer[career]
    if not list then list = {}; byCareer[career] = list end
    list[#list + 1] = { t = os.time(), a = amount }
end

--- Pays `base` x the player's pay multiplier in cash, honouring the hourly cap. Returns the amount paid.
function Careers.Pay(session, base, label)
    local Player = QBCore.Functions.GetPlayer(session.src)
    if not Player or not finite(base) or base <= 0 then return 0 end
    local handler = Careers.Handlers[session.career]

    local mult = Careers.GetPayMult(session.src, session.career)
    local amount = math.floor(base * mult + 0.5)
    if amount <= 0 then return 0 end

    local cap = handler and handler.hourlyCap or 0
    if cap > 0 then
        local left = capRemaining(session.cid, session.career, cap)
        if left <= 0 then
            if not session.capNotified then
                session.capNotified = true
                notify(session.src, 'You have reached the hourly pay limit for this career. Further work pays nothing until it resets.', 'error', 8000)
            end
            return 0
        end
        if amount > left then amount = left end
    end

    if not Player.Functions.AddMoney('cash', amount, 'vbrp-careers:' .. session.career) then return 0 end
    if cap > 0 then recordPayout(session.cid, session.career, amount) end
    session.earned = session.earned + amount
    dbg(('paid %d to %s (%s)'):format(amount, session.cid, tostring(label)))
    return amount
end

--- Takes a penalty from bank first, then cash. Never errors; returns the amount actually taken.
function Careers.Fine(src, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return 0 end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return 0 end
    for _, account in ipairs({ 'bank', 'cash' }) do
        local have = tonumber(Player.PlayerData.money[account]) or 0
        if have >= amount and Player.Functions.RemoveMoney(account, amount, reason or 'vbrp-careers:fine') then
            return amount
        end
    end
    return 0
end

-- ---------------------------------------------------------------------------
--  Vehicles
-- ---------------------------------------------------------------------------
local function plateTaken(plate)
    for _, s in pairs(Sessions) do
        if s.plate == plate then return true end
    end
    return false
end

function Careers.MakePlate(prefix)
    for _ = 1, 20 do
        local plate = ('%s%04d'):format(prefix, math.random(0, 9999))
        if not plateTaken(plate) then return plate end
    end
    return ('%s%04d'):format(prefix, math.random(0, 9999))
end

--- Spawns a job vehicle in the first free bay. Returns entity, netId, plate, point (or nil, reason).
function Careers.SpawnVehicle(model, vtype, points, platePrefix)
    local positions = {}
    for _, veh in ipairs(GetAllVehicles()) do positions[#positions + 1] = GetEntityCoords(veh) end

    local point
    for _, p in ipairs(points) do
        local free = true
        for _, pos in ipairs(positions) do
            local dx, dy, dz = pos.x - p.x, pos.y - p.y, pos.z - p.z
            if math.sqrt(dx * dx + dy * dy + dz * dz) < Config.Jobs.spawnClearance then free = false break end
        end
        if free then point = p break end
    end
    if not point then return nil, Config.Jobs.blockedVehicleNotice end

    local plate = Careers.MakePlate(platePrefix)
    local entity = CreateVehicleServerSetter(joaat(model), vtype or 'automobile', point.x, point.y, point.z, point.w)
    local tries = 0
    while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 100 do
        Wait(10)
        tries = tries + 1
    end
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil, 'The vehicle could not be prepared, try again.' end

    SetVehicleNumberPlateText(entity, plate)
    return entity, NetworkGetNetworkIdFromEntity(entity), plate, point
end

-- ---------------------------------------------------------------------------
--  Sessions
-- ---------------------------------------------------------------------------
function Careers.RegisterHandler(key, handler)
    handler.key = key
    Careers.Handlers[key] = handler
end

--- Creates a stop owned by `session`. `def` = { kind, x, y, z, radius, label, icon, duration, anim, optional, ... }
function Careers.NewStop(session, def)
    session.nextId = session.nextId + 1
    local stop = def
    stop.id = session.nextId
    stop.status = 'pending'
    session.byId[stop.id] = stop
    return stop
end

function Careers.CurrentStop(session) return session.seq[1] end

local function publicStop(stop, isCurrent)
    return {
        id = stop.id, kind = stop.kind, label = stop.label, icon = stop.icon,
        x = stop.x, y = stop.y, z = stop.z, r = stop.radius, optional = stop.optional and true or false,
        current = isCurrent and true or false,
    }
end

function Careers.Snapshot(session)
    local handler = Careers.Handlers[session.career]
    local now = GetGameTimer()
    local stops = {}
    for i, stop in ipairs(session.seq) do stops[#stops + 1] = publicStop(stop, i == 1) end
    for _, stop in ipairs(session.optional) do
        if stop.status == 'pending' then stops[#stops + 1] = publicStop(stop, false) end
    end
    local cur = session.seq[1]
    local snap = {
        career = handler.label, route = session.label, done = session.done, total = session.total,
        stops = stops, curId = cur and cur.id or nil, earned = session.earned,
        plate = session.plate, netId = session.netId,
        remain = session.deadlineAt and math.floor((session.deadlineAt - now) / 1000) or nil,
        hardRemain = session.hardAt and math.floor((session.hardAt - now) / 1000) or nil,
        task = cur and cur.label or '',
    }
    if handler.snapshotExtra then handler.snapshotExtra(session, snap) end
    return snap
end

function Careers.Push(session)
    TriggerClientEvent('vbrp-careers:client:session', session.src, Careers.Snapshot(session))
end

--- route = { label, stops = { stopDef... }, optional = { stopDef... }, deadlineSec, hardSec, data = {}, vehicle = {model, vtype, points, platePrefix} }
function Careers.OpenSession(src, handler, route)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, Config.Messages.notOnDuty end

    local entity, netId, plate, point = Careers.SpawnVehicle(route.vehicle.model, route.vehicle.vtype, route.vehicle.points, route.vehicle.platePrefix)
    if not entity then return nil, netId end

    -- another start request may have won while the vehicle was being created
    if Sessions[src] then
        DeleteEntity(entity)
        return nil, Config.Messages.busy
    end

    local now = GetGameTimer()
    local engine, body = Careers.ReadHealth(entity)
    local session = {
        src = src, cid = Player.PlayerData.citizenid, career = handler.key, label = route.label,
        startedAt = now, startedOs = os.time(),
        deadlineAt = route.deadlineSec and (now + route.deadlineSec * 1000) or nil,
        hardAt = route.hardSec and (now + route.hardSec * 1000) or nil,
        veh = entity, netId = netId, plate = plate, vehModel = route.vehicle.model, spawnPoint = point,
        startBody = body or 1000.0, lastBody = body or 1000.0, minBody = body or 1000.0, startEngine = engine or 1000.0,
        seq = {}, optional = {}, byId = {}, nextId = 0, active = nil,
        earned = 0, done = 0, total = route.total or #route.stops, skips = 0,
        lastProgress = now, awaySince = nil, missingTicks = 0, data = route.data or {},
    }
    for _, def in ipairs(route.stops) do session.seq[#session.seq + 1] = Careers.NewStop(session, def) end
    for _, def in ipairs(route.optional or {}) do
        def.optional = true
        session.optional[#session.optional + 1] = Careers.NewStop(session, def)
    end

    Sessions[src] = session
    Careers.EnsureGrade(src, handler.key)
    TriggerClientEvent('vbrp-careers:client:started', src, handler.label, route.label)
    Careers.Push(session)
    return session
end

function Careers.EndSession(session, outcome, reason, silent)
    if Sessions[session.src] ~= session then return end
    Sessions[session.src] = nil
    session.active = nil
    lastEnd[session.src] = os.time()

    local handler = Careers.Handlers[session.career]
    if handler and handler.onEnd then
        local ok, err = pcall(handler.onEnd, session, outcome, reason, silent)
        if not ok then print(('^1[vbrp-careers] onEnd error: %s^0'):format(tostring(err))) end
    end

    if session.veh and DoesEntityExist(session.veh) then DeleteEntity(session.veh) end
    if not silent then
        TriggerClientEvent('vbrp-careers:client:ended', session.src, outcome, reason)
    end
end

--- Why this player may not open a session right now, or nil.
function Careers.StartBlocked(src, handler)
    if Careers.RateLimited(src, 'start', 1500) then return Config.Messages.tooSoon end
    local Player, err = Careers.GetWorker(src, handler.job)
    if not Player then return err end
    if Sessions[src] then return Config.Messages.busy end
    local wait = (lastEnd[src] or 0) + Config.Jobs.startCooldownSeconds - os.time()
    if wait > 0 then return ('Wait %d seconds before starting another route.'):format(wait) end

    local atDepot = false
    for _, depot in ipairs(handler.depots) do
        if Careers.NearPoint(src, depot, depot.radius or 25.0, 30.0) then atDepot = true break end
    end
    if not atDepot then return Config.Messages.tooFar end
    return nil
end

-- ---------------------------------------------------------------------------
--  Callbacks / events from the client
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-careers:cb:start', function(src, cb, career, arg)
    local handler = type(career) == 'string' and Careers.Handlers[career] or nil
    if not handler then return cb(false, 'Unknown career.') end
    local blocked = Careers.StartBlocked(src, handler)
    if blocked then return cb(false, blocked) end
    if Sessions[src] then return cb(false, Config.Messages.busy) end

    local ok, result, err = pcall(handler.start, src, arg)
    if not ok then
        print(('^1[vbrp-careers] %s start error: %s^0'):format(career, tostring(result)))
        return cb(false, 'Something went wrong, try again.')
    end
    if not result then return cb(false, err or 'Could not start.') end
    cb(true)
end)

QBCore.Functions.CreateCallback('vbrp-careers:cb:offers', function(src, cb, career)
    local handler = type(career) == 'string' and Careers.Handlers[career] or nil
    if not handler or not handler.offers then return cb(false, 'Unknown career.') end
    local blocked = Careers.StartBlocked(src, handler)
    if blocked then return cb(false, blocked) end
    local ok, offers, err = pcall(handler.offers, src)
    if not ok or not offers then return cb(false, err or 'No assignments right now.') end
    cb(true, offers)
end)

QBCore.Functions.CreateCallback('vbrp-careers:cb:beginStop', function(src, cb, stopId)
    local session = Sessions[src]
    if not session then return cb(false, Config.Messages.noSession) end
    if Careers.RateLimited(src, 'begin', 400) then return cb(false, Config.Messages.tooSoon) end
    stopId = tonumber(stopId)
    local stop = stopId and session.byId[stopId]
    if not stop or stop.status ~= 'pending' then return cb(false, 'That stop is not available.') end

    local now = GetGameTimer()
    if session.active and session.active.expires > now then return cb(false, Config.Messages.tooSoon) end
    session.active = nil

    if not stop.optional and session.seq[1] ~= stop then return cb(false, 'Finish your current stop first.') end

    local handler = Careers.Handlers[session.career]
    local Player, err = Careers.GetWorker(src, handler.job)
    if not Player then return cb(false, err) end
    if not Careers.OnFoot(src) then return cb(false, 'Step out of the vehicle first.') end
    if not Careers.NearPoint(src, stop, stop.radius + Config.Jobs.stopZoneTolerance) then return cb(false, Config.Messages.tooFar) end

    local ok, allowed, why = pcall(handler.canBegin, session, stop)
    if not ok then
        print(('^1[vbrp-careers] canBegin error: %s^0'):format(tostring(allowed)))
        return cb(false, 'Something went wrong, try again.')
    end
    if not allowed then return cb(false, why or 'You cannot do that right now.') end

    local duration = stop.duration or 5000
    local nonce = newNonce()
    session.active = {
        stop = stop, nonce = nonce, beganAt = now, duration = duration,
        expires = now + duration + Config.Jobs.nonceTtlExtraSec * 1000,
    }
    cb(true, nonce, duration, stop.progress or stop.label, stop.anim)
end)

RegisterNetEvent('vbrp-careers:server:finishStop', function(nonce)
    local src = source
    local session = Sessions[src]
    local act = session and session.active
    if not act or type(nonce) ~= 'string' or act.nonce ~= nonce then return end
    session.active = nil

    local now = GetGameTimer()
    if now > act.expires then return end
    if now - act.beganAt < act.duration * Config.Jobs.minElapsedFactor then
        print(('^3[vbrp-careers] %s finished a task too fast (%dms of %dms)^0'):format(session.cid, now - act.beganAt, act.duration))
        return
    end

    local stop = act.stop
    if stop.status ~= 'pending' then return end
    local handler = Careers.Handlers[session.career]
    if not Careers.GetWorker(src, handler.job) then return end
    if not Careers.NearPoint(src, stop, stop.radius + Config.Jobs.stopZoneTolerance) then return end

    stop.status = 'done'
    session.lastProgress = now
    local ok, err = pcall(handler.onStopDone, session, stop)
    if not ok then print(('^1[vbrp-careers] onStopDone error: %s^0'):format(tostring(err))) end

    if Sessions[src] ~= session then return end -- the handler ended the session
    if not stop.optional and session.seq[1] == stop then table.remove(session.seq, 1) end
    if stop.counts ~= false and not stop.optional then session.done = session.done + 1 end
    if handler.afterAdvance then
        local ok2, err2 = pcall(handler.afterAdvance, session, stop)
        if not ok2 then print(('^1[vbrp-careers] afterAdvance error: %s^0'):format(tostring(err2))) end
    end
    if Sessions[src] == session then Careers.Push(session) end
end)

RegisterNetEvent('vbrp-careers:server:cancelStop', function(nonce)
    local session = Sessions[source]
    if session and session.active and session.active.nonce == nonce then session.active = nil end
end)

RegisterNetEvent('vbrp-careers:server:endShift', function()
    local src = source
    local session = Sessions[src]
    if not session or Careers.RateLimited(src, 'end', 1500) then return end
    Careers.EndSession(session, 'abort', 'You ended your shift. Anything not yet paid out is forfeited.')
end)

RegisterNetEvent('vbrp-careers:server:skipStop', function()
    local src = source
    local session = Sessions[src]
    if not session or Careers.RateLimited(src, 'skip', 1500) then return end
    if session.active then return notify(src, 'Finish or cancel your current task first.', 'error') end
    local stop = session.seq[1]
    local handler = Careers.Handlers[session.career]
    if not stop or not stop.skippable then return notify(src, 'This stop cannot be skipped.', 'error') end
    if session.skips >= Config.Jobs.maxSkips then
        return notify(src, ('You can skip at most %d stops per route.'):format(Config.Jobs.maxSkips), 'error')
    end

    session.skips = session.skips + 1
    stop.status = 'skipped'
    table.remove(session.seq, 1)
    session.lastProgress = GetGameTimer()
    if handler.onStopSkipped then
        local ok, err = pcall(handler.onStopSkipped, session, stop)
        if not ok then print(('^1[vbrp-careers] onStopSkipped error: %s^0'):format(tostring(err))) end
    end
    if Sessions[src] ~= session then return end
    if handler.afterAdvance then pcall(handler.afterAdvance, session, stop) end
    if Sessions[src] == session then Careers.Push(session) end
end)

-- ---------------------------------------------------------------------------
--  Supervision: vehicle alive, abandonment, timers, duty
-- ---------------------------------------------------------------------------
local function supervise(session, now)
    local src = session.src
    local handler = Careers.Handlers[session.career]

    if not QBCore.Functions.GetPlayer(src) then
        return Careers.EndSession(session, 'abort', 'disconnected', true)
    end
    local Player = QBCore.Functions.GetPlayer(src)
    local job = Player.PlayerData.job
    if not job or job.name ~= handler.job or not job.onduty then
        return Careers.EndSession(session, 'fail', 'You went off duty or changed job, the route was cancelled.')
    end

    -- vehicle
    if not session.veh or not DoesEntityExist(session.veh) then
        session.missingTicks = session.missingTicks + 1
        if session.missingTicks >= 3 then
            return Careers.EndSession(session, 'fail', 'The work vehicle was lost.')
        end
    else
        session.missingTicks = 0
        local engine, body = Careers.ReadHealth(session.veh)
        if engine and engine <= Config.Jobs.destroyedEngineHealth then
            return Careers.EndSession(session, 'fail', 'The work vehicle was destroyed.')
        end
        if body then
            session.lastBody = body
            if body < session.minBody then session.minBody = body end
        end

        local pc = Careers.PedCoords(src)
        if pc then
            local vc = GetEntityCoords(session.veh)
            local far = Careers.Dist2D(pc, vc) > Config.Jobs.abandonDistance
            if far then
                session.awaySince = session.awaySince or now
                if now - session.awaySince >= Config.Jobs.abandonSeconds * 1000 then
                    return Careers.EndSession(session, 'fail', 'You abandoned the work vehicle.')
                end
            else
                session.awaySince = nil
            end
        end
    end

    -- timers
    if session.hardAt and now > session.hardAt then
        return Careers.EndSession(session, 'fail', 'You ran out of time, the route was closed.')
    end
    if now - session.lastProgress > Config.Jobs.idleFailSeconds * 1000 then
        return Careers.EndSession(session, 'fail', 'No progress for a long time, the route was closed.')
    end
    if session.active and session.active.expires < now then session.active = nil end

    if handler.supervise then
        local ok, err = pcall(handler.supervise, session, now)
        if not ok then print(('^1[vbrp-careers] supervise error: %s^0'):format(tostring(err))) end
    end
end

CreateThread(function()
    local pushEvery = 0
    while true do
        Wait(Config.Jobs.tickSeconds * 1000)
        local now = GetGameTimer()
        pushEvery = pushEvery + Config.Jobs.tickSeconds
        for _, session in pairs(Sessions) do
            local ok, err = pcall(supervise, session, now)
            if not ok then print(('^1[vbrp-careers] supervise failed: %s^0'):format(tostring(err))) end
            if pushEvery >= 20 and Sessions[session.src] == session then Careers.Push(session) end
        end
        if pushEvery >= 20 then pushEvery = 0 end
    end
end)

-- ---------------------------------------------------------------------------
--  Cleanup
-- ---------------------------------------------------------------------------
AddEventHandler('vbrp-careers:internal:playerGone', function(src)
    local session = Sessions[src]
    if session then Careers.EndSession(session, 'abort', 'disconnected', true) end
    rate[src] = nil
    lastEnd[src] = nil
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, session in pairs(Sessions) do
        if session.veh and DoesEntityExist(session.veh) then DeleteEntity(session.veh) end
    end
end)

function Careers.PruneHourly()
    for cid, byCareer in pairs(payouts) do
        local empty = true
        for career, list in pairs(byCareer) do
            capRemaining(cid, career, 0)
            if #byCareer[career] > 0 then empty = false end
        end
        if empty then payouts[cid] = nil end
    end
end

CreateThread(function()
    while true do
        Wait(600000)
        Careers.PruneHourly()
    end
end)
