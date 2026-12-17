-- Orders: the mechanic builds a quote, the customer approves and pays the shop, the mechanic does the work line by line,
-- the shop pays the commission when the last line is done. Prices, parts and condition are decided here.
local QBCore = MX.QB
local SYS = MX.SYS

local pending = {}        -- order id -> { customer = src, mech = src, expires = os.time() }
local lastPerform = {}    -- src -> GetGameTimer()

local COSMETIC_KINDS = { mod = true, color1 = true, color2 = true, pearl = true, wheelcolor = true, wheeltype = true, tint = true,
    plate = true, neon = true, xenon = true, livery = true, extra = true }
local PERF_MODS = { [11] = true, [12] = true, [13] = true, [15] = true, [16] = true, [18] = true }

local function itemLabel(name)
    local it = QBCore.Shared.Items[name]
    return it and it.label or name
end

local function itemCount(src, name)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, name) end)
    return ok and tonumber(n) or 0
end

local function removeItem(src, name, qty)
    local ok, res = pcall(function() return exports['qb-inventory']:RemoveItem(src, name, qty, false, 'vbrp-mechanic') end)
    return ok and res ~= false
end

-- ---------------------------------------------------------------------------
--  pricing: turns what the client asked for into authoritative lines
-- ---------------------------------------------------------------------------
local function cosmeticKey(kind, value)
    if kind == 'mod' then return value.type end
    if kind == 'color1' then return 'paint' end
    if kind == 'color2' then return 'secondary' end
    if kind == 'pearl' then return 'pearl' end
    if kind == 'wheelcolor' then return 'wheelcolor' end
    if kind == 'wheeltype' then return 'wheeltype' end
    if kind == 'neon' then return 'neon' end
    if kind == 'xenon' then return value.color ~= nil and 'xenon' or 'xenon' end
    return kind
end

local function validCosmetic(kind, value)
    if not COSMETIC_KINDS[kind] then return nil end
    local function int(v, lo, hi) return MX.isInt(v) and v >= lo and v <= hi end
    if kind == 'mod' then
        if type(value) ~= 'table' or not int(value.type, 0, 49) or PERF_MODS[value.type] or not int(value.index, -1, 300) then return nil end
        return { type = value.type, index = value.index }
    elseif kind == 'color1' or kind == 'color2' or kind == 'pearl' or kind == 'wheelcolor' then
        if not int(value, 0, 160) then return nil end
        return value
    elseif kind == 'wheeltype' then
        if not int(value, 0, 12) then return nil end
        return value
    elseif kind == 'tint' then
        if not int(value, 0, 6) then return nil end
        return value
    elseif kind == 'plate' then
        if not int(value, 0, 5) then return nil end
        return value
    elseif kind == 'livery' then
        if not int(value, -1, 60) then return nil end
        return value
    elseif kind == 'extra' then
        if type(value) ~= 'table' or not int(value.id, 0, 20) or type(value.on) ~= 'boolean' then return nil end
        return { id = value.id, on = value.on }
    elseif kind == 'neon' then
        if type(value) ~= 'table' or type(value.on) ~= 'boolean' then return nil end
        local out = { on = value.on }
        if value.on then
            for _, c in ipairs({ 'r', 'g', 'b' }) do
                if not int(value[c], 0, 255) then return nil end
                out[c] = value[c]
            end
        end
        return out
    elseif kind == 'xenon' then
        if type(value) ~= 'table' or type(value.on) ~= 'boolean' or not int(value.color, -1, 12) then return nil end
        return { on = value.on, color = value.color }
    end
    return nil
end

