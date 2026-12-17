-- ============================================================================
--  vbrp-careers  -  server / COURIER & FREIGHT career (job: trucker)
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local C = Config.Courier

Careers.RegisterCareer(C.career, { label = C.label, job = C.job, levels = C.levels })

local handler = {
    label = C.label,
    job = C.job,
    hourlyCap = C.hourlyCap,
    depots = { { x = C.desk.coords.x, y = C.desk.coords.y, z = C.desk.coords.z, radius = C.depotRadius } },
}

local Offers = {}   -- [src] = { expires = GetGameTimer() ms, byId = { [id] = route } }

local function notify(src, msg, nType, ms) TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', ms or 6000) end

local function weightedPick(weights)
    local total = 0
    for _, w in pairs(weights) do total = total + w end
    if total <= 0 then return nil end
    local roll = math.random() * total
    for key, w in pairs(weights) do
        roll = roll - w
        if roll <= 0 then return key end
    end
    for key in pairs(weights) do return key end
end

local function streakKey(cid) return cid .. ':' .. C.career end

-- ---------------------------------------------------------------------------
--  Route building
-- ---------------------------------------------------------------------------
local function loadStop(x, y, z, radius, dropCount, label)
    local ms = math.min(C.loadMaxMs, C.loadBaseMs + C.loadPerDropMs * dropCount)
    return {
        kind = 'load', x = x, y = y, z = z, radius = radius, label = label or 'Load the van', icon = 'fas fa-dolly',
        duration = ms, anim = 'pickup', progress = 'Loading the van...', counts = false, skippable = false,
        truckRadius = C.depotVanRadius, where = 'Depot',
    }
end

local function returnStop(counts)
    return {
        kind = 'return', x = C.desk.coords.x, y = C.desk.coords.y, z = C.desk.coords.z, radius = 12.0,
        label = 'Hand in the van and clock out', icon = 'fas fa-clipboard-check', duration = C.returnDuration,
        anim = 'paperwork', progress = 'Signing off...', counts = counts and true or false, skippable = false,
        truckRadius = C.depotVanRadius, where = 'Depot',
    }
end

local function buildLongHaul(level)
    local L = C.longHaul
    local veh = C.vehicles.mule
    local leg1 = {
        kind = 'drop', parcel = 'freight', x = L.far.x, y = L.far.y, z = L.far.z, radius = L.far.radius,
        label = 'Deliver freight pallets', icon = 'fas fa-pallet', duration = L.unloadMs, anim = 'handover',
        progress = 'Unloading pallets...', basePay = L.leg1Pay, xp = L.leg1Xp, skippable = false,
        truckRadius = L.truckRadius, where = L.far.label, legTag = 'longhaul1',
    }
    local backhaul = loadStop(L.far.x, L.far.y, L.far.z, L.far.radius, 4, 'Load return freight')
    backhaul.where = L.far.label
    backhaul.truckRadius = L.truckRadius
    backhaul.duration = L.loadMs
    local ret = returnStop(true)
    ret.label = 'Deliver return freight and clock out'
    ret.legTag = 'longhaul2'
    ret.duration = L.unloadMs

    local soft = L.softSeconds
    return {
        label = 'Long-haul freight', total = 2, deadlineSec = soft, hardSec = math.floor(soft * L.hardMult),
        stops = { loadStop(C.desk.coords.x, C.desk.coords.y, C.desk.coords.z, 12.0, 4), leg1, backhaul, ret },
        optional = {},
        vehicle = { model = veh.model, vtype = 'automobile', points = C.spawnPoints, platePrefix = C.platePrefix },
        data = { routePay = 1.0, longHaul = true, softSec = soft, vehLabel = veh.label, loaded = false, failures = 0, damaged = 0, baseTotal = 0,
                 baseSum = L.leg1Pay + L.leg2Pay, parcelSummary = 'Freight pallets', dropCount = 2 },
    }
end

