-- ============================================================================
--  qb-taxijob  -  server
--  The server owns the cab, the NPC ride (pickup spot, dropoff, timers, distances) and the fare.
--  The client only asks (callback -> nonce + duration), plays the animation and reports "done" with that nonce.
--  Only coordinates that already exist in Config.NPCLocations are used.
--  The player-to-player meter (html/meter.*) is client display only, it never pays anything.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local S = Config.Server
local CAREER = Config.Career

local Rides = {}          -- [src] = ride (one active NPC ride per driver)
local Cabs = {}           -- [src] = { entity, plate, cid }
local Rate = {}           -- [src][kind] = GetGameTimer()
local NextRide = {}       -- [src] = GetGameTimer() before which no new ride may be requested
local Recent = {}         -- [cid] = { pickupIdx, ... }
local Payouts = {}        -- [cid] = { { t = os.time(), a = amount }, ... }
local Rewards = {}        -- [cid] = { os.time(), ... }
local capNotified = {}    -- [src] = true once the hourly cap message was shown
local nonceSeq = 0

local TaxiModels = {}
for _, v in pairs(Config.AllowedVehicles) do TaxiModels[joaat(v.model)] = true end
for _, m in ipairs(Config.ExtraTaxiModels or {}) do TaxiModels[joaat(m)] = true end

local CabModels = {}
for _, v in pairs(Config.AllowedVehicles) do CabModels[v.model] = true end

-- ---------------------------------------------------------------------------
--  Helpers
-- ---------------------------------------------------------------------------
local function dbg(...)
    if S.Debug then print('^3[qb-taxijob]^0', ...) end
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

