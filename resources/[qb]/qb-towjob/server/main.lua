-- ============================================================================
--  qb-towjob  -  server
--  The server owns the truck, the assignment, the target car, the timers, the distances and the pay.
--  The client only asks (callback -> nonce + duration), runs a progress bar and reports "done" with that nonce.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local D, P = Config.Dispatch, Config.Pay
local CAREER = Config.Career

local Trucks = {}          -- [src] = { entity, plate, cid, bail, model }
local Sessions = {}        -- [src] = session (one active assignment per driver)
local Rate = {}            -- [src][kind] = GetGameTimer()
local NextRequest = {}     -- [src] = GetGameTimer() before which no new call may be requested
local Recent = {}          -- [cid] = { spotIdx, ... }
local Payouts = {}         -- [cid] = { { t = os.time(), a = amount }, ... }
local Rewards = {}         -- [cid] = { os.time(), ... }
local Streaks = {}         -- [cid] = completed assignments in a row (memory only)
local PendingRefund = {}   -- [cid] = bail owed to a driver who disconnected with a truck out
local capNotified = {}     -- [src] = true once the hourly cap message was shown
local nonceSeq = 0

-- ---------------------------------------------------------------------------
--  Helpers
-- ---------------------------------------------------------------------------
local function dbg(...)
    if Config.Debug then print('^3[qb-towjob]^0', ...) end
end

local function notify(src, msg, nType, ms)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', ms or 6000)
end

local function finite(n)
    return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

local function limited(src, kind, ms)
    local bucket = Rate[src]
    if not bucket then bucket = {}; Rate[src] = bucket end
    local t = GetGameTimer()
    if bucket[kind] and t - bucket[kind] < ms then return true end
    bucket[kind] = t
    return false
end

