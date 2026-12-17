local QBCore = exports['qb-core']:GetCoreObject()
local Items = QBCore.Shared.Items

local Rests = {}        -- Rests[id] = config entry
local Overrides = {}    -- Overrides[id][field] = vec3
local Menu = {}         -- Menu[id][item] = { enabled, price }
local Tickets = {}      -- open tickets (status new / cooking / ready)
local Dishes = {}       -- Dishes[item] = config dish
local Ready = false
local lastOrder, rate = {}, {}

for _, r in ipairs(Config.Restaurants) do Rests[r.id] = r end
for _, d in ipairs(Config.Dishes) do Dishes[d.item] = d end

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function toast(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary') end
local function inv() return exports['qb-inventory'] end
local function passId(rid) return 'vbrp_rest_pass_' .. rid end

local function rateOK(src)
    local now = os.time()
    local e = rate[src]
    if not e or now - e.t > Config.RateWindowSec then e = { t = now, n = 0 }; rate[src] = e end
    e.n = e.n + 1
    return e.n <= Config.RateMax
end

AddEventHandler('playerDropped', function() rate[source] = nil; lastOrder[source] = nil end)

-- ---------------------------------------------------------------------------
--  Positions (config + admin overrides)
-- ---------------------------------------------------------------------------
local function point(rid, field)
    local o = Overrides[rid] and Overrides[rid][field]
    if o then return o end
    local r = Rests[rid]
    return r and r.points[field]
end

local function near(src, rid, field, dist)
    local p = point(rid, field)
    if not p then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - p) <= dist
end

local function allPoints(rid)
    local r = Rests[rid]
    local out = {}
    for f in pairs(r.points) do local p = point(rid, f); out[f] = { x = p.x, y = p.y, z = p.z } end
    return out
end

-- ---------------------------------------------------------------------------
--  Job helpers
-- ---------------------------------------------------------------------------
local function isStaff(Player, rid)
    local r = Rests[rid]
    if not Player or not r then return false end
    local j = Player.PlayerData.job
    return j and j.name == r.job and j.onduty == true
end

local function isBoss(Player, rid)
    if not isStaff(Player, rid) then return false end
    local j = Player.PlayerData.job
    return (j.isboss or (j.grade and j.grade.isboss)) and true or false
end

local function charName(Player)
    local c = Player.PlayerData.charinfo or {}
    return ((c.firstname or '') .. ' ' .. (c.lastname or '')):gsub('^%s+', '')
end

local function staffOnDutyCount(rid)
    local n = 0
    for _, p in pairs(QBCore.Functions.GetQBPlayers()) do
        if isStaff(p, rid) then n = n + 1 end
    end
    return n
end

local function pingStaff(rid, msg)
    for src, p in pairs(QBCore.Functions.GetQBPlayers()) do
        if isStaff(p, rid) then
            TriggerClientEvent('vbrp-restaurant:client:dirty', src, rid, msg)
        end
    end
end

-- ---------------------------------------------------------------------------
--  Money: business account through qb-management ledger, clean local fallback
-- ---------------------------------------------------------------------------
local function ledgerUsable()
    return Config.UseLedger and GetResourceState('qb-management') == 'started'
end

local function fundBalance(rid)
    return MySQL.scalar.await('SELECT balance FROM vbrp_restaurant_funds WHERE rid = ?', { rid }) or 0
end

local function businessBalance(rid)
    if ledgerUsable() then
        local ok, bal = pcall(function() return exports['qb-management']:GetLedgerBalance('job', Rests[rid].job, 'checking') end)
        if ok and tonumber(bal) then return tonumber(bal), 'ledger' end
    end
    return fundBalance(rid), 'local'
end

-- delta may be negative; returns true when applied
local function businessApply(rid, delta, kind, reason, cid)
    if ledgerUsable() then
        local ok, res = pcall(function()
            return exports['qb-management']:ApplyLedgerTransaction('job', Rests[rid].job, 'checking', delta, kind, reason, cid)
        end)
        if ok then return res and true or false end
    end
    if delta < 0 and fundBalance(rid) + delta < 0 then return false end
    MySQL.update.await('INSERT INTO vbrp_restaurant_funds (rid, balance) VALUES (?, ?) ON DUPLICATE KEY UPDATE balance = balance + ?', { rid, delta, delta })
    return true
