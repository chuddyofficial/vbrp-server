-- ============================================================================
--  vbrp-recycling  -  server. Everything authoritative: job state, searches, recipes, sale prices, payouts.
--  Action model (one active action per player): client asks to START, server validates and replies with a one-time
--  nonce + duration, client plays the progress bar and reports "finished" with the nonce; the server re-validates.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local J, AN = Config.Job, Config.Anti

VR = { QBCore = QBCore, Active = {} }
local nonceSeq = 0
local lastStart, localRate = {}, {}
local Cool = {}          -- [cid] = { [key] = os.time() }
local lastDumpster = {}  -- [cid] = os.time()
local depotPos = vec3(J.depot.coords.x, J.depot.coords.y, J.depot.coords.z)

local function dbg(...) if Config.Debug then print('^3[vbrp-recycling]^0', ...) end end

-- ---------------------------------------------------------------------------
--  helpers
-- ---------------------------------------------------------------------------
local function eco(name, ...)
    local args = table.pack(...)
    local ok, a, b, c = pcall(function()
        local e = exports[Config.Economy]
        return e[name](e, table.unpack(args, 1, args.n))
    end)
    if not ok then dbg('economy call failed', name, a) return nil end
    return a, b, c
end

local function flag(src, code, detail, sev) eco('Flag', src, 'recycling_' .. code, detail, sev or 1) end