local function d2(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

local function d3(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function entOk(e)
    return e ~= nil and e ~= 0 and DoesEntityExist(e)
end

local function bodyOf(e)
    if not entOk(e) then return nil end
    local ok, v = pcall(GetVehicleBodyHealth, e)
    if ok and finite(v) then return v end
    return nil
end

local function playerPos(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil, nil end
    return GetEntityCoords(ped), ped
end

local function onFoot(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return GetVehiclePedIsIn(ped, false) == 0
end

--- Tow driver, on duty, alive and free. Returns Player or nil + reason.
local function getWorker(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, Lang:t('error.not_on_duty') end
    local job = Player.PlayerData.job
    if not job or job.name ~= CAREER.job or not job.onduty then return nil, Lang:t('error.not_on_duty') end
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return nil, Lang:t('error.not_on_duty') end
    return Player
end

local function destVec(dest)
    return vector3(dest.coords.x, dest.coords.y, dest.coords.z)
end

-- ---------------------------------------------------------------------------
--  Career bridge (everything guarded: without vbrp-careers pay stays flat and XP is skipped)
-- ---------------------------------------------------------------------------
local function careersUp()
    return GetResourceState('vbrp-careers') == 'started'
end

local function registerCareer()
    if not careersUp() then return end
    local ok, err = pcall(function()
        exports['vbrp-careers']:RegisterCareer(CAREER.key, { label = CAREER.label, job = CAREER.job, levels = CAREER.levels })
    end)
    if not ok then print(('^1[qb-towjob] RegisterCareer failed: %s^0'):format(tostring(err))) end
end

AddEventHandler('vbrp-careers:server:ready', registerCareer)
AddEventHandler('onResourceStart', function(res)
    if res == GetCurrentResourceName() or res == 'vbrp-careers' then registerCareer() end
end)
registerCareer()

local function getProgress(src)
    if not careersUp() then return nil end
    local ok, p = pcall(function() return exports['vbrp-careers']:GetProgress(src, CAREER.key) end)
    if ok and type(p) == 'table' then return p end
    return nil
end

local function careerLevel(src)
    local p = getProgress(src)
    return p and tonumber(p.level) or 1
end

local function payMult(src)
    local p = getProgress(src)
    local m = p and tonumber(p.payMult)
    if m and finite(m) and m > 0 then return m end
    return 1.0
end

local function addXP(src, amount)
    amount = math.floor(tonumber(amount) or 0)
    if amount == 0 or not careersUp() then return end
    pcall(function() exports['vbrp-careers']:AddXP(src, CAREER.key, amount) end)
end

-- ---------------------------------------------------------------------------
--  Money: hourly cap and payout
-- ---------------------------------------------------------------------------
local function capLeft(cid)
    if (Config.HourlyCap or 0) <= 0 then return math.huge end
    local list = Payouts[cid]
    local used = 0
    if list then
        local cutoff = os.time() - 3600
        local keep = {}
        for _, row in ipairs(list) do
            if row.t >= cutoff then keep[#keep + 1] = row; used = used + row.a end
        end
        Payouts[cid] = keep
    end
    return Config.HourlyCap - used
end

local function recordPayout(cid, amount)
    local list = Payouts[cid]
    if not list then list = {}; Payouts[cid] = list end
    list[#list + 1] = { t = os.time(), a = amount }
end

--- Pays base x payMult (hourly cap, tax). Returns paid amount, multiplier.
local function payOut(src, Player, base, label)
    if not finite(base) or base <= 0 then return 0, 1.0 end
    local cid = Player.PlayerData.citizenid
    local mult = payMult(src)
    local amount = math.floor(base * mult + 0.5)
    if amount <= 0 then return 0, mult end

    local left = capLeft(cid)
    if left <= 0 then
        if not capNotified[src] then
            capNotified[src] = true
            notify(src, 'You reached the hourly pay limit for towing. Further work pays nothing until it resets.', 'error', 8000)
        end
        return 0, mult
    end
    if amount > left then amount = left end

    local tax = math.floor(amount * (Config.PaymentTax or 0) / 100)
    local net = amount - tax
    if net <= 0 then return 0, mult end
    if not Player.Functions.AddMoney(Config.PayAccount or 'cash', net, 'tow-job:' .. tostring(label)) then return 0, mult end
    recordPayout(cid, amount)
    return net, mult
end

local function maybeReward(src, Player)
    local r = Config.Reward
    if not r or not r.item or (r.chance or 0) <= 0 then return end
    if not QBCore.Shared.Items[r.item] then return end
    if math.random(1, 100) > r.chance then return end

    local cid = Player.PlayerData.citizenid
    local cutoff = os.time() - 3600
    local keep = {}
    for _, t in ipairs(Rewards[cid] or {}) do if t >= cutoff then keep[#keep + 1] = t end end
    Rewards[cid] = keep
    if #keep >= (r.perHour or 0) then return end

    local ok, added = pcall(function()
        if not exports['qb-inventory']:CanAddItem(src, r.item, 1) then return false end
        return exports['qb-inventory']:AddItem(src, r.item, 1, false, false, 'qb-towjob:reward')
    end)
    if ok and added then
        keep[#keep + 1] = os.time()
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[r.item], 'add')
    end
end

-- ---------------------------------------------------------------------------
--  Vehicles (server spawned, never a client model or plate)
-- ---------------------------------------------------------------------------
local function spawnVehicle(model, x, y, z, h, plate)
    local entity = CreateVehicleServerSetter(joaat(model), 'automobile', x, y, z, h)
    local tries = 0
    while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 100 do
        Wait(10)
        tries = tries + 1
    end
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    if plate then SetVehicleNumberPlateText(entity, plate) end
    return entity
end

local function sceneBlocked(center, radius)
    for _, veh in ipairs(GetAllVehicles()) do
        if d3(GetEntityCoords(veh), center) < radius then return true end
    end
    return false
end

local function freeBay()
    local positions = {}
    for _, veh in ipairs(GetAllVehicles()) do positions[#positions + 1] = GetEntityCoords(veh) end
    for _, bay in ipairs(Config.Locations.truckbays) do
        local free = true
        for _, pos in ipairs(positions) do
            if d3(pos, bay) < D.bayClearance then free = false break end
        end
        if free then return bay end
    end
    return nil
end

local function truckPlate()
    for _ = 1, 20 do
        local plate = ('TOWR%04d'):format(math.random(0, 9999))
        local taken = false
        for _, t in pairs(Trucks) do if t.plate == plate then taken = true break end end
        if not taken then return plate end
    end
    return ('TOWR%04d'):format(math.random(0, 9999))
end

-- ---------------------------------------------------------------------------
--  Assignment end
-- ---------------------------------------------------------------------------
--- outcome: 'complete' | 'fail' | 'abort' (abort = nobody's fault, no penalty)
local function finish(s, outcome, msg, opts)
    if Sessions[s.src] ~= s then return end
    Sessions[s.src] = nil
    opts = opts or {}

    local ent = s.target
    if entOk(ent) then
        if opts.delay then
            SetTimeout(opts.delay, function() if entOk(ent) then DeleteEntity(ent) end end)
        else
            DeleteEntity(ent)
        end
    end

    if outcome == 'complete' then
        Streaks[s.cid] = (Streaks[s.cid] or 0) + 1
    else
        Streaks[s.cid] = 0
    end
    if opts.xp and opts.xp ~= 0 then addXP(s.src, opts.xp) end
    if opts.cooldown then
        NextRequest[s.src] = math.max(NextRequest[s.src] or 0, GetGameTimer() + opts.cooldown * 1000)
    end

    TriggerClientEvent('qb-tow:client:End', s.src, outcome)
    if msg then notify(s.src, msg, outcome == 'complete' and 'success' or (outcome == 'abort' and 'primary' or 'error'), 9000) end
end

-- ---------------------------------------------------------------------------
--  Truck at the depot
-- ---------------------------------------------------------------------------
local function releaseTruck(src, refund)
    local t = Trucks[src]
    Trucks[src] = nil
    if not t then return end
    if entOk(t.entity) then DeleteEntity(t.entity) end
    if refund and refund > 0 then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player then
            Player.Functions.AddMoney('bank', refund, 'tow-bail-refund')
            notify(src, Lang:t('success.refund_to_bank', { value = refund }), 'success')
        else
            PendingRefund[t.cid] = (PendingRefund[t.cid] or 0) + refund
        end
    end
end

RegisterNetEvent('qb-tow:server:TakeTruck', function(modelKey)
    local src = source
    if limited(src, 'take', 3000) then return end
    local Player, why = getWorker(src)
    if not Player then return notify(src, why, 'error') end
    if type(modelKey) ~= 'string' or not Config.Vehicles[modelKey] then return end

    local pos = playerPos(src)
    local vc = Config.Locations.vehicle.coords
    if not pos or d3(pos, vector3(vc.x, vc.y, vc.z)) > 15.0 then return notify(src, Lang:t('error.too_far_away'), 'error') end

    local existing = Trucks[src]
    if existing and entOk(existing.entity) then return notify(src, Lang:t('error.have_truck'), 'error') end
    Trucks[src] = nil

    local price = Config.BailPrice
    local account
    if Player.PlayerData.money.cash >= price then account = 'cash'
    elseif Player.PlayerData.money.bank >= price then account = 'bank'
    else return notify(src, Lang:t('error.no_deposit', { value = price }), 'error') end

    local bay = freeBay()
    if not bay then return notify(src, Lang:t('error.no_bay'), 'error') end

    local plate = truckPlate()
    local entity = spawnVehicle(modelKey, bay.x, bay.y, bay.z, bay.w, plate)
    if not entity then return notify(src, Lang:t('error.spawn_failed'), 'error') end

    if not Player.Functions.RemoveMoney(account, price, 'tow-paid-bail') then
        DeleteEntity(entity)
        return notify(src, Lang:t('error.no_deposit', { value = price }), 'error')
    end
    Trucks[src] = { entity = entity, plate = plate, cid = Player.PlayerData.citizenid, bail = price, model = modelKey }
    notify(src, Lang:t(account == 'cash' and 'success.paid_with_cash' or 'success.paid_with_bank', { value = price }), 'success')
    TriggerClientEvent('qb-tow:client:TruckReady', src, NetworkGetNetworkIdFromEntity(entity), plate)
end)

RegisterNetEvent('qb-tow:server:ReturnTruck', function()
    local src = source
    if limited(src, 'return', 2000) then return end
    local t = Trucks[src]
    if not t then return notify(src, Lang:t('error.no_truck'), 'error') end
    if Sessions[src] then return notify(src, Lang:t('error.finish_work'), 'error') end

    local vc = Config.Locations.vehicle.coords
    local depot = vector3(vc.x, vc.y, vc.z)
    local pos = playerPos(src)
    if not pos or d3(pos, depot) > 30.0 then return notify(src, Lang:t('error.too_far_away'), 'error') end
    if entOk(t.entity) and d3(GetEntityCoords(t.entity), depot) > 30.0 then return notify(src, Lang:t('error.too_far_away'), 'error') end

    local body = bodyOf(t.entity) or 1000
    local fee = math.floor(t.bail * (Config.BailDamageShare or 0) * math.max(0, math.min(1, (1000 - body) / 700)))
    releaseTruck(src, math.max(0, t.bail - fee))
    if fee > 0 then notify(src, ('Damage fee kept from the deposit: $%d.'):format(fee), 'primary') end
end)

-- ---------------------------------------------------------------------------
--  Dispatch: choose, create, supervise
-- ---------------------------------------------------------------------------
local function pickJob(level)
    local list, total = {}, 0
    for _, j in ipairs(Config.Jobs) do
        if (j.minLevel or 1) <= level and (j.weight or 0) > 0 and #j.models > 0 then
            list[#list + 1] = j
            total = total + j.weight
        end
    end
    if total <= 0 then return nil end
    local roll = math.random() * total
    for _, j in ipairs(list) do
        roll = roll - j.weight
        if roll <= 0 then return j end
    end
    return list[#list]
end

local function pickSpot(cid, from)
    local spots = Config.Locations.towspots
    local isRecent = {}
    for _, i in ipairs(Recent[cid] or {}) do isRecent[i] = true end
    local far, any = {}, {}
    for i, s in ipairs(spots) do
        if not isRecent[i] then
            any[#any + 1] = i
            if from and d2(from, s.coords) >= D.minSpotDistance then far[#far + 1] = i end
        end
    end
    local pool = #far > 0 and far or any
    if #pool == 0 then
        for i in ipairs(spots) do pool[#pool + 1] = i end
    end
    local idx = pool[math.random(#pool)]
    local list = Recent[cid] or {}
    list[#list + 1] = idx
    while #list > D.recentSpots do table.remove(list, 1) end
    Recent[cid] = list
    return idx, spots[idx].coords
end

local function startDispatch(src, Player)
    local truck = Trucks[src]
    if not truck or not entOk(truck.entity) then return notify(src, Lang:t('error.no_truck'), 'error') end
    local t = GetGameTimer()
    if (NextRequest[src] or 0) > t then
        return notify(src, ('Dispatch has nothing for you yet. Try again in %d s.'):format(math.ceil((NextRequest[src] - t) / 1000)), 'primary')
    end

    local level = careerLevel(src)
    local job = pickJob(level)
    if not job then return notify(src, 'Dispatch has nothing for you right now.', 'primary') end

    local from = playerPos(src)
    local idx, spot = pickSpot(Player.PlayerData.citizenid, from)
    local dest = job.kind == 'tow' and Config.Locations.destinations[job.dest or 'yard'] or nil
    if job.kind == 'tow' and not dest then dest = Config.Locations.destinations.yard end

    local s = {
        src = src, cid = Player.PlayerData.citizenid, job = job, kind = job.kind, spotIdx = idx,
        spot = vector3(spot.x, spot.y, spot.z), heading = math.random(0, 359) + 0.0,
        model = job.models[math.random(#job.models)], startedAt = t, limitMs = job.minutes * 60000,
        state = 'assigned', spawned = false, traveled = 0, dest = dest,
    }
    Sessions[src] = s
    NextRequest[src] = t + D.requestCooldown * 1000
    capNotified[src] = nil

    TriggerClientEvent('qb-tow:client:Assign', src, {
        label = job.label, kind = job.kind, task = job.task, minutes = job.minutes,
        x = s.spot.x, y = s.spot.y, z = s.spot.z,
        dest = dest and { label = dest.label, x = dest.coords.x, y = dest.coords.y, z = dest.coords.z } or nil,
    })
    notify(src, ('Dispatch: %s. You have %d minutes.'):format(job.label, job.minutes), 'primary', 9000)
end

local function cancelDispatch(src, s)
    if s.state == 'hoisted' then
        finish(s, 'fail', 'You gave up the call with the car on the truck.', { xp = CAREER.cancelXp, cooldown = D.cancelCooldown })
    else
        finish(s, 'abort', Lang:t('mission.dispatch_off'), { cooldown = D.cancelCooldown })
    end
end

local function toggleDispatch(src)
    if limited(src, 'toggle', 1500) then return end
    local Player, why = getWorker(src)
    if not Player then return notify(src, why, 'error') end
    local s = Sessions[src]
    if s then return cancelDispatch(src, s) end
    startDispatch(src, Player)
end

RegisterNetEvent('qb-tow:server:ToggleDispatch', function() toggleDispatch(source) end)

local function spawnTarget(s)
    local job = s.job
    if sceneBlocked(s.spot, 3.0) then
        return finish(s, 'abort', 'The scene was cleared before you arrived. Request another call.')
    end
    local plate = ('DSP%05d'):format(math.random(0, 99999))
    local entity = spawnVehicle(s.model, s.spot.x, s.spot.y, s.spot.z + 0.5, s.heading, plate)
    if not entity then
        return finish(s, 'abort', 'Dispatch could not place the vehicle. Request another call.')
    end
    s.target = entity
    s.spawned = true
    TriggerClientEvent('qb-tow:client:TargetSpawned', s.src, NetworkGetNetworkIdFromEntity(entity), {
        damage = job.damage or 0.0, engine = job.engine or 'ok', kind = job.kind,
    })
end

local function tick(s)
    local src = s.src
    local Player = getWorker(src)
    if not Player then
        return finish(s, 'abort', 'You are off duty. The call was closed.')
    end

    local truck = Trucks[src]
    if not truck or not entOk(truck.entity) then
        return finish(s, 'fail', 'Your tow truck is gone. The call was closed.', { xp = CAREER.failXp })
    end
    if GetGameTimer() - s.startedAt > s.limitMs then
        return finish(s, 'fail', 'Dispatch closed the call: out of time.', { xp = CAREER.failXp })
    end
    local truckBody = bodyOf(truck.entity)
    if truckBody and truckBody < D.failTruckBody then
        return finish(s, 'fail', 'Your tow truck is too damaged to continue. The call was closed.', { xp = CAREER.failXp })
    end

    if not s.spawned then
        local pos = playerPos(src)
        if pos and d2(pos, s.spot) <= D.spawnRadius then spawnTarget(s) end
        return
    end

    local target = s.target
    if not entOk(target) then
        return finish(s, s.state == 'hoisted' and 'fail' or 'abort', 'The vehicle is gone. The call was closed.',
            { xp = s.state == 'hoisted' and CAREER.failXp or 0 })
    end

    local tpos = GetEntityCoords(target)
    local tbody = bodyOf(target)
    if tbody and tbody <= D.failTargetBody then
        return finish(s, 'fail', 'The vehicle is beyond recovery. The call was closed.', { xp = CAREER.failXp })
    end

    if s.state == 'assigned' then
        if d3(tpos, s.spot) > D.targetMovedFail then
            return finish(s, 'abort', 'Somebody else took the vehicle. The call was closed.')
        end
    elseif s.state == 'hoisted' then
        local truckPos = GetEntityCoords(truck.entity)
        if d3(tpos, truckPos) > D.cargoLostDistance then
            return finish(s, 'fail', 'The vehicle fell off your truck. The call was closed.', { xp = CAREER.failXp })
        end
        if s.lastTruckPos then
            local dd = d3(truckPos, s.lastTruckPos)
            if dd <= D.maxPlausibleSpeed * (D.tick / 1000) then s.traveled = s.traveled + dd end
        end
        s.lastTruckPos = truckPos
        if tbody and s.minBody and tbody < s.minBody then s.minBody = tbody end
    end
end

CreateThread(function()
    while true do
        Wait(D.tick)
        for _, s in pairs(Sessions) do
            local ok, err = pcall(tick, s)
            if not ok then
                print(('^1[qb-towjob] supervisor error: %s^0'):format(tostring(err)))
                finish(s, 'abort', 'Dispatch error. The call was closed.')
            end
        end
        for src, t in pairs(Trucks) do
            if not entOk(t.entity) then Trucks[src] = nil end
        end
    end
end)

-- ---------------------------------------------------------------------------
--  Progress-bar tickets: hoist / unhoist / assist
-- ---------------------------------------------------------------------------
local function newNonce()
    nonceSeq = nonceSeq + 1
    return ('%x%06x%06x'):format(nonceSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end

--- Same checks when the ticket is issued and again when the client reports "done".
local function validate(src, s, mode)
    local truck = Trucks[src]
    if not s.spawned or not entOk(s.target) then return false, 'There is no vehicle to work on yet.' end
    local pos = playerPos(src)
    if not pos then return false, Lang:t('error.too_far_away') end
    local tpos = GetEntityCoords(s.target)

    if mode == 'hoist' then
        if s.kind ~= 'tow' or s.state ~= 'assigned' then return false, Lang:t('error.vehicle_not_correct') end
        if not truck or not entOk(truck.entity) then return false, Lang:t('error.no_truck') end
        if not onFoot(src) then return false, Lang:t('error.not_towing_vehicle') end
        local truckPos = GetEntityCoords(truck.entity)
        if d3(truckPos, tpos) > D.hoistRange then return false, Lang:t('error.too_far_away') end
        if d3(pos, truckPos) > D.playerTruckRange then return false, Lang:t('error.too_far_away') end
        return true, D.hoistMs
    elseif mode == 'unhoist' then
        if s.kind ~= 'tow' or s.state ~= 'hoisted' then return false, Lang:t('error.vehicle_not_correct') end
        if not truck or not entOk(truck.entity) then return false, Lang:t('error.no_truck') end
        local dv = destVec(s.dest)
        local truckPos = GetEntityCoords(truck.entity)
        if d2(truckPos, dv) > D.destRadius or math.abs(truckPos.z - dv.z) > D.destZTolerance then
            return false, Lang:t('mission.goto_dest', { dest = s.dest.label })
        end
        if d2(tpos, dv) > D.destRadius + 6.0 then return false, Lang:t('error.too_far_away') end
        if d3(pos, truckPos) > D.playerTruckRange then return false, Lang:t('error.too_far_away') end
        return true, D.hoistMs
    elseif mode == 'assist' then
        if s.kind ~= 'assist' then return false, Lang:t('error.vehicle_not_correct') end
        if not onFoot(src) then return false, 'Get out of the vehicle first.' end
        if d3(pos, tpos) > D.assistRange + 1.5 then return false, Lang:t('error.too_far_away') end
        return true, s.job.duration or 9000
    end
    return false, nil
end

QBCore.Functions.CreateCallback('qb-tow:cb:Begin', function(src, cb, mode, netId)
    if limited(src, 'begin', 700) then return cb(false, Lang:t('error.slow_down')) end
    local Player, why = getWorker(src)
    if not Player then return cb(false, why) end
    local s = Sessions[src]
    if not s then return cb(false, 'You have no active call.') end
    if type(mode) ~= 'string' then return cb(false) end
    netId = tonumber(netId)
    if not netId or netId <= 0 then return cb(false) end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or ent ~= s.target then return cb(false, Lang:t('error.vehicle_not_correct')) end

    local ok, result = validate(src, s, mode)
    if not ok then return cb(false, result) end
    local id = newNonce()
    s.nonce = { id = id, mode = mode, at = GetGameTimer(), dur = result }
    cb(true, result, id)
end)

local function settleTow(s, Player)
    local job = s.job
    local src = s.src
    local tbody = bodyOf(s.target) or s.minBody or 1000
    if s.minBody and tbody < s.minBody then s.minBody = tbody end
    local loss = math.max(0, (s.bodyAtPickup or 1000) - (s.minBody or tbody))

    local tol = job.strict and P.conditionTolerance * 0.5 or P.conditionTolerance
    local maxLoss = job.strict and P.conditionMaxLoss * 0.7 or P.conditionMaxLoss
    local factor = 1.0
    if loss > tol then
        factor = math.max(P.minFactor, 1 - (loss - tol) / math.max(1, maxLoss - tol) * (1 - P.minFactor))
    end

    local elapsed = (GetGameTimer() - s.startedAt) / 1000
    local limit = s.limitMs / 1000
    local bonus, notes = 0, {}
    local speedOk = elapsed <= limit * P.speedFraction
    local careOk = loss <= (job.strict and P.careLoss * 0.5 or P.careLoss)
    if speedOk then bonus = bonus + P.speedBonus; notes[#notes + 1] = 'speed' end
    if careOk then bonus = bonus + P.careBonus; notes[#notes + 1] = 'careful handling' end
    local streak = math.min(Streaks[s.cid] or 0, P.streakMax)
    if streak > 0 then bonus = bonus + P.streakPer * streak; notes[#notes + 1] = ('streak x%d'):format(streak) end

    -- the server measured how far the truck really drove with the car on it
    local straight = s.straight or 0
    local heldSeconds = (GetGameTimer() - (s.hoistedAt or GetGameTimer())) / 1000
    local verified = s.traveled >= straight * D.towMinTravelShare and heldSeconds >= straight / D.maxPlausibleSpeed
    if not verified then
        print(('^3[qb-towjob] %s: tow not verified (drove %.0f m of %.0f m straight)^0'):format(s.cid, s.traveled, straight))
        finish(s, 'abort', 'Dispatch could not verify the tow route. No payment for this one.', { delay = 2500 })
        return
    end

    local extra = math.min(P.perKmMax, (s.traveled / 1000) * P.perKm)
    local base = job.pay * factor * (1 + bonus) + extra
    local paid = payOut(src, Player, base, job.key)

    local xp = math.floor(job.xp * (factor >= 0.9 and 1 or 0.7) + (speedOk and 5 or 0) + (careOk and 5 or 0))
    addXP(src, xp)
    maybeReward(src, Player)

    local msg = ('Delivered to %s. Paid $%d. Condition %d%%.'):format(s.dest.label, paid, math.floor(factor * 100 + 0.5))
    if #notes > 0 then msg = msg .. ' Bonus: ' .. table.concat(notes, ', ') .. '.' end
    if factor < 0.95 then msg = msg .. ' Damage reduced the pay.' end
    finish(s, 'complete', msg, { delay = 2500 })
end

local function settleAssist(s, Player)
    local job = s.job
    local elapsed = (GetGameTimer() - s.startedAt) / 1000
    local bonus = elapsed <= (s.limitMs / 1000) * P.speedFraction and P.speedBonus or 0
    local paid = payOut(s.src, Player, job.pay * (1 + bonus), job.key)
    addXP(s.src, job.xp)
    finish(s, 'complete', ('Roadside assist done. Paid $%d.'):format(paid), { delay = 1500 })
end

RegisterNetEvent('qb-tow:server:Done', function(mode, nonce)
    local src = source
    if type(mode) ~= 'string' or type(nonce) ~= 'string' then return end
    local Player, why = getWorker(src)
    if not Player then return notify(src, why, 'error') end
    local s = Sessions[src]
    local n = s and s.nonce
    if not n or n.id ~= nonce or n.mode ~= mode then return end
    s.nonce = nil

    local elapsed = GetGameTimer() - n.at
    if elapsed < n.dur * D.minElapsedFactor or elapsed > n.dur + D.nonceTtl * 1000 then
        return notify(src, Lang:t('error.failed'), 'error')
    end
    local ok, result = validate(src, s, mode)
    if not ok then return notify(src, result or Lang:t('error.failed'), 'error') end

    if mode == 'hoist' then
        local truck = Trucks[src]
        s.state = 'hoisted'
        s.hoistedAt = GetGameTimer()
        s.bodyAtPickup = bodyOf(s.target) or 1000
        s.minBody = s.bodyAtPickup
        s.lastTruckPos = GetEntityCoords(truck.entity)
        s.traveled = 0
        s.straight = d2(GetEntityCoords(s.target), s.dest.coords)
        TriggerClientEvent('qb-tow:client:Hoisted', src, {
            label = s.dest.label, x = s.dest.coords.x, y = s.dest.coords.y, z = s.dest.coords.z, radius = D.destRadius,
        })
    elseif mode == 'unhoist' then
        settleTow(s, Player)
    elseif mode == 'assist' then
        settleAssist(s, Player)
    end
end)

-- ---------------------------------------------------------------------------
--  Career status (HQ desk) and commands
-- ---------------------------------------------------------------------------
local function statusText(src, Player)
    local p = getProgress(src)
    local cid = Player.PlayerData.citizenid
    local parts = {}
    if p then
        parts[#parts + 1] = ('%s, level %d, %d XP%s, pay x%.2f'):format(p.title, p.level, p.xp, p.nextXp and (' of ' .. p.nextXp) or '', p.payMult or 1.0)
    else
        parts[#parts + 1] = 'Career tracking is offline, pay is flat'
    end
    if (Config.HourlyCap or 0) > 0 then
        local left = capLeft(cid)
        parts[#parts + 1] = ('hourly pay used $%d of $%d'):format(Config.HourlyCap - left, Config.HourlyCap)
    end
    local s = Sessions[src]
    if s then
        local left = math.max(0, math.floor((s.limitMs - (GetGameTimer() - s.startedAt)) / 1000))
        parts[#parts + 1] = ('call: %s (%d:%02d left)'):format(s.job.label, math.floor(left / 60), left % 60)
    end
    return table.concat(parts, ' | ')
end

RegisterNetEvent('qb-tow:server:Slip', function()
    local src = source
    if limited(src, 'slip', 2000) then return end
    local Player, why = getWorker(src)
    if not Player then return notify(src, why, 'error') end
    local pos = playerPos(src)
    local mc = Config.Locations.main.coords
    if not pos or d3(pos, vector3(mc.x, mc.y, mc.z)) > 20.0 then return end
    notify(src, statusText(src, Player), 'primary', 9000)
end)

QBCore.Commands.Add('towstatus', Lang:t('info.towstatus'), {}, false, function(source)
    local Player, why = getWorker(source)
    if not Player then return notify(source, why, 'error') end
    notify(source, statusText(source, Player), 'primary', 9000)
end)

QBCore.Commands.Add('npc', Lang:t('info.toggle_npc'), {}, false, function(source)
    toggleDispatch(source)
end)

QBCore.Commands.Add('tow', Lang:t('info.tow'), {}, false, function(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return end
    local job = Player.PlayerData.job
    if job and job.onduty and (job.name == 'tow' or job.name == 'mechanic') then
        TriggerClientEvent('qb-tow:client:TowVehicle', source)
    end
end)

-- ---------------------------------------------------------------------------
--  Clean-up
-- ---------------------------------------------------------------------------
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local cid = Player and Player.PlayerData and Player.PlayerData.citizenid
    local owed = cid and PendingRefund[cid]
    if owed then
        PendingRefund[cid] = nil
        Player.Functions.AddMoney('bank', owed, 'tow-bail-refund')
        notify(Player.PlayerData.source, Lang:t('success.refund_to_bank', { value = owed }), 'success')
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local s = Sessions[src]
    if s then finish(s, 'abort', nil) end
    local t = Trucks[src]
    if t then releaseTruck(src, t.bail) end
    Rate[src] = nil
    NextRequest[src] = nil
    capNotified[src] = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, s in pairs(Sessions) do
        if entOk(s.target) then DeleteEntity(s.target) end
    end
    for src, t in pairs(Trucks) do
        if entOk(t.entity) then DeleteEntity(t.entity) end
        local Player = QBCore.Functions.GetPlayer(src)
        if Player and t.bail then Player.Functions.AddMoney('bank', t.bail, 'tow-bail-refund') end
    end
end)
