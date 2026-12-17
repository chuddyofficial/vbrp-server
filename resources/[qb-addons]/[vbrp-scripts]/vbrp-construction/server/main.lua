-- ============================================================================
--  vbrp-construction  -  server. Node state, tools, yields, recipes, prices and payouts are all decided here.
--  Action model (same as vbrp-mining / vbrp-lumber): START -> nonce + duration -> client progress bar -> FINISH(nonce)
--  -> the server re-validates everything and only then changes inventory / pays.
-- ============================================================================
local RES = 'vbrp-construction'
local QBCore = exports['qb-core']:GetCoreObject()
local J, AN, H, RW = Config.Job, Config.Anti, Config.Hub, Config.Rewards
local hubPos = vec3(H.coords.x, H.coords.y, H.coords.z)
local TAG = '[' .. RES .. ']'

local Active = {}              -- [src] = action
local N = {}                   -- [nodeId] = { readyAt, busyBy, busyUntil }
local lastNode = {}            -- [src .. ':' .. nodeId] = ms
local nonceSeq = 0
local lastStart, localRate = {}, {}
for id in pairs(Config.Nodes) do N[id] = { readyAt = 0, busyBy = nil, busyUntil = 0 } end

local function dbg(...) if Config.Debug then print('^3' .. TAG .. '^0', ...) end end

-- ---------------------------------------------------------------------------
--  helpers
-- ---------------------------------------------------------------------------
local function eco(name, ...)
    local args = { ... }
    local ok, a, b, c = pcall(function()
        local e = exports[Config.Economy]
        return e[name](e, table.unpack(args))
    end)
    if not ok then dbg('economy call failed', name, a) return nil end
    return a, b, c
end
local function flag(src, code, detail, sev) eco('Flag', src, Config.FlagPrefix .. code, detail, sev or 1) end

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

--- horizontal reach + vertical tolerance, plus the economy's NearCoords as a coarse 3D check
local function near(src, coords, reach, ztol)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    local dx, dy = c.x - coords.x, c.y - coords.y
    if math.sqrt(dx * dx + dy * dy) > reach then return false end
    ztol = ztol or AN.zTolerance
    if math.abs(c.z - coords.z) > ztol then return false end
    if eco('NearCoords', src, vec3(coords.x, coords.y, coords.z), reach + ztol + 1.0) == false then return false end
    return true
end

local function level(src)
    local p = eco('GetProgress', src, Config.Track)
    return (p and tonumber(p.level)) or 0
end

local function hasJob() return J ~= nil and J.name ~= nil end
local function onDuty(Player)
    if not hasJob() then return true end
    local job = Player.PlayerData.job
    return job and job.name == J.name and job.onduty == true
end
local function jobGrade(Player)
    if not hasJob() then return 0 end
    local job = Player.PlayerData.job
    if job and job.name == J.name and job.grade then return tonumber(job.grade.level) or 0 end
    return 0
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

local function inv() return exports['qb-inventory'] end
local function count(src, item)
    local ok, n = pcall(function() return inv():GetItemCount(src, item) end)
    return (ok and tonumber(n)) or 0
end
local function canAdd(src, item, amount)
    local ok, r = pcall(function() return inv():CanAddItem(src, item, amount) end)
    return ok and r == true
end
local function addItem(src, item, amount, reason, info)
    local ok, r = pcall(function() return inv():AddItem(src, item, amount, false, info or false, reason or RES) end)
    return ok and r == true
end
local function removeItem(src, item, amount, reason, slot)
    local ok, r = pcall(function() return inv():RemoveItem(src, item, amount, slot or false, reason or RES) end)
    return ok and r == true
end

