-- ============================================================================
--  vbrp-careers  -  server / SANITATION career (job: garbage)
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local S = Config.Sanitation

Careers.RegisterCareer(S.career, { label = S.label, job = S.job, levels = S.levels })

local handler = {
    label = S.label,
    job = S.job,
    hourlyCap = S.hourlyCap,
    depots = { { x = S.desk.coords.x, y = S.desk.coords.y, z = S.desk.coords.z, radius = S.depotRadius } },
}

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

local function yardByKey(key)
    for _, y in ipairs(S.yards) do
        if y.key == key then return y end
    end
    return S.yards[1]
end

-- ---------------------------------------------------------------------------
--  Route building
-- ---------------------------------------------------------------------------
local function pickVehicle(level)
    local best
    for _, v in ipairs(S.vehicles) do
        if level >= v.minLevel and (not best or v.minLevel >= best.minLevel) then best = v end
    end
    return best or S.vehicles[1]
end

local function stopDef(kindKey, x, y, z, whereLabel, optional)
    local k = S.kinds[kindKey]
    return {
        kind = kindKey, x = x, y = y, z = z, radius = k.radius or 4.5, label = k.label, icon = k.icon,
        duration = k.duration, anim = k.anim, progress = k.progress, load = k.load, basePay = k.pay, xp = k.xp,
        truckRadius = k.truckRadius, where = whereLabel, optional = optional or nil,
        skippable = not optional, minLevel = k.minLevel,
    }
end

