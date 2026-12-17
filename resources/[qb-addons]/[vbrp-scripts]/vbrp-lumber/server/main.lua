-- ============================================================================
--  vbrp-lumber  -  server. Tree state, tools, yields, recipes, prices and payouts are all decided here.
--  Action model identical to vbrp-mining: START -> nonce + duration -> client progress bar -> FINISH(nonce) -> re-validate.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local J, AN, H = Config.Job, Config.Anti, nil
local campPos = vec3(J.foreman.coords.x, J.foreman.coords.y, J.foreman.coords.z)

local Active = {}              -- [src] = action
local N = {}                   -- [nodeId] = { depleted, respawnAt, busyBy, busyUntil, lastHit }
local nonceSeq = 0
local lastStart, localRate = {}, {}
for id in pairs(Config.Nodes) do N[id] = { depleted = false, respawnAt = 0, busyBy = nil, busyUntil = 0, lastHit = 0 } end

local function dbg(...) if Config.Debug then print('^3[vbrp-lumber]^0', ...) end end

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
local function flag(src, code, detail, sev) eco('Flag', src, 'lumber_' .. code, detail, sev or 1) end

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
local function maxAddable(src, item, want)
    local def = QBCore.Shared.Items[item]
    if not def then return 0 end
    local n = want
    local okF, free = pcall(function() return inv():GetFreeWeight(src) end)
    if okF and tonumber(free) and (def.weight or 0) > 0 then n = math.min(n, math.floor(tonumber(free) / def.weight)) end
    while n > 0 and not canAdd(src, item, n) do n = n - 1 end
    return math.max(0, n)
end
local function addItem(src, item, amount, reason, info)
    local ok, r = pcall(function() return inv():AddItem(src, item, amount, false, info or false, reason or 'vbrp-lumber') end)
    return ok and r == true
end
local function removeItem(src, item, amount, reason, slot)
    local ok, r = pcall(function() return inv():RemoveItem(src, item, amount, slot or false, reason or 'vbrp-lumber') end)
    return ok and r == true
end

-- tools ---------------------------------------------------------------------
local function findTool(src, toolName)
    local cfg = Config.Tools[toolName]
    if not cfg then return nil end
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
    local ok, it = pcall(function() return inv():GetItemBySlot(src, slot) end)
    if not ok or not it or it.name ~= toolName then return nil end
    local cfg = Config.Tools[toolName]
    local dur = it.info and tonumber(it.info.durability)
    if dur == nil then dur = cfg.maxDurability end
    if dur <= 0 then return nil end
    return it, dur
end

--- returns remaining percent (0 = broke and removed)
local function wearTool(src, toolName, slot, amount)
    local cfg = Config.Tools[toolName]
    local it, dur = toolAtSlot(src, toolName, slot)
    if not it then return 0 end
    local nd = dur - amount
    if nd <= 0 then
        pcall(function() inv():RemoveItem(src, toolName, 1, slot, 'vbrp-lumber: tool broke') end)
        return 0
    end
    local info = {}
    for k, v in pairs(it.info or {}) do info[k] = v end
    info.durability = nd
    pcall(function() inv():SetItemData(src, toolName, 'info', info, slot) end)
    return math.max(1, math.floor(nd / cfg.maxDurability * 100 + 0.5))
end

-- actions ---------------------------------------------------------------------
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
    if not rateOK(src, 'lumber_start', AN.rateWindowSec, AN.rateMax) then return false end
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
    Active[src] = nil          -- node reservation is released by the caller after it decides the outcome
    return a
end

local function idle(src) TriggerClientEvent('vbrp-lumber:client:idle', src) end

RegisterNetEvent('vbrp-lumber:server:cancel', function(nonce)
    local src = source
    local a = Active[src]
    if a and type(nonce) == 'string' and a.nonce == nonce then clearAction(src) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    clearAction(src)
    lastStart[src] = nil
end)

-- ---------------------------------------------------------------------------
--  Tree state sync
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-lumber:cb:snapshot', function(src, cb)
    if not getPlayer(src) then return cb(nil) end
    if not rateOK(src, 'lumber_snapshot', 30, 4) then return cb(nil) end
    local list = {}
    for id, n in pairs(N) do if n.depleted then list[#list + 1] = id end end
    cb(list)
end)