-- tools (durable, unique items with info.durability) --------------------------------
local function findTool(src, toolName)
    local cfg = Config.Tools and Config.Tools[toolName]
    if not cfg then return count(src, toolName) > 0 and 0 or nil end      -- plain tool: only has to be carried
    local ok, items = pcall(function() return inv():GetItemsByName(src, toolName) end)
    if not ok or type(items) ~= 'table' then return nil end
    for _, it in ipairs(items) do
        local dur = it.info and tonumber(it.info.durability)
        if dur == nil then dur = cfg.maxDurability end
        if dur > 0 and it.slot then return it.slot, dur end
    end
    return nil
end

local function toolAtSlot(src, toolName, slot)
    local cfg = Config.Tools and Config.Tools[toolName]
    if not cfg then return count(src, toolName) > 0 and true or nil end
    local ok, it = pcall(function() return inv():GetItemBySlot(src, slot) end)
    if not ok or not it or it.name ~= toolName then return nil end
    local dur = it.info and tonumber(it.info.durability)
    if dur == nil then dur = cfg.maxDurability end
    if dur <= 0 then return nil end
    return it, dur
end

--- returns remaining percent (0 = broke and removed); plain tools are never worn
local function wearTool(src, toolName, slot, amount)
    local cfg = Config.Tools and Config.Tools[toolName]
    if not cfg then return 100 end
    local it, dur = toolAtSlot(src, toolName, slot)
    if not it then return 0 end
    local nd = dur - amount
    if nd <= 0 then
        pcall(function() inv():RemoveItem(src, toolName, 1, slot, RES .. ': tool broke') end)
        return 0
    end
    local info = {}
    for k, v in pairs(it.info or {}) do info[k] = v end
    info.durability = nd
    pcall(function() inv():SetItemData(src, toolName, 'info', info, slot) end)
    return math.max(1, math.floor(nd / cfg.maxDurability * 100 + 0.5))
end

