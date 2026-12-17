-- ============================================================================
--  vbrp-farming  -  server: Vineyard / Winery career
--  Client -> server:  vbrp-farming:vineyard:begin (action, arg)   then   vbrp-farming:finish (nonce, skillPassed)
--  Callbacks:         vbrp-farming:cb:vineyardInfo (station)  |  vbrp-farming:cb:vineyardBuy (item, qty)
--  The client never sends money, amounts, prices or rewards. `arg` is only a row id / batch id / contract index.
-- ============================================================================
local V = Config.Vineyard
local MSG = Config.Messages
local CAREER_BUCKET = 'vineyard'

VF.RegisterCareer(V.career, { label = 'Vineyard', job = V.job, levels = V.levels })

local Rows = {}   -- [rowId] = { readyAt (os.time), pest, pruned, lockBy, lockUntil }

-- ---------------------------------------------------------------------------
--  Row state (memory only: a restart simply regrows the vines)
-- ---------------------------------------------------------------------------
local function regrowSeconds()
    local base = V.pick.regrowMinutes * 60
    local j = V.pick.regrowJitter
    return math.floor(base * (1 + (math.random() * 2 - 1) * j))
end

do
    local now = os.time()
    for id = 1, V.RowCount do
        Rows[id] = {
            readyAt = math.random() < 0.5 and now or (now + math.random(60, V.pick.regrowMinutes * 60)),
            pest = VF.Chance(V.pick.pestChance),
            pruned = false,
        }
    end
end

local function rowStatus(r, now)
    now = now or os.time()
    if r.readyAt > now then return 'growing' end
    if now > r.readyAt + V.pick.overripeMinutes * 60 then return 'overripe' end
    return 'ripe'
end

local function rowLocked(r, src)
    return r.lockBy ~= nil and r.lockBy ~= src and GetGameTimer() < (r.lockUntil or 0)
end

local function unlockRowsOf(src)
    for _, r in pairs(Rows) do
        if r.lockBy == src then r.lockBy = nil; r.lockUntil = nil end
    end
end

-- ---------------------------------------------------------------------------
--  Shared helpers
-- ---------------------------------------------------------------------------
local function levelOf(src)
    return VF.Level(src, V.career, V.levels)
end

