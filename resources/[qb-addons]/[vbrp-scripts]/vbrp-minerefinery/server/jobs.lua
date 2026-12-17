-- ============================================================================
--  vbrp-minerefinery / server: processing stations (smelting, refining, gem cutting, jewelry, mining gear)
--  Flow: cb stationInfo -> event start (validates, reserves one job per player, returns nonce+duration)
--        -> client progress bar -> event finish (nonce + minimum elapsed + distance) -> inputs removed, outputs added
--        (rollback if anything fails).
-- ============================================================================
local QBCore = R.QBCore
local jobs = {} -- [src] = { nonce, station, recipe, qty, startedAt, duration, cid }

local function stationVec(st) return vector3(st.coords.x, st.coords.y, st.coords.z) end

local function makeNonce(src)
    return ('%d-%d-%d'):format(src, GetGameTimer(), math.random(100000, 999999))
end

local function wearOf(rec) return rec.tool and (rec.wear or Config.KitWear) or 0 end

local function kitState(src, toolName)
    local kit = R.Inv('GetItemByName', src, toolName)
    if not kit then return nil end
    local dur = kit.info and tonumber(kit.info.durability)
    if not dur then dur = Config.ToolDurability[toolName] or 100 end
    return kit, dur
end

local function chances(level, rec)
    local bonus = rec.bonus and math.min(Config.YieldBonus.cap, level * Config.YieldBonus.perLevel) or 0
    local flaw = rec.flaw and math.max(Config.Flaw.floor, rec.flaw - level * Config.Flaw.perLevel) or 0
    return bonus, flaw
end

local function duration(rec, qty)
    return math.min(Config.MaxJobSecs, rec.secs * qty) * 1000
end

