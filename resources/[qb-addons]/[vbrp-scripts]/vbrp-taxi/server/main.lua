local QBCore = exports['qb-core']:GetCoreObject()

local M, P, C, N, X = Config.Meter, Config.Pay, Config.Calls, Config.Npc, Config.Xp

local Cabs = {}        -- [driverSrc] = { entity, plate, cid }
local Trips = {}       -- [driverSrc] = trip
local Calls = {}       -- [id] = call
local Pending = {}     -- [passengerSrc] = pay prompt
local NpcJobs = {}     -- [driverSrc] = npc job (before the meter starts)
local NpcHist = {}     -- [cid] = { {t, amt}, ... }
local NpcCool = {}     -- [cid] = os.time() when the next NPC ride is allowed
local PairLast = {}    -- ['driver:passenger'] = os.time()
local RateLimit = {}
local StatsCache = {}
local NextCall, NextTrip = 1, 1

-- ---------------------------------------------------------------------------
--  DB
-- ---------------------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_taxi_stats (
        citizenid VARCHAR(60) NOT NULL PRIMARY KEY,
        name VARCHAR(80) NOT NULL DEFAULT '',
        trips INT NOT NULL DEFAULT 0,
        earned INT NOT NULL DEFAULT 0,
        xp INT NOT NULL DEFAULT 0,
        rating_sum INT NOT NULL DEFAULT 0,
        rating_count INT NOT NULL DEFAULT 0
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_taxi_rides (
        id INT AUTO_INCREMENT PRIMARY KEY,
        driver_cid VARCHAR(60) NOT NULL,
        passenger_cid VARCHAR(60) NULL,
        mode VARCHAR(10) NOT NULL,
        fare INT NOT NULL DEFAULT 0,
        tip INT NOT NULL DEFAULT 0,
        distance_m INT NOT NULL DEFAULT 0,
        seconds INT NOT NULL DEFAULT 0,
        rating TINYINT NULL,
        created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_driver (driver_cid)
    )]])
end)

local function getStats(cid)
    local s = StatsCache[cid]
    if s then return s end
    local row = MySQL.single.await('SELECT trips, earned, xp, rating_sum, rating_count FROM vbrp_taxi_stats WHERE citizenid = ?', { cid })
    s = row or { trips = 0, earned = 0, xp = 0, rating_sum = 0, rating_count = 0 }
    StatsCache[cid] = s
    return s
end

local function avgRating(s)
    if not s or (s.rating_count or 0) <= 0 then return nil end
    return s.rating_sum / s.rating_count
end

local function levelTitle(xp)
    local t = X.Levels[1].title
    for _, l in ipairs(X.Levels) do if xp >= l.xp then t = l.title end end
    return t
end