local function gradeOfScore(q)
    for _, g in ipairs(V.grades) do
        if q >= g.min then return g end
    end
    return V.grades[#V.grades]
end

local function gradeIndex(key)
    for i, g in ipairs(V.grades) do
        if g.key == key then return i end
    end
    return nil
end

local function citizenId(src)
    local P = VF.QBCore.Functions.GetPlayer(src)
    return P and P.PlayerData.citizenid or nil
end

--- Worker + on foot + near a station. Returns Player, station | nil, message
local function atStation(src, key)
    local P, msg = VF.GetWorker(src, V.job)
    if not P then return nil, msg end
    if not VF.OnFoot(src) then return nil, MSG.tooFar end
    local st = V.stations[key]
    if not st or not VF.Near(src, st.coords, st.radius) then return nil, MSG.tooFar end
    return P, st
end

local function atRow(src, id)
    local P, msg = VF.GetWorker(src, V.job)
    if not P then return nil, msg end
    if not VF.OnFoot(src) then return nil, MSG.tooFar end
    id = math.floor(tonumber(id) or 0)
    local pt = V.RowPoints[id]
    if not pt or not Rows[id] then return nil, MSG.error end
    if not VF.Near(src, pt, V.rowRadius) then return nil, MSG.tooFar end
    return P, id, pt
end

local demandCache = { day = nil, value = 1.0 }
local function demand()
    local day = VF.Today()
    if demandCache.day ~= day then
        local rnd = VF.Seeded(day .. '|vbrp-farming|demand')
        demandCache.day = day
        demandCache.value = V.market.demandMin + rnd() * (V.market.demandMax - V.market.demandMin)
    end
    return demandCache.value
end

local contractCache = { day = nil, list = nil }
local function contracts()
    local day = VF.Today()
    if contractCache.day ~= day then
        local rnd = VF.Seeded(day .. '|vbrp-farming|contracts')
        local C = V.market.contracts
        local list = {}
        for i = 1, C.count do
            local gkey = C.grades[math.floor(rnd() * #C.grades) + 1]
            local qty = C.qty.min + math.floor(rnd() * (C.qty.max - C.qty.min + 1))
            local mult = C.priceMult.min + rnd() * (C.priceMult.max - C.priceMult.min)
            local rest = C.restaurants[math.floor(rnd() * #C.restaurants) + 1]
            local g = V.grades[gradeIndex(gkey) or #V.grades]
            list[i] = { idx = i, grade = g.key, gradeLabel = g.label, qty = qty, mult = mult, restaurant = rest, unitBase = math.floor(g.price * mult + 0.5) }
        end
        contractCache.day, contractCache.list = day, list
        for i = 1, #list do
            MySQL.insert.await('INSERT IGNORE INTO vbrp_winery_contracts (`day`, `idx`, `fulfilled`) VALUES (?, ?, 0)', { day, i })
        end
        MySQL.query.await('DELETE FROM vbrp_winery_contracts WHERE `day` < DATE_SUB(?, INTERVAL 7 DAY)', { day })
    end
    return contractCache.list
end

local function contractFulfilled(idx)
    local row = MySQL.single.await('SELECT fulfilled FROM vbrp_winery_contracts WHERE `day` = ? AND `idx` = ?', { VF.Today(), idx })
    return row and tonumber(row.fulfilled) or 0
end

local function grapeCounts(src)
    return VF.Count(src, V.items.grapePrime), VF.Count(src, V.items.grapeStd)
end

local function batchStatus(b, now)
    if b.status == 'pressed' then
        if now - b.pressed_at > V.cellar.pressedSpoilMinutes * 60 then return 'lost' end
        return 'pressed'
    elseif b.status == 'fermenting' then
        if not b.ready_at or now < b.ready_at then return 'fermenting', b.quality end
        local overdue = now - b.ready_at
        local grace = V.cellar.graceMinutes * 60
        local steps = 0
        if overdue > grace then steps = 1 + math.floor((overdue - grace) / (V.cellar.decayStepMinutes * 60)) end
        local q = b.quality - steps * V.cellar.decayPerStep
        if q < V.cellar.vinegarBelow then return 'lost' end
        return 'ready', q
    end
    return 'busy'
end

local function activeBatchCount(cid)
    return tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM vbrp_winery_batches WHERE citizenid = ? AND status IN ('pressed','fermenting','bottling')", { cid })) or 0
end

local function wineCounts(src)
    local t = {}
    for _, g in ipairs(V.grades) do t[g.key] = VF.Count(src, V.items.wine[g.key]) end
    return t
end

--- Sale plan for the bottles the player carries: highest grade first, bounded by maxPerSale and the hourly allowance.
local function sellPlan(src, cid, lv)
    local mult = VF.PayMult(src, V.career)
    local dem = demand()
    local capLeft = VF.CapLeft(cid, CAREER_BUCKET, lv.hourlyCap)
    local remaining = V.market.maxPerSale
    local have = wineCounts(src)
    local plan, total, pay = {}, 0, 0
    for _, g in ipairs(V.grades) do
        local unit = math.max(1, VF.Round(g.price * dem * mult))
        local k = math.min(have[g.key] or 0, remaining, math.floor(capLeft / unit))
        if k > 0 then
            plan[#plan + 1] = { key = g.key, label = g.label, count = k, unit = unit }
            remaining = remaining - k
            capLeft = capLeft - k * unit
            total = total + k
            pay = pay + k * unit
        end
    end
    return plan, total, pay
end

local function maybeBreakShears(src)
    if VF.Chance(V.pick.shearsBreakChance) and VF.Take(src, V.items.shears, 1, 'vineyard-shears-broke') then
        VF.Notify(src, 'Your pruning shears broke.', 'error')
    end
end

local function idle(src) TriggerClientEvent('vbrp-farming:client:idle', src) end

local function reject(src, msg)
    if msg then VF.Notify(src, msg, 'error') end
    idle(src)
end

-- ---------------------------------------------------------------------------
--  BEGIN handlers: validate, return a spec { duration, label, anim, extra, skill, lock }  or  nil, message
-- ---------------------------------------------------------------------------
local Begin = {}

local function toolsOk(src)
    if not VF.Has(src, V.items.shears, 1) then return false, 'You need pruning shears.' end
    return true
end

Begin.v_pick = function(src, arg)
    local P, id = atRow(src, arg)
    if not P then return nil, id end
    local r = Rows[id]
    if rowLocked(r, src) then return nil, 'Somebody else is working this row.' end
    local st = rowStatus(r)
    if st == 'growing' then return nil, 'The grapes on this row are not ripe yet.' end
    local ok, m = toolsOk(src); if not ok then return nil, m end
    if not VF.Has(src, V.items.basket, 1) then return nil, 'You need a harvest basket.' end
    local _, lv = levelOf(src)
    local p, s = grapeCounts(src)
    if p + s >= lv.basket then return nil, 'Your basket is full. Take the grapes to the press.' end
    if VF.RateLimited(src, 'v_pick', V.pick.cooldownMs) then return nil, MSG.tooSoon end
    return {
        duration = math.random(V.pick.durationMs.min, V.pick.durationMs.max),
        label = 'Picking grapes...', anim = 'pick', extra = { row = id },
        skill = Config.SkillCheck.enabled and VF.Chance(V.pick.skillCheckChance),
        lock = function() if rowLocked(r, src) then return false end r.lockBy = src r.lockUntil = GetGameTimer() + V.pick.durationMs.max + 30000 return true end,
    }
end

Begin.v_prune = function(src, arg)
    local P, id = atRow(src, arg)
    if not P then return nil, id end
    local r = Rows[id]
    if rowLocked(r, src) then return nil, 'Somebody else is working this row.' end
    if rowStatus(r) ~= 'growing' then return nil, 'Only a regrowing row can be pruned.' end
    if r.pruned then return nil, 'This row was already pruned this season.' end
    local ok, m = toolsOk(src); if not ok then return nil, m end
    if VF.RateLimited(src, 'v_prune', V.pick.cooldownMs) then return nil, MSG.tooSoon end
    return {
        duration = V.prune.durationMs, label = 'Pruning vines...', anim = 'prune', extra = { row = id },
        lock = function() if rowLocked(r, src) then return false end r.lockBy = src r.lockUntil = GetGameTimer() + V.prune.durationMs + 30000 return true end,
    }
end

Begin.v_pest = function(src, arg)
    local P, id = atRow(src, arg)
    if not P then return nil, id end
    local r = Rows[id]
    if rowLocked(r, src) then return nil, 'Somebody else is working this row.' end
    if rowStatus(r) == 'growing' and not r.pest then return nil, 'Nothing to treat here yet.' end
    if not VF.Has(src, V.items.spray, 1) then return nil, 'You need vine pest spray.' end
    if VF.RateLimited(src, 'v_pest', V.pick.cooldownMs) then return nil, MSG.tooSoon end
    return {
        duration = V.pest.durationMs, label = 'Treating vines...', anim = 'inspect', extra = { row = id },
        lock = function() if rowLocked(r, src) then return false end r.lockBy = src r.lockUntil = GetGameTimer() + V.pest.durationMs + 30000 return true end,
    }
end

Begin.v_press = function(src)
    local P, st = atStation(src, 'press')
    if not P then return nil, st end
    local cid = P.PlayerData.citizenid
    local _, lv = levelOf(src)
    local p, s = grapeCounts(src)
    local n = math.min(p + s, V.press.maxGrapes)
    if n < V.press.minGrapes then return nil, ('You need at least %d grapes.'):format(V.press.minGrapes) end
    if activeBatchCount(cid) >= lv.tanks then return nil, 'All your fermentation tanks are in use.' end
    if VF.RateLimited(src, 'v_press', V.press.cooldownMs) then return nil, MSG.tooSoon end
    return { duration = V.press.baseMs + n * V.press.perGrapeMs, label = 'Pressing grapes...', anim = 'press', extra = {} }
end

local function ownBatch(cid, id)
    id = math.floor(tonumber(id) or 0)
    if id <= 0 then return nil end
    return MySQL.single.await('SELECT id, quality, bottles, status, pressed_at, ready_at FROM vbrp_winery_batches WHERE id = ? AND citizenid = ?', { id, cid })
end

Begin.v_yeast = function(src, arg)
    local P, st = atStation(src, 'tanks')
    if not P then return nil, st end
    local b = ownBatch(P.PlayerData.citizenid, arg)
    if not b then return nil, MSG.error end
    if batchStatus(b, os.time()) ~= 'pressed' then return nil, 'This batch cannot take yeast.' end
    if not VF.Has(src, V.items.yeast, 1) then return nil, 'You need wine yeast.' end
    if VF.RateLimited(src, 'v_cellar', V.cellar.cooldownMs) then return nil, MSG.tooSoon end
    return { duration = V.cellar.yeastMs, label = 'Adding yeast...', anim = 'pour', extra = { batch = b.id } }
end

Begin.v_bottle = function(src, arg)
    local P, st = atStation(src, 'tanks')
    if not P then return nil, st end
    local b = ownBatch(P.PlayerData.citizenid, arg)
    if not b then return nil, MSG.error end
    local status = batchStatus(b, os.time())
    if status ~= 'ready' then return nil, 'This batch is not ready to bottle.' end
    if not VF.Has(src, V.items.bottle, b.bottles) then return nil, ('You need %d empty wine bottles.'):format(b.bottles) end
    if VF.RateLimited(src, 'v_cellar', V.cellar.cooldownMs) then return nil, MSG.tooSoon end
    return {
        duration = V.cellar.bottleBaseMs + b.bottles * V.cellar.bottlePerBottleMs,
        label = 'Bottling wine...', anim = 'pour', extra = { batch = b.id },
    }
end

Begin.v_sell = function(src)
    local P, st = atStation(src, 'buyer')
    if not P then return nil, st end
    local _, lv = levelOf(src)
    local plan, total = sellPlan(src, P.PlayerData.citizenid, lv)
    if total <= 0 then
        if VF.CapLeft(P.PlayerData.citizenid, CAREER_BUCKET, lv.hourlyCap) <= 0 then return nil, 'The buyer has no more budget for you this hour.' end
        return nil, 'You have no wine to sell.'
    end
    if VF.RateLimited(src, 'v_sell', 1500) then return nil, MSG.tooSoon end
    return { duration = V.market.sellBaseMs + total * V.market.sellPerBottleMs, label = 'Selling wine...', anim = 'handover', extra = {} }
end

Begin.v_contract = function(src, arg)
    local P, st = atStation(src, 'buyer')
    if not P then return nil, st end
    local idx = math.floor(tonumber(arg) or 0)
    local c = contracts()[idx]
    if not c then return nil, MSG.error end
    if contractFulfilled(idx) >= c.qty then return nil, 'That contract is already fulfilled.' end
    local gi = gradeIndex(c.grade)
    local owned = 0
    for i = gi, 1, -1 do owned = owned + VF.Count(src, V.items.wine[V.grades[i].key]) end
    if owned <= 0 then return nil, ('You need %s grade or better wine.'):format(c.gradeLabel) end
    local _, lv = levelOf(src)
    if VF.CapLeft(P.PlayerData.citizenid, CAREER_BUCKET, lv.hourlyCap) <= 0 then return nil, 'The buyer has no more budget for you this hour.' end
    if VF.RateLimited(src, 'v_contract', 1500) then return nil, MSG.tooSoon end
    local n = math.min(owned, c.qty, V.market.maxPerSale)
    return { duration = V.market.sellBaseMs + n * V.market.sellPerBottleMs, label = 'Delivering wine...', anim = 'handover', extra = { idx = idx } }
end

RegisterNetEvent('vbrp-farming:vineyard:begin', function(action, arg)
    local src = source
    if type(action) ~= 'string' or not Begin[action] then return end
    if VF.RateLimited(src, 'vbegin', V.rateMs) then return idle(src) end
    if VF.ActiveFor(src) then return reject(src, MSG.busy) end
    local ok, spec, msg = pcall(Begin[action], src, arg)
    if not ok then
        print(('^1[vbrp-farming] begin %s failed: %s^0'):format(action, tostring(spec)))
        return reject(src, MSG.error)
    end
    if not spec then return reject(src, msg) end
    local nonce, why = VF.IssueNonce(src, action, spec.duration, spec.extra)
    if not nonce then return reject(src, why) end
    if spec.lock and not spec.lock() then
        VF.ClearActive(src)
        return reject(src, 'Somebody else is working this row.')
    end
    local entry = VF.ActiveFor(src)
    if entry then entry.extra.skill = spec.skill and true or false end
    TriggerClientEvent('vbrp-farming:client:start', src, nonce, spec.label, spec.duration, spec.anim, spec.skill and true or false)
end)

-- ---------------------------------------------------------------------------
--  FINISHERS (re-validate everything; the nonce was already consumed by the core)
-- ---------------------------------------------------------------------------
local function reg(action, fn)
    VF.Finishers[action] = function(src, entry, skill)
        local ok, err = pcall(fn, src, entry, skill)
        idle(src)
        if not ok then error(err, 0) end
    end
end

VF.Cancelers.v_pick  = function(src) unlockRowsOf(src) end
VF.Cancelers.v_prune = VF.Cancelers.v_pick
VF.Cancelers.v_pest  = VF.Cancelers.v_pick

reg('v_pick', function(src, entry, skill)
    local id = entry.extra.row
    local P, rid, pt = atRow(src, id)
    local r = Rows[id]
    if not P then if r and r.lockBy == src then r.lockBy = nil end return VF.Notify(src, rid or MSG.error, 'error') end
    local function release() if r.lockBy == src then r.lockBy = nil; r.lockUntil = nil end end
    if r.lockBy ~= src then return VF.Notify(src, MSG.error, 'error') end
    local st = rowStatus(r)
    if st == 'growing' then release(); return VF.Notify(src, 'The grapes on this row are not ripe.', 'error') end
    if not VF.Has(src, V.items.shears, 1) or not VF.Has(src, V.items.basket, 1) then release(); return VF.Notify(src, 'You lost your tools.', 'error') end
    local lvl, lv = levelOf(src)
    local p, s = grapeCounts(src)
    local room = lv.basket - (p + s)
    if room <= 0 then release(); return VF.Notify(src, 'Your basket is full.', 'error') end

    local yield = VF.RandInt(V.pick.yield.min, V.pick.yield.max)
    if st == 'overripe' then yield = math.max(1, math.floor(yield * V.pick.overripeYieldMult)) end
    if r.pest then yield = math.max(1, math.floor(yield * V.pick.pestYieldMult)) end
    yield = math.min(yield, room)

    local primeChance = 0
    if st ~= 'overripe' then
        primeChance = V.pick.primeBase + lv.primeBonus
        if r.pruned then primeChance = primeChance + V.pick.primePruned end
        if skill and entry.extra.skill then primeChance = primeChance + V.pick.primeSkill end
        primeChance = VF.Clamp(primeChance, 0, V.pick.primeMax)
    end
    local nP = 0
    for _ = 1, yield do if VF.Chance(primeChance) then nP = nP + 1 end end
    local nS = yield - nP

    if nP > 0 and not VF.CanCarry(src, V.items.grapePrime, nP) then release(); return VF.Notify(src, MSG.noRoom, 'error') end
    if nS > 0 and not VF.CanCarry(src, V.items.grapeStd, nS) then release(); return VF.Notify(src, MSG.noRoom, 'error') end
    if nP > 0 and not VF.Give(src, V.items.grapePrime, nP, 'vineyard-pick') then release(); return VF.Notify(src, MSG.noRoom, 'error') end
    if nS > 0 and not VF.Give(src, V.items.grapeStd, nS, 'vineyard-pick') then
        if nP > 0 then VF.Take(src, V.items.grapePrime, nP, 'vineyard-pick-rollback') end
        release(); return VF.Notify(src, MSG.noRoom, 'error')
    end

    r.readyAt = os.time() + regrowSeconds()
    r.pest = VF.Chance(V.pick.pestChance)
    r.pruned = false
    release()
    VF.AddXP(src, V.career, V.xp.pick + (nP > 0 and V.xp.pickPrimeBonus or 0))
    VF.Notify(src, ('Picked %d bunches (%d prime).'):format(yield, nP), 'success')
    maybeBreakShears(src)
end)

reg('v_prune', function(src, entry)
    local id = entry.extra.row
    local P = atRow(src, id)
    local r = Rows[id]
    local function release() if r and r.lockBy == src then r.lockBy = nil; r.lockUntil = nil end end
    if not P then release(); return VF.Notify(src, MSG.tooFar, 'error') end
    if r.lockBy ~= src or rowStatus(r) ~= 'growing' or r.pruned then release(); return VF.Notify(src, MSG.error, 'error') end
    if not VF.Has(src, V.items.shears, 1) then release(); return VF.Notify(src, 'You need pruning shears.', 'error') end
    r.pruned = true
    release()
    local _, lv = levelOf(src)
    local paid = VF.PayCapped(src, P.PlayerData.citizenid, CAREER_BUCKET, lv.hourlyCap, V.prune.pay * VF.PayMult(src, V.career), 'vineyard-prune')
    VF.AddXP(src, V.career, V.prune.xp)
    VF.Notify(src, paid > 0 and ('Pruned. Earned $%d.'):format(paid) or 'Pruned. (hourly pay limit reached)', 'success')
    maybeBreakShears(src)
end)

reg('v_pest', function(src, entry)
    local id = entry.extra.row
    local P = atRow(src, id)
    local r = Rows[id]
    local function release() if r and r.lockBy == src then r.lockBy = nil; r.lockUntil = nil end end
    if not P then release(); return VF.Notify(src, MSG.tooFar, 'error') end
    if r.lockBy ~= src then release(); return VF.Notify(src, MSG.error, 'error') end
    if not VF.Take(src, V.items.spray, 1, 'vineyard-spray') then release(); return VF.Notify(src, 'You need vine pest spray.', 'error') end
    local infested = r.pest
    r.pest = false
    release()
    if infested then
        local _, lv = levelOf(src)
        local paid = VF.PayCapped(src, P.PlayerData.citizenid, CAREER_BUCKET, lv.hourlyCap, V.pest.pay * VF.PayMult(src, V.career), 'vineyard-pest')
        VF.AddXP(src, V.career, V.pest.xp)
        VF.Notify(src, paid > 0 and ('Pests cleared. Earned $%d.'):format(paid) or 'Pests cleared. (hourly pay limit reached)', 'success')
    else
        VF.AddXP(src, V.career, V.pest.xpClean)
        VF.Notify(src, 'The vines were healthy.', 'primary')
    end
end)

reg('v_press', function(src)
    local P = atStation(src, 'press')
    if not P then return VF.Notify(src, MSG.tooFar, 'error') end
    local cid = P.PlayerData.citizenid
    local lvl, lv = levelOf(src)
    if activeBatchCount(cid) >= lv.tanks then return VF.Notify(src, 'All your fermentation tanks are in use.', 'error') end
    local p, s = grapeCounts(src)
    local takeP = math.min(p, V.press.maxGrapes)
    local takeS = math.min(s, V.press.maxGrapes - takeP)
    local n = takeP + takeS
    if n < V.press.minGrapes then return VF.Notify(src, ('You need at least %d grapes.'):format(V.press.minGrapes), 'error') end
    if takeP > 0 and not VF.Take(src, V.items.grapePrime, takeP, 'vineyard-press') then return VF.Notify(src, MSG.error, 'error') end
    if takeS > 0 and not VF.Take(src, V.items.grapeStd, takeS, 'vineyard-press') then
        if takeP > 0 then VF.Give(src, V.items.grapePrime, takeP, 'vineyard-press-rollback') end
        return VF.Notify(src, MSG.error, 'error')
    end
    if VF.Chance(lv.contamination) then
        VF.AddXP(src, V.career, V.xp.contaminated)
        return VF.Notify(src, 'The batch was contaminated and had to be thrown away.', 'error')
    end
    local q = V.press.qualityBase + 62 * (takeP / n) + (lvl - 1) * V.press.qualityPerLevel + VF.RandInt(-V.press.qualityVariance, V.press.qualityVariance)
    q = VF.Clamp(math.floor(q + 0.5), 0, 100)
    local bottles = math.floor(n / V.press.grapesPerBottle)
    local id = MySQL.insert.await('INSERT INTO vbrp_winery_batches (citizenid, quality, bottles, status, pressed_at) VALUES (?, ?, ?, ?, ?)', { cid, q, bottles, 'pressed', os.time() })
    if not id then
        if takeP > 0 then VF.Give(src, V.items.grapePrime, takeP, 'vineyard-press-rollback') end
        if takeS > 0 then VF.Give(src, V.items.grapeStd, takeS, 'vineyard-press-rollback') end
        return VF.Notify(src, MSG.error, 'error')
    end
    VF.AddXP(src, V.career, V.xp.press)
    VF.Notify(src, ('Pressed %d grapes into %d bottles of must. Add yeast at the tanks.'):format(n, bottles), 'success')
end)

reg('v_yeast', function(src, entry)
    local P = atStation(src, 'tanks')
    if not P then return VF.Notify(src, MSG.tooFar, 'error') end
    local cid = P.PlayerData.citizenid
    local _, lv = levelOf(src)
    local now = os.time()
    local mins = V.cellar.fermentMinutes * lv.fermentMult * (1 + (math.random() * 2 - 1) * V.cellar.fermentJitter)
    local readyAt = now + math.floor(mins * 60)
    local changed = MySQL.update.await(
        "UPDATE vbrp_winery_batches SET status = 'fermenting', ready_at = ? WHERE id = ? AND citizenid = ? AND status = 'pressed' AND pressed_at >= ?",
        { readyAt, entry.extra.batch, cid, now - V.cellar.pressedSpoilMinutes * 60 })
    if changed ~= 1 then return VF.Notify(src, 'This batch cannot take yeast.', 'error') end
    if not VF.Take(src, V.items.yeast, 1, 'vineyard-yeast') then
        MySQL.update.await("UPDATE vbrp_winery_batches SET status = 'pressed', ready_at = NULL WHERE id = ? AND status = 'fermenting'", { entry.extra.batch })
        return VF.Notify(src, 'You need wine yeast.', 'error')
    end
    VF.AddXP(src, V.career, V.xp.ferment)
    VF.Notify(src, ('Fermentation started. Ready in about %d minutes.'):format(math.ceil(mins)), 'success')
end)

reg('v_bottle', function(src, entry)
    local P = atStation(src, 'tanks')
    if not P then return VF.Notify(src, MSG.tooFar, 'error') end
    local cid = P.PlayerData.citizenid
    local b = ownBatch(cid, entry.extra.batch)
    if not b then return VF.Notify(src, MSG.error, 'error') end
    local now = os.time()
    local status, q = batchStatus(b, now)
    if status == 'lost' then
        MySQL.update.await("DELETE FROM vbrp_winery_batches WHERE id = ? AND citizenid = ?", { b.id, cid })
        return VF.Notify(src, 'The batch spoiled and was thrown away.', 'error')
    end
    if status ~= 'ready' then return VF.Notify(src, 'This batch is not ready.', 'error') end
    local grade = gradeOfScore(q)
    local wineItem = V.items.wine[grade.key]
    if not VF.Has(src, V.items.bottle, b.bottles) then return VF.Notify(src, 'You need empty wine bottles.', 'error') end
    if not VF.CanCarry(src, wineItem, b.bottles) then return VF.Notify(src, MSG.noRoom, 'error') end
    local claimed = MySQL.update.await("UPDATE vbrp_winery_batches SET status = 'bottling' WHERE id = ? AND citizenid = ? AND status = 'fermenting' AND ready_at <= ?", { b.id, cid, now })
    if claimed ~= 1 then return VF.Notify(src, MSG.error, 'error') end
    local function revert() MySQL.update.await("UPDATE vbrp_winery_batches SET status = 'fermenting' WHERE id = ? AND status = 'bottling'", { b.id }) end
    if not VF.Take(src, V.items.bottle, b.bottles, 'vineyard-bottle') then revert(); return VF.Notify(src, 'You need empty wine bottles.', 'error') end
    if not VF.Give(src, wineItem, b.bottles, 'vineyard-bottle') then
        VF.Give(src, V.items.bottle, b.bottles, 'vineyard-bottle-rollback')
        revert()
        return VF.Notify(src, MSG.noRoom, 'error')
    end
    MySQL.update.await('DELETE FROM vbrp_winery_batches WHERE id = ? AND citizenid = ?', { b.id, cid })
    local xp = V.xp.bottlePer * b.bottles
    if grade.key == 'fine' then xp = xp + V.xp.bottleFineBonus elseif grade.key == 'reserve' then xp = xp + V.xp.bottleReserveBonus end
    VF.AddXP(src, V.career, xp)
    VF.Notify(src, ('Bottled %d x %s (%s).'):format(b.bottles, VF.QBCore.Shared.Items[wineItem] and VF.QBCore.Shared.Items[wineItem].label or wineItem, grade.label), 'success')
end)

reg('v_sell', function(src)
    local P = atStation(src, 'buyer')
    if not P then return VF.Notify(src, MSG.tooFar, 'error') end
    local cid = P.PlayerData.citizenid
    local _, lv = levelOf(src)
    local plan = sellPlan(src, cid, lv)
    local sold, pay = 0, 0
    for _, e in ipairs(plan) do
        if VF.Take(src, V.items.wine[e.key], e.count, 'vineyard-sell') then
            sold = sold + e.count
            pay = pay + e.count * e.unit
        end
    end
    if sold <= 0 then return VF.Notify(src, 'You have no wine to sell.', 'error') end
    local paid = VF.PayCapped(src, cid, CAREER_BUCKET, lv.hourlyCap, pay, 'vineyard-sell')
    VF.AddXP(src, V.career, V.market.xpPerBottle * sold)
    VF.Notify(src, ('Sold %d bottles for $%d.'):format(sold, paid), paid > 0 and 'success' or 'error')
end)

reg('v_contract', function(src, entry)
    local P = atStation(src, 'buyer')
    if not P then return VF.Notify(src, MSG.tooFar, 'error') end
    local cid = P.PlayerData.citizenid
    local c = contracts()[entry.extra.idx]
    if not c then return VF.Notify(src, MSG.error, 'error') end
    local _, lv = levelOf(src)
    local mult = VF.PayMult(src, V.career)
    local unit = math.max(1, VF.Round(c.unitBase * mult))
    local capLeft = VF.CapLeft(cid, CAREER_BUCKET, lv.hourlyCap)
    local remaining = c.qty - contractFulfilled(c.idx)
    local gi = gradeIndex(c.grade)
    local owned = 0
    for i = gi, 1, -1 do owned = owned + VF.Count(src, V.items.wine[V.grades[i].key]) end
    local k = math.min(remaining, owned, V.market.maxPerSale, math.floor(capLeft / unit))
    if k <= 0 then return VF.Notify(src, 'Nothing to deliver right now.', 'error') end
    local day = VF.Today()
    local claimed = MySQL.update.await('UPDATE vbrp_winery_contracts SET fulfilled = fulfilled + ? WHERE `day` = ? AND `idx` = ? AND fulfilled + ? <= ?', { k, day, c.idx, k, c.qty })
    if claimed ~= 1 then return VF.Notify(src, 'That contract was just fulfilled.', 'error') end
    -- take the lowest eligible grade first
    local taken, left = 0, k
    for i = gi, 1, -1 do
        if left <= 0 then break end
        local item = V.items.wine[V.grades[i].key]
        local n = math.min(left, VF.Count(src, item))
        if n > 0 and VF.Take(src, item, n, 'vineyard-contract') then taken = taken + n; left = left - n end
    end
    if taken < k then
        MySQL.update.await('UPDATE vbrp_winery_contracts SET fulfilled = GREATEST(fulfilled - ?, 0) WHERE `day` = ? AND `idx` = ?', { k - taken, day, c.idx })
    end
    if taken <= 0 then return VF.Notify(src, 'Nothing to deliver right now.', 'error') end
    local paid = VF.PayCapped(src, cid, CAREER_BUCKET, lv.hourlyCap, taken * unit, 'vineyard-contract')
    VF.AddXP(src, V.career, V.market.xpContractBottle * taken)
    VF.Notify(src, ('Delivered %d bottles to %s for $%d.'):format(taken, c.restaurant, paid), paid > 0 and 'success' or 'error')
end)

-- ---------------------------------------------------------------------------
--  Info callback (menus) and shop purchase
-- ---------------------------------------------------------------------------
VF.Callback('vbrp-farming:cb:vineyardInfo', function(src, station)
    if type(station) ~= 'string' or not V.stations[station] then return false, MSG.error end
    if VF.RateLimited(src, 'v_info', 400) then return false, MSG.tooSoon end
    local P, st = atStation(src, station)
    if not P then return false, st end
    local cid = P.PlayerData.citizenid
    local lvl, lv = levelOf(src)
    local info = { title = lv.title, level = lvl }

    if station == 'press' then
        local p, s = grapeCounts(src)
        info.prime, info.std = p, s
        info.min, info.max = V.press.minGrapes, V.press.maxGrapes
        info.tanksUsed, info.tanks = activeBatchCount(cid), lv.tanks
        info.basket = lv.basket
    elseif station == 'tanks' then
        local rows = MySQL.query.await("SELECT id, quality, bottles, status, pressed_at, ready_at FROM vbrp_winery_batches WHERE citizenid = ? AND status IN ('pressed','fermenting') ORDER BY id", { cid }) or {}
        local now = os.time()
        local list = {}
        for _, b in ipairs(rows) do
            local status, q = batchStatus(b, now)
            if status == 'lost' then
                MySQL.update.await('DELETE FROM vbrp_winery_batches WHERE id = ? AND citizenid = ?', { b.id, cid })
            else
                local e = { id = b.id, bottles = b.bottles, status = status }
                if status == 'fermenting' then e.remaining = (b.ready_at or now) - now end
                if status == 'ready' then e.grade = gradeOfScore(q).label end
                if status == 'pressed' then e.spoilIn = math.max(0, b.pressed_at + V.cellar.pressedSpoilMinutes * 60 - now) end
                list[#list + 1] = e
            end
        end
        info.batches = list
    elseif station == 'shop' then
        local items = {}
        for _, e in ipairs(V.shop) do items[#items + 1] = { item = e.item, label = e.label, price = e.price, max = e.max } end
        info.items = items
    elseif station == 'buyer' then
        local dem = demand()
        local mult = VF.PayMult(src, V.career)
        info.demand = dem
        info.capLeft = VF.CapLeft(cid, CAREER_BUCKET, lv.hourlyCap)
        local have = wineCounts(src)
        local grades = {}
        for _, g in ipairs(V.grades) do
            grades[#grades + 1] = { key = g.key, label = g.label, have = have[g.key] or 0, unit = math.max(1, VF.Round(g.price * dem * mult)) }
        end
        info.grades = grades
        local cs = {}
        for _, c in ipairs(contracts()) do
            cs[#cs + 1] = { idx = c.idx, restaurant = c.restaurant, grade = c.gradeLabel, remaining = math.max(0, c.qty - contractFulfilled(c.idx)), unit = math.max(1, VF.Round(c.unitBase * mult)) }
        end
        info.contracts = cs
    end
    return true, info
end)

VF.Callback('vbrp-farming:cb:vineyardBuy', function(src, item, qty)
    if type(item) ~= 'string' or not VF.Finite(qty) then return false, MSG.error end
    if VF.RateLimited(src, 'v_buy', 500) then return false, MSG.tooSoon end
    local P, st = atStation(src, 'shop')
    if not P then return false, st end
    local entry
    for _, e in ipairs(V.shop) do if e.item == item then entry = e break end end
    if not entry then return false, MSG.error end
    qty = math.floor(qty)
    if qty < 1 or qty > entry.max then return false, MSG.error end
    if item == V.items.basket and VF.Count(src, item) >= 1 then return false, 'You already own a basket.' end
    if not VF.CanCarry(src, item, qty) then return false, MSG.noRoom end
    local total = entry.price * qty
    if not VF.Charge(src, total, 'vineyard-shop') then return false, MSG.noMoney end
    if not VF.Give(src, item, qty, 'vineyard-shop') then
        local Pl = VF.QBCore.Functions.GetPlayer(src)
        if Pl then Pl.Functions.AddMoney('cash', total, 'vineyard-shop-refund') end
        return false, MSG.noRoom
    end
    return true, ('Bought %d x %s for $%d.'):format(qty, entry.label, total)
end)

-- ---------------------------------------------------------------------------
--  Housekeeping
-- ---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    unlockRowsOf(source)
end)

VF.WhenDbReady(function()
    contracts()
end)

CreateThread(function()
    while true do
        Wait(10 * 60 * 1000)
        if VF.DbReady then
            MySQL.update.await("DELETE FROM vbrp_winery_batches WHERE status = 'pressed' AND pressed_at < ?", { os.time() - (V.cellar.pressedSpoilMinutes + 60) * 60 })
        end
    end
end)