end

local function giveBank(cid, amount, reason)
    if amount <= 0 then return end
    local P = QBCore.Functions.GetPlayerByCitizenId(cid)
    if P then
        P.Functions.AddMoney('bank', amount, reason)
        toast(P.PlayerData.source, ('You received $%d (%s)'):format(amount, reason), 'success')
    else
        pcall(function()
            MySQL.update.await("UPDATE players SET money = JSON_SET(money, '$.bank', COALESCE(JSON_EXTRACT(money, '$.bank'), 0) + ?) WHERE citizenid = ?", { amount, cid })
        end)
    end
end

-- ---------------------------------------------------------------------------
--  Menu
-- ---------------------------------------------------------------------------
local function dishState(rid, d)
    local m = Menu[rid] and Menu[rid][d.item]
    local enabled, price
    if m then enabled, price = m.enabled, m.price else enabled, price = d.on ~= false, d.price end
    return enabled, clamp(math.floor(tonumber(price) or d.price), d.min, d.max)
end

local function menuFor(rid, includeDisabled)
    local out = {}
    for _, d in ipairs(Config.Dishes) do
        local it = Items[d.item]
        if it then
            local enabled, price = dishState(rid, d)
            if enabled or includeDisabled then
                out[#out + 1] = { item = d.item, label = it.label, image = it.image or (d.item .. '.png'), price = price, enabled = enabled, min = d.min, max = d.max }
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
--  Tickets
-- ---------------------------------------------------------------------------
local function ticketView(t)
    local lines, count = {}, 0
    for _, l in ipairs(t.items) do
        lines[#lines + 1] = { item = l.item, label = (Items[l.item] and Items[l.item].label) or l.item, qty = l.qty }
        count = count + l.qty
    end
    local cookName
    if t.cook then
        local P = QBCore.Functions.GetPlayerByCitizenId(t.cook)
        cookName = P and charName(P) or 'Staff'
    end
    return { id = t.id, status = t.status, customer = t.cname, items = lines, count = count, total = t.subtotal,
        age = os.time() - t.created, cook = cookName, cookCid = t.cook, tip = t.tipmax > 0 }
end

local function saveTicketStatus(t)
    MySQL.update('UPDATE vbrp_restaurant_tickets SET status = ?, cook = ? WHERE id = ?', { t.status, t.cook, t.id })
end

local function openCountFor(cid)
    local n = 0
    for _, t in pairs(Tickets) do if t.cid == cid then n = n + 1 end end
    return n
end

local function refund(t)
    local P = QBCore.Functions.GetPlayerByCitizenId(t.cid)
    if P then
        P.Functions.AddMoney(t.method, t.subtotal, 'restaurant-refund')
        toast(P.PlayerData.source, ('Your restaurant order #%d was cancelled and refunded ($%d)'):format(t.id, t.subtotal), 'error')
    else
        giveBank(t.cid, t.subtotal, 'restaurant-refund')
    end
end

-- ---------------------------------------------------------------------------
--  Callbacks: customer
-- ---------------------------------------------------------------------------
lib.callback.register('vbrp-restaurant:cb:config', function()
    local out = {}
    for _, r in ipairs(Config.Restaurants) do
        out[#out + 1] = { id = r.id, label = r.label, job = r.job, blip = r.blip, points = allPoints(r.id) }
    end
    return out
end)

lib.callback.register('vbrp-restaurant:cb:menu', function(src, rid)
    if not Ready or not Rests[rid] or not rateOK(src) then return { ok = false } end
    if not near(src, rid, 'menu', Config.OrderDistance) then return { ok = false, msg = 'Too far from the menu board' } end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return { ok = false } end
    return { ok = true, mode = 'order', restaurant = Rests[rid].label, rid = rid, dishes = menuFor(rid, false),
        cash = P.PlayerData.money.cash or 0, bank = P.PlayerData.money.bank or 0,
        tipPct = math.floor(Config.Tip.maxPct * 100), maxPerDish = Config.MaxPerDish, maxItems = Config.MaxItems,
        open = staffOnDutyCount(rid) > 0 }
end)

lib.callback.register('vbrp-restaurant:cb:order', function(src, rid, cart, method, tipOn)
    if not Ready or not Rests[rid] or not rateOK(src) then return { ok = false, msg = 'Try again' } end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return { ok = false } end
    if not near(src, rid, 'menu', Config.OrderDistance) then return { ok = false, msg = 'Too far from the menu board' } end
    if method ~= 'cash' and method ~= 'bank' then return { ok = false, msg = 'Choose cash or bank' } end
    if type(cart) ~= 'table' then return { ok = false } end
    local now = os.time()
    if lastOrder[src] and now - lastOrder[src] < Config.OrderCooldownSec then return { ok = false, msg = 'Slow down a little' } end
    local cid = P.PlayerData.citizenid
    if openCountFor(cid) >= Config.MaxOpenPerCustomer then return { ok = false, msg = 'You already have open orders here' } end
    if Config.RequireStaffOnDuty and staffOnDutyCount(rid) == 0 then return { ok = false, msg = 'No staff on duty right now' } end

    local lines, subtotal, count = {}, 0, 0
    for item, qty in pairs(cart) do
        local d = Dishes[tostring(item)]
        qty = math.floor(tonumber(qty) or 0)
        if qty ~= 0 then
            if not d or not Items[d.item] or qty < 1 or qty > Config.MaxPerDish then return { ok = false, msg = 'Invalid order' } end
            local enabled, price = dishState(rid, d)
            if not enabled then return { ok = false, msg = (Items[d.item].label .. ' is not on the menu') } end
            lines[#lines + 1] = { item = d.item, qty = qty, price = price }
            subtotal = subtotal + price * qty
            count = count + qty
        end
    end
    if count < 1 or count > Config.MaxItems then return { ok = false, msg = 'Pick between 1 and ' .. Config.MaxItems .. ' dishes' } end
    if (P.PlayerData.money[method] or 0) < subtotal then return { ok = false, msg = 'Not enough ' .. method } end
    if not P.Functions.RemoveMoney(method, subtotal, 'restaurant-order') then return { ok = false, msg = 'Payment failed' } end

    lastOrder[src] = now
    local tipmax = (tipOn and math.floor(subtotal * Config.Tip.maxPct)) or 0
    local cname = P.PlayerData.charinfo and P.PlayerData.charinfo.firstname or 'Guest'
    local id = MySQL.insert.await('INSERT INTO vbrp_restaurant_tickets (rid, cid, cname, items, subtotal, tipmax, method, status, created) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { rid, cid, cname, json.encode(lines), subtotal, tipmax, method, 'new', now })
    if not id then
        P.Functions.AddMoney(method, subtotal, 'restaurant-order-failed')
        return { ok = false, msg = 'Could not place the order' }
    end
    Tickets[id] = { id = id, rid = rid, cid = cid, cname = cname, items = lines, subtotal = subtotal, tipmax = tipmax, method = method,
        status = 'new', created = now }
    pingStaff(rid, ('New order #%d (%d dishes)'):format(id, count))
    return { ok = true, msg = ('Order #%d placed for $%d. Wait near the counter.'):format(id, subtotal) }
end)

-- ---------------------------------------------------------------------------
--  Callbacks: kitchen
-- ---------------------------------------------------------------------------
lib.callback.register('vbrp-restaurant:cb:kitchen', function(src, rid)
    if not Ready or not Rests[rid] or not rateOK(src) then return { ok = false } end
    local P = QBCore.Functions.GetPlayer(src)
    if not isStaff(P, rid) then return { ok = false, msg = 'Staff only (on duty)' } end
    if not near(src, rid, 'kitchen', Config.StaffDistance) then return { ok = false, msg = 'Too far from the kitchen screen' } end
    local list = {}
    for _, t in pairs(Tickets) do if t.rid == rid then list[#list + 1] = ticketView(t) end end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { ok = true, mode = 'kitchen', restaurant = Rests[rid].label, rid = rid, tickets = list, me = P.PlayerData.citizenid, boss = isBoss(P, rid) }
end)

lib.callback.register('vbrp-restaurant:cb:ticket', function(src, rid, id, action)
    if not Ready or not Rests[rid] or not rateOK(src) then return { ok = false } end
    local P = QBCore.Functions.GetPlayer(src)
    if not isStaff(P, rid) then return { ok = false, msg = 'Staff only (on duty)' } end
    if not near(src, rid, 'kitchen', Config.StaffDistance) then return { ok = false, msg = 'Too far from the kitchen screen' } end
    local t = Tickets[tonumber(id) or -1]
    if not t or t.rid ~= rid then return { ok = false, msg = 'Ticket not found' } end
    local cid = P.PlayerData.citizenid
    if action == 'cook' then
        if t.status ~= 'new' then return { ok = false, msg = 'Already taken' } end
        t.status = 'cooking'; t.cook = cid
    elseif action == 'ready' then
        if t.status ~= 'cooking' then return { ok = false, msg = 'Not cooking' } end
        if t.cook ~= cid and not isBoss(P, rid) then return { ok = false, msg = 'This ticket belongs to another cook' } end
        t.status = 'ready'
        local cust = QBCore.Functions.GetPlayerByCitizenId(t.cid)
        if cust then toast(cust.PlayerData.source, ('Your order #%d is ready at the counter!'):format(t.id), 'success') end
    elseif action == 'cancel' then
        if t.cook and t.cook ~= cid and not isBoss(P, rid) then return { ok = false, msg = 'This ticket belongs to another cook' } end
        refund(t)
        MySQL.update('UPDATE vbrp_restaurant_tickets SET status = ?, finished = ? WHERE id = ?', { 'cancelled', os.time(), t.id })
        Tickets[t.id] = nil
    else
        return { ok = false }
    end
    if Tickets[t.id] then saveTicketStatus(t) end
    pingStaff(rid)
    return { ok = true }
end)

RegisterNetEvent('vbrp-restaurant:server:openPass', function(rid)
    local src = source
    if not Ready or not Rests[rid] or not rateOK(src) then return end
    local P = QBCore.Functions.GetPlayer(src)
    if not isStaff(P, rid) then return toast(src, 'Staff only (on duty)', 'error') end
    if not near(src, rid, 'pass', Config.StaffDistance) then return toast(src, 'Too far from the pass', 'error') end
    local cfg = Rests[rid].pass or {}
    exports['qb-inventory']:OpenInventory(src, passId(rid), { label = Rests[rid].label .. ' Pass', maxweight = cfg.weight or 60000, slots = cfg.slots or 30 })
end)

-- ready tickets for the Deliver order menu
lib.callback.register('vbrp-restaurant:cb:readyList', function(src, rid)
    if not Ready or not Rests[rid] or not rateOK(src) then return {} end
    local P = QBCore.Functions.GetPlayer(src)
    if not isStaff(P, rid) or not near(src, rid, 'deliver', Config.StaffDistance) then return {} end
    local list = {}
    for _, t in pairs(Tickets) do
        if t.rid == rid and t.status == 'ready' then
            local v = ticketView(t)
            local cust = QBCore.Functions.GetPlayerByCitizenId(t.cid)
            v.here = cust ~= nil and near(cust.PlayerData.source, rid, 'deliver', Config.CustomerDeliverDistance)
            list[#list + 1] = v
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end)

-- ---------------------------------------------------------------------------
--  Deliver: pull dishes from the pass, hand them to the customer, pay out
-- ---------------------------------------------------------------------------
local function satisfaction(serveSec, quality)
    local T = Config.Tip
    local speed = clamp(1 - (serveSec - T.fastSec) / math.max(1, (T.slowSec - T.fastSec)), 0, 1)
    local q = clamp(quality / 100, 0, 1)
    local w = T.timeWeight + T.qualityWeight
    return clamp((T.timeWeight * speed + T.qualityWeight * q) / (w > 0 and w or 1), 0, 1)
end

local delivering = {}

RegisterNetEvent('vbrp-restaurant:server:deliver', function(rid, id)
    local src = source
    if not Ready or not Rests[rid] or not rateOK(src) then return end
    local P = QBCore.Functions.GetPlayer(src)
    if not isStaff(P, rid) then return toast(src, 'Staff only (on duty)', 'error') end
    if not near(src, rid, 'deliver', Config.StaffDistance) then return toast(src, 'Too far from the counter', 'error') end
    id = tonumber(id) or -1
    local t = Tickets[id]
    if not t or t.rid ~= rid or t.status ~= 'ready' then return toast(src, 'That order is not ready', 'error') end
    if delivering[id] then return end
    delivering[id] = true

    local function fail(msg) delivering[id] = nil; toast(src, msg, 'error') end

    local cust = QBCore.Functions.GetPlayerByCitizenId(t.cid)
    if not cust then return fail('The customer is not here') end
    local csrc = cust.PlayerData.source
    if not near(csrc, rid, 'deliver', Config.CustomerDeliverDistance) then return fail('The customer is not at the counter') end

    local sid = passId(rid)
    local stash = inv():GetInventory(sid)
    if not stash then return fail('Open the pass once first (it is not loaded)') end
    if stash.isOpen then return fail('The pass is open, close it first') end

    -- pick the best quality dishes from the pass
    local picks, qSum, qN = {}, 0, 0
    for _, l in ipairs(t.items) do
        local slots = {}
        for slot, it in pairs(stash.items) do
            if it and it.name == l.item then
                slots[#slots + 1] = { slot = it.slot or slot, amount = it.amount or 1, info = it.info, q = tonumber(it.info and it.info.quality) or Config.DefaultQuality }
            end
        end
        table.sort(slots, function(a, b) return a.q > b.q end)
        local need = l.qty
        for _, s in ipairs(slots) do
            if need <= 0 then break end
            local take = math.min(need, s.amount)
            picks[#picks + 1] = { item = l.item, slot = s.slot, n = take, info = s.info }
            qSum = qSum + s.q * take; qN = qN + take
            need = need - take
        end
        if need > 0 then
            local label = Items[l.item] and Items[l.item].label or l.item
            return fail(('The pass is missing %dx %s'):format(need, label))
        end
    end

    -- the customer must be able to carry everything
    local totals = {}
    for _, p in ipairs(picks) do totals[p.item] = (totals[p.item] or 0) + p.n end
    for item, n in pairs(totals) do
        local ok, can = pcall(function() return inv():CanAddItem(csrc, item, n) end)
        if not ok or not can then return fail('The customer cannot carry the order') end
    end

    local removed, given = {}, {}
    local good = true
    for _, p in ipairs(picks) do
        local ok, res = pcall(function() return inv():RemoveItem(sid, p.item, p.n, p.slot, 'vbrp-restaurant:deliver') end)
        if ok and res then removed[#removed + 1] = p else good = false; break end
    end
    if good then
        for _, p in ipairs(picks) do
            local ok, res = pcall(function() return inv():AddItem(csrc, p.item, p.n, false, p.info, 'vbrp-restaurant:deliver') end)
            if ok and res then given[#given + 1] = p else good = false; break end
        end
    end
    if not good then
        for _, p in ipairs(given) do pcall(function() inv():RemoveItem(csrc, p.item, p.n, false, 'vbrp-restaurant:rollback') end) end
        for _, p in ipairs(removed) do pcall(function() inv():AddItem(sid, p.item, p.n, false, p.info, 'vbrp-restaurant:rollback') end) end
        return fail('Could not hand over the order, try again')
    end

    -- satisfaction and tip
    local now = os.time()
    local serveSec = now - t.created
    local quality = qN > 0 and (qSum / qN) or Config.DefaultQuality
    local sat = satisfaction(serveSec, quality)
    local tip = 0
    if t.tipmax > 0 and sat >= Config.Tip.minSat then
        tip = math.floor(t.tipmax * sat)
        if (cust.PlayerData.money[t.method] or 0) < tip or not cust.Functions.RemoveMoney(t.method, tip, 'restaurant-tip') then tip = 0 end
    end

    -- business income + commission
    businessApply(rid, t.subtotal, 'deposit', ('Restaurant order #%d'):format(t.id), t.cid)
    local sid2 = P.PlayerData.citizenid
    local function commission(cid, share)
        local amt = math.min(Config.CommissionMax, math.floor(t.subtotal * share))
        if amt > 0 and businessApply(rid, -amt, 'withdraw', ('Commission order #%d'):format(t.id), cid) then
            giveBank(cid, amt, 'restaurant-commission')
        end
    end
    commission(sid2, Config.Commission.server)
    if t.cook then commission(t.cook, Config.Commission.cook) end
    if tip > 0 then giveBank(sid2, tip, 'restaurant-tip') end

    MySQL.update('UPDATE vbrp_restaurant_tickets SET status = ?, finished = ?, tip = ?, sat = ?, serve_sec = ?, server = ? WHERE id = ?',
        { 'done', now, tip, math.floor(sat * 100), serveSec, sid2, t.id })
    Tickets[id] = nil
    delivering[id] = nil

    local stars = math.max(1, math.floor(sat * 5 + 0.5))
    toast(csrc, ('Enjoy your meal! Order #%d served in %ds (%d/5 stars)%s'):format(t.id, serveSec, stars, tip > 0 and (', tip $' .. tip) or ''), 'success')
    toast(src, ('Order #%d delivered. Satisfaction %d/5%s'):format(t.id, stars, tip > 0 and (', tip $' .. tip) or ''), 'success')
    pingStaff(rid)
end)

-- ---------------------------------------------------------------------------
--  Manager
-- ---------------------------------------------------------------------------
local function gradeList(job)
    local list = {}
    local j = QBCore.Shared.Jobs[job]
    if j then
        for lvl, g in pairs(j.grades) do
            list[#list + 1] = { level = tonumber(lvl), name = g.name, pay = g.payment or 0, boss = g.isboss and true or false }
        end
    end
    table.sort(list, function(a, b) return a.level < b.level end)
    return list
end

local function managerCheck(src, rid)
    if not Ready or not Rests[rid] or not rateOK(src) then return nil end
    local P = QBCore.Functions.GetPlayer(src)
    if not isBoss(P, rid) then toast(src, 'Managers only (on duty)', 'error'); return nil end
    if not near(src, rid, 'manager', Config.StaffDistance) then toast(src, 'Too far from the manager desk', 'error'); return nil end
    return P
end

lib.callback.register('vbrp-restaurant:cb:manage', function(src, rid)
    local P = managerCheck(src, rid)
    if not P then return { ok = false } end
    local r = Rests[rid]
    local staff = {}
    for s, p in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = p.PlayerData.job
        if j.name == r.job then
            staff[#staff + 1] = { cid = p.PlayerData.citizenid, name = charName(p), grade = j.grade.level, gradeName = j.grade.name, duty = j.onduty and true or false, boss = (j.isboss or j.grade.isboss) and true or false, src = s }
        end
    end
    local today = MySQL.single.await("SELECT COUNT(*) AS n, COALESCE(SUM(subtotal),0) AS rev, COALESCE(SUM(tip),0) AS tips, COALESCE(AVG(sat),0) AS sat, COALESCE(AVG(serve_sec),0) AS spd FROM vbrp_restaurant_tickets WHERE rid = ? AND status = 'done' AND DATE(FROM_UNIXTIME(finished)) = CURDATE()", { rid }) or {}
    local week = MySQL.query.await("SELECT DATE(FROM_UNIXTIME(finished)) AS d, COUNT(*) AS n, SUM(subtotal) AS rev FROM vbrp_restaurant_tickets WHERE rid = ? AND status = 'done' AND finished > ? GROUP BY DATE(FROM_UNIXTIME(finished)) ORDER BY d DESC LIMIT 7", { rid, os.time() - 8 * 86400 }) or {}
    local weekOut = {}
    for _, w in ipairs(week) do weekOut[#weekOut + 1] = { day = tostring(w.d), n = tonumber(w.n) or 0, rev = tonumber(w.rev) or 0 } end
    local bal, mode = businessBalance(rid)
    return { ok = true, mode = 'manage', restaurant = r.label, rid = rid, dishes = menuFor(rid, true), staff = staff, grades = gradeList(r.job),
        sales = { orders = tonumber(today.n) or 0, revenue = tonumber(today.rev) or 0, tips = tonumber(today.tips) or 0,
            sat = math.floor((tonumber(today.sat) or 0)), speed = math.floor(tonumber(today.spd) or 0), week = weekOut },
        balance = bal, balanceMode = mode, me = P.PlayerData.citizenid }
end)

lib.callback.register('vbrp-restaurant:cb:setDish', function(src, rid, item, enabled, price)
    local P = managerCheck(src, rid)
    if not P then return { ok = false } end
    local d = Dishes[tostring(item)]
    if not d then return { ok = false, msg = 'Unknown dish' } end
    price = math.floor(tonumber(price) or -1)
    if price < d.min or price > d.max then return { ok = false, msg = ('Price must be between $%d and $%d'):format(d.min, d.max) } end
    enabled = enabled and true or false
    Menu[rid] = Menu[rid] or {}
    Menu[rid][d.item] = { enabled = enabled, price = price }
    MySQL.update('INSERT INTO vbrp_restaurant_menu (rid, item, enabled, price) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE enabled = VALUES(enabled), price = VALUES(price)',
        { rid, d.item, enabled and 1 or 0, price })
    return { ok = true }
end)

lib.callback.register('vbrp-restaurant:cb:hire', function(src, rid, target, grade)
    local P = managerCheck(src, rid)
    if not P then return { ok = false } end
    local r = Rests[rid]
    target = tonumber(target)
    grade = math.floor(tonumber(grade) or -1)
    local T = target and QBCore.Functions.GetPlayer(target)
    if not T or target == src then return { ok = false, msg = 'Player not found' } end
    local g = QBCore.Shared.Jobs[r.job] and QBCore.Shared.Jobs[r.job].grades[tostring(grade)]
    if not g then return { ok = false, msg = 'Invalid grade' } end
    if g.isboss and not Config.AllowBossPromotion then return { ok = false, msg = 'Boss grades cannot be assigned here' } end
    local tp, mp = GetEntityCoords(GetPlayerPed(target)), GetEntityCoords(GetPlayerPed(src))
    if #(tp - mp) > Config.HireDistance then return { ok = false, msg = 'That player is too far away' } end
    local tj = T.PlayerData.job
    if tj.name == r.job and (tj.isboss or tj.grade.isboss) then return { ok = false, msg = 'You cannot change a manager' } end
    T.Functions.SetJob(r.job, grade)
    toast(target, ('You are now %s at %s'):format(g.name, r.label), 'success')
    return { ok = true, msg = charName(T) .. ' hired as ' .. g.name }
end)

lib.callback.register('vbrp-restaurant:cb:setGrade', function(src, rid, cid, grade)
    local P = managerCheck(src, rid)
    if not P then return { ok = false } end
    local r = Rests[rid]
    local T = QBCore.Functions.GetPlayerByCitizenId(tostring(cid))
    if not T or T.PlayerData.job.name ~= r.job then return { ok = false, msg = 'Employee not online' } end
    grade = math.floor(tonumber(grade) or -1)
    local g = QBCore.Shared.Jobs[r.job] and QBCore.Shared.Jobs[r.job].grades[tostring(grade)]
    if not g then return { ok = false, msg = 'Invalid grade' } end
    if g.isboss and not Config.AllowBossPromotion then return { ok = false, msg = 'Boss grades cannot be assigned here' } end
    if T.PlayerData.job.isboss or T.PlayerData.job.grade.isboss then return { ok = false, msg = 'You cannot change a manager' } end
    T.Functions.SetJob(r.job, grade)
    toast(T.PlayerData.source, ('Your grade is now %s'):format(g.name), 'primary')
    return { ok = true, msg = 'Grade updated' }
end)

lib.callback.register('vbrp-restaurant:cb:fire', function(src, rid, cid)
    local P = managerCheck(src, rid)
    if not P then return { ok = false } end
    local r = Rests[rid]
    local T = QBCore.Functions.GetPlayerByCitizenId(tostring(cid))
    if not T or T.PlayerData.job.name ~= r.job then return { ok = false, msg = 'Employee not online' } end
    if T.PlayerData.job.isboss or T.PlayerData.job.grade.isboss then return { ok = false, msg = 'You cannot fire a manager' } end
    T.Functions.SetJob('unemployed', 0)
    toast(T.PlayerData.source, 'You were fired from ' .. r.label, 'error')
    return { ok = true, msg = charName(T) .. ' was fired' }
end)

-- only for the local fallback balance (with qb-management use its own finance menu)
lib.callback.register('vbrp-restaurant:cb:withdraw', function(src, rid, amount)
    local P = managerCheck(src, rid)
    if not P then return { ok = false } end
    local _, mode = businessBalance(rid)
    if mode ~= 'local' then return { ok = false, msg = 'Use the qb-management finance menu for this account' } end
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 then return { ok = false, msg = 'Invalid amount' } end
    if not businessApply(rid, -amount, 'withdraw', 'Manager withdrawal', P.PlayerData.citizenid) then return { ok = false, msg = 'Not enough funds' } end
    P.Functions.AddMoney('bank', amount, 'restaurant-withdraw')
    return { ok = true, msg = ('$%d moved to your bank'):format(amount) }
end)

-- ---------------------------------------------------------------------------
--  Admin: set a point to your current position
-- ---------------------------------------------------------------------------
local FIELDS = { menu = true, kitchen = true, pass = true, deliver = true, manager = true }

QBCore.Commands.Add(Config.SetCommand, 'Set a restaurant point here: /' .. Config.SetCommand .. ' <id> <menu|kitchen|pass|deliver|manager>',
    { { name = 'id', help = 'restaurant id' }, { name = 'field', help = 'menu | kitchen | pass | deliver | manager' } }, true,
    function(src, args)
        local rid, field = tostring(args[1] or ''), tostring(args[2] or ''):lower()
        if not Rests[rid] or not FIELDS[field] then return toast(src, 'Usage: /' .. Config.SetCommand .. ' <id> <menu|kitchen|pass|deliver|manager>', 'error') end
        local c = GetEntityCoords(GetPlayerPed(src))
        Overrides[rid] = Overrides[rid] or {}
        Overrides[rid][field] = vec3(c.x, c.y, c.z)
        MySQL.update('INSERT INTO vbrp_restaurant_pos (rid, field, x, y, z) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE x = VALUES(x), y = VALUES(y), z = VALUES(z)',
            { rid, field, c.x, c.y, c.z })
        TriggerClientEvent('vbrp-restaurant:client:reload', -1)
        toast(src, ('%s: %s point saved'):format(rid, field), 'success')
    end, Config.AdminPermission)

QBCore.Commands.Add(Config.ListCommand, 'List restaurants', {}, false, function(src)
    for _, r in ipairs(Config.Restaurants) do
        toast(src, ('%s (job %s) fields: menu kitchen pass deliver manager'):format(r.id, r.job), 'primary')
    end
end, Config.AdminPermission)

-- ---------------------------------------------------------------------------
--  Startup: tables, menu, overrides, open tickets
-- ---------------------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_restaurant_menu (
        rid VARCHAR(48) NOT NULL, item VARCHAR(48) NOT NULL, enabled TINYINT NOT NULL DEFAULT 1, price INT NOT NULL,
        PRIMARY KEY (rid, item))]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_restaurant_pos (
        rid VARCHAR(48) NOT NULL, field VARCHAR(16) NOT NULL, x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL,
        PRIMARY KEY (rid, field))]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_restaurant_funds (
        rid VARCHAR(48) NOT NULL, balance INT NOT NULL DEFAULT 0, PRIMARY KEY (rid))]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_restaurant_tickets (
        id INT NOT NULL AUTO_INCREMENT, rid VARCHAR(48) NOT NULL, cid VARCHAR(50) NOT NULL, cname VARCHAR(60) NOT NULL DEFAULT '',
        items LONGTEXT NOT NULL, subtotal INT NOT NULL, tipmax INT NOT NULL DEFAULT 0, method VARCHAR(8) NOT NULL DEFAULT 'bank',
        status VARCHAR(12) NOT NULL DEFAULT 'new', cook VARCHAR(50) NULL, server VARCHAR(50) NULL,
        created INT NOT NULL, finished INT NULL, tip INT NOT NULL DEFAULT 0, sat INT NULL, serve_sec INT NULL,
        PRIMARY KEY (id), KEY idx_rid_status (rid, status))]])

    for _, m in ipairs(MySQL.query.await('SELECT rid, item, enabled, price FROM vbrp_restaurant_menu') or {}) do
        Menu[m.rid] = Menu[m.rid] or {}
        Menu[m.rid][m.item] = { enabled = m.enabled == 1, price = m.price }
    end
    for _, p in ipairs(MySQL.query.await('SELECT rid, field, x, y, z FROM vbrp_restaurant_pos') or {}) do
        Overrides[p.rid] = Overrides[p.rid] or {}
        Overrides[p.rid][p.field] = vec3(p.x + 0.0, p.y + 0.0, p.z + 0.0)
    end
    for _, row in ipairs(MySQL.query.await("SELECT * FROM vbrp_restaurant_tickets WHERE status IN ('new','cooking','ready')") or {}) do
        local items = json.decode(row.items) or {}
        Tickets[row.id] = { id = row.id, rid = row.rid, cid = row.cid, cname = row.cname, items = items, subtotal = row.subtotal,
            tipmax = row.tipmax, method = row.method, status = row.status, cook = row.cook, created = row.created }
    end
    Ready = true
    print('[vbrp-restaurant] ready')
end)