CreateThread(function()
    while true do
        Wait(10000)
        local now = GetGameTimer()
        for id, n in pairs(N) do
            if n.depleted and now >= n.respawnAt then
                n.depleted = false
                TriggerClientEvent('vbrp-lumber:client:node', -1, id, true)
            end
            if n.busyBy and now > n.busyUntil then n.busyBy = nil end
        end
    end
end)

-- ---------------------------------------------------------------------------
--  Felling
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-lumber:server:fell', function(nodeId, toolName)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(nodeId) ~= 'string' or #nodeId > 40 or not Config.Nodes[nodeId] or type(toolName) ~= 'string' or not Config.Tools[toolName] then
        flag(src, 'bad_fell_args', tostring(nodeId):sub(1, 24), 2)
        return
    end
    if not canStart(src) then return idle(src) end
    local fail = function(msg) if msg then toast(src, 'error', 'Lumber', msg, 4000) end idle(src) end
    if not onDuty(Player) then return fail(Config.Text.notLumberjack) end
    if not capable(Player, false) then return idle(src) end
    local node, tool, site = Config.Nodes[nodeId], Config.Tools[toolName], nil
    site = Config.SiteById[node.site]
    local lv = level(src)
    if lv < (tool.minLevel or 0) then return fail(Config.Text.needLevel:format(tool.minLevel)) end
    if lv < (site.minLevel or 0) then return fail(Config.Text.needLevel:format(site.minLevel)) end
    if not near(src, node.coords, AN.reach) then flag(src, 'far_tree', nodeId, 2) return fail(Config.Text.tooFar) end
    local st = N[nodeId]
    local now = GetGameTimer()
    if st.depleted then return fail(Config.Text.depleted) end
    if st.busyBy and st.busyBy ~= src and now < st.busyUntil then return fail(Config.Text.busy) end
    if now - st.lastHit < AN.nodeCooldownMs then return fail(Config.Text.busy) end
    local slot = findTool(src, toolName)
    if not slot then return fail(Config.Text.needTool) end
    st.busyBy, st.busyUntil = src, now + tool.durationMs + AN.nonceTtlExtraSec * 1000
    local a = beginAction(src, 'fell', tool.durationMs, { nodeId = nodeId, tool = toolName, slot = slot })
    TriggerClientEvent('vbrp-lumber:client:start', src, a.nonce, tool.durationMs, 'fell', toolName, 'Cutting with the ' .. tool.label:lower() .. '...')
end)

local function finishFell(src, Player, a)
    local node, st, tool = Config.Nodes[a.nodeId], N[a.nodeId], Config.Tools[a.tool]
    local function done(msg, kind) releaseNode(a, src) if msg then toast(src, kind or 'error', 'Lumber', msg, 4000) end idle(src) end
    if not onDuty(Player) or not capable(Player, false) then return done() end
    if not near(src, node.coords, AN.reach + 2.5) then return done(Config.Text.tooFar) end
    if st.depleted then return done(Config.Text.depleted) end
    if toolAtSlot(src, a.tool, a.slot) == nil then return done(Config.Text.needTool) end
    local qty = math.min(AN.maxLogsPerAction, math.random(tool.logsMin, tool.logsMax))
    qty = maxAddable(src, 'timber_log', qty)
    if qty <= 0 then return done(Config.Text.invFull) end
    if not addItem(src, 'timber_log', qty, 'vbrp-lumber: fell') then return done(Config.Text.invFull) end

    st.depleted, st.respawnAt, st.lastHit = true, GetGameTimer() + Config.TreeRespawnSec * 1000, GetGameTimer()
    releaseNode(a, src)
    TriggerClientEvent('vbrp-lumber:client:node', -1, a.nodeId, false)

    local pct = wearTool(src, a.tool, a.slot, tool.wear)
    if pct <= 0 then toast(src, 'error', 'Lumber', Config.Text.broke:format(tool.label), 5000)
    elseif pct <= Config.WearWarnPercent then toast(src, 'info', 'Lumber', Config.Text.wearWarn:format(tool.label, pct), 4000) end

    eco('IncStat', src, 'logs_cut', qty)
    eco('AwardXP', src, Config.Track, tool.xp, 'lumber:fell')
    if math.random() < 0.4 then eco('AwardRep', src, Config.Track, 1, 'lumber:fell') end
    toast(src, 'success', 'Lumber', ('Timber! +%d log%s'):format(qty, qty > 1 and 's' or ''), 3500)
    idle(src)