-- actions ------------------------------------------------------------------------------
local function newNonce()
    nonceSeq = nonceSeq + 1
    return ('%x%06x%06x'):format(nonceSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end

local function releaseNode(a, src)
    if a and a.nodeId then
        local n = N[a.nodeId]
        if n and n.busyBy == src then n.busyBy, n.busyUntil = nil, 0 end
    end
end

local function clearAction(src)
    local a = Active[src]
    Active[src] = nil
    releaseNode(a, src)
end

local function getActive(src)
    local a = Active[src]
    if a and GetGameTimer() > a.startedAt + a.duration + AN.nonceTtlExtraSec * 1000 then clearAction(src) return nil end
    return a
end

local function canStart(src)
    if getActive(src) then return false end
    local now = GetGameTimer()
    if lastStart[src] and now - lastStart[src] < AN.startGapMs then return false end
    if not rateOK(src, RES .. '_start', AN.rateWindowSec, AN.rateMax) then return false end
    lastStart[src] = now
    return true
end

local function beginAction(src, kind, durationMs, extra)
    local a = extra or {}
    a.nonce, a.kind, a.startedAt, a.duration = newNonce(), kind, GetGameTimer(), durationMs
    Active[src] = a
    return a
end

local function takeAction(src, nonce, kind)
    local a = Active[src]
    if type(nonce) ~= 'string' or #nonce > 40 then flag(src, 'bad_nonce', 'type/length', 2) return nil end
    if not a or a.nonce ~= nonce or a.kind ~= kind then flag(src, 'nonce_mismatch', 'kind=' .. tostring(kind), 2) return nil end
    local elapsed = GetGameTimer() - a.startedAt
    if elapsed > a.duration + AN.nonceTtlExtraSec * 1000 then clearAction(src) return nil end
    if elapsed < a.duration * AN.minElapsedFactor then
        clearAction(src)
        flag(src, 'too_fast', ('kind=%s elapsed=%d need=%d'):format(kind, elapsed, a.duration), 2)
        return nil
    end
    Active[src] = nil          -- the node reservation is released by the caller after the outcome is decided
    return a
end

local function idle(src) TriggerClientEvent(RES .. ':client:idle', src) end

RegisterNetEvent(RES .. ':server:cancel', function(nonce)
    local src = source
    local a = Active[src]
    if a and type(nonce) == 'string' and a.nonce == nonce then clearAction(src) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    clearAction(src)
    lastStart[src] = nil
end)

local function itemLabel(item)
    local d = QBCore.Shared.Items[item]
    return d and d.label or item
end

--- weighted pick from { {item=,w=,min=,max=} }
local function pickWeighted(list)
    local total = 0
    for _, e in ipairs(list) do total = total + (e.w or 1) end
    if total <= 0 then return nil end
    local roll = math.random() * total
    for _, e in ipairs(list) do
        roll = roll - (e.w or 1)
        if roll <= 0 then return e end
    end
    return list[#list]
end

-- ---------------------------------------------------------------------------
--  Node state sync
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback(RES .. ':cb:snapshot', function(src, cb)
    if not getPlayer(src) then return cb(nil) end
    if not rateOK(src, RES .. '_snapshot', 30, 4) then return cb(nil) end
    local list, now = {}, GetGameTimer()
    for id, n in pairs(N) do if now < n.readyAt then list[#list + 1] = id end end
    cb(list)
end)

CreateThread(function()
    while true do
        Wait(5000)
        local now = GetGameTimer()
        for id, n in pairs(N) do
            if n.readyAt > 0 and now >= n.readyAt then
                n.readyAt = 0
                TriggerClientEvent(RES .. ':client:node', -1, id, true)
            end
            if n.busyBy and now > n.busyUntil then n.busyBy = nil end
        end
    end
end)

-- ---------------------------------------------------------------------------
--  Work at a node
-- ---------------------------------------------------------------------------
local function inputsOk(src, inputs)
    if not inputs then return true end
    for item, n in pairs(inputs) do if count(src, item) < n then return false, item end end
    return true
end

RegisterNetEvent(RES .. ':server:work', function(nodeId)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(nodeId) ~= 'string' or #nodeId > 48 or not Config.Nodes[nodeId] then
        flag(src, 'bad_node', tostring(nodeId):sub(1, 24), 2)
        return
    end
    if not canStart(src) then return idle(src) end
    local fail = function(msg) if msg then toast(src, 'error', Config.Title, msg, 4000) end idle(src) end
    local node = Config.Nodes[nodeId]
    if J and J.required and not onDuty(Player) then return fail(Config.Text.notOnDuty) end
    if not capable(Player, false) then return idle(src) end
    local lv = level(src)
    if lv < (node.minLevel or 0) then return fail(Config.Text.needLevel:format(node.minLevel)) end
    if not near(src, node.coords, (node.radius or 2.0) + AN.reach, node.ztol) then flag(src, 'far_node', nodeId, 2) return fail(Config.Text.tooFar) end
    local st, now = N[nodeId], GetGameTimer()
    if now < st.readyAt then return fail(Config.Text.cooling) end
    if st.busyBy and st.busyBy ~= src and now < st.busyUntil then return fail(Config.Text.busy) end
    local pk = src .. ':' .. nodeId
    if node.perPlayerCdSec and lastNode[pk] and now - lastNode[pk] < node.perPlayerCdSec * 1000 then return fail(Config.Text.cooling) end
    local slot
    if node.tool then
        slot = findTool(src, node.tool)
        if slot == nil then return fail(Config.Text.needTool:format(itemLabel(node.tool))) end
    end
    local okIn, missing = inputsOk(src, node.inputs)
    if not okIn then return fail(Config.Text.needItem:format(itemLabel(missing))) end
    st.busyBy, st.busyUntil = src, now + node.ms + AN.nonceTtlExtraSec * 1000
    local a = beginAction(src, 'work', node.ms, { nodeId = nodeId, slot = slot })
    TriggerClientEvent(RES .. ':client:start', src, a.nonce, node.ms, 'work', nodeId, node.progressLabel or Config.Text.working)
end)

local function rollOutputs(node, Player)
    local out = {}                      -- item -> qty
    for _, o in ipairs(node.outputs or {}) do
        if (o.chance or 1.0) >= 1.0 or math.random() < o.chance then
            local q = math.random(o.min or 1, o.max or o.min or 1)
            if q > 0 then out[o.item] = (out[o.item] or 0) + q end
        end
    end
    if node.weighted then
        local rolls = math.random(node.rolls and node.rolls[1] or 1, node.rolls and node.rolls[2] or 1)
        for _ = 1, rolls do
            local e = pickWeighted(node.weighted)
            if e then out[e.item] = (out[e.item] or 0) + math.random(e.min or 1, e.max or e.min or 1) end
        end
    end
    return out
end

local function ppeBonus(src)
    local b = 0.0
    for item, pct in pairs(RW.ppeBonus or {}) do if count(src, item) > 0 then b = b + pct end end
    return b
end

local function finishWork(src, Player, a)
    local node, st = Config.Nodes[a.nodeId], N[a.nodeId]
    local function done(msg, kind) releaseNode(a, src) if msg then toast(src, kind or 'error', Config.Title, msg, 4000) end idle(src) end
    if J and J.required and not onDuty(Player) then return done(Config.Text.notOnDuty) end
    if not capable(Player, false) then return done() end
    if not near(src, node.coords, (node.radius or 2.0) + AN.reach + 2.5, node.ztol and (node.ztol + 4.0) or nil) then return done(Config.Text.tooFar) end
    if GetGameTimer() < st.readyAt then return done(Config.Text.cooling) end
    if node.tool and toolAtSlot(src, node.tool, a.slot) == nil then return done(Config.Text.needTool:format(itemLabel(node.tool))) end
    local okIn, missing = inputsOk(src, node.inputs)
    if not okIn then return done(Config.Text.needItem:format(itemLabel(missing))) end

    -- decide outputs, make sure they fit, then swap inputs for outputs with rollback
    local out = rollOutputs(node, Player)
    local removed, ok = {}, true
    for item, n in pairs(node.inputs or {}) do
        if removeItem(src, item, n, RES .. ': ' .. a.nodeId) then removed[#removed + 1] = { item, n } else ok = false break end
    end
    local function rollbackIn() for _, rm in ipairs(removed) do addItem(src, rm[1], rm[2], RES .. ': rollback') end end
    if not ok then rollbackIn() return done(Config.Text.failed) end
    local added = {}
    local gained = 0
    for item, q in pairs(out) do
        if q > 0 and QBCore.Shared.Items[item] then
            if canAdd(src, item, q) and addItem(src, item, q, RES .. ': ' .. a.nodeId) then
                added[#added + 1] = { item, q }
                gained = gained + q
            else
                for _, ad in ipairs(added) do removeItem(src, ad[1], ad[2], RES .. ': rollback') end
                rollbackIn()
                return done(Config.Text.invFull)
            end
        end
    end

    st.readyAt = GetGameTimer() + (node.cooldownSec or 60) * 1000
    releaseNode(a, src)
    lastNode[src .. ':' .. a.nodeId] = GetGameTimer()
    TriggerClientEvent(RES .. ':client:node', -1, a.nodeId, false)

    if node.tool then
        local pct = wearTool(src, node.tool, a.slot, (Config.Tools and Config.Tools[node.tool] and Config.Tools[node.tool].wear) or 1)
        local label = itemLabel(node.tool)
        if pct <= 0 then toast(src, 'error', Config.Title, Config.Text.broke:format(label), 5000)
        elseif Config.Tools and Config.Tools[node.tool] and pct <= (Config.WearWarnPercent or 20) then toast(src, 'info', Config.Title, Config.Text.wearWarn:format(label, pct), 4000) end
    end

    -- cash
    local paid = 0
    if node.pay then
        local base = math.random(node.pay[1], node.pay[2])
        local mult = 1.0 + (RW.payBonusPerGrade or 0) * jobGrade(Player) + ppeBonus(src)
        local pay = math.floor(base * mult)
        if pay > 0 then
            if eco('CheckPayoutCap', src, Config.PayoutSource, pay) == true then
                Player.Functions.AddMoney('cash', pay, RES .. '-' .. a.nodeId)
                paid = pay
            else
                toast(src, 'info', Config.Title, Config.Text.capped, 5000)
            end
        end
    end

    -- progression
    local xp = node.xp or 0
    if xp > 0 then
        if hasJob() and onDuty(Player) then xp = math.floor(xp * (RW.dutyXpMult or 1.0) + 0.5) end
        eco('AwardXP', src, Config.Track, xp, RES .. ':' .. a.nodeId)
        if (RW.generalXpShare or 0) > 0 then
            local gx = math.floor(xp * RW.generalXpShare)
            if gx > 0 then eco('AwardXP', src, 'general', gx, RES .. ':' .. a.nodeId) end
        end
    end
    if node.repChance and math.random() < node.repChance then eco('AwardRep', src, Config.Track, 1, RES .. ':' .. a.nodeId) end
    local stat = node.stat or Config.Stat
    if stat then eco('IncStat', src, stat, node.statPerOutput and math.max(1, gained) or 1) end
    eco('LogAggregate', 'economy', Config.Title .. ' tasks', nameOf(Player), { tasks = 1, cash = paid }, 3066993)

    local parts = {}
    for _, ad in ipairs(added) do parts[#parts + 1] = ('+%d %s'):format(ad[2], itemLabel(ad[1])) end
    if paid > 0 then parts[#parts + 1] = ('$%d'):format(paid) end
    toast(src, 'success', Config.Title, (node.doneText or 'Done.') .. (#parts > 0 and (' ' .. table.concat(parts, ', ')) or ''), 4000)
    idle(src)
end

-- ---------------------------------------------------------------------------
--  Hub recipes (bench)
-- ---------------------------------------------------------------------------
local RecipeById = {}
for _, r in ipairs(Config.Recipes or {}) do RecipeById[r.id] = r end

RegisterNetEvent(RES .. ':server:process', function(id)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(id) ~= 'string' or not RecipeById[id] then flag(src, 'bad_recipe', tostring(id):sub(1, 24), 2) return end
    if not canStart(src) then return idle(src) end
    local fail = function(msg) toast(src, 'error', Config.Title, msg, 4000) idle(src) end
    if J and J.required and not onDuty(Player) then return fail(Config.Text.notOnDuty) end
    if not capable(Player, false) then return idle(src) end
    if not near(src, hubPos, H.benchReach or 12.0, 15.0) then flag(src, 'far_bench', id, 2) return fail(Config.Text.tooFar) end
    local r = RecipeById[id]
    if level(src) < r.minLevel then return fail(Config.Text.needLevel:format(r.minLevel)) end
    local okIn, missing = inputsOk(src, r.inputs)
    if not okIn then return fail(Config.Text.needItem:format(itemLabel(missing))) end
    local a = beginAction(src, 'process', r.ms, { recipe = r })
    TriggerClientEvent(RES .. ':client:start', src, a.nonce, r.ms, 'process', id, r.label .. '...')
end)

local function finishProcess(src, Player, a)
    local r = a.recipe
    local function done(msg) if msg then toast(src, 'error', Config.Title, msg, 4000) end idle(src) end
    if J and J.required and not onDuty(Player) then return done() end
    if not capable(Player, false) then return done() end
    if not near(src, hubPos, (H.benchReach or 12.0) + 3.0, 15.0) then return done(Config.Text.tooFar) end
    if level(src) < r.minLevel then return done() end
    if not inputsOk(src, r.inputs) then return done(Config.Text.failed) end
    local removed, ok = {}, true
    for item, n in pairs(r.inputs) do
        if removeItem(src, item, n, RES .. ': ' .. r.id) then removed[#removed + 1] = { item, n } else ok = false break end
    end
    local function rollback() for _, rm in ipairs(removed) do addItem(src, rm[1], rm[2], RES .. ': rollback') end end
    if not ok then rollback() return done(Config.Text.failed) end
    local added = {}
    for item, n in pairs(r.outputs) do
        if canAdd(src, item, n) and addItem(src, item, n, RES .. ': ' .. r.id) then added[#added + 1] = { item, n }
        else
            for _, ad in ipairs(added) do removeItem(src, ad[1], ad[2], RES .. ': rollback') end
            rollback()
            return done(Config.Text.invFull)
        end
    end
    if r.xp and r.xp > 0 then eco('AwardXP', src, Config.Track, r.xp, RES .. ':' .. r.id) end
    eco('LogAggregate', 'economy', Config.Title .. ' crafting', nameOf(Player), { crafts = 1 }, 3066993)
    toast(src, 'success', Config.Title, r.label .. ' done.', 3500)
    idle(src)
end

RegisterNetEvent(RES .. ':server:finish', function(nonce)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    local act = Active[src]
    local kind = act and act.kind
    if kind ~= 'work' and kind ~= 'process' then flag(src, 'finish_no_action', 'finish without action', 2) return end
    local a = takeAction(src, nonce, kind)
    if not a then return idle(src) end
    if kind == 'work' then finishWork(src, Player, a) else finishProcess(src, Player, a) end
end)

-- ---------------------------------------------------------------------------
--  Hub: state, duty, gear shop, sale
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback(RES .. ':cb:hub', function(src, cb)
    local Player = getPlayer(src)
    if not Player then return cb(nil) end
    if not rateOK(src, RES .. '_hub_cb', 10, 6) then return cb(nil) end
    local lv = level(src)
    local job = Player.PlayerData.job or {}
    local recipes = {}
    for _, r in ipairs(Config.Recipes or {}) do
        recipes[#recipes + 1] = { id = r.id, label = r.label, minLevel = r.minLevel, inputs = r.inputs, outputs = r.outputs, locked = lv < r.minLevel }
    end
    local sellable, total = {}, 0
    local buyer = Config.Buyer
    if buyer then
        for item, price in pairs(buyer.prices) do
            local n = count(src, item)
            if n > 0 then sellable[#sellable + 1] = { item = item, count = n, price = price }; total = total + n * price end
        end
        table.sort(sellable, function(a, b) return a.item < b.item end)
    end
    local gear = {}
    for _, g in ipairs(Config.Shop or {}) do
        gear[#gear + 1] = { item = g.item, price = g.price, minLevel = g.minLevel, desc = g.desc, amounts = g.amounts or { 1 }, locked = lv < (g.minLevel or 0) }
    end
    local out = { level = lv, recipes = recipes, sellable = sellable, estimate = total, gear = gear, hasJob = hasJob(), buyer = buyer ~= nil }
    if hasJob() then
        local gj = QBCore.Shared.Jobs[J.name] and QBCore.Shared.Jobs[J.name].grades[tostring(gradeForLevel(lv))]
        out.isWorker = job.name == J.name
        out.onDuty = onDuty(Player)
        out.canSignOn = job.name == 'unemployed' or job.name == J.name
        out.gradeName = gj and gj.name or ''
    end
    cb(out)
end)

local ACTIONS = { duty_on = true, duty_off = true, quit = true }
RegisterNetEvent(RES .. ':server:hub', function(action)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if not hasJob() then return end
    if type(action) ~= 'string' or not ACTIONS[action] then flag(src, 'bad_hub_action', tostring(action):sub(1, 24), 2) return end
    if not rateOK(src, RES .. '_hub', 10, 5) then return end
    if not capable(Player, true) then return end
    if not near(src, hubPos, H.interactDistance + 3.0, 8.0) then flag(src, 'far_hub', action, 2) return end
    local job = Player.PlayerData.job or {}
    if action == 'duty_on' then
        if job.name ~= J.name and job.name ~= 'unemployed' then return toast(src, 'error', H.label, 'Leave your current job first.', 5000) end
        if not QBCore.Shared.Jobs[J.name] then return toast(src, 'error', H.label, 'This job is not set up yet.', 5000) end
        local grade = gradeForLevel(level(src))
        if job.name ~= J.name or (job.grade and tonumber(job.grade.level) ~= grade) then Player.Functions.SetJob(J.name, grade) end
        Player.Functions.SetJobDuty(true)
        toast(src, 'success', H.label, Config.Text.signedOn, 7000)
    elseif action == 'duty_off' then
        if job.name == J.name then Player.Functions.SetJobDuty(false) toast(src, 'info', H.label, 'Shift ended.', 4000) end
    elseif action == 'quit' then
        if job.name == J.name then Player.Functions.SetJob('unemployed', 0) toast(src, 'info', H.label, 'You left the crew.', 4000) end
    end
end)

local GearByItem = {}
for _, g in ipairs(Config.Shop or {}) do GearByItem[g.item] = g end

RegisterNetEvent(RES .. ':server:buy', function(item, amount)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(item) ~= 'string' or #item > 32 or type(amount) ~= 'number' or amount ~= math.floor(amount) or amount < 1 or amount > 100 then flag(src, 'bad_buy_args', 'type', 2) return end
    local g = GearByItem[item]
    if not g then flag(src, 'bad_buy_item', item:sub(1, 32), 2) return end
    local allowed = false
    for _, a in ipairs(g.amounts or { 1 }) do if a == amount then allowed = true end end
    if not allowed then flag(src, 'bad_buy_amount', item, 2) return end
    if not rateOK(src, RES .. '_shop', 20, 6) then return end
    if not capable(Player, true) then return end
    if not near(src, hubPos, H.interactDistance + 3.0, 8.0) then flag(src, 'far_shop', item, 2) return end
    if level(src) < (g.minLevel or 0) then return toast(src, 'error', H.label, Config.Text.needLevel:format(g.minLevel), 4000) end
    if not canAdd(src, item, amount) then return toast(src, 'error', H.label, Config.Text.invFull, 4000) end
    local total = g.price * amount
    if (Player.Functions.GetMoney('cash') or 0) < total then return toast(src, 'error', H.label, ('That costs $%d cash.'):format(total), 4000) end
    if not Player.Functions.RemoveMoney('cash', total, RES .. '-gear') then return toast(src, 'error', H.label, 'Payment failed.', 4000) end
    local tool = Config.Tools and Config.Tools[item]
    local given = 0
    if tool then
        for _ = 1, amount do
            if addItem(src, item, 1, RES .. ': shop', { durability = tool.maxDurability }) then given = given + 1 else break end
        end
    elseif addItem(src, item, amount, RES .. ': shop') then
        given = amount
    end
    if given < amount then Player.Functions.AddMoney('cash', g.price * (amount - given), RES .. '-gear-refund') end
    if given <= 0 then return toast(src, 'error', H.label, Config.Text.invFull, 4000) end
    toast(src, 'success', H.label, ('Bought %dx %s for $%d.'):format(given, itemLabel(item), g.price * given), 4000)
end)

RegisterNetEvent(RES .. ':server:sell', function(which)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    local B = Config.Buyer
    if not B then return end
    if type(which) ~= 'string' or #which > 32 then return end
    if which ~= 'all' and not B.prices[which] then flag(src, 'bad_sell_item', which:sub(1, 24), 2) return end
    if not rateOK(src, RES .. '_sell', 10, 4) then return end
    if B.requireDuty and not onDuty(Player) then return toast(src, 'error', H.label, Config.Text.notOnDuty, 4000) end
    if not capable(Player, true) then return end
    if not near(src, hubPos, H.interactDistance + 4.0, 8.0) then flag(src, 'far_sell', which, 2) return end
    local plan, units, value, list = {}, 0, 0, {}
    if which == 'all' then for item in pairs(B.prices) do list[#list + 1] = item end table.sort(list) else list[1] = which end
    for _, item in ipairs(list) do
        if units >= B.maxItemsPerSale then break end
        local n = math.min(count(src, item), B.maxItemsPerSale - units)
        if n > 0 and QBCore.Shared.Items[item] then
            plan[#plan + 1] = { item = item, n = n, price = B.prices[item] }
            units, value = units + n, value + n * B.prices[item]
        end
    end
    if units <= 0 then return toast(src, 'error', H.label, 'You have nothing to sell.', 4000) end
    local mult = 1.0 + (B.payBonusPerGrade or 0) * jobGrade(Player)
    local pay = math.floor(value * mult)
    if eco('CheckPayoutCap', src, B.source or (Config.PayoutSource .. '_sell'), pay) ~= true then
        return toast(src, 'error', H.label, Config.Text.capped, 5000)
    end
    local soldUnits, soldValue = 0, 0
    for _, p in ipairs(plan) do
        if removeItem(src, p.item, p.n, RES .. ': sale') then soldUnits, soldValue = soldUnits + p.n, soldValue + p.n * p.price end
    end
    if soldUnits <= 0 then return toast(src, 'error', H.label, 'Could not take the goods.', 4000) end
    pay = math.floor(soldValue * mult)
    if pay > 0 then Player.Functions.AddMoney('cash', pay, RES .. '-sale') end
    local xp = math.floor(soldUnits / (B.xpPerUnits or 12))
    if xp > 0 then eco('AwardXP', src, Config.Track, math.min(xp, 25), RES .. ':sale') end
    eco('LogAggregate', 'economy', Config.Title .. ' sales', nameOf(Player), { items = soldUnits, cash = pay }, 3066993)
    toast(src, 'success', H.label, ('Sold %d items for $%d.'):format(soldUnits, pay), 5000)
end)

-- ---------------------------------------------------------------------------
--  Start-up checks
-- ---------------------------------------------------------------------------
CreateThread(function()
    Wait(2000)
    local bad = {}
    local function chk(item) if not QBCore.Shared.Items[item] then bad[#bad + 1] = item end end
    for item in pairs(Config.Tools or {}) do chk(item) end
    for _, g in ipairs(Config.Shop or {}) do chk(g.item) end
    if Config.Buyer then for item in pairs(Config.Buyer.prices) do chk(item) end end
    for _, r in ipairs(Config.Recipes or {}) do
        for item in pairs(r.inputs) do chk(item) end
        for item in pairs(r.outputs) do chk(item) end
    end
    for _, node in pairs(Config.Nodes) do
        if node.tool then chk(node.tool) end
        for item in pairs(node.inputs or {}) do chk(item) end
        for _, o in ipairs(node.outputs or {}) do chk(o.item) end
        for _, o in ipairs(node.weighted or {}) do chk(o.item) end
    end
    if #bad > 0 then print('^1' .. TAG .. ' unknown item ids in config: ' .. table.concat(bad, ', ') .. '^7') end
    if hasJob() and not QBCore.Shared.Jobs[J.name] then print('^3' .. TAG .. ' job "' .. J.name .. '" is missing from qb-core jobs.lua^7') end
end)

QBCore.Commands.Add((RES:gsub('%-', '')) .. 'pos', 'Print your coordinates (admin, setup helper)', {}, false, function(src)
    if src == 0 then return end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    TriggerClientEvent('chat:addMessage', src, { args = { RES, ('vec4(%.1f, %.1f, %.1f, %.1f)'):format(c.x, c.y, c.z, h) } })
end, 'admin')