local function buildRoute(src, level)
    local candidates = {}
    for _, tpl in ipairs(S.routes) do
        if level >= tpl.minLevel then candidates[tpl.key] = tpl.weight end
    end
    local tplKey = weightedPick(candidates)
    local tpl
    for _, t in ipairs(S.routes) do
        if t.key == tplKey then tpl = t end
    end
    if not tpl then return nil end

    local count = math.random(tpl.stops[1], tpl.stops[2])
    local pools = {}
    for name in pairs(tpl.districts) do
        local copy = {}
        for i, p in ipairs(S.districts[name].points) do copy[i] = p end
        pools[name] = copy
    end

    -- draw stops (without repeating a point in the same route; a point shared by two districts is dropped once)
    local used, picked = {}, {}
    for _ = 1, count do
        local weights = {}
        for name, w in pairs(tpl.districts) do
            if #pools[name] > 0 then weights[name] = w end
        end
        local district = weightedPick(weights)
        if not district then break end
        local idx = math.random(#pools[district])
        local p = table.remove(pools[district], idx)
        local sig = ('%d:%d'):format(math.floor(p[1]), math.floor(p[2]))
        if not used[sig] then
            used[sig] = true
            picked[#picked + 1] = { kind = weightedPick(tpl.kinds), x = p[1], y = p[2], z = p[3], where = S.districts[district].label }
        end
    end
    if #picked < 3 then return nil end

    -- nearest-neighbour order from the depot so the route is a sensible drive
    local ordered, cursor = {}, { x = S.desk.coords.x, y = S.desk.coords.y }
    while #picked > 0 do
        local bestI, bestD = 1, math.huge
        for i, p in ipairs(picked) do
            local d = Careers.Dist2D(cursor, p)
            if d < bestD then bestI, bestD = i, d end
        end
        local p = table.remove(picked, bestI)
        ordered[#ordered + 1] = p
        cursor = p
    end

    local stops, totalLoad = {}, 0
    for _, p in ipairs(ordered) do
        local def = stopDef(p.kind, p.x, p.y, p.z, p.where, false)
        stops[#stops + 1] = def
        totalLoad = totalLoad + def.load
    end

    -- optional side tasks sit a short walk from a random route stop
    local optional = {}
    local function addSide(kindKey)
        local anchor = ordered[math.random(#ordered)]
        local angle = math.random() * math.pi * 2
        local dist = S.sideTaskOffset[1] + math.random() * (S.sideTaskOffset[2] - S.sideTaskOffset[1])
        optional[#optional + 1] = stopDef(kindKey, anchor.x + math.cos(angle) * dist, anchor.y + math.sin(angle) * dist, anchor.z, anchor.where, true)
    end
    if math.random() < tpl.litterChance then addSide('litter') end
    if math.random() < tpl.hazmatChance and level >= (S.kinds.hazmat.minLevel or 1) then addSide('hazmat') end

    local veh = pickVehicle(level)
    local risk = S.risk[tpl.risk] or S.risk.low
    local unloads = math.max(1, math.ceil(totalLoad / veh.capacity))
    local soft = math.floor((S.timer.baseSeconds + S.timer.perStopSeconds * #stops + S.timer.perUnloadSeconds * unloads) * risk.timeMult)

    return {
        label = tpl.label, stops = stops, optional = optional, total = #stops,
        deadlineSec = soft, hardSec = math.floor(soft * S.timer.hardMult),
        vehicle = { model = veh.model, vtype = 'automobile', points = S.spawnPoints, platePrefix = S.platePrefix },
        data = {
            tpl = tpl, risk = risk, cap = veh.capacity, load = 0, pendingBase = 0, baseTotal = 0,
            unloads = 0, materials = 0, softSec = soft,
        },
    }
end

-- ---------------------------------------------------------------------------
--  Handler hooks
-- ---------------------------------------------------------------------------
function handler.start(src)
    local progress = Careers.GetProgress(src, S.career)
    local route = buildRoute(src, progress and progress.level or 1)
    if not route then return false, 'No route is available right now.' end
    local session, err = Careers.OpenSession(src, handler, route)
    if not session then return false, err end
    return true
end

local function truckNear(session, point, radius)
    if not session.veh or not DoesEntityExist(session.veh) then return false end
    return Careers.Dist2D(GetEntityCoords(session.veh), point) <= radius
end

function handler.canBegin(session, stop)
    local d = session.data
    if stop.kind == 'unload' then
        if d.load <= 0 then return false, 'The truck is empty.' end
        if not truckNear(session, stop, S.unloadTruckRadius) then return false, 'Bring the truck to the processing yard.' end
        return true
    elseif stop.kind == 'return' then
        if not truckNear(session, stop, S.unloadTruckRadius) then return false, 'Bring the truck back to the depot.' end
        return true
    end

    if not truckNear(session, stop, stop.truckRadius or 35.0) then return false, 'Park the truck closer to this stop.' end
    if d.load + stop.load > d.cap then return false, 'The truck is full. Unload at the processing yard first.' end
    if stop.minLevel then
        local p = Careers.GetProgress(session.src, S.career)
        if not p or p.level < stop.minLevel then return false, 'You need a higher level for hazmat handling.' end
    end
    return true
end

local function rewardMaterials(session, kind)
    local d = session.data
    if not kind.materials or d.materials >= S.maxMaterialsPerRoute then return end
    if math.random(100) > (kind.materialChance or 0) then return end
    local m = kind.materials[math.random(#kind.materials)]
    local qty = math.random(m.min, m.max)
    if not QBCore.Shared.Items[m.item] then return end
    if exports['qb-inventory']:CanAddItem(session.src, m.item, qty) then
        if exports['qb-inventory']:AddItem(session.src, m.item, qty, false, false, 'vbrp-careers:sanitation') then
            d.materials = d.materials + qty
            notify(session.src, ('Sorted out %dx %s.'):format(qty, QBCore.Shared.Items[m.item].label), 'success', 4000)
        end
    end
end

local function isLate(session)
    return session.deadlineAt and GetGameTimer() > session.deadlineAt
end

local function completeRoute(session)
    local d = session.data
    local base = d.baseTotal
    local _, body = Careers.ReadHealth(session.veh)
    if body and body < session.minBody then session.minBody = body end
    local lost = math.max(0, session.startBody - session.minBody)
    local elapsed = (GetGameTimer() - session.startedAt) / 1000

    local b = S.bonuses
    local bonus, parts = 0, {}
    if session.skips == 0 then
        bonus = bonus + base * b.fullRoute
        parts[#parts + 1] = 'full route'
    end
    if not isLate(session) and elapsed <= d.softSec * b.speedWithin then
        bonus = bonus + base * b.speed
        parts[#parts + 1] = 'speed'
    end
    if lost <= b.lowDamageMax then
        bonus = bonus + base * b.lowDamage
        parts[#parts + 1] = 'low damage'
    end
    local streak = math.min(Careers.Streaks[session.cid] or 0, b.streakMax)
    if streak > 0 then
        bonus = bonus + base * b.streakPer * streak
        parts[#parts + 1] = ('streak x%d'):format(streak)
    end

    local fee = 0
    if lost > S.damage.heavyAbove then
        fee = base * math.min(S.damage.maxFeeShare, (lost - S.damage.heavyAbove) / 1000) * d.risk.feeMult
    end

    local net = bonus - fee
    local paid = 0
    local feeNote = ''
    if net > 0 then
        paid = Careers.Pay(session, net, 'completion')
    elseif net < 0 then
        local taken = Careers.Fine(session.src, math.floor(-net + 0.5), 'vbrp-careers:sanitation damage fee')
        if taken > 0 then feeNote = (' Vehicle damage fee: $%d.'):format(taken) end
    end

    local xp = S.xp.routeComplete + (session.skips == 0 and S.xp.fullRoute or 0)
    Careers.AddXP(session.src, S.career, xp)
    d.finalBonus = paid

    local detail = #parts > 0 and (' Bonuses: ' .. table.concat(parts, ', ') .. '.') or ''
    d.summary = ('Route complete. Earned $%d in total.%s%s'):format(session.earned, detail, feeNote)
end

function handler.onStopDone(session, stop)
    local src = session.src
    local d = session.data

    if stop.kind == 'unload' then
        local factor = isLate(session) and S.lateUnloadFactor or 1.0
        local paid = Careers.Pay(session, d.pendingBase * factor, 'unload')
        d.baseTotal = d.baseTotal + d.pendingBase
        d.pendingBase = 0
        d.load = 0
        d.unloads = d.unloads + 1
        notify(src, ('Unloaded the truck. Paid $%d.%s'):format(paid, factor < 1 and ' (late rate)' or ''), 'success', 5000)
        return
    end

    if stop.kind == 'return' then
        completeRoute(session)
        Careers.EndSession(session, 'complete', session.data.summary)
        return
    end

    d.load = d.load + stop.load
    d.pendingBase = d.pendingBase + stop.basePay
    Careers.AddXP(src, S.career, stop.xp)
    rewardMaterials(session, S.kinds[stop.kind])
    if stop.optional then notify(src, 'Side task done.', 'success', 3000) end
end

function handler.onStopSkipped(session, stop)
    Careers.AddXP(session.src, S.career, S.xp.skip)
    notify(session.src, 'Stop skipped. No pay for it.', 'primary', 4000)
end

-- queue an unload (when the truck cannot take the next stop) or the final unload / return
function handler.afterAdvance(session, doneStop)
    local d = session.data
    local nxt = session.seq[1]

    local function insert(kind)
        local truckPos = (session.veh and DoesEntityExist(session.veh)) and GetEntityCoords(session.veh) or Careers.PedCoords(session.src)
        local yard
        if kind == 'unload' then
            local bestD = math.huge
            for _, y in ipairs(S.yards) do
                local dist = truckPos and Careers.Dist2D(truckPos, y) or 0
                if dist < bestD then yard, bestD = y, dist end
            end
        else
            yard = yardByKey(S.returnYard)
        end
        local def = {
            kind = kind, x = yard.x, y = yard.y, z = yard.z, radius = yard.radius, counts = false, truckRadius = S.unloadTruckRadius,
            label = kind == 'unload' and ('Unload at ' .. yard.label) or 'Hand in truck and clock out',
            icon = kind == 'unload' and 'fas fa-dumpster-fire' or 'fas fa-clipboard-check',
            duration = kind == 'unload' and S.unloadDuration or S.returnDuration,
            anim = kind == 'unload' and 'throw' or 'paperwork',
            progress = kind == 'unload' and 'Unloading the truck...' or 'Signing off...',
            where = yard.label, skippable = false, load = 0,
        }
        table.insert(session.seq, 1, Careers.NewStop(session, def))
    end

    if not nxt then
        if doneStop.kind == 'return' then return end
        if d.load > 0 then insert('unload') else insert('return') end
        return
    end
    if nxt.kind == 'unload' or nxt.kind == 'return' then return end
    if d.load + (nxt.load or 0) > d.cap or d.load >= d.cap - S.fullHeadroom then insert('unload') end
end

function handler.snapshotExtra(session, snap)
    local d = session.data
    snap.load, snap.cap, snap.loadLabel = d.load, d.cap, 'Truck load'
    local cur = session.seq[1]
    if cur then snap.task = cur.where and (cur.label .. ' - ' .. cur.where) or cur.label end
end

function handler.onEnd(session, outcome, reason, silent)
    local src, cid = session.src, session.cid
    if outcome == 'complete' then
        Careers.Streaks[cid] = (Careers.Streaks[cid] or 0) + 1
        return
    end
    Careers.Streaks[cid] = 0
    if silent or outcome ~= 'fail' then return end

    -- a failed route: only costs something when real work was already done
    local worked = session.done > 0 or session.data.baseTotal > 0
    if worked then
        local fine = Careers.Fine(src, S.failFine, 'vbrp-careers:sanitation failure')
        Careers.AddXP(src, S.career, S.xp.fail)
        if fine > 0 then notify(src, ('Route failure fee: $%d. The unpaid load is lost.'):format(fine), 'error', 8000) end
    end
end

Careers.RegisterHandler(S.career, handler)