--- Builds one authoritative line from a client request, or nil + error.
local function buildLine(req, row, level, shopCfg, field)
    if type(req) ~= 'table' then return nil, 'bad_line' end
    local labour = shopCfg.labour
    local t = req.t

    if t == 'repair' then
        local sys = SYS[req.system]
        if not sys then return nil, 'bad_system' end
        if level < sys.level then return nil, 'level_too_low', sys.level end
        local cap = field and Config.Field.maxRestore or 100
        local cur = row[sys.key] or 100
        if cur >= cap - 0.5 then return nil, 'nothing_to_repair' end
        local kits = math.ceil((cap - cur) / sys.restore)
        local price = MX.round(kits * sys.price * labour * (field and Config.Field.priceMultiplier or 1))
        return { t = 'repair', system = sys.key, kits = kits, price = price, cap = cap,
                 label = ('%s repair (%d x %s)'):format(sys.label, kits, itemLabel(sys.part)) }

    elseif t == 'tune' then
        if field then return nil, 'not_in_field' end
        local def = Config.Tuning.stats[req.stat]
        if not def then return nil, 'bad_stat' end
        local lvl = req.level
        if not MX.isInt(lvl) or lvl < 0 or lvl > #def.prices then return nil, 'bad_level' end
        local tune = MX.decode(row.tune)
        local cur = tonumber(tune[req.stat]) or 0
        if lvl == cur then return nil, 'no_change' end
        if lvl > 0 and level < def.levels[lvl] then return nil, 'level_too_low', def.levels[lvl] end
        if (row[def.system] or 100) < Config.Tuning.minCondition then return nil, 'too_damaged', def.system end
        local price = 0
        for i = cur + 1, lvl do price = price + def.prices[i] end
        return { t = 'tune', stat = req.stat, level = lvl, price = MX.round(price * labour),
                 label = lvl == 0 and ('%s: remove tuning'):format(def.label) or ('%s: stage %d'):format(def.label, lvl) }

    elseif t == 'swap' then
        if field then return nil, 'not_in_field' end
        local def
        for _, s in ipairs(Config.EngineSwaps) do if s.key == req.key then def = s end end
        if not def then return nil, 'bad_swap' end
        if row.swap == def.key then return nil, 'no_change' end
        if level < def.level then return nil, 'level_too_low', def.level end
        if (row.engine or 100) < Config.Tuning.minCondition then return nil, 'too_damaged', 'engine' end
        return { t = 'swap', key = def.key, price = MX.round(def.price * labour), label = 'Engine: ' .. def.label }

    elseif t == 'handling' then
        if field then return nil, 'not_in_field' end
        local H = Config.Handling
        if level < H.level then return nil, 'level_too_low', H.level end
        local slider
        for _, s in ipairs(H.sliders) do if s.key == req.key then slider = s end end
        if not slider then return nil, 'bad_slider' end
        local v = req.value
        if not MX.isInt(v) or v < -H.range or v > H.range then return nil, 'bad_value' end
        local cur = tonumber(MX.decode(row.handling)[slider.key]) or 0
        if v == cur then return nil, 'no_change' end
        return { t = 'handling', key = slider.key, value = v, price = MX.round(H.price * labour), label = ('%s: %+d%%'):format(slider.label, v) }

    elseif t == 'cosmetic' then
        if field then return nil, 'not_in_field' end
        if level < Config.Cosmetics.level then return nil, 'level_too_low', Config.Cosmetics.level end
        local value = validCosmetic(req.kind, req.value)
        if value == nil then return nil, 'bad_cosmetic' end
        local pk = cosmeticKey(req.kind, type(value) == 'table' and value or {})
        local base = Config.Cosmetics.prices[pk] or Config.Cosmetics.default
        return { t = 'cosmetic', kind = req.kind, value = value, price = MX.round(base * labour), label = MX.clean(req.label, 70) or 'Customisation' }

    elseif t == 'dyno' then
        if field then return nil, 'not_in_field' end
        return { t = 'dyno', price = MX.round(Config.Dyno.price * labour), label = 'Dyno run' }
    end
    return nil, 'bad_line'
end

-- ---------------------------------------------------------------------------
--  orders table helpers
-- ---------------------------------------------------------------------------
local function loadOrder(id)
    id = tonumber(id)
    if not id then return nil end
    local row = MySQL.single.await('SELECT * FROM vbrp_mech_orders WHERE id = ?', { id })
    if not row then return nil end
    row.lines = MX.decode(row.lines)
    if row.lines[1] == nil and next(row.lines) ~= nil then row.lines = {} end
    return row
end

local function orderView(o)
    return { id = o.id, shop = o.shop, plate = o.plate, model = o.model, customer = o.customer_name, mechanic = o.mech_name, total = o.total,
             lines = o.lines, done = o.done_lines, status = o.status, free = o.free == 1, field = o.field == 1, commission = o.commission }