local function addStats(cid, name, earned, xp, rating)
    local s = getStats(cid)
    s.trips = s.trips + 1
    s.earned = s.earned + earned
    s.xp = s.xp + xp
    if rating then s.rating_sum = s.rating_sum + rating; s.rating_count = s.rating_count + 1 end
    MySQL.query([[INSERT INTO vbrp_taxi_stats (citizenid, name, trips, earned, xp, rating_sum, rating_count)
        VALUES (?, ?, 1, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE name = VALUES(name), trips = trips + 1, earned = earned + VALUES(earned),
        xp = xp + VALUES(xp), rating_sum = rating_sum + VALUES(rating_sum), rating_count = rating_count + VALUES(rating_count)]],
        { cid, name or '', earned, xp, rating or 0, rating and 1 or 0 })
end

-- ---------------------------------------------------------------------------
--  Helpers
-- ---------------------------------------------------------------------------
local function notify(src, msg, nType)
    TriggerClientEvent('ox_lib:notify', src, { title = 'Taxi', description = msg, type = nType or 'inform' })
end

local function limited(src, key, ms)
    local k = key .. ':' .. src
    local now = GetGameTimer()
    if RateLimit[k] and now - RateLimit[k] < ms then return true end
    RateLimit[k] = now
    return false
end

local function pos(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function entOk(e) return e and e ~= 0 and DoesEntityExist(e) end

local function grade(Player)
    local g = Player.PlayerData.job and Player.PlayerData.job.grade
    return tonumber(g and g.level) or 0
end

local function isBoss(Player)
    local g = Player.PlayerData.job and Player.PlayerData.job.grade
    return g and g.isboss == true
end

--- Working taxi driver (job, duty, alive, not cuffed)
local function getDriver(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, 'Player not found' end
    local job = Player.PlayerData.job
    if not job or job.name ~= Config.Job or not job.onduty then return nil, 'You are not on duty as a taxi driver' end
    if grade(Player) < Config.DriverGrade then return nil, 'Your grade cannot drive taxis' end
    local md = Player.PlayerData.metadata or {}
    if md.isdead or md.inlaststand or md.ishandcuffed then return nil, 'You cannot do that right now' end
    return Player
end

local function isDispatcher(Player)
    return Player.PlayerData.job.name == Config.Job and Player.PlayerData.job.onduty
        and (grade(Player) >= Config.DispatcherGrade or isBoss(Player))
end

local function playerName(Player)
    local ci = Player.PlayerData.charinfo or {}
    return ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):gsub('^%s+', '')
end

local function pedToSrcMap()
    local m = {}
    for _, p in ipairs(GetPlayers()) do
        local s = tonumber(p)
        m[GetPlayerPed(s)] = s
    end
    return m
end

--- Vehicle the player drives (entity) or nil
local function drivingVehicle(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local veh = GetVehiclePedIsIn(ped, false)
    if not entOk(veh) then return nil end
    if GetPedInVehicleSeat(veh, -1) ~= ped then return nil end
    return veh
end

--- list of player sources sitting in the vehicle except the driver
local function passengersOf(veh, driverSrc)
    local out = {}
    local map = pedToSrcMap()
    for seat = 0, 6 do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped and ped ~= 0 and map[ped] and map[ped] ~= driverSrc then out[#out + 1] = map[ped] end
    end
    return out
end

local function inList(list, v)
    for _, x in ipairs(list) do if x == v then return true end end
    return false
end

local function isNight()
    local h = tonumber(os.date('%H')) or 12
    if M.NightFrom > M.NightTo then return h >= M.NightFrom or h < M.NightTo end
    return h >= M.NightFrom and h < M.NightTo
end

local function allowedModel(model, g)
    for _, v in ipairs(Config.Vehicles) do
        if v.model == model and g >= v.grade then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
--  Fare maths
-- ---------------------------------------------------------------------------
local function calcFare(t)
    local base = M.BaseFare
    local distAmt = (t.dist / 1000.0) * M.RatePerKm
    local timeAmt = (t.moveSec / 60.0) * M.RatePerMin
    local waitAmt = (t.waitSec / 60.0) * M.RateWait
    local sub = base + distAmt + timeAmt + waitAmt
    local night = isNight()
    local nightAmt = night and (sub * M.NightPercent / 100.0) or 0.0
    local total = math.floor(math.min(sub + nightAmt, M.MaxFare) + 0.5)
    if total < M.MinFare then total = M.MinFare end
    return { base = base, dist = distAmt, time = timeAmt, wait = waitAmt, night = night, nightAmt = nightAmt, total = total }
end

local function meterState(t, f)
    local drv = QBCore.Functions.GetPlayer(t.driver)
    local avg, cnt = nil, 0
    if drv then
        local s = StatsCache[drv.PlayerData.citizenid]
        if s then avg = avgRating(s); cnt = s.rating_count end
    end
    return {
        active = true, mode = t.mode, driverName = t.driverName,
        base = f.base, distKm = t.dist / 1000.0, distAmt = f.dist,
        moveSec = t.moveSec, timeAmt = f.time, waitSec = t.waitSec, waitAmt = f.wait,
        night = f.night, nightPct = M.NightPercent, nightAmt = f.nightAmt,
        total = f.total, elapsed = os.time() - t.start,
        rateKm = M.RatePerKm, rateMin = M.RatePerMin, rateWait = M.RateWait,
        rating = avg, ratings = cnt, destLabel = t.destLabel,
    }
end

local function pushMeter(t)
    local f = calcFare(t)
    t.fare = f.total
    local st = meterState(t, f)
    TriggerClientEvent('vbrp-taxi:client:meter', t.driver, st)
    if t.passenger and GetPlayerName(t.passenger) then TriggerClientEvent('vbrp-taxi:client:meter', t.passenger, st) end
end

local function hideMeter(t)
    TriggerClientEvent('vbrp-taxi:client:meter', t.driver, { active = false })
    if t.passenger and GetPlayerName(t.passenger) then TriggerClientEvent('vbrp-taxi:client:meter', t.passenger, { active = false }) end
end

-- ---------------------------------------------------------------------------
--  Payment (player fares)
-- ---------------------------------------------------------------------------
local function bonusPercent(s)
    if not s or (s.rating_count or 0) < P.MinRatingsForBonus then return 0 end
    local avg = avgRating(s) or 0
    for _, b in ipairs(P.Bonus) do
        if avg >= b.minAvg then return b.percent end
    end
    return 0
end

local function charge(Player, amt)
    if amt <= 0 then return 'cash' end
    if Player.PlayerData.money.cash >= amt then
        Player.Functions.RemoveMoney('cash', amt, 'taxi-fare')
        return 'cash'
    end
    if Player.PlayerData.money.bank >= amt then
        Player.Functions.RemoveMoney('bank', amt, 'taxi-fare')
        return 'bank'
    end
    return nil
end

local function settle(passSrc, tipPct, rating)
    local pay = Pending[passSrc]
    if not pay then return end
    Pending[passSrc] = nil

    local PP = QBCore.Functions.GetPlayer(passSrc)
    local DP = QBCore.Functions.GetPlayerByCitizenId(pay.driverCid)
    if not DP then
        if PP then notify(passSrc, 'The driver left, you were not charged', 'inform') end
        return
    end
    local driverSrc = DP.PlayerData.source
    if not PP then
        notify(driverSrc, 'The passenger left without paying', 'error')
        return
    end

    tipPct = tonumber(tipPct) or 0
    if not inList(P.TipOptions, tipPct) then tipPct = 0 end
    local tip = math.min(math.floor(pay.fare * tipPct / 100), P.MaxTip)

    local method = charge(PP, pay.fare + tip)
    if not method and tip > 0 then
        tip = 0
        method = charge(PP, pay.fare)
    end
    if not method then
        notify(passSrc, ('You cannot afford the fare of $%d'):format(pay.fare), 'error')
        notify(driverSrc, 'The passenger could not pay the fare', 'error')
        return
    end

    local total = pay.fare + tip
    DP.Functions.AddMoney('cash', total, 'taxi-fare')

    local real = pay.dist >= P.MinRatedDistance and pay.seconds >= P.MinRatedSeconds
    local pairKey = pay.driverCid .. ':' .. PP.PlayerData.citizenid
    local now = os.time()
    local pairOk = real and (not PairLast[pairKey] or now - PairLast[pairKey] >= P.PairCooldown)

    local dstats = getStats(pay.driverCid)
    local bonus, xp, rated = 0, 0, nil
    if pairOk then
        PairLast[pairKey] = now
        local pct = bonusPercent(dstats)
        bonus = math.min(math.floor(pay.fare * pct / 100), P.MaxBonus)
        if bonus > 0 then DP.Functions.AddMoney('cash', bonus, 'taxi-rating-bonus') end
        xp = math.min(X.PerRide + math.floor(pay.dist / 1000.0) * X.PerKm, X.MaxPerRide)
        rating = tonumber(rating)
        if rating then
            rating = math.floor(rating)
            if rating >= 1 and rating <= 5 then rated = rating end
        end
    end

    addStats(pay.driverCid, playerName(DP), total + bonus, xp, rated)
    MySQL.insert('INSERT INTO vbrp_taxi_rides (driver_cid, passenger_cid, mode, fare, tip, distance_m, seconds, rating) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { pay.driverCid, PP.PlayerData.citizenid, 'player', pay.fare, tip, math.floor(pay.dist), pay.seconds, rated })

    notify(passSrc, ('Paid $%d%s'):format(total, tip > 0 and (' (tip $' .. tip .. ')') or ''), 'success')
    local msg = ('Fare received $%d'):format(total)
    if bonus > 0 then msg = msg .. (' + $%d rating bonus'):format(bonus) end
    if rated then msg = msg .. (' | rated %d/5'):format(rated) end
    if xp > 0 then msg = msg .. (' | +%d XP'):format(xp) end
    notify(driverSrc, msg, 'success')
end

-- ---------------------------------------------------------------------------
--  Trips
-- ---------------------------------------------------------------------------
local function closeCallFor(passSrc, status)
    for id, c in pairs(Calls) do
        if c.src == passSrc then Calls[id] = nil end
    end
end

local function startTrip(driverSrc, veh, mode, passSrc, extra)
    local DP = QBCore.Functions.GetPlayer(driverSrc)
    local t = {
        id = NextTrip, driver = driverSrc, driverCid = DP.PlayerData.citizenid, driverName = playerName(DP),
        veh = veh, mode = mode, passenger = passSrc, start = os.time(),
        last = GetEntityCoords(veh), lastT = GetGameTimer(),
        dist = 0.0, moveSec = 0.0, waitSec = 0.0, driverAbsent = 0, paxAbsent = 0, fare = M.MinFare,
    }
    NextTrip = NextTrip + 1
    if extra then for k, v in pairs(extra) do t[k] = v end end
    getStats(t.driverCid)
    Trips[driverSrc] = t
    if passSrc then closeCallFor(passSrc) end
    pushMeter(t)
    return t
end

local function npcPayout(t)
    local DP = QBCore.Functions.GetPlayerByCitizenId(t.driverCid)
    if not DP then return end
    local src = DP.PlayerData.source
    local straight = #(vec3(t.pickup.x, t.pickup.y, t.pickup.z) - vec3(t.dest.x, t.dest.y, t.dest.z))
    local seconds = os.time() - t.start
    local minSec = math.max(N.MinSeconds, math.floor(straight / N.MaxPlausibleSpeed))
    if t.dist < straight * N.MinTravelShare or seconds < minSec then
        notify(src, 'The fare was not valid (route too short / too fast), no payment', 'error')
        return
    end

    local f = calcFare(t)
    local pay = math.floor(f.total * N.PayMult)
    pay = math.max(N.MinPay, math.min(N.MaxPay, pay))
    local tip = 0
    if math.random(100) <= N.TipChance then tip = math.random(N.TipMin, N.TipMax) end

    local now = os.time()
    local hist = NpcHist[t.driverCid] or {}
    local fresh, sum = {}, 0
    for _, h in ipairs(hist) do
        if now - h.t < 3600 then fresh[#fresh + 1] = h; sum = sum + h.amt end
    end
    NpcHist[t.driverCid] = fresh
    if N.HourlyCap > 0 then
        local room = N.HourlyCap - sum
        if room <= 0 then
            notify(src, 'Hourly NPC fare limit reached, no payment', 'error')
            return
        end
        if pay + tip > room then pay = math.min(pay, room); tip = math.min(tip, room - pay) end
    end

    fresh[#fresh + 1] = { t = now, amt = pay + tip }
    DP.Functions.AddMoney('cash', pay + tip, 'taxi-npc-fare')
    local xp = math.min(X.PerRide + math.floor(t.dist / 1000.0) * X.PerKm, X.MaxPerRide)
    addStats(t.driverCid, playerName(DP), pay + tip, xp, nil)
    MySQL.insert('INSERT INTO vbrp_taxi_rides (driver_cid, passenger_cid, mode, fare, tip, distance_m, seconds, rating) VALUES (?, NULL, ?, ?, ?, ?, ?, NULL)',
        { t.driverCid, 'npc', pay, tip, math.floor(t.dist), seconds })
    notify(src, ('NPC fare paid $%d%s | +%d XP'):format(pay, tip > 0 and (' + tip $' .. tip) or '', xp), 'success')
end

local function finishTrip(t, reason)
    if Trips[t.driver] ~= t then return end
    Trips[t.driver] = nil
    hideMeter(t)
    local f = calcFare(t)
    t.fare = f.total
    local seconds = os.time() - t.start

    if t.mode == 'npc' then
        TriggerClientEvent('vbrp-taxi:client:npcEnd', t.driver, reason == 'arrived')
        NpcCool[t.driverCid] = os.time() + N.Cooldown
        if reason == 'arrived' then
            npcPayout(t)
        else
            notify(t.driver, 'NPC ride cancelled, no payment', 'error')
        end
        return
    end

    -- player ride
    if not t.passenger or not GetPlayerName(t.passenger) then
        notify(t.driver, 'Passenger is gone, no payment', 'error')
        return
    end
    if Pending[t.passenger] then settle(t.passenger, 0, nil) end
    Pending[t.passenger] = {
        driver = t.driver, driverCid = t.driverCid, fare = f.total, dist = t.dist, seconds = seconds,
        expires = os.time() + P.PromptSeconds,
    }
    local dstats = getStats(t.driverCid)
    local avg = avgRating(dstats)
    TriggerClientEvent('vbrp-taxi:client:pay', t.passenger, {
        fare = f.total, distKm = t.dist / 1000.0, seconds = seconds, driverName = t.driverName,
        tips = P.TipOptions, avg = avg, canRate = t.dist >= P.MinRatedDistance and seconds >= P.MinRatedSeconds,
    })
    notify(t.driver, ('Trip ended, fare $%d. Waiting for the passenger to pay'):format(f.total), 'inform')
end

-- Supervisor
CreateThread(function()
    while true do
        Wait(M.TickMs)
        local now = GetGameTimer()
        for dsrc, t in pairs(Trips) do
            local dropped = not GetPlayerName(dsrc)
            if dropped or not entOk(t.veh) then
                Trips[dsrc] = nil
                if t.passenger and GetPlayerName(t.passenger) then
                    TriggerClientEvent('vbrp-taxi:client:meter', t.passenger, { active = false })
                end
                if not dropped then
                    TriggerClientEvent('vbrp-taxi:client:meter', dsrc, { active = false })
                    if t.mode == 'npc' then TriggerClientEvent('vbrp-taxi:client:npcEnd', dsrc, false) end
                    notify(dsrc, 'Your cab is gone, the fare was cancelled', 'error')
                end
            else
                local dt = (now - t.lastT) / 1000.0
                if dt <= 0 then dt = 0.001 end
                t.lastT = now
                local cur = GetEntityCoords(t.veh)
                local d = #(cur - t.last)
                local vel = GetEntityVelocity(t.veh)
                local speed = #vel
                if d <= M.MaxSpeed * dt + 2.0 then
                    if speed > M.MovingSpeed then
                        t.dist = t.dist + d
                        t.moveSec = t.moveSec + dt
                    else
                        t.waitSec = t.waitSec + dt
                    end
                end
                t.last = cur

                -- driver still driving?
                local ped = GetPlayerPed(dsrc)
                if GetVehiclePedIsIn(ped, false) ~= t.veh or GetPedInVehicleSeat(t.veh, -1) ~= ped then
                    t.driverAbsent = t.driverAbsent + dt
                else
                    t.driverAbsent = 0
                end

                local ended = nil
                if t.driverAbsent > M.LeaveGrace then
                    ended = (t.mode == 'npc') and 'driver_left' or 'stopped'
                elseif os.time() - t.start > ((t.mode == 'npc') and N.MaxRideMinutes or M.MaxTripMinutes) * 60 then
                    ended = (t.mode == 'npc') and 'timeout' or 'stopped'
                elseif t.mode == 'player' then
                    local pp = t.passenger and GetPlayerPed(t.passenger) or 0
                    if pp == 0 or GetVehiclePedIsIn(pp, false) ~= t.veh then
                        t.paxAbsent = t.paxAbsent + dt
                        if t.paxAbsent > M.LeaveGrace then ended = 'passenger_left' end
                    else
                        t.paxAbsent = 0
                    end
                elseif t.mode == 'npc' and t.dest then
                    if #(cur - vec3(t.dest.x, t.dest.y, t.dest.z)) <= N.DropRadius and speed <= 3.0 then
                        ended = 'arrived'
                    end
                end

                if ended then
                    finishTrip(t, ended)
                else
                    pushMeter(t)
                end
            end
        end

        -- pending payments
        local nowS = os.time()
        for psrc, pay in pairs(Pending) do
            if nowS >= pay.expires or not GetPlayerName(psrc) then settle(psrc, 0, nil) end
        end
        -- NPC jobs waiting for pickup
        for dsrc, job in pairs(NpcJobs) do
            if not GetPlayerName(dsrc) then
                NpcJobs[dsrc] = nil
            elseif nowS - job.assigned > N.AssignTimeoutMinutes * 60 then
                NpcJobs[dsrc] = nil
                TriggerClientEvent('vbrp-taxi:client:npcEnd', dsrc, false)
                notify(dsrc, 'The customer got tired of waiting', 'error')
            end
        end
        -- call expiry
        for id, c in pairs(Calls) do
            if nowS - c.t > C.Expire or not GetPlayerName(c.src) then
                Calls[id] = nil
                if GetPlayerName(c.src) then notify(c.src, 'Your taxi request expired', 'inform') end
            end
        end
    end
end)

-- ---------------------------------------------------------------------------
--  Meter control
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-taxi:server:toggleMeter', function()
    local src = source
    if limited(src, 'meter', 1500) then return end
    local Player, why = getDriver(src)
    if not Player then return notify(src, why, 'error') end

    local t = Trips[src]
    if t then
        if t.mode == 'npc' then return notify(src, 'Use /taxinpc to cancel the NPC ride', 'error') end
        return finishTrip(t, 'stopped')
    end

    local veh = drivingVehicle(src)
    local cab = Cabs[src]
    if not veh or not cab or cab.entity ~= veh then return notify(src, 'Drive your own company cab to use the meter', 'error') end
    if NpcJobs[src] then return notify(src, 'Finish or cancel your NPC fare first', 'error') end
    local pax = passengersOf(veh, src)
    if #pax == 0 then return notify(src, 'No passenger in the cab', 'error') end
    local passSrc
    for _, p in ipairs(pax) do
        if not Pending[p] then
            local alreadyIn = false
            for _, other in pairs(Trips) do if other.passenger == p then alreadyIn = true end end
            if not alreadyIn then passSrc = p break end
        end
    end
    if not passSrc then return notify(src, 'The passenger is still settling another fare', 'error') end
    startTrip(src, veh, 'player', passSrc)
    notify(src, 'Meter started', 'success')
    notify(passSrc, 'The taxi meter is running', 'inform')
end)

RegisterNetEvent('vbrp-taxi:server:payResponse', function(tipPct, rating)
    local src = source
    if not Pending[src] then return end
    settle(src, tipPct, rating)
end)

-- ---------------------------------------------------------------------------
--  Depot / vehicles
-- ---------------------------------------------------------------------------
local function nearDepot(src, extra)
    local p = pos(src)
    return p and #(p - Config.Depot.coords) <= (Config.Depot.returnRadius + (extra or 0))
end

local function freeSpawn()
    local taken = {}
    for _, v in ipairs(GetAllVehicles()) do taken[#taken + 1] = GetEntityCoords(v) end
    for _, sp in ipairs(Config.Depot.spawns) do
        local free = true
        local v3 = vec3(sp.x, sp.y, sp.z)
        for _, tp in ipairs(taken) do if #(tp - v3) < 2.5 then free = false break end end
        if free then return sp end
    end
end

local function newPlate()
    for _ = 1, 30 do
        local plate = ('%s%04d'):format(Config.PlatePrefix, math.random(0, 9999))
        local used = false
        for _, c in pairs(Cabs) do if c.plate == plate then used = true break end end
        if not used then return plate end
    end
    return ('%s%04d'):format(Config.PlatePrefix, math.random(0, 9999))
end

local function releaseCab(src)
    local c = Cabs[src]
    Cabs[src] = nil
    if Trips[src] then finishTrip(Trips[src], 'stopped') end
    if NpcJobs[src] then NpcJobs[src] = nil; TriggerClientEvent('vbrp-taxi:client:npcEnd', src, false) end
    if c and entOk(c.entity) then DeleteEntity(c.entity) end
end

RegisterNetEvent('vbrp-taxi:server:takeCab', function(model)
    local src = source
    if limited(src, 'take', 3000) then return end
    local Player, why = getDriver(src)
    if not Player then return notify(src, why, 'error') end
    if type(model) ~= 'string' or not allowedModel(model, grade(Player)) then return notify(src, 'Your grade cannot take that cab', 'error') end
    if not nearDepot(src) then return notify(src, 'You are too far from the depot', 'error') end
    local sp = freeSpawn()
    if not sp then return notify(src, 'All bays are occupied', 'error') end
    if Cabs[src] then releaseCab(src) end

    local plate = newPlate()
    local entity = CreateVehicleServerSetter(joaat(model), 'automobile', sp.x, sp.y, sp.z, sp.w)
    local tries = 0
    while entity and entity ~= 0 and not DoesEntityExist(entity) and tries < 100 do Wait(10); tries = tries + 1 end
    if not entity or entity == 0 or not DoesEntityExist(entity) then return notify(src, 'Could not spawn the cab', 'error') end
    SetVehicleNumberPlateText(entity, plate)
    Cabs[src] = { entity = entity, plate = plate, cid = Player.PlayerData.citizenid }
    TriggerClientEvent('vbrp-taxi:client:cabReady', src, NetworkGetNetworkIdFromEntity(entity), plate)
end)

RegisterNetEvent('vbrp-taxi:server:returnCab', function()
    local src = source
    if limited(src, 'return', 2000) then return end
    local Player, why = getDriver(src)
    if not Player then return notify(src, why, 'error') end
    local c = Cabs[src]
    if not c or not entOk(c.entity) then return notify(src, 'You have no company cab', 'error') end
    if not nearDepot(src) or #(GetEntityCoords(c.entity) - Config.Depot.coords) > Config.Depot.returnRadius then
        return notify(src, 'Bring the cab back to the depot', 'error')
    end
    releaseCab(src)
    notify(src, 'Cab returned', 'success')
end)

-- ---------------------------------------------------------------------------
--  Calls
-- ---------------------------------------------------------------------------
local function onDutyDrivers()
    local out = {}
    for _, p in ipairs(QBCore.Functions.GetQBPlayers()) do
        local j = p.PlayerData.job
        if j and j.name == Config.Job and j.onduty then out[#out + 1] = p end
    end
    return out
end

RegisterCommand('taxi', function(src)
    if src == 0 then return end
    if limited(src, 'call', 1000) then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    local md = Player.PlayerData.metadata or {}
    if md.isdead or md.inlaststand then return end
    for _, c in pairs(Calls) do
        if c.src == src then return notify(src, 'You already have a taxi request open (/taxicancel)', 'error') end
    end
    local now = os.time()
    if RateLimit['callcd:' .. src] and now - RateLimit['callcd:' .. src] < C.Cooldown then
        return notify(src, 'Please wait before requesting another taxi', 'error')
    end
    local drivers = onDutyDrivers()
    if #drivers == 0 then return notify(src, 'No taxi drivers are on duty', 'error') end
    local p = pos(src)
    if not p then return end
    RateLimit['callcd:' .. src] = now
    local id = NextCall
    NextCall = NextCall + 1
    Calls[id] = { id = id, src = src, cid = Player.PlayerData.citizenid, name = playerName(Player), coords = p, t = now, state = 'open' }
    notify(src, ('Taxi requested (%d cabs on duty). You will be notified'):format(#drivers), 'success')
    for _, d in ipairs(drivers) do
        TriggerClientEvent('vbrp-taxi:client:newCall', d.PlayerData.source, { id = id, name = Calls[id].name })
    end
end, false)

RegisterCommand('taxicancel', function(src)
    if src == 0 then return end
    for id, c in pairs(Calls) do
        if c.src == src then
            if c.driver and GetPlayerName(c.driver) then notify(c.driver, 'The customer cancelled the call', 'inform') end
            Calls[id] = nil
            return notify(src, 'Taxi request cancelled', 'success')
        end
    end
    notify(src, 'You have no taxi request', 'error')
end, false)

local function assignCall(id, driverSrc, byDispatcher)
    local c = Calls[id]
    if not c then return false, 'Call not found' end
    if c.state ~= 'open' then return false, 'Call already taken' end
    local DP = getDriver(driverSrc)
    if not DP then return false, 'Driver unavailable' end
    c.state = 'assigned'
    c.driver = driverSrc
    local dp = pos(driverSrc)
    local eta = dp and math.max(1, math.ceil(#(dp - c.coords) / C.EtaSpeed / 60.0)) or 5
    local cab = Cabs[driverSrc]
    notify(c.src, ('%s is on the way (%s, ~%d min)'):format(playerName(DP), cab and cab.plate or 'taxi', eta), 'success')
    TriggerClientEvent('vbrp-taxi:client:callAssigned', driverSrc, { id = id, name = c.name, coords = c.coords, eta = eta, dispatched = byDispatcher == true })
    return true
end

RegisterNetEvent('vbrp-taxi:server:callAccept', function(id)
    local src = source
    if limited(src, 'accept', 1000) then return end
    id = tonumber(id)
    local ok, why = assignCall(id, src, false)
    if not ok then notify(src, why, 'error') end
end)

RegisterNetEvent('vbrp-taxi:server:dispatchAssign', function(id, driverSrc)
    local src = source
    if limited(src, 'dassign', 1000) then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not isDispatcher(Player) then return end
    local ok, why = assignCall(tonumber(id), tonumber(driverSrc), true)
    notify(src, ok and 'Call assigned' or why, ok and 'success' or 'error')
end)

RegisterNetEvent('vbrp-taxi:server:dispatchCancel', function(id)
    local src = source
    if limited(src, 'dcancel', 1000) then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not isDispatcher(Player) then return end
    local c = Calls[tonumber(id)]
    if not c then return end
    Calls[c.id] = nil
    if GetPlayerName(c.src) then notify(c.src, 'Your taxi request was cancelled by dispatch', 'inform') end
    if c.driver and GetPlayerName(c.driver) then notify(c.driver, 'Call cancelled by dispatch', 'inform') end
    notify(src, 'Call cancelled', 'success')
end)

lib.callback.register('vbrp-taxi:overview', function(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    local j = Player.PlayerData.job
    if j.name ~= Config.Job or not j.onduty then return nil end
    local dispatcher = isDispatcher(Player)
    local myPos = pos(src)

    local calls = {}
    for id, c in pairs(Calls) do
        if dispatcher or c.state == 'open' then
            local dist = myPos and math.floor(#(myPos - c.coords)) or 0
            calls[#calls + 1] = {
                id = id, name = c.name, state = c.state, age = os.time() - c.t, dist = dist,
                driverName = c.driver and GetPlayerName(c.driver) or nil,
            }
        end
    end
    table.sort(calls, function(a, b) return a.age < b.age end)

    local cabs = {}
    if dispatcher then
        for _, p in ipairs(onDutyDrivers()) do
            local s = p.PlayerData.source
            local st = 'Free'
            if Trips[s] then st = Trips[s].mode == 'npc' and 'NPC fare' or 'On trip'
            elseif NpcJobs[s] then st = 'NPC pickup' end
            local stats = StatsCache[p.PlayerData.citizenid] or getStats(p.PlayerData.citizenid)
            local cp = pos(s)
            cabs[#cabs + 1] = {
                src = s, name = playerName(p), plate = Cabs[s] and Cabs[s].plate or '-', state = st,
                avg = avgRating(stats), ratings = stats.rating_count,
                dist = (myPos and cp) and math.floor(#(myPos - cp)) or nil,
                free = (st == 'Free') and Cabs[s] ~= nil,
            }
        end
    end
    return { dispatcher = dispatcher, calls = calls, cabs = cabs }
end)

lib.callback.register('vbrp-taxi:myStats', function(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    local s = getStats(Player.PlayerData.citizenid)
    return { trips = s.trips, earned = s.earned, xp = s.xp, title = levelTitle(s.xp), avg = avgRating(s), ratings = s.rating_count }
end)

-- ---------------------------------------------------------------------------
--  NPC fares
-- ---------------------------------------------------------------------------
local Recent = {}

RegisterNetEvent('vbrp-taxi:server:npcRequest', function()
    local src = source
    if limited(src, 'npcreq', 2000) then return end
    local Player, why = getDriver(src)
    if not Player then return notify(src, why, 'error') end
    local cid = Player.PlayerData.citizenid
    if Trips[src] or NpcJobs[src] then return notify(src, 'You already have a fare', 'error') end
    local veh = drivingVehicle(src)
    local cab = Cabs[src]
    if not veh or not cab or cab.entity ~= veh then return notify(src, 'Drive your own company cab', 'error') end
    local wait = (NpcCool[cid] or 0) - os.time()
    if wait > 0 then return notify(src, ('Next NPC fare in %d seconds'):format(wait), 'error') end

    -- players who are waiting take priority
    local open = 0
    for _, c in pairs(Calls) do if c.state == 'open' then open = open + 1 end end

    local pick, tries = nil, 0
    repeat
        pick = N.Pickups[math.random(#N.Pickups)]
        tries = tries + 1
    until (not inList(Recent, pick) or tries > 12)
    Recent[#Recent + 1] = pick
    if #Recent > 4 then table.remove(Recent, 1) end

    local cands = {}
    local pv = vec3(pick.x, pick.y, pick.z)
    for _, d in ipairs(N.Dropoffs) do
        local dist = #(pv - vec3(d.x, d.y, d.z))
        if dist >= N.MinRideDistance and dist <= N.MaxRideDistance then cands[#cands + 1] = d end
    end
    if #cands == 0 then return notify(src, 'No fares available right now', 'error') end
    local dest = cands[math.random(#cands)]

    NpcJobs[src] = {
        pickup = pick, dest = dest, assigned = os.time(), startPos = GetEntityCoords(veh),
        model = N.Models[math.random(#N.Models)],
    }
    TriggerClientEvent('vbrp-taxi:client:npcAssigned', src, { pickup = pick, model = NpcJobs[src].model })
    if open > 0 then notify(src, ('%d player call(s) are waiting (/taxicalls)'):format(open), 'inform') end
end)

RegisterNetEvent('vbrp-taxi:server:npcBoarded', function()
    local src = source
    local job = NpcJobs[src]
    if not job or Trips[src] then return end
    local Player = getDriver(src)
    if not Player then return end
    local veh = drivingVehicle(src)
    local cab = Cabs[src]
    if not veh or not cab or cab.entity ~= veh then return end
    local pv = vec3(job.pickup.x, job.pickup.y, job.pickup.z)
    if #(GetEntityCoords(veh) - pv) > N.PickupRadius + 6.0 then
        return notify(src, 'You are not at the pickup point', 'error')
    end
    -- time floor: the cab cannot reach the pickup faster than physically possible
    local minT = #(job.startPos - pv) / N.MaxPlausibleSpeed
    if os.time() - job.assigned < minT then return end
    NpcJobs[src] = nil
    local dv = job.dest
    local t = startTrip(src, veh, 'npc', nil, {
        pickup = job.pickup, dest = job.dest, destLabel = ('%d m to destination'):format(math.floor(#(pv - vec3(dv.x, dv.y, dv.z)))),
    })
    TriggerClientEvent('vbrp-taxi:client:npcDrive', src, { dest = job.dest })
end)

RegisterNetEvent('vbrp-taxi:server:npcCancel', function()
    local src = source
    if limited(src, 'npccancel', 1500) then return end
    if Trips[src] and Trips[src].mode == 'npc' then
        finishTrip(Trips[src], 'cancel')
    elseif NpcJobs[src] then
        NpcJobs[src] = nil
        TriggerClientEvent('vbrp-taxi:client:npcEnd', src, false)
        local Player = QBCore.Functions.GetPlayer(src)
        if Player then NpcCool[Player.PlayerData.citizenid] = os.time() + math.floor(N.Cooldown / 2) end
        notify(src, 'NPC fare cancelled', 'inform')
    end
end)

-- ---------------------------------------------------------------------------
--  Cleanup
-- ---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    if Trips[src] then hideMeter(Trips[src]); Trips[src] = nil end
    for dsrc, t in pairs(Trips) do
        if t.passenger == src then finishTrip(t, 'passenger_left') end
    end
    local c = Cabs[src]
    Cabs[src] = nil
    if c and entOk(c.entity) then DeleteEntity(c.entity) end
    NpcJobs[src] = nil
    for id, call in pairs(Calls) do
        if call.src == src or call.driver == src then Calls[id] = nil end
    end
end)

AddEventHandler('QBCore:Server:OnJobUpdate', function(src, job)
    if not src or not job then return end
    if job.name ~= Config.Job or not job.onduty then
        if Cabs[src] or Trips[src] or NpcJobs[src] then releaseCab(src) end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, c in pairs(Cabs) do if entOk(c.entity) then DeleteEntity(c.entity) end end
end)
