-- Tablet bootstrap, parts counter (buy / craft), boss tab (labour rate, commission, staff, shop money) and the usable items.
local QBCore = MX.QB
local SYS = MX.SYS

local function itemLabel(name)
    local it = QBCore.Shared.Items[name]
    return it and it.label or name
end

local function itemCount(src, name)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, name) end)
    return ok and tonumber(n) or 0
end

local function addItem(src, name, qty)
    local ok, res = pcall(function() return exports['qb-inventory']:AddItem(src, name, qty, false, false, 'vbrp-mechanic') end)
    return ok and res ~= false
end

local function removeItem(src, name, qty)
    local ok, res = pcall(function() return exports['qb-inventory']:RemoveItem(src, name, qty, false, 'vbrp-mechanic') end)
    return ok and res ~= false
end

local PART_ITEMS = {}
for _, s in ipairs(Config.Systems) do PART_ITEMS[s.part] = s end

-- ---------------------------------------------------------------------------
--  bootstrap: who am I, what can I do, what does everything cost
-- ---------------------------------------------------------------------------
MX.A.bootstrap = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    local st = MX.staff(P.PlayerData.citizenid, MX.name(P))
    local level, title, nextXp, levelXp = MX.levelFor(st.xp)
    local cfg = MX.shop(shop)
    local boss = MX.isBoss(P)

    local systems = {}
    for _, s in ipairs(Config.Systems) do
        systems[#systems + 1] = { key = s.key, label = s.label, part = s.part, partLabel = itemLabel(s.part), restore = s.restore,
            price = MX.round(s.price * cfg.labour), level = s.level, have = itemCount(src, s.part) }
    end
    local tuning = {}
    for key, def in pairs(Config.Tuning.stats) do
        local prices = {}
        for i, pr in ipairs(def.prices) do prices[i] = MX.round(pr * cfg.labour) end
        tuning[#tuning + 1] = { key = key, label = def.label, prices = prices, levels = def.levels, system = def.system }
    end
    table.sort(tuning, function(a, b) return a.key < b.key end)
    local swaps = {}
    for _, s in ipairs(Config.EngineSwaps) do
        swaps[#swaps + 1] = { key = s.key, label = s.label, desc = s.desc, price = MX.round(s.price * cfg.labour), level = s.level }
    end

    return {
        ok = true,
        me = {
            name = MX.name(P), cid = P.PlayerData.citizenid, level = level, title = title, xp = st.xp, levelXp = levelXp, nextXp = nextXp,
            jobs = st.jobs, earned = st.earned, shop = shop, shopLabel = P.PlayerData.job.label, grade = P.PlayerData.job.grade and P.PlayerData.job.grade.name or '',
            boss = boss, duty = P.PlayerData.job.onduty == true, admin = MX.isAdmin(src),
        },
        shop = { labour = cfg.labour, commission = cfg.commission, balance = boss and MX.balance(shop) or nil },
        systems = systems, tuning = tuning, swaps = swaps,
        handling = { level = Config.Handling.level, price = MX.round(Config.Handling.price * cfg.labour), range = Config.Handling.range, sliders = Config.Handling.sliders },
        cosmetics = (function()
            local prices = {}
            for k, v in pairs(Config.Cosmetics.prices) do prices[tostring(k)] = MX.round(v * cfg.labour) end
            return { level = Config.Cosmetics.level, default = MX.round(Config.Cosmetics.default * cfg.labour), prices = prices }
        end)(),
        field = { maxRestore = Config.Field.maxRestore, multiplier = Config.Field.priceMultiplier, hasToolbox = itemCount(src, Config.Items.toolbox) > 0 },
        orders = { quoteSeconds = Config.Orders.quoteSeconds, freeForBoss = Config.Orders.freeForBoss and boss },
        levels = Config.Levels,
        work = { secondsPerLine = Config.Work.secondsPerLine, repairSeconds = Config.Field.repairSeconds },
        dyno = Config.Dyno,
    }
end

-- ---------------------------------------------------------------------------
--  parts counter
-- ---------------------------------------------------------------------------
local function atCounter(src, shop)
    return MX.stationNear(src, shop, { parts = true }) ~= nil
end

local function boughtToday(cid)
    return tonumber(MySQL.scalar.await('SELECT qty FROM vbrp_mech_buys WHERE citizenid = ? AND day = CURDATE()', { cid })) or 0
end

MX.A.parts = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    if not atCounter(src, shop) then return MX.fail('not_at_counter') end
    local level = MX.level(P)
    local parts = {}
    for _, s in ipairs(Config.Systems) do
        local craft = Config.Craft[s.part]
        local needs = {}
        if craft then
            for item, qty in pairs(craft.needs) do needs[#needs + 1] = { item = item, label = itemLabel(item), qty = qty, have = itemCount(src, item) } end
            table.sort(needs, function(a, b) return a.item < b.item end)
        end
        parts[#parts + 1] = { item = s.part, label = itemLabel(s.part), system = s.label, cost = s.cost, have = itemCount(src, s.part),
            craft = craft and { seconds = craft.seconds, level = craft.level, needs = needs, ok = level >= craft.level } or nil }
    end
    local mats = {}
    for item, m in pairs(Config.Materials) do mats[#mats + 1] = { item = item, label = itemLabel(item) or m.label, price = m.price, have = itemCount(src, item) } end
    table.sort(mats, function(a, b) return a.item < b.item end)
    return { ok = true, parts = parts, materials = mats, boughtToday = boughtToday(P.PlayerData.citizenid), limit = Config.Shop.buyLimitPerDay,
             balance = MX.balance(shop), perTrip = Config.Shop.buyMaxPerTrip }
end

MX.W.buy = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    if not MX.onDuty(P) then return MX.fail('off_duty') end
    if not atCounter(src, shop) then return MX.fail('not_at_counter') end
    local item = p.item
    local qty = p.qty
    if type(item) ~= 'string' or not MX.isInt(qty) or qty < 1 or qty > Config.Shop.buyMaxPerTrip then return MX.fail('bad_amount') end
    local unit, isPart
    if PART_ITEMS[item] then unit, isPart = PART_ITEMS[item].cost, true
    elseif Config.Materials[item] then unit = Config.Materials[item].price
    else return MX.fail('bad_item') end
    if not QBCore.Shared.Items[item] then return MX.fail('bad_item') end
    local from = p.from == 'self' and 'self' or 'shop'
    local cid = P.PlayerData.citizenid
    local total = unit * qty

    return MX.withLock('buy:' .. cid, function()
        if from == 'shop' then
            if boughtToday(cid) + qty > Config.Shop.buyLimitPerDay then return MX.fail('daily_limit') end
            local ok = MX.ledger(shop, -total, 'purchase', ('%dx %s'):format(qty, itemLabel(item)), cid)
            if not ok then return MX.fail('shop_funds') end
            if not addItem(src, item, qty) then
                MX.ledger(shop, total, 'refund', 'Purchase reversed (inventory full)', cid)
                return MX.fail('inventory_full')
            end
            MySQL.update.await('INSERT INTO vbrp_mech_buys (citizenid, day, qty) VALUES (?, CURDATE(), ?) ON DUPLICATE KEY UPDATE qty = qty + VALUES(qty)', { cid, qty })
            MX.audit(src, 'buy_shop', shop, item, { qty = qty, total = total })
        else
            local account = p.account == 'cash' and 'cash' or 'bank'
            if not P.Functions.RemoveMoney(account, total, 'mechanic-parts') then return MX.fail('insufficient_funds') end
            if not addItem(src, item, qty) then
                P.Functions.AddMoney(account, total, 'mechanic-parts-refund')
                return MX.fail('inventory_full')
            end
        end
        return { ok = true, have = itemCount(src, item), total = total }
    end)
end

-- ---------------------------------------------------------------------------
--  crafting
-- ---------------------------------------------------------------------------
local crafts = {}   -- src -> { item, readyAt, needs }

MX.W.craft_start = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop then return MX.fail('not_mechanic') end
    if not MX.onDuty(P) then return MX.fail('off_duty') end
    if not atCounter(src, shop) then return MX.fail('not_at_counter') end
    if crafts[src] then return MX.fail('already_crafting') end
    local recipe = Config.Craft[p.item]
    if not recipe or not QBCore.Shared.Items[p.item] then return MX.fail('bad_item') end
    if MX.level(P) < recipe.level then return MX.fail('level_too_low', { need = recipe.level }) end
    for item, qty in pairs(recipe.needs) do
        if itemCount(src, item) < qty then return MX.fail('missing_materials', { item = item, label = itemLabel(item), need = qty }) end
    end
    for item, qty in pairs(recipe.needs) do
        if not removeItem(src, item, qty) then
            -- give back what was already taken
            for i2, q2 in pairs(recipe.needs) do if i2 == item then break end addItem(src, i2, q2) end
            return MX.fail('missing_materials')
        end
    end
    crafts[src] = { item = p.item, readyAt = GetGameTimer() + (recipe.seconds - 1.5) * 1000, needs = recipe.needs }
    return { ok = true, seconds = recipe.seconds }
end

MX.W.craft_finish = function(src, p, P)
    local c = crafts[src]
    if not c then return MX.fail('not_crafting') end
    if GetGameTimer() < c.readyAt then return MX.fail('too_fast') end
    crafts[src] = nil
    if not addItem(src, c.item, 1) then
        -- no room: give the materials back instead of losing them
        for item, qty in pairs(c.needs) do addItem(src, item, qty) end
        return MX.fail('inventory_full')
    end
    local leveled, lvl = MX.addXP(P.PlayerData.citizenid, MX.name(P), Config.XP.craft, 0, 0)
    if leveled then MX.notify(src, ('You reached mechanic level %d.'):format(lvl), 'success') end
    return { ok = true, item = c.item, label = itemLabel(c.item) }
end

MX.W.craft_cancel = function(src, p, P)
    local c = crafts[src]
    if not c then return { ok = true } end
    crafts[src] = nil
    for item, qty in pairs(c.needs) do addItem(src, item, qty) end
    return { ok = true }
end

AddEventHandler('playerDropped', function()
    local src = source
    local c = crafts[src]
    crafts[src] = nil
    -- nothing to return to a player who left; the materials are gone with the session (they were removed from the inventory)
end)

-- ---------------------------------------------------------------------------
--  boss tab
-- ---------------------------------------------------------------------------
MX.A.shop = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop or not MX.isBoss(P) then return MX.fail('forbidden') end
    local cfg = MX.shop(shop)
    local rows = MySQL.query.await("SELECT citizenid FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(job, '$.name')) = ? LIMIT 80", { shop }) or {}
    local staff = {}
    for _, r in ipairs(rows) do
        local st = MX.staff(r.citizenid)
        local level, title = MX.levelFor(st.xp)
        staff[#staff + 1] = { cid = r.citizenid, name = st.name, level = level, title = title, xp = st.xp, jobs = st.jobs, earned = st.earned }
    end
    table.sort(staff, function(a, b) return a.xp > b.xp end)
    local week = MySQL.single.await("SELECT COUNT(*) AS n, COALESCE(SUM(total), 0) AS revenue, COALESCE(SUM(commission), 0) AS commission FROM vbrp_mech_orders WHERE shop = ? AND status = 'done' AND done_at >= (NOW() - INTERVAL 7 DAY)", { shop }) or {}
    local today = MySQL.single.await("SELECT COUNT(*) AS n, COALESCE(SUM(total), 0) AS revenue FROM vbrp_mech_orders WHERE shop = ? AND status = 'done' AND DATE(done_at) = CURDATE()", { shop }) or {}
    return { ok = true, labour = cfg.labour, commission = cfg.commission, balance = MX.balance(shop), staff = staff,
             week = { orders = tonumber(week.n) or 0, revenue = tonumber(week.revenue) or 0, commission = tonumber(week.commission) or 0 },
             today = { orders = tonumber(today.n) or 0, revenue = tonumber(today.revenue) or 0 },
             limits = { labourMin = Config.Shop.labourMin, labourMax = Config.Shop.labourMax, commissionMax = Config.Shop.commissionMax } }
end

MX.W.shop_set = function(src, p, P)
    local shop = MX.shopOf(P)
    if not shop or not MX.isBoss(P) then return MX.fail('forbidden') end
    local labour, commission = tonumber(p.labour), tonumber(p.commission)
    if not labour or not commission or not MX.isFinite(labour) or not MX.isFinite(commission) then return MX.fail('bad_value') end
    if labour < Config.Shop.labourMin or labour > Config.Shop.labourMax then return MX.fail('bad_value') end
    if commission < 0 or commission > Config.Shop.commissionMax then return MX.fail('bad_value') end
    labour = MX.round(labour * 100) / 100
    local before = MX.shop(shop)
    MX.saveShop(shop, labour, commission)
    MX.audit(src, 'shop_set', shop, nil, { labour = { before.labour, labour }, commission = { before.commission, commission } })
    return { ok = true }
end

-- ---------------------------------------------------------------------------
--  usable items
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateUseableItem(Config.Items.tablet, function(src)
    local P = MX.player(src)
    if not P then return end
    if not MX.isMechanic(P) then return MX.notify(src, 'This tablet is locked to mechanics.', 'error') end
    TriggerClientEvent('vbrp-mechanic:client:openTablet', src, 'auto')
end)

QBCore.Functions.CreateUseableItem(Config.Items.scanner, function(src)
    local P = MX.player(src)
    if not P then return end
    if not MX.isMechanic(P) then return MX.notify(src, 'This scanner is locked to mechanics.', 'error') end
    TriggerClientEvent('vbrp-mechanic:client:openTablet', src, 'scan')
end)

-- limp-home kits (anyone). The client plays the work, the server decides.
local kitCooldown = {}
for kit in pairs(Config.Kits) do
    QBCore.Functions.CreateUseableItem(kit, function(src)
        local P = MX.player(src)
        if not P then return end
        TriggerClientEvent('vbrp-mechanic:client:useKit', src, kit)
    end)
end

RegisterNetEvent('vbrp-mechanic:server:kitDone', function(kit, netId)
    local src = source
    local def = type(kit) == 'string' and Config.Kits[kit]
    if not def then return end
    local P = MX.player(src)
    if not P then return end
    local now = GetGameTimer()
    if kitCooldown[src] and now - kitCooldown[src] < 8000 then return end
    if type(netId) ~= 'number' then return end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return end
    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ent) - GetEntityCoords(ped)) > 6.0 then return end
    if itemCount(src, kit) < 1 then return end
    kitCooldown[src] = now
    if not removeItem(src, kit, 1) then return end
    TriggerClientEvent('vbrp-mechanic:client:kitApply', src, kit, netId, def)
end)
AddEventHandler('playerDropped', function() kitCooldown[source] = nil end)