end

-- ---------------------------------------------------------------------------
--  Sawmill
-- ---------------------------------------------------------------------------
local RecipeById = {}
for _, r in ipairs(Config.Recipes) do RecipeById[r.id] = r end

RegisterNetEvent('vbrp-lumber:server:process', function(id)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(id) ~= 'string' or not RecipeById[id] then flag(src, 'bad_recipe', tostring(id):sub(1, 24), 2) return end
    if not canStart(src) then return idle(src) end
    local fail = function(msg) toast(src, 'error', 'Lumber', msg, 4000) idle(src) end
    if not onDuty(Player) then return fail(Config.Text.notLumberjack) end
    if not capable(Player, false) then return idle(src) end
    if not near(src, campPos, J.sawReach, 15.0) then flag(src, 'far_saw', id, 2) return fail('Take the logs to the sawmill yard.') end
    local r = RecipeById[id]
    if level(src) < r.minLevel then return fail(Config.Text.needLevel:format(r.minLevel)) end
    for item, n in pairs(r.inputs) do
        if count(src, item) < n then return fail('You do not have enough logs.') end
    end
    local a = beginAction(src, 'process', r.ms, { recipe = r })
    TriggerClientEvent('vbrp-lumber:client:start', src, a.nonce, r.ms, 'process', nil, r.label .. '...')
end)