--- Vehicle the player is driving, only if it is an allowed taxi model.
local function driverTaxi(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local veh = GetVehiclePedIsIn(ped, false)
    if not entOk(veh) then return nil end
    if GetPedInVehicleSeat(veh, -1) ~= ped then return nil end
    if not TaxiModels[GetEntityModel(veh)] then return nil end
    return veh
end

--- Taxi driver, on duty, alive and not cuffed. Returns Player or nil + reason.
local function getWorker(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, Lang:t('error.not_on_duty') end
    local job = Player.PlayerData.job
    if not job or job.name ~= Config.jobRequired or not job.onduty then return nil, Lang:t('error.not_on_duty') end
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return nil, Lang:t('error.not_on_duty') end
    return Player
end

local function vec(v)
    return vector3(v.x, v.y, v.z)
end

-- ---------------------------------------------------------------------------
--  Career bridge (all guarded: without vbrp-careers pay stays flat and XP is skipped)
-- ---------------------------------------------------------------------------
local function careersUp()
    return GetResourceState('vbrp-careers') == 'started'
end

local function registerCareer()
    if not careersUp() then return end
    local ok, err = pcall(function()
        exports['vbrp-careers']:RegisterCareer(CAREER.key, { label = CAREER.label, job = CAREER.job, levels = CAREER.levels })
    end)
    if not ok then print(('^1[qb-taxijob] RegisterCareer failed: %s^0'):format(tostring(err))) end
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
--  Money: hourly cap, payout, reward item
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

--- Pays `amount` (already multiplied) respecting the hourly cap. Returns the paid amount.
local function payOut(src, Player, amount)
    amount = math.floor(amount)
    if not finite(amount) or amount <= 0 then return 0 end
    local cid = Player.PlayerData.citizenid
    local left = capLeft(cid)
    if left <= 0 then
        if not capNotified[src] then
            capNotified[src] = true
            notify(src, Lang:t('error.hourly_cap'), 'error', 8000)
        end
        return 0
    end
    if amount > left then amount = math.floor(left) end
    if amount <= 0 then return 0 end

    if Config.Management then
        local ok, err = pcall(function()
            exports['qb-management']:ApplyLedgerTransaction('job', 'taxi', 'checking', amount, 'deposit', 'Customer payment', nil)
        end)
        if not ok then
            print(('^1[qb-taxijob] ledger deposit failed: %s^0'):format(tostring(err)))
            return 0
        end
    else
        if not Player.Functions.AddMoney(Config.PayAccount or 'cash', amount, 'Taxi payout') then return 0 end
    end
    recordPayout(cid, amount)
    return amount
end

local function maybeReward(src, Player)
    local item = Config.Rewards
    if type(item) ~= 'string' or item == '' or (Config.RewardChance or 0) <= 0 then return end
    if not QBCore.Shared.Items[item] then return end
    if math.random(1, 100) > Config.RewardChance then return end

    local cid = Player.PlayerData.citizenid
    local cutoff = os.time() - 3600
    local keep = {}
    for _, t in ipairs(Rewards[cid] or {}) do if t >= cutoff then keep[#keep + 1] = t end end
    Rewards[cid] = keep
    if #keep >= (Config.RewardPerHour or 0) then return end

    local ok, added = pcall(function()
        if not exports['qb-inventory']:CanAddItem(src, item, 1) then return false end
        return exports['qb-inventory']:AddItem(src, item, 1, false, false, 'qb-taxi:reward')
    end)
    if ok and added then
        keep[#keep + 1] = os.time()
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add')
    end
end

-- ---------------------------------------------------------------------------
--  Cabs (server spawned)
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

local function freeSpawn()
    local positions = {}
    for _, veh in ipairs(GetAllVehicles()) do positions[#positions + 1] = GetEntityCoords(veh) end
    for _, sp in ipairs(Config.CabSpawns) do
        local free = true
        for _, pos in ipairs(positions) do
            if d3(pos, sp) < 2.5 then free = false break end
        end
        if free then return sp end
    end
    return nil
end

local function cabPlate()
    for _ = 1, 20 do
        local plate = ('TAXI%04d'):format(math.random(0, 9999))
        local taken = false
        for _, c in pairs(Cabs) do if c.plate == plate then taken = true break end end
        if not taken then return plate end
    end
    return ('TAXI%04d'):format(math.random(0, 9999))
end

local function nearGarage(src)
    local pos = playerPos(src)
    return pos ~= nil and d3(pos, Config.parkLocation) <= S.GarageRadius
end

local function releaseCab(src)
    local c = Cabs[src]
    Cabs[src] = nil
    if c and entOk(c.entity) then DeleteEntity(c.entity) end
end

-- ---------------------------------------------------------------------------
--  Ride end
-- ---------------------------------------------------------------------------
--- outcome: 'complete' | 'fail' | 'abort' (abort = nobody's fault, no penalty)
local function finish(r, outcome, msg, opts)
    if Rides[r.src] ~= r then return end
    Rides[r.src] = nil
    opts = opts or {}
    if opts.xp and opts.xp ~= 0 then addXP(r.src, opts.xp) end
    NextRide[r.src] = math.max(NextRide[r.src] or 0, GetGameTimer() + (opts.cooldown or S.RideCooldown) * 1000)
    TriggerClientEvent('qb-taxi:client:CancelTaxiNpc', r.src, outcome)
    if msg then notify(r.src, msg, outcome == 'complete' and 'success' or (outcome == 'abort' and 'primary' or 'error'), 8000) end
end

-- ---------------------------------------------------------------------------
--  Ride creation
-- ---------------------------------------------------------------------------
local function pickPickup(cid)
    local spots = Config.NPCLocations.TakeLocations
    local isRecent = {}
    for _, i in ipairs(Recent[cid] or {}) do isRecent[i] = true end
    local pool = {}
    for i in ipairs(spots) do
        if not isRecent[i] then pool[#pool + 1] = i end
    end
    if #pool == 0 then
        for i in ipairs(spots) do pool[#pool + 1] = i end
    end
    local idx = pool[math.random(#pool)]
    local list = Recent[cid] or {}
    list[#list + 1] = idx
    while #list > S.RecentSpots do table.remove(list, 1) end
    Recent[cid] = list
    return idx
end

local function pickDropoff(pickup)
    local drops = Config.NPCLocations.DeliverLocations
    local far, best, bestDist = {}, nil, -1
    for i, d in ipairs(drops) do
        local dist = d2(pickup, d)
        if dist >= S.MinRideDistance then far[#far + 1] = i end
        if dist > bestDist then best, bestDist = i, dist end
    end
    if #far > 0 then return far[math.random(#far)] end
    return best
end

QBCore.Functions.CreateCallback('qb-taxi:cb:RequestRide', function(src, cb)
    if limited(src, 'request', 1500) then return cb(false, Lang:t('error.slow_down')) end
    local Player, why = getWorker(src)
    if not Player then return cb(false, why) end
    if Rides[src] then return cb(false, Lang:t('error.already_mission')) end

    local t = GetGameTimer()
    if (NextRide[src] or 0) > t then
        return cb(false, Lang:t('error.wait_cooldown', { value = math.ceil((NextRide[src] - t) / 1000) }))
    end
    local veh = driverTaxi(src)
    if not veh then return cb(false, Lang:t('error.not_in_taxi')) end
    local body = bodyOf(veh)
    if Config.Advanced.Bonus.Enabled and body and body < Config.Advanced.MinCabHealth then
        return cb(false, Lang:t('error.broken_taxi'))
    end

    local pIdx = pickPickup(Player.PlayerData.citizenid)
    local pick = vec(Config.NPCLocations.TakeLocations[pIdx])
    local dIdx = pickDropoff(pick)
    local drop = vec(Config.NPCLocations.DeliverLocations[dIdx])

    Rides[src] = {
        src = src, cid = Player.PlayerData.citizenid, state = 'assigned',
        pickIdx = pIdx, dropIdx = dIdx, pickup = pick, drop = drop,
        startedAt = t, straight = d2(pick, drop), traveled = 0, crashes = 0,
    }
    NextRide[src] = t + S.RideCooldown * 1000
    capNotified[src] = nil
    cb(true, pIdx)
end)

-- ---------------------------------------------------------------------------
--  Nonce tickets: pickup (boarding) and dropoff (alighting)
-- ---------------------------------------------------------------------------
local function newNonce()
    nonceSeq = nonceSeq + 1
    return ('%x%06x%06x'):format(nonceSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end

--- Same checks when the ticket is issued and again when the client reports "done".
--- Returns ok, durationOrMessage
local function validate(src, r, mode)
    local pos = playerPos(src)
    if not pos then return false, Lang:t('error.too_far_away') end
    local veh = driverTaxi(src)
    if not veh then return false, Lang:t('error.not_in_taxi') end
    local vpos = GetEntityCoords(veh)

    if mode == 'pickup' then
        if r.state ~= 'assigned' then return false, Lang:t('error.already_mission') end
        if d2(pos, r.pickup) > S.PickupRadius or math.abs(pos.z - r.pickup.z) > 8.0 then
            return false, Lang:t('error.too_far_away')
        end
        if d2(vpos, r.pickup) > S.PickupRadius + 6.0 then return false, Lang:t('error.too_far_away') end
        local body = bodyOf(veh)
        if Config.Advanced.Bonus.Enabled and body and body < Config.Advanced.MinCabHealth then
            return false, Lang:t('error.broken_taxi')
        end
        return true, S.BoardMs
    elseif mode == 'drop' then
        if r.state ~= 'picked_up' then return false, Lang:t('error.no_passenger') end
        if r.veh ~= veh then return false, Lang:t('error.wrong_cab') end
        if d2(pos, r.drop) > S.DropRadius or math.abs(pos.z - r.drop.z) > 8.0 then
            return false, Lang:t('error.too_far_away')
        end
        if d2(vpos, r.drop) > S.DropRadius + 6.0 then return false, Lang:t('error.too_far_away') end
        local elapsed = (GetGameTimer() - r.pickedAt) / 1000
        if elapsed < math.max(S.MinRideSeconds, r.straight / S.MaxPlausibleSpeed) then
            return false, Lang:t('error.too_fast')
        end
        if r.traveled < r.straight * S.MinTravelShare then return false, Lang:t('error.too_fast') end
        return true, S.AlightMs
    end
    return false, nil
end

QBCore.Functions.CreateCallback('qb-taxi:cb:Begin', function(src, cb, mode)
    if limited(src, 'begin', 700) then return cb(false, Lang:t('error.slow_down')) end
    local Player, why = getWorker(src)
    if not Player then return cb(false, why) end
    local r = Rides[src]
    if not r then return cb(false, Lang:t('error.no_ride')) end
    if mode ~= 'pickup' and mode ~= 'drop' then return cb(false) end

    local ok, result = validate(src, r, mode)
    if not ok then return cb(false, result) end
    local id = newNonce()
    r.nonce = { id = id, mode = mode, at = GetGameTimer(), dur = result }
    cb(true, result, id)
end)

local function nonceOk(src, r, mode, nonce)
    local n = r and r.nonce
    if not n or type(nonce) ~= 'string' or n.id ~= nonce or n.mode ~= mode then return false end
    r.nonce = nil
    local elapsed = GetGameTimer() - n.at
    if elapsed < n.dur * S.MinElapsedFactor or elapsed > n.dur + S.NonceTtl * 1000 then
        notify(src, Lang:t('error.failed'), 'error')
        return false
    end
    return true
end

RegisterNetEvent('qb-taxi:server:PickedUp', function(nonce)
    local src = source
    local Player, why = getWorker(src)
    if not Player then return notify(src, why, 'error') end
    local r = Rides[src]
    if not r or not nonceOk(src, r, 'pickup', nonce) then return end
    local ok, result = validate(src, r, 'pickup')
    if not ok then return notify(src, result or Lang:t('error.failed'), 'error') end

    local veh = driverTaxi(src)
    r.state = 'picked_up'
    r.veh = veh
    r.pickedAt = GetGameTimer()
    r.bodyAtPickup = bodyOf(veh)
    r.lastBody = r.bodyAtPickup
    r.lastPos = playerPos(src)
    r.traveled = 0
    TriggerClientEvent('qb-taxi:client:RideStarted', src, r.dropIdx)
end)

-- ---------------------------------------------------------------------------
--  Settlement
-- ---------------------------------------------------------------------------
local function computeFare(r)
    local miles = r.straight / S.MilesToMeters
    local fare = (Config.Meter.startingPrice or 0) + miles * (Config.Meter.defaultPrice or 0)
    fare = math.floor(fare)
    if fare < 0 then fare = 0 end
    if Config.MaxFare and fare > Config.MaxFare then fare = Config.MaxFare end
    return fare
end

local function settle(src, Player, r, hint)
    local crashes = r.crashes
    hint = tonumber(hint)
    if hint and finite(hint) then
        -- the client hint can only make the ride worse, never better
        hint = math.max(0, math.min(math.floor(hint), Config.Advanced.MaxCrashesAllowed))
        if hint > crashes then crashes = hint end
    end
    if crashes >= Config.Advanced.MaxCrashesAllowed then
        return finish(r, 'fail', Lang:t('error.ride_canceled'), { xp = CAREER.failXp })
    end

    local body = bodyOf(r.veh)
    local loss = (r.bodyAtPickup and body) and math.max(0, r.bodyAtPickup - body) or 0
    local fare = computeFare(r)
    local tip, noTip = 0, true
    if Config.Advanced.Bonus.Enabled and crashes == 0 and loss <= S.TipBodyLoss then
        tip = math.floor(fare * Config.Advanced.Bonus.Percentage / 100)
        noTip = false
    end
    local lucky = 0
    if math.random(1, 100) <= (S.LuckyChance or 0) then lucky = math.random(S.LuckyMin, S.LuckyMax) end

    local total = (fare + tip + lucky) * payMult(src)
    local paid = payOut(src, Player, total)

    if paid > 0 then
        addXP(src, CAREER.rideXp + (tip > 0 and CAREER.tipXp or 0))
        maybeReward(src, Player)
    end
    if Config.Advanced.Bonus.Enabled then
        if noTip then
            notify(src, Lang:t('info.tip_not_received'), 'primary', 5000)
        elseif tip > 0 then
            notify(src, Lang:t('info.tip_received', { value = tip }), 'primary', 5000)
        end
    end
    TriggerClientEvent('qb-taxi:client:RideDone', src, crashes == 0)
    finish(r, 'complete', Lang:t('info.ride_paid', { value = paid }))
end

RegisterNetEvent('qb-taxi:server:DroppedOff', function(nonce, crashHint)
    local src = source
    local Player, why = getWorker(src)
    if not Player then return notify(src, why, 'error') end
    local r = Rides[src]
    if not r or not nonceOk(src, r, 'drop', nonce) then return end
    local ok, result = validate(src, r, 'drop')
    if not ok then return notify(src, result or Lang:t('error.failed'), 'error') end
    -- one payout per ride: the ride is removed from the table inside finish()
    settle(src, Player, r, crashHint)
end)

RegisterNetEvent('qb-taxi:server:Cancel', function()
    local src = source
    if limited(src, 'cancel', 1500) then return end
    local r = Rides[src]
    if not r then return end
    finish(r, r.state == 'picked_up' and 'fail' or 'abort', Lang:t('success.mission_cancelled'),
        { xp = r.state == 'picked_up' and CAREER.failXp or 0 })
end)

-- ---------------------------------------------------------------------------
--  Supervisor
-- ---------------------------------------------------------------------------
local function tick(r)
    local src = r.src
    local Player = getWorker(src)
    if not Player then
        return finish(r, 'abort', Lang:t('error.off_duty_closed'))
    end
    if GetGameTimer() - r.startedAt > S.MaxRideMinutes * 60000 then
        return finish(r, r.state == 'picked_up' and 'fail' or 'abort', Lang:t('error.ride_timeout'),
            { xp = r.state == 'picked_up' and CAREER.failXp or 0 })
    end
    if r.state ~= 'picked_up' then return end

    if not entOk(r.veh) then
        return finish(r, 'fail', Lang:t('error.cab_gone'), { xp = CAREER.failXp })
    end
    local pos = playerPos(src)
    if pos and r.lastPos then
        local dd = d3(pos, r.lastPos)
        -- only plausible movement counts as driven distance (teleports add nothing)
        if dd <= S.MaxPlausibleSpeed * (S.Tick / 1000) * 1.5 then r.traveled = r.traveled + dd end
    end
    r.lastPos = pos

    local body = bodyOf(r.veh)
    if body then
        if Config.Advanced.Bonus.Enabled and body < Config.Advanced.MinCabHealth then
            return finish(r, 'fail', Lang:t('error.broken_taxi'), { xp = CAREER.failXp })
        end
        if r.lastBody and r.lastBody - body >= S.CrashDrop then
            r.crashes = r.crashes + 1
            TriggerClientEvent('qb-taxi:client:Crash', src, r.crashes, (r.lastBody - body) >= 10)
            if r.crashes >= Config.Advanced.MaxCrashesAllowed then
                return finish(r, 'fail', Lang:t('error.ride_canceled'), { xp = CAREER.failXp })
            end
        end
        r.lastBody = body
    end
end

CreateThread(function()
    while true do
        Wait(S.Tick)
        for _, r in pairs(Rides) do
            local ok, err = pcall(tick, r)
            if not ok then
                print(('^1[qb-taxijob] supervisor error: %s^0'):format(tostring(err)))
                finish(r, 'abort', Lang:t('error.failed'))
            end
        end
        for src, c in pairs(Cabs) do
            if not entOk(c.entity) then Cabs[src] = nil end
        end
    end
end)

-- ---------------------------------------------------------------------------
--  Cab garage (server spawned)
-- ---------------------------------------------------------------------------
RegisterNetEvent('qb-taxi:server:TakeVehicle', function(model)
    local src = source
    if limited(src, 'take', 3000) then return end
    local Player, why = getWorker(src)
    if not Player then return notify(src, why, 'error') end
    if type(model) ~= 'string' or not CabModels[model] then return end
    if not nearGarage(src) then return notify(src, Lang:t('error.too_far_away'), 'error') end

    local sp = freeSpawn()
    if not sp then return notify(src, Lang:t('info.no_spawn_point'), 'error') end

    local old = Cabs[src]
    if old then
        local ride = Rides[src]
        if ride then finish(ride, ride.state == 'picked_up' and 'fail' or 'abort', nil) end
        releaseCab(src)
    end

    local plate = cabPlate()
    local entity = spawnVehicle(model, sp.x, sp.y, sp.z, sp.w, plate)
    if not entity then return notify(src, Lang:t('error.spawn_failed'), 'error') end
    Cabs[src] = { entity = entity, plate = plate, cid = Player.PlayerData.citizenid }
    TriggerClientEvent('qb-taxi:client:VehicleReady', src, NetworkGetNetworkIdFromEntity(entity), plate)
end)

RegisterNetEvent('qb-taxi:server:ReturnVehicle', function()
    local src = source
    if limited(src, 'return', 2000) then return end
    local Player, why = getWorker(src)
    if not Player then return notify(src, why, 'error') end
    local c = Cabs[src]
    if not c or not entOk(c.entity) then return notify(src, Lang:t('error.no_cab'), 'error') end
    if not nearGarage(src) or d3(GetEntityCoords(c.entity), Config.parkLocation) > S.GarageRadius then
        return notify(src, Lang:t('error.too_far_away'), 'error')
    end
    local ride = Rides[src]
    if ride then finish(ride, ride.state == 'picked_up' and 'fail' or 'abort', nil) end
    releaseCab(src)
    notify(src, Lang:t('info.taxi_returned'), 'success')
end)

-- ---------------------------------------------------------------------------
--  Clean-up
-- ---------------------------------------------------------------------------
AddEventHandler('QBCore:Server:OnJobUpdate', function(src, job)
    if not job or job.name == Config.jobRequired then return end
    local r = Rides[src]
    if r then finish(r, 'abort', nil) end
    releaseCab(src)
end)

AddEventHandler('playerDropped', function()
    local src = source
    local r = Rides[src]
    if r then Rides[src] = nil end
    releaseCab(src)
    Rate[src] = nil
    NextRide[src] = nil
    capNotified[src] = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, c in pairs(Cabs) do
        if entOk(c.entity) then DeleteEntity(c.entity) end
    end
end)