end

local function tellMechanic(o, extra)
    local P = MX.QB.Functions.GetPlayerByCitizenId(o.mech_cid)
    if P then
        local data = orderView(o)
        for k, v in pairs(extra or {}) do data[k] = v end
        TriggerClientEvent('vbrp-mechanic:client:orderUpdate', P.PlayerData.source, data)
    end
end

-- ---------------------------------------------------------------------------
--  charging
-- ---------------------------------------------------------------------------
local function charge(P, o, account)
    if account ~= 'cash' and account ~= 'bank' then return false, 'bad_account' end
    local total = o.total
    if total > 0 then
        if not P.Functions.RemoveMoney(account, total, 'mechanic-order-' .. o.id) then return false, 'insufficient_funds' end
        local ok = MX.ledger(o.shop, total, 'invoice', ('Order #%d %s'):format(o.id, o.plate), P.PlayerData.citizenid)
        if not ok then
            P.Functions.AddMoney(account, total, 'mechanic-order-refund-' .. o.id)
            return false, 'shop_account_error'
        end
    end
    MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'paid', account = ?, paid_at = NOW() WHERE id = ? AND status = 'quote'", { account, o.id })
    o.status = 'paid'
    return true
end

-- ---------------------------------------------------------------------------
--  quote
-- ---------------------------------------------------------------------------
local function workContext(src, P, p, plate)
    local shop = MX.shopOf(P)
    if p.ctx == 'field' then
        if itemCount(src, Config.Items.toolbox) < 1 then return nil, 'need_toolbox' end
        local ent = MX.vehicleNear(src, p.netId, plate, Config.FieldDistance)
        if not ent then return nil, 'vehicle_not_here' end
        return { field = true, ent = ent }
    end
    local ent = MX.vehicleNear(src, p.netId, plate, 14.0)
    if not ent then return nil, 'vehicle_not_here' end
    if not MX.stationNear(src, shop, { bay = true }) then return nil, 'not_at_bay' end
    if not MX.bayOf(shop, ent) then return nil, 'vehicle_not_in_bay' end
    return { field = false, ent = ent }
end