local function finishProcess(src, Player, a)
    local r = a.recipe
    local function done(msg) if msg then toast(src, 'error', 'Lumber', msg, 4000) end idle(src) end
    if not onDuty(Player) or not capable(Player, false) then return done() end
    if not near(src, campPos, J.sawReach + 3.0, 15.0) then return done('Take the logs to the sawmill yard.') end
    if level(src) < r.minLevel then return done() end
    for item, n in pairs(r.inputs) do if count(src, item) < n then return done('Missing materials.') end end
    local removed, ok = {}, true
    for item, n in pairs(r.inputs) do
        if removeItem(src, item, n, 'vbrp-lumber: ' .. r.id) then removed[#removed + 1] = { item, n } else ok = false break end
    end
    local function rollback() for _, rm in ipairs(removed) do addItem(src, rm[1], rm[2], 'vbrp-lumber: rollback') end end
    if not ok then rollback() return done('Could not take the logs.') end
    local added = {}
    for item, n in pairs(r.outputs) do
        if canAdd(src, item, n) and addItem(src, item, n, 'vbrp-lumber: ' .. r.id) then added[#added + 1] = { item, n } else ok = false break end
    end
    if not ok then
        for _, ad in ipairs(added) do removeItem(src, ad[1], ad[2], 'vbrp-lumber: rollback') end
        rollback()
        return done(Config.Text.invFull)
    end
    if r.xp and r.xp > 0 then eco('AwardXP', src, Config.Track, r.xp, 'lumber:' .. r.id) end
    eco('LogAggregate', 'economy', 'Lumber processed', nameOf(Player), { crafts = 1 }, 3066993)
    toast(src, 'success', 'Lumber', r.label .. ' done.', 3500)
    idle(src)
end

RegisterNetEvent('vbrp-lumber:server:finish', function(nonce)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    local act = Active[src]
    local kind = act and act.kind
    if kind ~= 'fell' and kind ~= 'process' then flag(src, 'finish_no_action', 'finish without action', 2) return end
    local a = takeAction(src, nonce, kind)
    if not a then return idle(src) end
    if kind == 'fell' then finishFell(src, Player, a) else finishProcess(src, Player, a) end
end)

-- ---------------------------------------------------------------------------
--  Camp: state, duty, gear, sale
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-lumber:cb:camp', function(src, cb)
    local Player = getPlayer(src)
    if not Player then return cb(nil) end
    if not rateOK(src, 'lumber_camp_cb', 10, 6) then return cb(nil) end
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
    local gear = {}
    for _, g in ipairs(Config.Gear) do gear[#gear + 1] = { item = g.item, price = g.price, minLevel = g.minLevel, desc = g.desc, locked = lv < (g.minLevel or 0) } end
    local gj = QBCore.Shared.Jobs[J.name] and QBCore.Shared.Jobs[J.name].grades[tostring(gradeForLevel(lv))]
    cb({
        level = lv, isLumberjack = job.name == J.name, onDuty = onDuty(Player), canSignOn = job.name == 'unemployed' or job.name == J.name,
        gradeName = gj and gj.name or '', recipes = recipes, sellable = sellable, estimate = total, gear = gear,
    })
end)

local ACTIONS = { duty_on = true, duty_off = true, quit = true }
RegisterNetEvent('vbrp-lumber:server:camp', function(action)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(action) ~= 'string' or not ACTIONS[action] then flag(src, 'bad_camp_action', tostring(action):sub(1, 24), 2) return end
    if not rateOK(src, 'lumber_camp', 10, 5) then return end
    if not capable(Player, true) then return end
    if not near(src, campPos, J.foreman.interactDistance + 3.0, 8.0) then flag(src, 'far_camp', action, 2) return end
    local job = Player.PlayerData.job or {}
    if action == 'duty_on' then
        if job.name ~= J.name and job.name ~= 'unemployed' then return toast(src, 'error', 'Foreman', 'Leave your current job first.', 5000) end
        if not QBCore.Shared.Jobs[J.name] then return toast(src, 'error', 'Foreman', 'The lumberjack job is not set up yet.', 5000) end
        local grade = gradeForLevel(level(src))
        if job.name ~= J.name or (job.grade and tonumber(job.grade.level) ~= grade) then Player.Functions.SetJob(J.name, grade) end
        Player.Functions.SetJobDuty(true)
        toast(src, 'success', 'Foreman', 'You are on shift. Get an axe, fell trees in the forest and bring the logs back to the sawmill.', 6000)
    elseif action == 'duty_off' then
        if job.name == J.name then Player.Functions.SetJobDuty(false) toast(src, 'info', 'Foreman', 'Shift ended.', 4000) end
    elseif action == 'quit' then
        if job.name == J.name then Player.Functions.SetJob('unemployed', 0) toast(src, 'info', 'Foreman', 'You left the lumber crew.', 4000) end
    end
end)

local GearByItem = {}
for _, g in ipairs(Config.Gear) do GearByItem[g.item] = g end

RegisterNetEvent('vbrp-lumber:server:buy', function(item)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(item) ~= 'string' or #item > 32 then flag(src, 'bad_buy_args', 'type', 2) return end
    local g = GearByItem[item]
    if not g then flag(src, 'bad_buy_item', item:sub(1, 32), 2) return end
    if not rateOK(src, 'lumber_shop', 20, 6) then return end
    if not capable(Player, true) then return end
    if not near(src, campPos, J.foreman.interactDistance + 3.0, 8.0) then flag(src, 'far_shop', item, 2) return end
    if level(src) < (g.minLevel or 0) then return toast(src, 'error', 'Foreman', Config.Text.needLevel:format(g.minLevel), 4000) end
    if not canAdd(src, item, 1) then return toast(src, 'error', 'Foreman', Config.Text.invFull, 4000) end
    if (Player.Functions.GetMoney('cash') or 0) < g.price then return toast(src, 'error', 'Foreman', ('That costs $%d cash.'):format(g.price), 4000) end
    if not Player.Functions.RemoveMoney('cash', g.price, 'vbrp-lumber-gear') then return toast(src, 'error', 'Foreman', 'Payment failed.', 4000) end
    local tool = Config.Tools[item]
    if not addItem(src, item, 1, 'vbrp-lumber: gear shop', tool and { durability = tool.maxDurability } or nil) then
        Player.Functions.AddMoney('cash', g.price, 'vbrp-lumber-gear-refund')
        return toast(src, 'error', 'Foreman', Config.Text.invFull, 4000)
    end
    local def = QBCore.Shared.Items[item]
    toast(src, 'success', 'Foreman', ('Bought %s for $%d.'):format(def and def.label or item, g.price), 4000)
end)

RegisterNetEvent('vbrp-lumber:server:sell', function(which)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(which) ~= 'string' or #which > 32 then return end
    if which ~= 'all' and not Config.Buyer.prices[which] then flag(src, 'bad_sell_item', which:sub(1, 24), 2) return end
    if not rateOK(src, 'lumber_sell', 10, 4) then return end
    if not onDuty(Player) then return toast(src, 'error', 'Yard', Config.Text.notLumberjack, 4000) end
    if not capable(Player, true) then return end
    if not near(src, campPos, J.foreman.interactDistance + 4.0, 8.0) then flag(src, 'far_sell', which, 2) return end
    local plan, units, value, list = {}, 0, 0, {}
    if which == 'all' then for item in pairs(Config.Buyer.prices) do list[#list + 1] = item end table.sort(list) else list[1] = which end
    for _, item in ipairs(list) do
        if units >= Config.Buyer.maxItemsPerSale then break end
        local n = math.min(count(src, item), Config.Buyer.maxItemsPerSale - units)
        if n > 0 and QBCore.Shared.Items[item] then
            plan[#plan + 1] = { item = item, n = n, price = Config.Buyer.prices[item] }
            units, value = units + n, value + n * Config.Buyer.prices[item]
        end
    end
    if units <= 0 then return toast(src, 'error', 'Yard', 'You have nothing to sell.', 4000) end
    local grade = Player.PlayerData.job and Player.PlayerData.job.grade and tonumber(Player.PlayerData.job.grade.level) or 0
    local pay = math.floor(value * (1.0 + Config.Buyer.payBonusPerGrade * grade))
    if eco('CheckPayoutCap', src, 'lumber_sell', pay) ~= true then return toast(src, 'error', 'Yard', 'The yard cannot pay out any more right now. Come back later.', 5000) end
    local soldUnits, soldValue = 0, 0
    for _, p in ipairs(plan) do
        if removeItem(src, p.item, p.n, 'vbrp-lumber: sale') then soldUnits, soldValue = soldUnits + p.n, soldValue + p.n * p.price end
    end
    if soldUnits <= 0 then return toast(src, 'error', 'Yard', 'Could not take the goods.', 4000) end
    pay = math.floor(soldValue * (1.0 + Config.Buyer.payBonusPerGrade * grade))
    if pay > 0 then Player.Functions.AddMoney('cash', pay, 'vbrp-lumber-sale') end
    local xp = math.floor(soldUnits / 12)
    if xp > 0 then eco('AwardXP', src, Config.Track, math.min(xp, 25), 'lumber:sale') end
    eco('LogAggregate', 'economy', 'Lumber sales', nameOf(Player), { items = soldUnits, cash = pay }, 3066993)
    toast(src, 'success', 'Yard', ('Sold %d items for $%d.'):format(soldUnits, pay), 5000)
end)

-- ---------------------------------------------------------------------------
--  Start-up checks
-- ---------------------------------------------------------------------------
CreateThread(function()
    Wait(2000)
    local bad = {}
    local function chk(item) if not QBCore.Shared.Items[item] then bad[#bad + 1] = item end end
    chk('timber_log')
    for item in pairs(Config.Tools) do chk(item) end
    for item in pairs(Config.Buyer.prices) do chk(item) end
    for _, r in ipairs(Config.Recipes) do
        for item in pairs(r.inputs) do chk(item) end
        for item in pairs(r.outputs) do chk(item) end
    end
    if #bad > 0 then print('^1[vbrp-lumber] unknown item ids in config: ' .. table.concat(bad, ', ') .. '^7') end
    if not QBCore.Shared.Jobs[J.name] then print('^3[vbrp-lumber] job "' .. J.name .. '" is missing from qb-core jobs.lua^7') end
end)
