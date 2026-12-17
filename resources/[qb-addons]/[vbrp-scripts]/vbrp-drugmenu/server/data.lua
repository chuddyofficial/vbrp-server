-- Read-side handlers. Each returns a plain, JSON-safe table.
DM = DM or {}
DM.read = {}

local QBCore = DM.QBCore

local function c3(v)
    return { x = math.floor(v.x * 100 + 0.5) / 100, y = math.floor(v.y * 100 + 0.5) / 100, z = math.floor(v.z * 100 + 0.5) / 100 }
end

local function itemRow(item, extra)
    local label, image = DM.itemMeta(item)
    local row = { item = item, label = label, image = image }
    if extra then for k, v in pairs(extra) do row[k] = v end end
    return row
end

local function drugcreatorCfg()
    local cfg = DM.foreign('drugcreator') or {}
    local gz = cfg.GrowZone or {}
    return {
        slotsPerZone = gz.slotsPerZone or 4,
        growTimeMs = gz.growTimeMs or (20 * 60 * 1000),
        types = cfg.DrugTypes or {},
        rawPlant = cfg.RawPlantItem or 'raw_drug_plant',
        present = cfg.GrowZone ~= nil,
    }
end

------------------------------------------------------------
-- Shared builders
------------------------------------------------------------
local function buildProduction()
    local dc = drugcreatorCfg()
    local nowMs = os.time() * 1000
    local result = { zones = {}, labs = {}, available = dc.present, slotsPerZone = dc.slotsPerZone,
        growTimeMin = math.floor(dc.growTimeMs / 60000 * 10 + 0.5) / 10,
        plantsPerHourPerZone = math.floor(dc.slotsPerZone * 3600000 / math.max(1, dc.growTimeMs) * 10 + 0.5) / 10,
        rawPlant = dc.rawPlant }

    local ok, rows = pcall(function()
        return MySQL.query.await([[SELECT z.id, z.x, z.y, z.z, s.slot_index, s.state, s.ready_at
            FROM drugcreator_growzones z LEFT JOIN drugcreator_growzone_slots s ON s.zone_id = z.id
            ORDER BY z.id, s.slot_index]])
    end)
    if ok and rows then
        local byId = {}
        for _, r in ipairs(rows) do
            local z = byId[r.id]
            if not z then
                z = { id = r.id, coords = c3(vector3(r.x, r.y, r.z)), growing = 0, ready = 0, empty = dc.slotsPerZone, nextReadySec = nil }
                byId[r.id] = z
                result.zones[#result.zones + 1] = z
            end
            if r.slot_index and r.state then
                local state = r.state
                if state == 'growing' and r.ready_at and nowMs >= r.ready_at then state = 'ready' end
                if state == 'ready' then
                    z.ready = z.ready + 1
                    z.empty = z.empty - 1
                elseif state == 'growing' then
                    z.growing = z.growing + 1
                    z.empty = z.empty - 1
                    local rem = math.max(0, math.floor((r.ready_at - nowMs) / 1000))
                    if not z.nextReadySec or rem < z.nextReadySec then z.nextReadySec = rem end
                end
            end
        end
        for _, z in ipairs(result.zones) do
            if z.empty < 0 then z.empty = 0 end
        end
    end

    local ok2, labs = pcall(function()
        return MySQL.query.await([[SELECT l.id, l.x, l.y, l.z, l.drug_type, r.item_name, r.strain_name, r.effect_preset
            FROM drugcreator_labs l LEFT JOIN drugcreator_recipes r ON r.lab_id = l.id ORDER BY l.id]])
    end)
    if ok2 and labs then
        for _, l in ipairs(labs) do
            local def = dc.types[l.drug_type] or {}
            local ingredient, amount
            if def.growRequired then ingredient, amount = dc.rawPlant, 1 else ingredient, amount = def.rawItem, def.rawItemAmount or 1 end
            local lab = {
                id = l.id, coords = c3(vector3(l.x, l.y, l.z)),
                drugType = l.drug_type, typeLabel = def.label or l.drug_type,
                processSec = math.floor((def.processTimeMs or 0) / 1000),
                hasRecipe = l.item_name ~= nil,
                strain = l.strain_name, preset = l.effect_preset,
            }
            if ingredient then
                local label = DM.itemMeta(ingredient)
                lab.ingredient = ('%dx %s'):format(amount, label)
            end
            if l.item_name then
                local label = DM.itemMeta(l.item_name)
                lab.output = label
                lab.outputItem = l.item_name
                local p = DM.product(l.item_name)
                lab.price = p and p.price or nil
            end
            result.labs[#result.labs + 1] = lab
        end
    end
    return result
end
DM.buildProduction = buildProduction

local function queuedJobs(orgKey)
    return MySQL.query.await("SELECT id, citizenid, recipe, batches, out_item, out_amount, ready_at FROM vbrp_drug_jobs WHERE gang = ? AND state = 'queued' ORDER BY id", { orgKey }) or {}
end

function DM.slotCount(level)
    local P = Config.Processing
    local slots = P.baseSlots
    for lvl, extra in pairs(P.slotsPerLevel) do
        if level >= lvl then slots = slots + extra end
    end
    return math.min(P.maxSlots, slots)
end

local function onlineMembers(orgKey)
    local list = {}
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local o = DM.getOrg(P)
        if o and o.key == orgKey then
            local ci = P.PlayerData.charinfo or {}
            list[#list + 1] = { id = src, cid = P.PlayerData.citizenid, name = ('%s %s'):format(ci.firstname or '', ci.lastname or ''), grade = o.grade, gradeName = o.gradeName }
        end
    end
    return list
end
DM.onlineMembers = onlineMembers

------------------------------------------------------------
-- Handlers
------------------------------------------------------------
DM.read.open = function(ctx)
    local row = DM.orgRow(ctx.org.key)
    local level = DM.levelInfo(row.xp)
    local perms = {}
    for _, p in ipairs(Config.Permissions) do perms[p.key] = DM.hasPerm(ctx.org, p.key) end
    perms.manage_perms = DM.hasPerm(ctx.org, 'manage_perms')
    return {
        org = { key = ctx.org.key, label = ctx.org.label, type = ctx.org.type, grade = ctx.org.grade, gradeName = ctx.org.gradeName, isboss = ctx.org.isboss },
        level = level,
        perms = perms,
    }
end

DM.read.overview = function(ctx)
    local k = ctx.org.key
    local row = DM.orgRow(k)
    local level, floorXp, nextXp = DM.levelInfo(row.xp)
    local b = DM.bonuses(level)
    local heat = DM.heatNow(row)
    local stock = DM.stockAll(k)
    local units, value = 0, 0
    for item, n in pairs(stock) do
        units = units + n
        local p = DM.product(item)
        if p then value = value + p.price * n end
    end
    local jobs = queuedJobs(k)
    local now = os.time()
    local ready = 0
    for _, j in ipairs(jobs) do if j.ready_at <= now then ready = ready + 1 end end
    local gross = DM.orgGrossLastHour(k)
    local day = MySQL.single.await([[SELECT
        COALESCE(SUM(CASE WHEN action = 'sell' THEN `value` ELSE 0 END), 0) AS sold,
        COALESCE(SUM(CASE WHEN action IN ('harvest','process_ext','pickup_ext','process_start') THEN amount ELSE 0 END), 0) AS produced,
        COUNT(DISTINCT citizenid) AS active
        FROM vbrp_drug_log WHERE gang = ? AND created_at >= (NOW() - INTERVAL 1 DAY)]], { k }) or {}
    local prod = buildProduction()
    local readySlots, growingSlots = 0, 0
    for _, z in ipairs(prod.zones) do readySlots = readySlots + z.ready; growingSlots = growingSlots + z.growing end
    local turfs = DM.ownedTurfs(k)
    local gcfg = DM.foreign('gangs')
    local perTurfHour = 0
    if gcfg and gcfg.Turf then
        perTurfHour = math.floor((gcfg.Turf.incomePerTurf or 0) * (60 / math.max(1, gcfg.Turf.incomeInterval or 15)))
    end
    return {
        level = level, xp = row.xp, floorXp = floorXp, nextXp = nextXp,
        bonuses = { price = b.price, yield = b.yield, discount = b.discount },
        heat = math.floor(heat * 10) / 10, heatMax = Config.Heat.max,
        seizeChance = DM.seizeChance(heat),
        stockUnits = units, stockValue = math.floor(value),
        jobsQueued = #jobs, jobsReady = ready, jobSlots = DM.slotCount(level),
        grossHour = gross, grossCap = Config.Sales.hourlyGrossCap,
        day = { sold = tonumber(day.sold) or 0, produced = tonumber(day.produced) or 0, active = tonumber(day.active) or 0 },
        sites = { zones = #prod.zones, labs = #prod.labs, readySlots = readySlots, growingSlots = growingSlots, available = prod.available },
        turfs = { owned = #turfs, incomePerHour = perTurfHour * #turfs },
        status = (#jobs > 0 or readySlots > 0) and 'Active' or 'Idle',
    }
end

DM.read.inventory = function(ctx)
    local k = ctx.org.key
    local stock = DM.stockAll(k)
    local rows = {}
    for item, n in pairs(stock) do
        local p = DM.product(item)
        rows[#rows + 1] = itemRow(item, {
            amount = n, price = p and p.price or nil, category = p and p.category or (DM.supplyByItem[item] and 'Supply' or 'Material'),
        })
    end
    table.sort(rows, function(a, b) return a.label < b.label end)

    local carryMap = {}
    for _, it in pairs(ctx.Player.PlayerData.items or {}) do
        if it and DM.isStockable(it.name) then carryMap[it.name] = (carryMap[it.name] or 0) + (it.amount or 0) end
    end
    local carry = {}
    for item, n in pairs(carryMap) do carry[#carry + 1] = itemRow(item, { amount = n }) end
    table.sort(carry, function(a, b) return a.label < b.label end)

    return { stock = rows, carry = carry, maxPerItem = Config.Stock.maxPerItem, maxTransfer = Config.Stock.maxTransfer,
        needSpot = { deposit = Config.RequireSpot.deposit, withdraw = Config.RequireSpot.withdraw },
        atSpot = DM.atOps(ctx.src, k) ~= nil }
end

DM.read.production = function(ctx)
    local prod = buildProduction()
    local act = MySQL.query.await([[SELECT action, COALESCE(SUM(amount), 0) AS n FROM vbrp_drug_log
        WHERE gang = ? AND action IN ('harvest','process_ext','pickup_ext','process_start') AND created_at >= (NOW() - INTERVAL 1 DAY)
        GROUP BY action]], { ctx.org.key }) or {}
    local last24 = { harvest = 0, process_ext = 0, pickup_ext = 0, process_start = 0 }
    for _, r in ipairs(act) do last24[r.action] = tonumber(r.n) or 0 end
    prod.last24 = last24
    local gcfg = DM.foreign('gangs')
    if gcfg and gcfg.Drugs then
        prod.runs = { item = gcfg.Drugs.item, perPickup = gcfg.Drugs.packageWeight, cooldownSec = gcfg.Drugs.pickupCooldown,
            points = type(gcfg.DrugPickups) == 'table' and #gcfg.DrugPickups or 0 }
    end
    return prod
end

DM.read.processing = function(ctx)
    local k = ctx.org.key
    local row = DM.orgRow(k)
    local level = DM.levelInfo(row.xp)
    local b = DM.bonuses(level)
    local stock = DM.stockAll(k)
    local recipes = {}
    for _, r in ipairs(Config.Recipes) do
        local inputs, maxByStock, valueIn = {}, r.maxBatches, 0
        for item, need in pairs(r.inputs) do
            local have = stock[item] or 0
            inputs[#inputs + 1] = itemRow(item, { need = need, have = have })
            maxByStock = math.min(maxByStock, math.floor(have / need))
            local p = DM.product(item)
            local s = DM.supplyByItem[item]
            valueIn = valueIn + need * ((p and p.price) or (s and s.price) or 0)
        end
        table.sort(inputs, function(a, c) return a.label < c.label end)
        local outAmt = r.output.amount
        if r.yieldBonus then outAmt = math.floor(r.output.amount * (1 + b.yield) + 0.5) end
        local op = DM.product(r.output.item)
        recipes[#recipes + 1] = {
            key = r.key, label = r.label, minLevel = r.minLevel, locked = level < r.minLevel,
            timeSec = r.timeSec, maxBatches = r.maxBatches, xp = r.xp,
            inputs = inputs, output = itemRow(r.output.item, { amount = r.output.amount, withBonus = outAmt }),
            maxByStock = math.max(0, maxByStock),
            valueIn = valueIn, valueOut = (op and op.price or 0) * outAmt,
        }
    end
    local jobs = {}
    local now = os.time()
    local cids = {}
    local raw = queuedJobs(k)
    for _, j in ipairs(raw) do cids[#cids + 1] = j.citizenid end
    local names = DM.names(cids)
    for _, j in ipairs(raw) do
        local rec = DM.recipeByKey[j.recipe]
        jobs[#jobs + 1] = itemRow(j.out_item, {
            id = j.id, recipe = rec and rec.label or j.recipe, batches = j.batches, amount = j.out_amount,
            remainingSec = math.max(0, j.ready_at - now), ready = j.ready_at <= now, by = names[j.citizenid] or j.citizenid,
        })
    end
    return { recipes = recipes, jobs = jobs, slots = DM.slotCount(level), level = level,
        needSpot = Config.RequireSpot.processStart, atSpot = DM.atOps(ctx.src, k) ~= nil }
end

DM.read.distribution = function(ctx)
    local inv = DM.read.inventory(ctx)
    local members = {}
    for _, m in ipairs(onlineMembers(ctx.org.key)) do
        if m.cid ~= ctx.cid then members[#members + 1] = m end
    end
    return { stock = inv.stock, members = members, maxDistribute = Config.Stock.maxDistribute,
        range = Config.DistributeRange, needSpot = Config.RequireSpot.distribute, atSpot = inv.atSpot }
end

local function marketRows(orgKey, level, stock)
    local rows = {}
    local function add(item, p)
        local sold = DM.soldLastHour(item)
        local price, sat = DM.unitPrice(p, level, sold)
        rows[#rows + 1] = itemRow(item, {
            category = p.category, base = p.price, price = math.floor(price + 0.5),
            saturation = math.floor((1 - sat) * 100 + 0.5), soldHour = sold, depth = p.depth,
            minLevel = p.minLevel or 0, locked = level < (p.minLevel or 0), held = stock[item] or 0,
        })
    end
    for item, p in pairs(Config.Products) do if QBCore.Shared.Items[item] then add(item, p) end end
    for item, p in pairs(DM.dynamicProducts) do add(item, p) end
    table.sort(rows, function(a, b)
        if a.category ~= b.category then return a.category < b.category end
        return a.label < b.label
    end)
    return rows
end

DM.read.sales = function(ctx)
    local k = ctx.org.key
    local row = DM.orgRow(k)
    local level = DM.levelInfo(row.xp)
    local heat = DM.heatNow(row)
    local stock = DM.stockAll(k)
    local gross = DM.orgGrossLastHour(k)
    local hist = MySQL.query.await([[SELECT citizenid, action, item, amount, `value`, note, UNIX_TIMESTAMP(created_at) AS t
        FROM vbrp_drug_log WHERE gang = ? AND action IN ('sell','sell_ext') ORDER BY id DESC LIMIT 40]], { k }) or {}
    local cids = {}
    for _, h in ipairs(hist) do cids[#cids + 1] = h.citizenid end
    local names = DM.names(cids)
    local history = {}
    for _, h in ipairs(hist) do
        history[#history + 1] = itemRow(h.item, {
            who = names[h.citizenid] or h.citizenid, action = h.action, amount = h.amount, value = h.value, note = h.note, t = h.t,
        })
    end
    local existing
    local g = DM.foreign('gangs')
    if g and g.Drugs then
        existing = { item = g.Drugs.item, min = g.Drugs.sellPriceMin, max = g.Drugs.sellPriceMax, perDeal = g.Drugs.packageWeight,
            cooldownSec = g.Drugs.sellCooldown, points = type(g.DrugSellPoints) == 'table' and #g.DrugSellPoints or 0 }
        existing.label = DM.itemMeta(g.Drugs.item)
    end
    return {
        market = marketRows(k, level, stock), history = history, existing = existing,
        feePct = Config.Sales.feePct, grossHour = gross, grossCap = Config.Sales.hourlyGrossCap,
        maxUnits = Config.Sales.maxUnitsPerSale, cooldownSec = Config.Sales.perPlayerCooldownSec,
        payout = (Config.Sales.payout == 'gang' and ctx.org.type == 'gang') and 'gang account' or 'cash',
        heat = math.floor(heat * 10) / 10, seizeChance = DM.seizeChance(heat), seizeFraction = Config.Heat.seizeFraction,
        priceBonus = DM.bonuses(level).price, atBuyer = DM.atBuyer(ctx.src) ~= nil,
    }
end

DM.read.supply = function(ctx)
    local k = ctx.org.key
    local row = DM.orgRow(k)
    local level = DM.levelInfo(row.xp)
    local disc = DM.bonuses(level).discount
    local stock = DM.stockAll(k)
    local bought = MySQL.query.await("SELECT item, COALESCE(SUM(amount), 0) AS n FROM vbrp_drug_log WHERE gang = ? AND action = 'supply_buy' AND created_at >= (NOW() - INTERVAL 1 HOUR) GROUP BY item", { k }) or {}
    local boughtMap = {}
    for _, r in ipairs(bought) do boughtMap[r.item] = tonumber(r.n) or 0 end
    local supplies = {}
    for _, s in ipairs(Config.Supplies) do
        supplies[#supplies + 1] = itemRow(s.item, {
            price = math.max(1, math.ceil(s.price * (1 - disc))), basePrice = s.price, held = stock[s.item] or 0,
            maxPerBuy = s.maxPerBuy, hourlyCap = s.hourlyCap, hourlyUsed = boughtMap[s.item] or 0,
        })
    end
    local needs = {}
    for _, r in ipairs(Config.Recipes) do
        local inputs = {}
        for item, need in pairs(r.inputs) do inputs[#inputs + 1] = itemRow(item, { need = need, have = stock[item] or 0 }) end
        table.sort(inputs, function(a, b) return a.label < b.label end)
        needs[#needs + 1] = { recipe = r.label, minLevel = r.minLevel, inputs = inputs }
    end
    local dc = drugcreatorCfg()
    local labInputs = {}
    for key, def in pairs(dc.types) do
        local ingredient, amount
        if def.growRequired then ingredient, amount = dc.rawPlant, 1 else ingredient, amount = def.rawItem, def.rawItemAmount or 1 end
        if ingredient then
            labInputs[#labInputs + 1] = itemRow(ingredient, { type = def.label or key, need = amount, have = stock[ingredient] or 0 })
        end
    end
    table.sort(labInputs, function(a, b) return a.type < b.type end)
    return { supplies = supplies, needs = needs, labInputs = labInputs, discount = disc, spotRequired = Config.RequireSpot.buySupplies }
end

DM.read.members = function(ctx, payload)
    local k = ctx.org.key
    local days = (payload and tonumber(payload.days) == 30) and 30 or 7
    local stats = MySQL.query.await([[SELECT citizenid,
        COALESCE(SUM(CASE WHEN action IN ('process_start','harvest','process_ext','pickup_ext') THEN amount ELSE 0 END), 0) AS produced,
        COALESCE(SUM(CASE WHEN action IN ('sell','sell_ext') THEN amount ELSE 0 END), 0) AS sold,
        COALESCE(SUM(CASE WHEN action = 'sell' THEN `value` ELSE 0 END), 0) AS sold_value,
        COALESCE(SUM(CASE WHEN action = 'deposit' THEN amount ELSE 0 END), 0) AS deposited,
        UNIX_TIMESTAMP(MAX(created_at)) AS last_t
        FROM vbrp_drug_log WHERE gang = ? AND created_at >= (NOW() - INTERVAL ? DAY) GROUP BY citizenid]], { k, days }) or {}
    local statMap = {}
    for _, s in ipairs(stats) do
        statMap[s.citizenid] = {
            produced = tonumber(s.produced) or 0, sold = tonumber(s.sold) or 0, sold_value = tonumber(s.sold_value) or 0,
            deposited = tonumber(s.deposited) or 0, last_t = tonumber(s.last_t),
        }
    end

    local roster = {}
    local col = ctx.org.type == 'gang' and 'gang' or 'job'
    local key = ctx.org.type == 'gang' and k or k:gsub('^job:', '')
    local rows = MySQL.query.await(('SELECT citizenid, charinfo, `%s` AS org FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(`%s`, \'$.name\')) = ? LIMIT 150'):format(col, col), { key }) or {}
    local seen = {}
    for _, r in ipairs(rows) do
        local ci = json.decode(r.charinfo or '{}') or {}
        local og = json.decode(r.org or '{}') or {}
        local st = statMap[r.citizenid] or {}
        seen[r.citizenid] = true
        roster[#roster + 1] = {
            cid = r.citizenid, name = ('%s %s'):format(ci.firstname or '', ci.lastname or ''),
            grade = og.grade and og.grade.name or '', online = QBCore.Functions.GetPlayerByCitizenId(r.citizenid) ~= nil,
            produced = st.produced or 0, sold = st.sold or 0, soldValue = st.sold_value or 0, deposited = st.deposited or 0, lastT = st.last_t,
        }
    end
    -- people who logged actions but have since left the operation
    local extra = {}
    for cid in pairs(statMap) do if not seen[cid] then extra[#extra + 1] = cid end end
    if #extra > 0 then
        local names = DM.names(extra)
        for _, cid in ipairs(extra) do
            local st = statMap[cid]
            roster[#roster + 1] = { cid = cid, name = names[cid] or cid, grade = 'Former member', online = false,
                produced = st.produced, sold = st.sold, soldValue = st.sold_value, deposited = st.deposited, lastT = st.last_t }
        end
    end
    table.sort(roster, function(a, b) return (a.soldValue or 0) > (b.soldValue or 0) end)
    return { members = roster, days = days }
end

DM.read.locations = function(ctx)
    local k = ctx.org.key
    local list = {}
    local function add(kind, label, coords, detail)
        list[#list + 1] = { kind = kind, label = label, detail = detail, coords = c3(coords) }
    end
    for _, s in ipairs(DM.opsSpots(k)) do add('Ops spot', s.label, s.coords, ('radius %dm'):format(math.floor(s.radius))) end
    for _, s in ipairs(Config.TargetSpots) do add('Drug ledger', s.label or 'Ledger', s.coords) end
    local g = DM.foreign('gangs')
    if g then
        if type(g.DrugPickups) == 'table' then
            for i, c in ipairs(g.DrugPickups) do add('Pickup point', 'Pickup ' .. i, vector3(c.x, c.y, c.z), 'qb-gangs product pickup') end
        end
    end
    for _, s in ipairs(DM.buyerSpots()) do add('Buyer', s.label, s.coords, 'wholesale / street sales') end
    local owners = {}
    local okT, rowsT = pcall(function() return MySQL.query.await('SELECT name, owner FROM gang_turfs') end)
    if okT and rowsT then for _, r in ipairs(rowsT) do owners[r.name] = r.owner end end
    for _, t in ipairs(DM.turfList()) do
        local owner = owners[t.name]
        local detail = (owner == k) and 'Owned by you' or ((owner and owner ~= 'none') and ('Held by ' .. owner) or 'Unclaimed')
        add('Turf', t.name, t.coords, detail)
    end
    local prod = buildProduction()
    for _, z in ipairs(prod.zones) do
        list[#list + 1] = { kind = 'Grow zone', label = 'Grow zone #' .. z.id, detail = ('%d ready, %d growing'):format(z.ready, z.growing), coords = z.coords }
    end
    for _, l in ipairs(prod.labs) do
        list[#list + 1] = { kind = 'Lab', label = ('Lab #%d (%s)'):format(l.id, l.typeLabel), detail = l.output or 'No recipe set', coords = l.coords }
    end
    return { locations = list }
end

local allowedFilters = { sell = true, sell_ext = true, deposit = true, withdraw = true, distribute = true, process_start = true,
    process_collect = true, supply_buy = true, seized = true, harvest = true, process_ext = true, pickup_ext = true, perm_change = true }
DM.historyFilters = allowedFilters

DM.read.history = function(ctx, payload)
    payload = payload or {}
    local k = ctx.org.key
    local page = math.max(1, math.min(500, math.floor(tonumber(payload.page) or 1)))
    local size = Config.Log.historyPageSize
    local filter = type(payload.filter) == 'string' and allowedFilters[payload.filter] and payload.filter or nil
    local where, params = 'gang = ?', { k }
    if filter then where = where .. ' AND action = ?'; params[#params + 1] = filter end
    local total = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_drug_log WHERE ' .. where, params) or 0
    params[#params + 1] = size
    params[#params + 1] = (page - 1) * size
    local rows = MySQL.query.await('SELECT citizenid, action, item, amount, `value`, note, UNIX_TIMESTAMP(created_at) AS t FROM vbrp_drug_log WHERE '
        .. where .. ' ORDER BY id DESC LIMIT ? OFFSET ?', params) or {}
    local cids = {}
    for _, r in ipairs(rows) do cids[#cids + 1] = r.citizenid end
    local names = DM.names(cids)
    local out = {}
    for _, r in ipairs(rows) do
        out[#out + 1] = {
            who = names[r.citizenid] or r.citizenid, action = r.action, item = r.item,
            itemLabel = r.item ~= '' and DM.itemMeta(r.item) or '', amount = r.amount, value = r.value, note = r.note, t = r.t,
        }
    end
    local filters = {}
    for key in pairs(allowedFilters) do filters[#filters + 1] = key end
    table.sort(filters)
    return { rows = out, page = page, pages = math.max(1, math.ceil(total / size)), total = total, filter = filter, filters = filters }
end

DM.read.permissions = function(ctx)
    local m = DM.permMap(ctx.org.key)
    local perms = {}
    for _, p in ipairs(Config.Permissions) do
        perms[#perms + 1] = { key = p.key, label = p.label, grade = m[p.key], default = p.default }
    end
    perms[#perms + 1] = { key = 'manage_perms', label = 'Edit these permissions', grade = nil, locked = true }
    local grades = {}
    local src
    if ctx.org.type == 'gang' then
        src = QBCore.Shared.Gangs[ctx.org.key]
    else
        src = QBCore.Shared.Jobs[(ctx.org.key:gsub('^job:', ''))]
    end
    if src and src.grades then
        for lvl, g in pairs(src.grades) do grades[#grades + 1] = { level = tonumber(lvl) or 0, name = g.name or tostring(lvl), boss = g.isboss == true } end
        table.sort(grades, function(a, b) return a.level < b.level end)
    end
    return { perms = perms, grades = grades, canEdit = ctx.org.isboss == true }
end