MX.W.quote = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    if not MX.onDuty(P) then return MX.fail('off_duty') end
    local plate = MX.plate(p.plate)
    if not plate then return MX.fail('bad_plate') end
    if type(p.lines) ~= 'table' or #p.lines < 1 or #p.lines > Config.Orders.maxLines then return MX.fail('bad_lines') end
    local ctx, err = workContext(src, P, p, plate)
    if not ctx then return MX.fail(err) end

    local cid = P.PlayerData.citizenid
    if not MX.rate(src, 'quote', 30, 6) then return MX.fail('rate_limited') end

    -- an open order for this mechanic and vehicle blocks a second one
    local open = MySQL.single.await("SELECT id, status FROM vbrp_mech_orders WHERE mech_cid = ? AND status IN ('quote','paid') ORDER BY id DESC LIMIT 1", { cid })
    if open and open.status == 'quote' and not pending[open.id] then
        MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'expired' WHERE id = ?", { open.id })   -- an unanswered quote that nobody is waiting on any more
        open = nil
    end
    if open then return MX.fail('open_order', { id = open.id }) end

    -- customer
    local customer, free = nil, false
    if p.customer == 'free' then
        if not (Config.Orders.freeForBoss and MX.isBoss(P)) then return MX.fail('forbidden') end
        free = true
    elseif p.customer == 'self' then
        customer = P
    else
        local id = tonumber(p.customer)
        if not id or not MX.isInt(id) then return MX.fail('bad_customer') end
        local C = MX.player(id)
        if not C then return MX.fail('customer_offline') end
        if C.PlayerData.citizenid == cid then
            customer = P
        else
            local a, b = GetPlayerPed(src), GetPlayerPed(id)
            if a == 0 or b == 0 or #(GetEntityCoords(a) - GetEntityCoords(b)) > Config.Orders.customerRange then return MX.fail('customer_far') end
            customer = C
        end
    end

    local row = MX.getVehicle(plate)
    local level = MX.level(P)
    local shopCfg = MX.shop(shop)
    local lines, total, seen = {}, 0, {}
    for _, req in ipairs(p.lines) do
        local line, e, extra = buildLine(req, row, level, shopCfg, ctx.field)
        if not line then return MX.fail(e, { need = extra, line = type(req) == 'table' and req.t or nil }) end
        local key = line.t .. ':' .. tostring(line.system or line.stat or line.key or line.kind or '') .. ':' .. (line.t == 'cosmetic' and json.encode(line.value) or '')
        if line.t ~= 'cosmetic' and seen[key] then return MX.fail('duplicate_line') end
        seen[key] = true
        lines[#lines + 1] = line
        total = total + line.price
    end
    if free then total = 0 end
    if total <= 0 and not free then return MX.fail('nothing_to_do') end

    local selfPay = customer ~= nil and customer.PlayerData.citizenid == cid
    local label = MX.clean(p.label, 60)
    local id = MySQL.insert.await(
        'INSERT INTO vbrp_mech_orders (shop, plate, model, customer_cid, customer_name, mech_cid, mech_name, `lines`, total, free, field, status) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { shop, plate, label or '', customer and customer.PlayerData.citizenid or '', customer and MX.name(customer) or (free and 'No charge' or ''), cid, MX.name(P),
          json.encode(lines), total, (free or selfPay) and 1 or 0, ctx.field and 1 or 0, 'quote' })
    if not id then return MX.fail('failed') end
    local o = loadOrder(id)
    if selfPay then o.free = 1; MySQL.update.await('UPDATE vbrp_mech_orders SET free = 1 WHERE id = ?', { id }) end   -- no commission on own jobs

    if free then
        MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'paid', paid_at = NOW() WHERE id = ?", { id })
        o.status = 'paid'
        MX.audit(src, 'order_free', shop, id, { plate = plate, lines = #lines })
        return { ok = true, order = orderView(o) }
    end

    if selfPay then
        local ok, e2 = charge(P, o, p.account == 'cash' and 'cash' or 'bank')
        if not ok then
            MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'cancelled' WHERE id = ?", { id })
            return MX.fail(e2)
        end
        MX.audit(src, 'order_paid', shop, id, { plate = plate, total = total, self = true })
        o = loadOrder(id)
        return { ok = true, order = orderView(o) }
    end

    -- ask the customer
    local csrc = customer.PlayerData.source
    pending[id] = { customer = csrc, mech = src, expires = os.time() + Config.Orders.quoteSeconds }
    local view = orderView(o)
    view.shopLabel = P.PlayerData.job.label
    view.expires = Config.Orders.quoteSeconds
    view.model = label
    TriggerClientEvent('vbrp-mechanic:client:quote', csrc, view)
    MX.audit(src, 'quote', shop, id, { plate = plate, total = total, customer = customer.PlayerData.citizenid })
    return { ok = true, order = view, waiting = true }
end

-- the customer answers
RegisterNetEvent('vbrp-mechanic:server:respond', function(id, accept, account)
    local src = source
    id = tonumber(id)
    local pend = id and pending[id]
    if not pend or pend.customer ~= src then return end
    local P = MX.player(src)
    if not P then return end
    local result = MX.withLock('order:' .. id, function()
        local o = loadOrder(id)
        if not o or o.status ~= 'quote' then return MX.fail('gone') end
        if o.customer_cid ~= P.PlayerData.citizenid then return MX.fail('forbidden') end
        pending[id] = nil
        if os.time() > pend.expires then
            MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'expired' WHERE id = ?", { id })
            o.status = 'expired'
            return { ok = false, error = 'expired', order = o }
        end
        if accept ~= true then
            MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'declined' WHERE id = ?", { id })
            o.status = 'declined'
            return { ok = true, order = o }
        end
        local ok, err = charge(P, o, account == 'cash' and 'cash' or 'bank')
        if not ok then
            pending[id] = pend   -- the customer may try again (other account) until the quote runs out
            return { ok = false, error = err, order = o }
        end
        MX.audit(pend.mech, 'order_paid', o.shop, id, { plate = o.plate, total = o.total, customer = o.customer_cid })
        return { ok = true, order = o }
    end)
    local o = result.order or loadOrder(id)
    if o then tellMechanic(o, { error = result.ok == false and result.error or nil }) end
    if result.ok == false then
        local msg = ({ insufficient_funds = 'You cannot afford this.', expired = 'The quote expired.', shop_account_error = 'The shop account could not take the payment.' })[result.error]
        MX.notify(src, msg or 'Could not pay for this order.', 'error')
    elseif accept == true then
        MX.notify(src, ('Paid $%d. The mechanic can start now.'):format(result.order.total), 'success')
    end
end)

CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()
        for id, pend in pairs(pending) do
            if now > pend.expires + 2 then
                pending[id] = nil
                MX.withLock('order:' .. id, function()
                    local o = loadOrder(id)
                    if o and o.status == 'quote' then
                        MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'expired' WHERE id = ?", { id })
                        o.status = 'expired'
                        tellMechanic(o)
                    end
                    return { ok = true }
                end)
            end
        end
    end
end)

-- ---------------------------------------------------------------------------
--  perform one line (the client plays the progress bar first; the server enforces the pace)
-- ---------------------------------------------------------------------------
local function dynoFor(row)
    local tune = MX.decode(row.tune)
    local swap = { dyno = 1.0 }
    for _, s in ipairs(Config.EngineSwaps) do if s.key == row.swap then swap = s end end
    local stage = (tune.engine or 0) + (tune.transmission or 0) + (tune.turbo or 0) * 2
    local health = 0.55 + 0.45 * ((row.engine or 100) / 100)
    local hp = (Config.Dyno.baseHp + stage * Config.Dyno.perStage) * swap.dyno * health
    local tq = (Config.Dyno.baseTorque + stage * Config.Dyno.perStage * 0.8) * swap.dyno * health
    local zs = Config.Dyno.baseZeroToSixty / (0.55 + 0.45 * swap.dyno + stage * 0.015) / health
    return { hp = MX.round(hp), torque = MX.round(tq), zeroToSixty = MX.round(zs * 10) / 10 }
end

local function applyLine(src, P, o, line, row, field)
    local effect = { t = line.t }
    if line.t == 'repair' then
        local sys = SYS[line.system]
        local cur = row[sys.key] or 100
        local cap = line.cap or 100
        local used = 0
        if cur < cap - 0.5 then
            used = math.min(line.kits, math.ceil((cap - cur) / sys.restore))
            local have = itemCount(src, sys.part)
            if have < used then return nil, 'missing_parts', { item = sys.part, label = itemLabel(sys.part), need = used, have = have } end
            if not removeItem(src, sys.part, used) then return nil, 'missing_parts', { item = sys.part, label = itemLabel(sys.part), need = used, have = have } end
            row[sys.key] = math.min(cap, cur + used * sys.restore)
        end
        effect.system = sys.key; effect.value = row[sys.key]; effect.used = used
    elseif line.t == 'tune' then
        local tune = MX.decode(row.tune)
        tune[line.stat] = line.level
        row.tune = json.encode(tune)
        effect.stat = line.stat; effect.level = line.level
    elseif line.t == 'swap' then
        row.swap = line.key
        for _, s in ipairs(Config.EngineSwaps) do if s.key == line.key then effect.modLevel = s.modLevel end end
        effect.key = line.key
    elseif line.t == 'handling' then
        local h = MX.decode(row.handling)
        h[line.key] = line.value
        row.handling = json.encode(h)
        effect.key = line.key; effect.value = line.value
    elseif line.t == 'cosmetic' then
        effect.kind = line.kind; effect.value = line.value
    elseif line.t == 'dyno' then
        effect.result = dynoFor(row)
    end
    return effect
end

MX.W.perform = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    if not MX.onDuty(P) then return MX.fail('off_duty') end
    local id = tonumber(p.id)
    if not id then return MX.fail('bad_order') end
    local now = GetGameTimer()

    return MX.withLock('order:' .. id, function()
        local o = loadOrder(id)
        if not o or o.shop ~= shop or o.mech_cid ~= P.PlayerData.citizenid then return MX.fail('unknown_order') end
        if o.status ~= 'paid' then return MX.fail('not_paid') end
        local idx = o.done_lines + 1
        local line = o.lines[idx]
        if not line then return MX.fail('already_done') end
        -- the client plays a progress bar per line; the server holds it to the same pace (same durations as client/work.lua)
        local secs = Config.Work.secondsPerLine
        if line.t == 'dyno' then secs = Config.Dyno.seconds
        elseif line.t == 'cosmetic' then secs = math.max(3, math.floor(Config.Work.secondsPerLine * 0.6)) end
        if lastPerform[src] and now - lastPerform[src] < (secs - 1.5) * 1000 then return MX.fail('too_fast') end
        local ctx, err = workContext(src, P, { ctx = o.field == 1 and 'field' or 'bay', netId = p.netId }, o.plate)
        if not ctx then return MX.fail(err) end
        local row = MX.getVehicle(o.plate)
        local effect, e, extra = applyLine(src, P, o, line, row, o.field == 1)
        if not effect then return MX.fail(e, extra) end
        lastPerform[src] = now
        MX.saveVehicle(o.plate, true)
        MySQL.update.await('UPDATE vbrp_mech_orders SET done_lines = ? WHERE id = ?', { idx, id })
        o.done_lines = idx

        local result = { ok = true, effect = effect, done = idx, total = #o.lines, condition = MX.conditionOf(row) }
        if idx >= #o.lines then
            result.completed = MX.completeOrder(src, P, o, row)
        end
        return result
    end)
end

function MX.completeOrder(src, P, o, row)
    local cid = P.PlayerData.citizenid
    local commission = 0
    if o.free ~= 1 and o.total > 0 then
        local pct = MX.shop(o.shop).commission
        commission = math.floor(o.total * pct / 100)
        if commission > 0 then
            local ok = MX.ledger(o.shop, -commission, 'payroll', ('Commission order #%d'):format(o.id), cid)
            if ok then
                P.Functions.AddMoney('bank', commission, 'mechanic-commission-' .. o.id)
            else
                commission = 0
            end
        end
    end
    local xp = math.max(Config.XP.minPerOrder, MX.round(o.total * Config.XP.perOrderDollar))
    local repairs = 0
    for _, l in ipairs(o.lines) do
        if l.t == 'repair' then xp = xp + Config.XP.perRepairLine repairs = repairs + 1
        elseif l.t == 'tune' or l.t == 'swap' or l.t == 'handling' then xp = xp + Config.XP.perTuneLine end
    end
    local leveled, newLevel = MX.addXP(cid, MX.name(P), xp, 1, commission)
    if repairs > 0 then MX.markServiced(o.plate) end
    MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'done', done_at = NOW(), commission = ? WHERE id = ?", { commission, o.id })
    o.status = 'done'; o.commission = commission
    MX.audit(src, 'order_done', o.shop, o.id, { plate = o.plate, total = o.total, commission = commission, xp = xp })
    if o.customer_cid ~= '' and o.customer_cid ~= cid then
        local C = QBCore.Functions.GetPlayerByCitizenId(o.customer_cid)
        if C then MX.notify(C.PlayerData.source, ('Your vehicle %s is ready.'):format(o.plate), 'success') end
    end
    if leveled then MX.notify(src, ('You reached mechanic level %d.'):format(newLevel), 'success') end
    return { commission = commission, xp = xp, levelUp = leveled and newLevel or nil }
end

-- the finished vehicle's properties are saved onto its garage record (so a customised car keeps its look when stored)
RegisterNetEvent('vbrp-mechanic:server:saveProps', function(id, props)
    local src = source
    local P = MX.player(src)
    if not P or type(props) ~= 'table' then return end
    id = tonumber(id)
    local o = id and loadOrder(id)
    if not o or o.status ~= 'done' or o.mech_cid ~= P.PlayerData.citizenid then return end
    local hasCosmetic = false
    for _, l in ipairs(o.lines) do if l.t ~= 'repair' and l.t ~= 'dyno' then hasCosmetic = true end end
    if not hasCosmetic then return end
    if MX.plate(tostring(props.plate or '')) ~= o.plate then return end
    local ok, enc = pcall(json.encode, props)
    if not ok or #enc > 60000 then return end
    MySQL.update("UPDATE player_vehicles SET mods = ? WHERE REPLACE(UPPER(plate), ' ', '') = ?", { enc, o.plate })
end)

-- ---------------------------------------------------------------------------
--  listing / cancelling
-- ---------------------------------------------------------------------------
MX.A.orders = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    local boss = MX.isBoss(P)
    local rows
    if boss then
        rows = MySQL.query.await('SELECT * FROM vbrp_mech_orders WHERE shop = ? ORDER BY id DESC LIMIT ?', { shop, Config.Orders.historyLimit })
    else
        rows = MySQL.query.await('SELECT * FROM vbrp_mech_orders WHERE shop = ? AND mech_cid = ? ORDER BY id DESC LIMIT ?', { shop, P.PlayerData.citizenid, Config.Orders.historyLimit })
    end
    local out = {}
    for _, r in ipairs(rows or {}) do
        r.lines = MX.decode(r.lines)
        local v = orderView(r)
        v.created = r.created_at
        out[#out + 1] = v
    end
    -- open order of this mechanic (to continue after a relog)
    local open = MySQL.single.await("SELECT * FROM vbrp_mech_orders WHERE mech_cid = ? AND status IN ('quote','paid') ORDER BY id DESC LIMIT 1", { P.PlayerData.citizenid })
    local openView
    if open then
        open.lines = MX.decode(open.lines)
        openView = orderView(open)
        if open.status == 'quote' and not pending[open.id] then
            MySQL.update('UPDATE vbrp_mech_orders SET status = ? WHERE id = ?', { 'expired', open.id })
            openView = nil
        end
    end
    return { ok = true, orders = out, open = openView }
end

MX.W.cancel = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    local id = tonumber(p.id)
    if not id then return MX.fail('bad_order') end
    return MX.withLock('order:' .. id, function()
        local o = loadOrder(id)
        if not o or o.shop ~= shop then return MX.fail('unknown_order') end
        local boss = MX.isBoss(P)
        local mine = o.mech_cid == P.PlayerData.citizenid
        if o.status == 'quote' then
            if not mine and not boss then return MX.fail('forbidden') end
            pending[id] = nil
            MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'cancelled' WHERE id = ?", { id })
            return { ok = true }
        end
        if o.status ~= 'paid' then return MX.fail('not_open') end
        if not boss then return MX.fail('forbidden') end
        -- refund what was paid for work not done (all of it when nothing was done)
        local refund = 0
        if o.total > 0 and o.free ~= 1 and o.done_lines == 0 then refund = o.total end
        if refund > 0 then
            local C = QBCore.Functions.GetPlayerByCitizenId(o.customer_cid)
            if not C then return MX.fail('customer_offline') end
            local ok = MX.ledger(shop, -refund, 'refund', ('Refund order #%d'):format(id), P.PlayerData.citizenid)
            if not ok then return MX.fail('shop_account_error') end
            C.Functions.AddMoney('bank', refund, 'mechanic-refund-' .. id)
            MX.notify(C.PlayerData.source, ('Order #%d was cancelled. $%d refunded to your bank.'):format(id, refund), 'primary')
        end
        MySQL.update.await("UPDATE vbrp_mech_orders SET status = 'cancelled' WHERE id = ?", { id })
        MX.audit(src, 'order_cancel', shop, id, { refund = refund, done = o.done_lines })
        local M = QBCore.Functions.GetPlayerByCitizenId(o.mech_cid)
        if M then TriggerClientEvent('vbrp-mechanic:client:orderUpdate', M.PlayerData.source, { id = id, status = 'cancelled' }) end
        return { ok = true, refunded = refund }
    end)
end

-- nearby people the quote can be sent to
MX.A.nearby = function(src, p, P)
    local ped = GetPlayerPed(src)
    if ped == 0 then return MX.fail('failed') end
    local pos = GetEntityCoords(ped)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local n = tonumber(id)
        if n and n ~= src then
            local C = MX.player(n)
            local cp = C and GetPlayerPed(n)
            if C and cp ~= 0 and #(GetEntityCoords(cp) - pos) <= Config.Orders.customerRange then
                list[#list + 1] = { id = n, name = MX.name(C) }
            end
        end
    end
    return { ok = true, people = list }
end

AddEventHandler('playerDropped', function() lastPerform[source] = nil end)