local function buildRoute(level, tpl)
    if tpl.longHaul then return buildLongHaul(level) end

    local count = math.random(tpl.drops[1], tpl.drops[2])
    local pools = {}
    for name in pairs(tpl.districts) do
        local copy = {}
        for i, p in ipairs(C.districts[name].points) do copy[i] = p end
        pools[name] = copy
    end

    local picked, used = {}, {}
    for _ = 1, count do
        local weights = {}
        for name, w in pairs(tpl.districts) do
            if #pools[name] > 0 then weights[name] = w end
        end
        local district = weightedPick(weights)
        if not district then break end
        local p = table.remove(pools[district], math.random(#pools[district]))
        local sig = ('%d:%d'):format(math.floor(p[1]), math.floor(p[2]))
        if not used[sig] then
            used[sig] = true
            picked[#picked + 1] = { x = p[1], y = p[2], z = p[3], where = C.districts[district].label }
        end
    end
    if #picked < 2 then return nil end

    -- parcel types (respect level unlocks and per-route limits)
    local express, cold = 0, 0
    for _, p in ipairs(picked) do
        local ptype
        if tpl.allFreight then
            ptype = 'freight'
        else
            local weights = {}
            for key, w in pairs(tpl.parcels) do
                local cfg = C.parcels[key]
                if w > 0 and cfg and level >= cfg.minLevel then
                    if not (key == 'express' and express >= C.maxExpressPerRoute) and not (key == 'cold' and cold >= C.maxColdPerRoute) then
                        weights[key] = w
                    end
                end
            end
            ptype = weightedPick(weights) or 'standard'
            if ptype == 'express' then express = express + 1 end
            if ptype == 'cold' then cold = cold + 1 end
        end
        p.parcel = ptype
    end

    -- nearest-neighbour order from the depot
    local ordered, cursor = {}, { x = C.desk.coords.x, y = C.desk.coords.y }
    local cumulative = 0
    while #picked > 0 do
        local bestI, bestD = 1, math.huge
        for i, p in ipairs(picked) do
            local d = Careers.Dist2D(cursor, p)
            if d < bestD then bestI, bestD = i, d end
        end
        local p = table.remove(picked, bestI)
        p.legDist = bestD
        cumulative = cumulative + bestD
        p.cumDist = cumulative
        ordered[#ordered + 1] = p
        cursor = p
    end

    local veh = C.vehicles[tpl.vehicle]
    local stops, baseSum = {}, 0
    local summary = {}
    stops[1] = loadStop(C.desk.coords.x, C.desk.coords.y, C.desk.coords.z, 12.0, #ordered)
    for _, p in ipairs(ordered) do
        local cfg = C.parcels[p.parcel]
        local def = {
            kind = 'drop', parcel = p.parcel, x = p.x, y = p.y, z = p.z, radius = 4.0,
            label = 'Hand over: ' .. cfg.label, icon = cfg.icon, duration = cfg.handoverMs, anim = 'handover',
            progress = 'Handing over the parcel...', basePay = cfg.pay, xp = cfg.xp, skippable = true,
            truckRadius = C.dropTruckRadius, where = p.where,
        }
        if p.parcel == 'express' then
            def.windowSec = math.floor(cfg.windowBase + p.legDist * cfg.windowPerMetre)
            def.timerFrom = 'leg'
        elseif p.parcel == 'cold' then
            def.windowSec = math.floor(cfg.windowBase + p.cumDist * cfg.windowPerMetre)
            def.timerFrom = 'load'
        end
        stops[#stops + 1] = def
        baseSum = baseSum + cfg.pay
        summary[cfg.label] = (summary[cfg.label] or 0) + 1
    end
    stops[#stops + 1] = returnStop(false)

    local parts = {}
    for label, n in pairs(summary) do parts[#parts + 1] = ('%dx %s'):format(n, label) end
    table.sort(parts)

    local soft = math.floor(C.timer.baseSeconds + C.timer.perStopSeconds * #ordered)
    return {
        label = tpl.label, total = #ordered, stops = stops, optional = {},
        deadlineSec = soft, hardSec = math.floor(soft * C.timer.hardMult),
        vehicle = { model = veh.model, vtype = 'automobile', points = C.spawnPoints, platePrefix = C.platePrefix },
        data = { routePay = tpl.pay, softSec = soft, vehLabel = veh.label, loaded = false, failures = 0, damaged = 0, baseTotal = 0,
                 baseSum = baseSum, parcelSummary = table.concat(parts, ', '), dropCount = #ordered },
    }
end

-- ---------------------------------------------------------------------------
--  Offers and start
-- ---------------------------------------------------------------------------
local function templatesFor(level)
    local list = {}
    for _, tpl in ipairs(C.routes) do
        local veh = tpl.longHaul and C.vehicles.mule or C.vehicles[tpl.vehicle]
        if level >= tpl.minLevel and veh and level >= veh.minLevel then list[#list + 1] = tpl end
    end
    return list
end

function handler.offers(src)
    local progress = Careers.GetProgress(src, C.career)
    local level = progress and progress.level or 1
    local mult = progress and progress.payMult or 1.0
    local avail = templatesFor(level)
    if #avail == 0 then return nil, 'No assignments right now.' end

    -- shuffle a copy so the three offers differ when possible
    local pool = {}
    for i, t in ipairs(avail) do pool[i] = t end
    for i = #pool, 2, -1 do
        local j = math.random(i)
        pool[i], pool[j] = pool[j], pool[i]
    end

    local byId, out = {}, {}
    for i = 1, C.offers.count do
        local tpl = pool[((i - 1) % #pool) + 1]
        local route = buildRoute(level, tpl)
        if route then
            byId[i] = route
            out[#out + 1] = {
                id = i, label = route.label, vehicle = route.data.vehLabel, drops = route.data.dropCount,
                parcels = route.data.parcelSummary, minutes = math.floor(route.deadlineSec / 60),
                estimate = math.floor(route.data.baseSum * route.data.routePay * mult + 0.5),
            }
        end
    end
    if #out == 0 then return nil, 'No assignments right now.' end

    Offers[src] = { expires = GetGameTimer() + C.offers.ttlSeconds * 1000, byId = byId }
    return out
end

function handler.start(src, offerId)
    local offer = Offers[src]
    offerId = tonumber(offerId)
    if not offer or not offerId or offer.expires < GetGameTimer() then
        Offers[src] = nil
        return false, 'That assignment is no longer available. Ask for new ones.'
    end
    local route = offer.byId[offerId]
    if not route then return false, 'That assignment is no longer available.' end
    Offers[src] = nil

    local session, err = Careers.OpenSession(src, handler, route)
    if not session then
        Offers[src] = offer -- keep the assignments, e.g. when every bay was busy
        return false, err
    end
    return true
end

-- ---------------------------------------------------------------------------
--  Hooks
-- ---------------------------------------------------------------------------
local function truckNear(session, point, radius)
    if not session.veh or not DoesEntityExist(session.veh) then return false end
    return Careers.Dist2D(GetEntityCoords(session.veh), point) <= radius
end

function handler.canBegin(session, stop)
    local d = session.data
    if not truckNear(session, stop, stop.truckRadius or C.dropTruckRadius) then
        if stop.kind == 'load' or stop.kind == 'return' then return false, 'Bring the van closer to the depot.' end
        return false, 'Park the van closer to this address.'
    end
    if stop.kind == 'drop' and not d.loaded then return false, 'Load the van first.' end
    return true
end

local function currentBody(session)
    local _, body = Careers.ReadHealth(session.veh)
    if body and body < session.minBody then session.minBody = body end
    return body or session.lastBody
end

function handler.supervise(session)
    local d = session.data
    if d.loaded and d.minSinceLoad and session.lastBody < d.minSinceLoad then d.minSinceLoad = session.lastBody end
end

local function evaluateDrop(session, stop)
    local d = session.data
    local now = GetGameTimer()
    local cfg = C.parcels[stop.parcel]
    local mult, note, failed = 1.0, nil, false

    if stop.parcel == 'fragile' then
        local body = currentBody(session)
        if d.minSinceLoad and body < d.minSinceLoad then d.minSinceLoad = body end
        local loss = math.max(0, (d.loadBody or session.startBody) - (d.minSinceLoad or body))
        if loss >= cfg.destroyedAt then
            mult, failed, note = 0, true, 'The fragile parcel was destroyed in transit.'
        elseif loss > cfg.tolerance then
            local penalty = math.min(cfg.breakMaxPenalty, (loss - cfg.tolerance) / (cfg.breakAt - cfg.tolerance) * cfg.breakMaxPenalty)
            mult = 1.0 - penalty
            d.damaged = d.damaged + 1
            note = 'The fragile parcel arrived damaged.'
        end
    elseif stop.windowSec then
        local from = stop.timerFrom == 'load' and d.loadedAt or d.legStart
        local elapsed = from and (now - from) / 1000 or 0
        local win = stop.windowSec
        if stop.parcel == 'express' then
            if elapsed <= win * cfg.early then mult, note = cfg.earlyMult, 'Express delivered early: bonus.'
            elseif elapsed <= win then mult, note = cfg.onTimeMult, 'Express delivered on time: bonus.'
            elseif elapsed <= win * cfg.hardMult then mult, note = cfg.lateMult, 'Express delivery was late.'
            else mult, failed, note = 0, true, 'Express delivery refused, it came too late.' end
        else -- cold chain
            if elapsed <= win then mult, note = cfg.onTimeMult, 'Cold chain intact: bonus.'
            elseif elapsed <= win * cfg.hardMult then mult, note = cfg.lateMult, 'Cold chain warmed up, reduced pay.'
            else mult, failed, note = 0, true, 'The cold chain parcel spoiled.' end
        end
    end
    return mult, note, failed
end

local function completeRoute(session)
    local d = session.data
    local base = d.baseTotal or 0
    currentBody(session)
    local lost = math.max(0, session.startBody - session.minBody)
    local elapsed = (GetGameTimer() - session.startedAt) / 1000
    local b = C.bonuses

    local bonus, parts = 0, {}
    if session.skips == 0 and d.failures == 0 and d.damaged == 0 then
        bonus = bonus + base * b.perfect
        parts[#parts + 1] = 'perfect delivery'
    end
    if elapsed <= d.softSec * b.speedWithin then
        bonus = bonus + base * b.speed
        parts[#parts + 1] = 'speed'
    end
    if lost <= b.lowDamageMax then
        bonus = bonus + base * b.lowDamage
        parts[#parts + 1] = 'low damage'
    end
    local streak = math.min(Careers.Streaks[streakKey(session.cid)] or 0, b.streakMax)
    if streak > 0 then
        bonus = bonus + base * b.streakPer * streak
        parts[#parts + 1] = ('streak x%d'):format(streak)
    end

    local fee = 0
    if lost > C.damage.heavyAbove then
        fee = base * math.min(C.damage.maxFeeShare, (lost - C.damage.heavyAbove) / 1000)
    end

    local net = bonus - fee
    local feeNote = ''
    if net > 0 then
        Careers.Pay(session, net, 'completion')
    elseif net < 0 then
        local taken = Careers.Fine(session.src, math.floor(-net + 0.5), 'vbrp-careers:courier damage fee')
        if taken > 0 then feeNote = (' Vehicle damage fee: $%d.'):format(taken) end
    end

    local xp = d.longHaul and C.xp.longHaulComplete or C.xp.routeComplete
    if session.skips == 0 and d.failures == 0 then xp = xp + C.xp.perfect end
    Careers.AddXP(session.src, C.career, xp)

    local detail = #parts > 0 and (' Bonuses: ' .. table.concat(parts, ', ') .. '.') or ''
    return ('Route complete. Earned $%d in total.%s%s'):format(session.earned, detail, feeNote)
end

function handler.onStopDone(session, stop)
    local src = session.src
    local d = session.data
    local now = GetGameTimer()

    if stop.kind == 'load' then
        if not d.loaded then
            d.loaded = true
            d.loadedAt = now
            d.loadBody = currentBody(session)
            d.minSinceLoad = d.loadBody
            d.legStart = now
            d.baseTotal = 0
            notify(src, 'Parcels loaded. Your deliveries are marked on the map.', 'success', 5000)
        else
            d.legStart = now
            notify(src, 'Return freight loaded.', 'success', 5000)
        end
        return
    end

    if stop.kind == 'drop' then
        local mult, note, failed = 1.0, nil, false
        if stop.parcel ~= 'freight' then mult, note, failed = evaluateDrop(session, stop) end
        local amount = stop.basePay * mult * d.routePay
        d.baseTotal = d.baseTotal + amount
        local paid = amount > 0 and Careers.Pay(session, amount, 'drop') or 0
        if failed then
            d.failures = d.failures + 1
            Careers.AddXP(src, C.career, C.xp.failedDelivery)
        else
            Careers.AddXP(src, C.career, stop.xp)
        end
        d.legStart = now
        local msg = paid > 0 and ('Delivered. Paid $%d.'):format(paid) or 'Delivered, no pay.'
        notify(src, note and (msg .. ' ' .. note) or msg, failed and 'error' or 'success', 6000)
        return
    end

    if stop.kind == 'return' then
        if stop.legTag == 'longhaul2' then
            local amount = C.longHaul.leg2Pay
            d.baseTotal = d.baseTotal + amount
            Careers.Pay(session, amount, 'leg2')
            Careers.AddXP(src, C.career, C.longHaul.leg2Xp)
        end
        local summary = completeRoute(session)
        Careers.EndSession(session, 'complete', summary)
    end
end

function handler.onStopSkipped(session, stop)
    local d = session.data
    d.failures = d.failures + 1
    Careers.AddXP(session.src, C.career, C.xp.skip)
    d.legStart = GetGameTimer()
    notify(session.src, 'Delivery skipped. No pay for it.', 'primary', 4000)
end

function handler.snapshotExtra(session, snap)
    local d = session.data
    local cur = session.seq[1]
    if not cur then return end
    snap.task = cur.where and (cur.label .. ' - ' .. cur.where) or cur.label
    if cur.kind == 'drop' and cur.windowSec and d.loaded then
        local cfg = C.parcels[cur.parcel]
        local from = cur.timerFrom == 'load' and d.loadedAt or d.legStart
        local elapsed = from and (GetGameTimer() - from) / 1000 or 0
        snap.remain = math.floor(cur.windowSec - elapsed)
        snap.hardRemain = math.floor(cur.windowSec * cfg.hardMult - elapsed)
        snap.task = (cur.parcel == 'express' and 'EXPRESS - ' or 'COLD CHAIN - ') .. snap.task
    end
end

function handler.onEnd(session, outcome, reason, silent)
    local src, key = session.src, streakKey(session.cid)
    Offers[src] = nil
    if outcome == 'complete' then
        Careers.Streaks[key] = (Careers.Streaks[key] or 0) + 1
        return
    end
    Careers.Streaks[key] = 0
    if silent or outcome ~= 'fail' then return end

    if session.done > 0 or (session.data.baseTotal or 0) > 0 then
        local fine = Careers.Fine(src, C.failFine, 'vbrp-careers:courier failure')
        Careers.AddXP(src, C.career, C.xp.fail)
        if fine > 0 then notify(src, ('Failed delivery fee: $%d.'):format(fine), 'error', 8000) end
    end
end

AddEventHandler('vbrp-careers:internal:playerGone', function(src) Offers[src] = nil end)

Careers.RegisterHandler(C.career, handler)