local function rateOK(src, key, window, max)
    local r = eco('RateLimit', src, key, window, max)
    if r ~= nil then return r == true end
    local now, k = GetGameTimer(), tostring(src) .. key
    local fresh = {}
    for _, t in ipairs(localRate[k] or {}) do if now - t < window * 1000 then fresh[#fresh + 1] = t end end
    if #fresh >= max then localRate[k] = fresh return false end
    fresh[#fresh + 1] = now
    localRate[k] = fresh
    return true
end

local function toast(src, kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerClientEvent('vbrp:client:toast', src, kind, title, msg, ms or 5000)
    else
        TriggerClientEvent('QBCore:Notify', src, (title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or 'primary', ms or 5000)
    end
end

local function finite(n) return type(n) == 'number' and n == n and n > -math.huge and n < math.huge end

local function getPlayer(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

local function capable(Player, allowVehicle)
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return false end
    local ped = GetPlayerPed(Player.PlayerData.source)
    if not ped or ped == 0 then return false end
    if not allowVehicle and GetVehiclePedIsIn(ped, false) ~= 0 then return false end
    return true
end

local function near(src, coords, reach, ztol)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    local dx, dy = c.x - coords.x, c.y - coords.y
    if math.sqrt(dx * dx + dy * dy) > reach then return false end
    ztol = ztol or AN.zTolerance
    if math.abs(c.z - coords.z) > ztol then return false end
    if eco('NearCoords', src, coords, reach + ztol + 1.0) == false then return false end
    return true
end

local function level(src)
    local p = eco('GetProgress', src, Config.Track)
    return (p and tonumber(p.level)) or 0
end

local function onDuty(Player)
    local job = Player.PlayerData.job
    return job and job.name == J.name and job.onduty == true
end

local function inv() return exports['qb-inventory'] end
local function count(src, item)
    local ok, n = pcall(function() return inv():GetItemCount(src, item) end)
    return (ok and tonumber(n)) or 0
end
local function canAdd(src, item, amount)
    local ok, r = pcall(function() return inv():CanAddItem(src, item, amount) end)
    return ok and r == true
end
local function maxAddable(src, item, want)
    local def = QBCore.Shared.Items[item]
    if not def then return 0 end
    local n = want
    local okF, free = pcall(function() return inv():GetFreeWeight(src) end)
    if okF and tonumber(free) and (def.weight or 0) > 0 then n = math.min(n, math.floor(tonumber(free) / def.weight)) end
    while n > 0 and not canAdd(src, item, n) do n = n - 1 end
    return math.max(0, n)
end
local function addItem(src, item, amount, reason)
    local ok, r = pcall(function() return inv():AddItem(src, item, amount, false, false, reason or 'vbrp-recycling') end)
    return ok and r == true
end
local function removeItem(src, item, amount, reason)
    local ok, r = pcall(function() return inv():RemoveItem(src, item, amount, false, reason or 'vbrp-recycling') end)
    return ok and r == true
end

local function nameOf(Player)
    local ci = Player.PlayerData.charinfo
    return ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or Player.PlayerData.citizenid
end

local function gradeForLevel(lv)
    local g = 0
    for _, row in ipairs(J.grades) do if lv >= row[1] then g = row[2] end end
    return g
end

-- ---------------------------------------------------------------------------
--  actions (nonce)
-- ---------------------------------------------------------------------------
local function newNonce()
    nonceSeq = nonceSeq + 1
    return ('%x%06x%06x'):format(nonceSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end

local function expired(a) return GetGameTimer() > a.startedAt + a.duration + AN.nonceTtlExtraSec * 1000 end

local function getActive(src)
    local a = VR.Active[src]
    if a and expired(a) then VR.Active[src] = nil return nil end
    return a
end

local function canStart(src)
    if getActive(src) then return false end
    local now = GetGameTimer()
    if lastStart[src] and now - lastStart[src] < AN.startGapMs then return false end
    if not rateOK(src, 'recycling_start', AN.rateWindowSec, AN.rateMax) then return false end
    lastStart[src] = now
    return true
end

local function beginAction(src, kind, durationMs, extra)
    local a = extra or {}
    a.nonce, a.kind, a.startedAt, a.duration = newNonce(), kind, GetGameTimer(), durationMs
    VR.Active[src] = a
    return a
end

local function takeAction(src, nonce, kind)
    local a = VR.Active[src]
    if type(nonce) ~= 'string' or #nonce > 40 then flag(src, 'bad_nonce', 'type/length', 2) return nil end
    if not a or a.nonce ~= nonce or a.kind ~= kind then flag(src, 'nonce_mismatch', 'kind=' .. tostring(kind), 2) return nil end
    local elapsed = GetGameTimer() - a.startedAt
    if elapsed > a.duration + AN.nonceTtlExtraSec * 1000 then VR.Active[src] = nil return nil end
    if elapsed < a.duration * AN.minElapsedFactor then
        VR.Active[src] = nil
        flag(src, 'too_fast', ('kind=%s elapsed=%d need=%d'):format(kind, elapsed, a.duration), 2)
        return nil
    end
    VR.Active[src] = nil
    return a
end

local function idle(src) TriggerClientEvent('vbrp-recycling:client:idle', src) end

RegisterNetEvent('vbrp-recycling:server:cancel', function(nonce)
    local src = source
    local a = VR.Active[src]
    if a and type(nonce) == 'string' and a.nonce == nonce then VR.Active[src] = nil end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if Player and Player.PlayerData then
        Cool[Player.PlayerData.citizenid] = nil
        lastDumpster[Player.PlayerData.citizenid] = nil
    end
    VR.Active[src], lastStart[src] = nil, nil
end)

-- ---------------------------------------------------------------------------
--  drop rolling
-- ---------------------------------------------------------------------------
local function pickDrop(tbl, lv)
    local total, list = 0, {}
    for _, e in ipairs(tbl) do
        if lv >= (e.minLevel or 0) and QBCore.Shared.Items[e.item] then
            total = total + e.weight
            list[#list + 1] = e
        end
    end
    if total <= 0 then return nil end
    local roll = math.random() * total
    for _, e in ipairs(list) do
        roll = roll - e.weight
        if roll <= 0 then return e end
    end
    return list[#list]
end

local function cooldownLeft(cid, key, sec)
    local t = Cool[cid] and Cool[cid][key]
    if not t then return 0 end
    return math.max(0, sec - (os.time() - t))
end
local function setCooldown(cid, key)
    Cool[cid] = Cool[cid] or {}
    Cool[cid][key] = os.time()
end

local PointById = {}
for _, p in ipairs(Config.Points) do PointById[p.id] = p end

local function bucketOf(x, y) return ('d:%d:%d'):format(math.floor(x / 2.0), math.floor(y / 2.0)) end

-- ---------------------------------------------------------------------------
--  Search (pile / dumpster)
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-recycling:server:search', function(kind, ref)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if kind ~= 'pile' and kind ~= 'dumpster' then flag(src, 'bad_search_kind', tostring(kind):sub(1, 16), 2) return end
    if not canStart(src) then return idle(src) end
    local fail = function(msg) if msg then toast(src, 'error', 'Recycling', msg, 4000) end idle(src) end
    if not onDuty(Player) then return fail(Config.Text.notRecycler) end
    if not capable(Player, false) then return idle(src) end
    local cid = Player.PlayerData.citizenid
    local extra = { sub = kind }
    if kind == 'pile' then
        local pt = type(ref) == 'string' and PointById[ref]
        if not pt then flag(src, 'bad_point', tostring(ref):sub(1, 24), 2) return idle(src) end
        if not near(src, pt.coords, AN.pointReach) then flag(src, 'far_point', pt.id, 2) return fail(Config.Text.tooFar) end
        if cooldownLeft(cid, pt.id, AN.pointCooldownSec) > 0 then return fail(Config.Text.cooldown) end
        extra.point = pt
    else
        if type(ref) ~= 'table' or not finite(ref.x) or not finite(ref.y) or not finite(ref.z) then flag(src, 'bad_dumpster', 'coords', 2) return idle(src) end
        local pos = vec3(ref.x + 0.0, ref.y + 0.0, ref.z + 0.0)
        if not near(src, pos, AN.dumpsterReach + 1.0, 8.0) then flag(src, 'far_dumpster', 'claimed coords not near player', 2) return fail(Config.Text.tooFar) end
        if os.time() - (lastDumpster[cid] or 0) < AN.dumpsterGapSec then return fail(Config.Text.cooldown) end
        if not rateOK(src, 'recycling_dump_hour', 3600, 150) then return fail(Config.Text.cooldown) end
        local key = bucketOf(pos.x, pos.y)
        if cooldownLeft(cid, key, AN.dumpsterCooldownSec) > 0 then return fail(Config.Text.cooldown) end
        extra.key, extra.pos = key, pos
    end
    local ms = Config.SearchMs[kind] or 6000
    local a = beginAction(src, 'search', ms, extra)
    TriggerClientEvent('vbrp-recycling:client:start', src, a.nonce, ms, 'search', kind == 'pile' and 'Sorting through the pile...' or 'Searching the dumpster...')
end)

RegisterNetEvent('vbrp-recycling:server:finish', function(nonce)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    local act = VR.Active[src]
    local kind = act and act.kind
    if kind ~= 'search' and kind ~= 'process' then flag(src, 'finish_no_action', 'finish without action', 2) return end
    local a = takeAction(src, nonce, kind)
    if not a then return idle(src) end
    local cid = Player.PlayerData.citizenid
    if not onDuty(Player) or not capable(Player, false) then return idle(src) end

    if kind == 'search' then
        local sub = a.sub
        if sub == 'pile' then
            if not near(src, a.point.coords, AN.pointReach + 2.0) then return idle(src) end
            if cooldownLeft(cid, a.point.id, AN.pointCooldownSec) > 0 then return idle(src) end
            setCooldown(cid, a.point.id)
        else
            if not near(src, a.pos, AN.dumpsterReach + 3.0, 10.0) then return idle(src) end
            if cooldownLeft(cid, a.key, AN.dumpsterCooldownSec) > 0 then return idle(src) end
            setCooldown(cid, a.key)
            lastDumpster[cid] = os.time()
        end
        local lv = level(src)
        local rolls = sub == 'pile' and Config.RollsPile or Config.RollsDumpster
        local bonus = sub == 'pile' and math.min(3, math.floor(lv / Config.LevelBonusEvery)) or 0
        local got, parts = {}, {}
        for _ = 1, rolls do
            local e = pickDrop(Config.Drops[sub] or {}, lv)
            if e then
                local qty = math.random(e.min, e.max) + bonus
                qty = maxAddable(src, e.item, qty)
                if qty > 0 and addItem(src, e.item, qty, 'vbrp-recycling: ' .. sub) then
                    got[e.item] = (got[e.item] or 0) + qty
                end
            end
        end
        for item, n in pairs(got) do
            local def = QBCore.Shared.Items[item]
            parts[#parts + 1] = ('%dx %s'):format(n, def and def.label or item)
        end
        if #parts == 0 then
            toast(src, 'info', 'Recycling', Config.Text.nothing, 4000)
        else
            table.sort(parts)
            toast(src, 'success', 'Recycling', 'Found ' .. table.concat(parts, ', '), 5000)
            local xp = Config.SearchXP[sub] or 0
            if xp > 0 then eco('AwardXP', src, Config.Track, xp, 'recycling:' .. sub) end
            local rep = Config.SearchRep[sub] or 0
            if rep > 0 then eco('AwardRep', src, Config.Track, rep, 'recycling:' .. sub) end
        end
        return idle(src)
    end

    -- process
    local r = a.recipe
    if not near(src, depotPos, J.workReach, 15.0) then return idle(src) end
    local lv = level(src)
    if lv < r.minLevel then return idle(src) end
    for item, n in pairs(r.inputs) do
        if count(src, item) < n then toast(src, 'error', 'Recycling', 'Missing materials.', 4000) return idle(src) end
    end
    local removed = {}
    local okAll = true
    for item, n in pairs(r.inputs) do
        if removeItem(src, item, n, 'vbrp-recycling: ' .. r.id) then removed[#removed + 1] = { item, n } else okAll = false break end
    end
    local function rollback() for _, rm in ipairs(removed) do addItem(src, rm[1], rm[2], 'vbrp-recycling: rollback') end end
    if not okAll then rollback() toast(src, 'error', 'Recycling', 'Could not take the materials.', 4000) return idle(src) end
    local added = {}
    for item, n in pairs(r.outputs) do
        if canAdd(src, item, n) and addItem(src, item, n, 'vbrp-recycling: ' .. r.id) then
            added[#added + 1] = { item, n }
        else
            okAll = false
            break
        end
    end
    if not okAll then
        for _, ad in ipairs(added) do removeItem(src, ad[1], ad[2], 'vbrp-recycling: rollback') end
        rollback()
        toast(src, 'error', 'Recycling', Config.Text.invFull, 4000)
        return idle(src)
    end
    local units = 0
    for _, n in pairs(r.inputs) do units = units + n end
    eco('IncStat', src, 'recycled_items', units)
    if r.xp and r.xp > 0 then eco('AwardXP', src, Config.Track, r.xp, 'recycling:' .. r.id) end
    eco('LogAggregate', 'economy', 'Recycling processed', nameOf(Player), { items = units }, 3066993)
    toast(src, 'success', 'Recycling', r.label .. ' done.', 4000)
    idle(src)
end)

-- ---------------------------------------------------------------------------
--  Process (start)
-- ---------------------------------------------------------------------------
local RecipeById = {}
for _, r in ipairs(Config.Recipes) do RecipeById[r.id] = r end

RegisterNetEvent('vbrp-recycling:server:process', function(id)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(id) ~= 'string' or not RecipeById[id] then flag(src, 'bad_recipe', tostring(id):sub(1, 24), 2) return end
    if not canStart(src) then return idle(src) end
    local fail = function(msg) toast(src, 'error', 'Recycling', msg, 4000) idle(src) end
    if not onDuty(Player) then return fail(Config.Text.notRecycler) end
    if not capable(Player, false) then return idle(src) end
    if not near(src, depotPos, J.workReach, 15.0) then flag(src, 'far_process', id, 2) return fail(Config.Text.tooFar) end
    local r = RecipeById[id]
    if level(src) < r.minLevel then return fail(('You need recycling level %d.'):format(r.minLevel)) end
    for item, n in pairs(r.inputs) do
        if count(src, item) < n then return fail('You do not have the materials.') end
    end
    local a = beginAction(src, 'process', r.ms, { recipe = r })
    TriggerClientEvent('vbrp-recycling:client:start', src, a.nonce, r.ms, 'process', r.label .. '...')
end)

-- ---------------------------------------------------------------------------
--  Depot: foreman state, duty, sell
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-recycling:cb:depot', function(src, cb)
    local Player = getPlayer(src)
    if not Player then return cb(nil) end
    if not rateOK(src, 'recycling_depot_cb', 10, 6) then return cb(nil) end
    local lv = level(src)
    local job = Player.PlayerData.job or {}
    local recipes = {}
    for _, r in ipairs(Config.Recipes) do
        recipes[#recipes + 1] = { id = r.id, label = r.label, minLevel = r.minLevel, inputs = r.inputs, outputs = r.outputs, locked = lv < r.minLevel }
    end
    local sellable, total = {}, 0
    for item, price in pairs(Config.Buyer.prices) do
        local n = count(src, item)
        if n > 0 then sellable[#sellable + 1] = { item = item, count = n, price = price }; total = total + n * price end
    end
    table.sort(sellable, function(a, b) return a.item < b.item end)
    local g = QBCore.Shared.Jobs[J.name] and QBCore.Shared.Jobs[J.name].grades[tostring(gradeForLevel(lv))]
    cb({
        level = lv, isRecycler = job.name == J.name, onDuty = onDuty(Player), canSignOn = job.name == 'unemployed' or job.name == J.name,
        gradeName = g and g.name or '', recipes = recipes, sellable = sellable, estimate = total,
    })
end)

local ACTIONS = { duty_on = true, duty_off = true, quit = true }
RegisterNetEvent('vbrp-recycling:server:depot', function(action)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(action) ~= 'string' or not ACTIONS[action] then flag(src, 'bad_depot_action', tostring(action):sub(1, 24), 2) return end
    if not rateOK(src, 'recycling_depot', 10, 5) then return end
    if not capable(Player, true) then return end
    if not near(src, depotPos, J.depot.interactDistance + 3.0, 8.0) then flag(src, 'far_depot', action, 2) return end
    local job = Player.PlayerData.job or {}
    if action == 'duty_on' then
        if job.name ~= J.name and job.name ~= 'unemployed' then return toast(src, 'error', 'Depot', 'Leave your current job first.', 5000) end
        if not QBCore.Shared.Jobs[J.name] then return toast(src, 'error', 'Depot', 'The recycler job is not set up yet.', 5000) end
        local grade = gradeForLevel(level(src))
        if job.name ~= J.name or (job.grade and tonumber(job.grade.level) ~= grade) then Player.Functions.SetJob(J.name, grade) end
        Player.Functions.SetJobDuty(true)
        toast(src, 'success', 'Depot', 'You are on shift. Search the sorting piles and dumpsters, then process and sell here.', 6000)
    elseif action == 'duty_off' then
        if job.name == J.name then Player.Functions.SetJobDuty(false) toast(src, 'info', 'Depot', 'Shift ended.', 4000) end
    elseif action == 'quit' then
        if job.name == J.name then
            Player.Functions.SetJob('unemployed', 0)
            toast(src, 'info', 'Depot', 'You left the recycling crew.', 4000)
        end
    end
end)

RegisterNetEvent('vbrp-recycling:server:sell', function(which)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(which) ~= 'string' or #which > 32 then return end
    if which ~= 'all' and not Config.Buyer.prices[which] then flag(src, 'bad_sell_item', which:sub(1, 24), 2) return end
    if not rateOK(src, 'recycling_sell', 10, 4) then return end
    if not onDuty(Player) then return toast(src, 'error', 'Depot', Config.Text.notRecycler, 4000) end
    if not capable(Player, true) then return end
    if not near(src, depotPos, J.depot.interactDistance + 4.0, 8.0) then flag(src, 'far_sell', which, 2) return end

    local plan, units, value = {}, 0, 0
    local list = {}
    if which == 'all' then for item in pairs(Config.Buyer.prices) do list[#list + 1] = item end table.sort(list) else list[1] = which end
    for _, item in ipairs(list) do
        if units >= Config.Buyer.maxItemsPerSale then break end
        local have = count(src, item)
        local n = math.min(have, Config.Buyer.maxItemsPerSale - units)
        if n > 0 and QBCore.Shared.Items[item] then
            plan[#plan + 1] = { item = item, n = n, price = Config.Buyer.prices[item] }
            units, value = units + n, value + n * Config.Buyer.prices[item]
        end
    end
    if units <= 0 then return toast(src, 'error', 'Depot', 'You have nothing to sell.', 4000) end
    local grade = Player.PlayerData.job and Player.PlayerData.job.grade and tonumber(Player.PlayerData.job.grade.level) or 0
    local pay = math.floor(value * (1.0 + Config.Buyer.payBonusPerGrade * grade))
    local allowed = eco('CheckPayoutCap', src, 'recycling_sell', pay)
    if allowed ~= true then return toast(src, 'error', 'Depot', 'The depot cannot pay out any more right now. Come back later.', 5000) end
    local soldUnits, soldValue = 0, 0
    for _, p in ipairs(plan) do
        if removeItem(src, p.item, p.n, 'vbrp-recycling: sale') then
            soldUnits, soldValue = soldUnits + p.n, soldValue + p.n * p.price
        end
    end
    if soldUnits <= 0 then return toast(src, 'error', 'Depot', 'Could not take the goods.', 4000) end
    pay = math.floor(soldValue * (1.0 + Config.Buyer.payBonusPerGrade * grade))
    if pay > 0 then Player.Functions.AddMoney('cash', pay, 'vbrp-recycling-sale') end
    eco('IncStat', src, 'recycled_items', soldUnits)
    local xp = math.floor(soldUnits / 10)
    if xp > 0 then eco('AwardXP', src, Config.Track, math.min(xp, 30), 'recycling:sale') end
    eco('LogAggregate', 'economy', 'Recycling sales', nameOf(Player), { items = soldUnits, cash = pay }, 3066993)
    toast(src, 'success', 'Depot', ('Sold %d items for $%d.'):format(soldUnits, pay), 5000)
end)

-- ---------------------------------------------------------------------------
--  Start-up checks
-- ---------------------------------------------------------------------------
CreateThread(function()
    Wait(2000)
    local bad = {}
    local function chk(item) if not QBCore.Shared.Items[item] then bad[#bad + 1] = item end end
    for _, tbl in pairs(Config.Drops) do for _, e in ipairs(tbl) do chk(e.item) end end
    for item in pairs(Config.Buyer.prices) do chk(item) end
    for _, r in ipairs(Config.Recipes) do
        for item in pairs(r.inputs) do chk(item) end
        for item in pairs(r.outputs) do chk(item) end
    end
    if #bad > 0 then print('^1[vbrp-recycling] unknown item ids in config: ' .. table.concat(bad, ', ') .. '^7') end
    if not QBCore.Shared.Jobs[J.name] then print('^3[vbrp-recycling] job "' .. J.name .. '" is missing from qb-core jobs.lua^7') end
end)