-- ---------------------------------------------------------------------------
--  Info for the UI
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-refinery:cb:stationInfo', function(src, cb, key)
    local P = R.Player(src)
    if not P or not R.Ready or type(key) ~= 'string' then return cb({ ok = false, msg = 'Unavailable.' }) end
    local st = Config.Stations[key]
    if not st then R.Flag(src, 'bad_station', tostring(key), 1) return cb({ ok = false, msg = 'Unavailable.' }) end
    if not R.RateOk(src, 'info', 3, 6) then return cb({ ok = false, msg = 'Slow down.' }) end
    if not R.Near(src, st.coords, st.radius + 2.0) then return cb({ ok = false, msg = 'You are too far away.' }) end
    local prog = R.Progress(src, 'refining')
    local recipes = {}
    for rkey, rec in pairs(Config.Recipes) do
        if rec.station == key then
            local ins, outs, canMake = {}, {}, 99
            for item, n in pairs(rec.inputs) do
                local have = R.Count(src, item)
                ins[#ins + 1] = { item = item, label = R.Label(item), need = n, have = have }
                canMake = math.min(canMake, math.floor(have / n))
            end
            table.sort(ins, function(a, b) return a.item < b.item end)
            for item, n in pairs(rec.outputs) do outs[#outs + 1] = { item = item, label = R.Label(item), n = n } end
            local bonus, flaw = chances(prog.level, rec)
            local r = { key = rkey, label = rec.label, inputs = ins, outputs = outs, secs = rec.secs, level = rec.level, xp = rec.xp,
                locked = prog.level < rec.level, canMake = math.min(canMake, Config.MaxBatch),
                bonusPct = math.floor(bonus * 100 + 0.5), flawPct = math.floor(flaw * 100 + 0.5), gear = rec.gear or false, gem = rec.gem or false,
                sell = nil }
            if rec.tool then
                local kit, dur = kitState(src, rec.tool)
                r.tool = { item = rec.tool, label = R.Label(rec.tool), have = kit ~= nil, durability = kit and dur or 0, wear = wearOf(rec) }
            end
            local o = next(rec.outputs)
            if o and Config.Items[o] then r.sell = R.Price(o) end
            recipes[#recipes + 1] = r
        end
    end
    table.sort(recipes, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.label < b.label end)
    cb({ ok = true, mode = 'station', key = key, label = st.label, verb = st.verb, recipes = recipes, maxBatch = Config.MaxBatch,
        progress = prog, coins = tonumber(R.E('GetCoins', src)) or 0, busy = jobs[src] ~= nil })
end)

-- ---------------------------------------------------------------------------
--  Start
-- ---------------------------------------------------------------------------
local function idle(src) TriggerClientEvent('vbrp-refinery:client:idle', src) end

local function checkInputs(src, rec, qty)
    for item, n in pairs(rec.inputs) do
        if R.Count(src, item) < n * qty then return false, ('You need %dx %s.'):format(n * qty, R.Label(item)) end
    end
    if rec.tool then
        local kit, dur = kitState(src, rec.tool)
        if not kit then return false, ('You need a %s.'):format(R.Label(rec.tool)) end
        if dur < wearOf(rec) * qty then return false, ('Your %s is too worn for this batch.'):format(R.Label(rec.tool)) end
    end
    return true
end

RegisterNetEvent('vbrp-refinery:server:start', function(stationKey, recipeKey, qty)
    local src = source
    local P = R.Player(src)
    if not P or not R.Ready then return end
    if type(stationKey) ~= 'string' or type(recipeKey) ~= 'string' then R.Flag(src, 'start_types', 'bad arg types', 2) return idle(src) end
    if not R.RateOk(src, 'start', Config.StartRateLimit.window, Config.StartRateLimit.calls) then return idle(src) end
    local st, rec = Config.Stations[stationKey], Config.Recipes[recipeKey]
    if not st or not rec or rec.station ~= stationKey then R.Flag(src, 'start_bad_recipe', stationKey .. '/' .. recipeKey, 2) return idle(src) end
    qty = R.Int(qty, 1, Config.MaxBatch)
    if not qty then R.Flag(src, 'start_bad_qty', 'invalid quantity', 2) return idle(src) end
    if not R.Near(src, st.coords, st.radius) then
        R.Flag(src, 'start_far', stationKey, 2)
        R.Notify(src, 'error', st.label, 'You are too far from the station.')
        return idle(src)
    end
    local old = jobs[src]
    if old then
        if GetGameTimer() - old.startedAt > old.duration + 45000 then jobs[src] = nil
        else R.Notify(src, 'error', st.label, 'You are already working on something.') return idle(src) end
    end
    local meta = P.PlayerData.metadata or {}
    if meta.isdead or meta.inlaststand or meta.ishandcuffed then return idle(src) end
    local level = R.Level(src, 'refining')
    if level < rec.level then
        R.Notify(src, 'error', rec.label, ('Requires Refining level %d.'):format(rec.level))
        return idle(src)
    end
    local ok, msg = checkInputs(src, rec, qty)
    if not ok then R.Notify(src, 'error', rec.label, msg) return idle(src) end
    local dur = duration(rec, qty)
    local job = { nonce = makeNonce(src), station = stationKey, recipe = recipeKey, qty = qty, startedAt = GetGameTimer(),
        duration = dur, cid = P.PlayerData.citizenid }
    jobs[src] = job
    SetTimeout(dur + 90000, function() if jobs[src] == job then jobs[src] = nil end end)
    TriggerClientEvent('vbrp-refinery:client:start', src, job.nonce, ('%s x%d'):format(rec.label, qty), dur, st.anim or 'work')
end)

RegisterNetEvent('vbrp-refinery:server:cancel', function(nonce)
    local src = source
    local j = jobs[src]
    if j and type(nonce) == 'string' and j.nonce == nonce then jobs[src] = nil end
end)

AddEventHandler('playerDropped', function() jobs[source] = nil end)

-- ---------------------------------------------------------------------------
--  Finish
-- ---------------------------------------------------------------------------
local function giveBack(src, removed)
    for item, n in pairs(removed) do R.Inv('AddItem', src, item, n, false, false, 'vbrp-refinery:rollback') end
end

local function giveOutput(src, item, n, info)
    local def = QBCore.Shared.Items[item]
    if def and def.unique then
        for i = 1, n do
            local meta = info and { durability = info } or nil
            if not R.Inv('AddItem', src, item, 1, false, meta, 'vbrp-refinery') then return false, i - 1 end
        end
        return true, n
    end
    if not R.Inv('AddItem', src, item, n, false, false, 'vbrp-refinery') then return false, 0 end
    return true, n
end

local function execute(src, P, job)
    local rec, st = Config.Recipes[job.recipe], Config.Stations[job.station]
    local qty = job.qty
    local level = R.Level(src, 'refining')
    if level < rec.level then return false, 'Your level is too low.' end
    local ok, msg = checkInputs(src, rec, qty)
    if not ok then return false, msg end
    local kit, kitDur
    if rec.tool then kit, kitDur = kitState(src, rec.tool) end

    -- roll outcomes first (nothing touched yet)
    local bonusP, flawP = chances(level, rec)
    local succ, extra = 0, 0
    for _ = 1, qty do
        if rec.flaw and math.random() < flawP then
            -- flawed stone: lost
        else
            succ = succ + 1
            if rec.bonus and math.random() < bonusP then extra = extra + 1 end
        end
    end
    local flawed = qty - succ

    -- remove inputs
    local removed = {}
    for item, n in pairs(rec.inputs) do
        local need = n * qty
        if not R.Inv('RemoveItem', src, item, need, false, 'vbrp-refinery:' .. job.recipe) then
            giveBack(src, removed)
            return false, 'Could not take the materials.'
        end
        removed[item] = need
    end

    -- outputs (CanAddItem first, then AddItem; rollback on any failure)
    local added = {}
    local totalMult = succ + extra
    if totalMult > 0 then
        for item, n in pairs(rec.outputs) do
            local amt = n * totalMult
            local can = R.Inv('CanAddItem', src, item, amt)
            if can ~= true then
                for _, a in ipairs(added) do R.Inv('RemoveItem', src, a.item, a.n, false, 'vbrp-refinery:rollback') end
                giveBack(src, removed)
                return false, 'Your inventory is too full for the result.'
            end
            local dura = Config.ToolDurability[item]
            local gok, gave = giveOutput(src, item, amt, dura)
            if gave and gave > 0 then added[#added + 1] = { item = item, n = gave } end
            if not gok then
                for _, a in ipairs(added) do R.Inv('RemoveItem', src, a.item, a.n, false, 'vbrp-refinery:rollback') end
                giveBack(src, removed)
                return false, 'Your inventory is too full for the result.'
            end
        end
    end

    -- tool wear
    if kit then
        local newDur = kitDur - wearOf(rec) * qty
        if newDur <= 0 then
            R.Inv('RemoveItem', src, rec.tool, 1, kit.slot, 'vbrp-refinery:worn_out')
            R.Notify(src, 'info', R.Label(rec.tool), 'Your tool wore out and was discarded.')
        else
            local info = kit.info or {}
            info.durability = newDur
            R.Inv('SetItemData', src, rec.tool, 'info', info, kit.slot)
        end
    end

    -- progression
    local xpAmt = math.max(1, math.floor(rec.xp * (succ + 0.5 * flawed) + 0.5))
    local res = R.E('AwardXP', src, 'refining', xpAmt, 'refinery:' .. job.recipe)
    R.E('AwardRep', src, 'refining', 1, 'refinery:' .. job.recipe)
    R.E('AwardRep', src, 'mining', 1, 'refinery:' .. job.recipe)
    local gained = res and res.gained or xpAmt
    if rec.bar and totalMult > 0 then R.E('IncStat', src, 'refinery_bars', succ + extra) end
    if rec.gem and succ > 0 then R.E('IncStat', src, 'refinery_gems_cut', succ) end
    if not rec.bar and not rec.gem and succ > 0 then R.E('IncStat', src, 'refinery_crafted', succ) end

    -- feedback
    local outItem = next(rec.outputs)
    local label = R.Label(outItem)
    local line
    if flawed == qty then
        line = ('The stone cracked. No usable %s. +%d XP'):format(label, gained)
        R.Notify(src, 'error', rec.label, line)
    else
        line = ('%dx %s%s%s. +%d XP'):format(totalMult * (rec.outputs[outItem] or 1), label,
            extra > 0 and (' (%d bonus)'):format(extra) or '', flawed > 0 and (', %d flawed'):format(flawed) or '', gained)
        R.Notify(src, 'success', rec.label, line)
    end
    return true
end

RegisterNetEvent('vbrp-refinery:server:finish', function(nonce)
    local src = source
    local P = R.Player(src)
    if not P then return end
    local job = jobs[src]
    if not job or type(nonce) ~= 'string' or job.nonce ~= nonce then
        R.Flag(src, 'finish_nonce', 'finish without a valid job', 2)
        return idle(src)
    end
    jobs[src] = nil
    local elapsed = GetGameTimer() - job.startedAt
    if elapsed < job.duration * Config.JobSlackPct then
        R.Flag(src, 'finish_early', ('elapsed %dms of %dms (%s)'):format(elapsed, job.duration, job.recipe), 3)
        return idle(src)
    end
    if elapsed > job.duration + 120000 then
        R.Notify(src, 'error', 'Refinery', 'That job timed out.')
        return idle(src)
    end
    local st = Config.Stations[job.station]
    if P.PlayerData.citizenid ~= job.cid or not R.Near(src, st.coords, st.radius + 2.0) then
        R.Flag(src, 'finish_far', job.station, 2)
        R.Notify(src, 'error', st.label, 'You left the station.')
        return idle(src)
    end
    local ok, msg = execute(src, P, job)
    if not ok then R.Notify(src, 'error', Config.Recipes[job.recipe].label, msg or 'Failed.') end
    idle(src)
end)
