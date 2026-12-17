-- ============================================================================
--  vbrp-farming  -  server: Food vendor career
--  Client -> server:  vbrp-farming:vendor:begin (action, arg)   then   vbrp-farming:finish (nonce, skillPassed)
--  Callbacks:         vbrp-farming:cb:vendorInfo (station) | vbrp-farming:cb:vendorBuy (item, qty) | vbrp-farming:cb:vendorPermit ()
--  Prices, stock moves and payouts are decided here; the client only sends a station name, a recipe key or an item name.
-- ============================================================================
local F = Config.Vendor
local MSG = Config.Messages
local BUCKET = 'vendor'

local function itemLabel(name)
    local it = VF.QBCore.Shared.Items[name]
    return it and it.label or name
end

local function stationDef(key)
    local st = F.stations[key]
    if st and st.coords then return st end
    return nil
end

local function atStation(src, key)
    local P, msg = VF.GetWorker(src, F.job)
    if not P then return nil, msg end
    if not VF.OnFoot(src) then return nil, MSG.tooFar end
    local st = stationDef(key)
    if not st or not VF.Near(src, st.coords, st.radius) then return nil, MSG.tooFar end
    return P, st
end

local function permitSeconds(cid)
    local exp = tonumber(MySQL.scalar.await('SELECT expires_at FROM vbrp_vendor_permits WHERE citizenid = ?', { cid })) or 0
    return math.max(0, exp - os.time())
end

local function hasPermit(cid) return permitSeconds(cid) > 0 end

local function idle(src) TriggerClientEvent('vbrp-farming:client:idle', src) end
local function reject(src, msg)
    if msg then VF.Notify(src, msg, 'error') end
    idle(src)
end

-- ---------------------------------------------------------------------------
--  Startup sanity: report stations without coordinates and items missing from qb-core
-- ---------------------------------------------------------------------------
CreateThread(function()
    Wait(1500)
    local missing = {}
    for key, st in pairs(F.stations) do
        if not st.coords then missing[#missing + 1] = key end
    end
    if #missing > 0 then
        print(('^3[vbrp-farming] food vendor inactive: no coords configured for %s (see OWNER_COORDINATES.txt)^0'):format(table.concat(missing, ', ')))
    end
    local items = Config.Vineyard and Config.Vineyard.items or {}
    local names = {}
    for k, v in pairs(items) do
        if type(v) == 'table' then for _, n in pairs(v) do names[n] = true end else names[v] = true end
    end
    for _, e in ipairs(Config.Vineyard and Config.Vineyard.shop or {}) do names[e.item] = true end
    for _, v in pairs(F.items) do names[v] = true end
    for _, e in ipairs(F.supplies) do names[e.item] = true end
    for _, e in ipairs(F.products) do names[e.item] = true end
    for _, r in pairs(F.recipes) do
        names[r.output.item] = true
        for n in pairs(r.inputs) do names[n] = true end
    end
    local bad = {}
    for n in pairs(names) do
        if not VF.QBCore.Shared.Items[n] then bad[#bad + 1] = n end
    end
    if #bad > 0 then
        table.sort(bad)
        print(('^3[vbrp-farming] items missing from qb-core shared items (merge items_to_add.lua): %s^0'):format(table.concat(bad, ', ')))
    end
end)

-- ---------------------------------------------------------------------------
--  Cart stock (database)
-- ---------------------------------------------------------------------------
local productByItem = {}
for _, p in ipairs(F.products) do productByItem[p.item] = p end

local function purgeStock(cid)
    MySQL.update.await('DELETE FROM vbrp_vendor_stock WHERE citizenid = ? AND (expires_at <= ? OR qty <= 0)', { cid, os.time() })
end

local function stockTotal(cid)
    return tonumber(MySQL.scalar.await('SELECT COALESCE(SUM(qty), 0) FROM vbrp_vendor_stock WHERE citizenid = ? AND expires_at > ?', { cid, os.time() })) or 0
end

local function stockByItem(cid)
    return MySQL.query.await('SELECT item, SUM(qty) AS qty, MIN(expires_at) AS exp FROM vbrp_vendor_stock WHERE citizenid = ? AND expires_at > ? AND qty > 0 GROUP BY item', { cid, os.time() }) or {}
end

-- ---------------------------------------------------------------------------
--  BEGIN handlers
-- ---------------------------------------------------------------------------
local Begin = {}

Begin.f_cook = function(src, arg)
    local P, st = atStation(src, 'grill')
    if not P then return nil, st end
    if type(arg) ~= 'string' or not F.recipes[arg] then return nil, MSG.error end
    if not hasPermit(P.PlayerData.citizenid) then return nil, 'You need a valid vendor permit.' end
    local r = F.recipes[arg]
    for item, n in pairs(r.inputs) do
        if not VF.Has(src, item, n) then return nil, ('You need %d x %s.'):format(n, itemLabel(item)) end
    end
    if VF.RateLimited(src, 'f_cook', F.cookCooldownMs) then return nil, MSG.tooSoon end
    return { duration = r.durationMs, label = ('Cooking %s...'):format(r.label), anim = 'grill', extra = { recipe = arg } }
end

Begin.f_load = function(src)
    local P, st = atStation(src, 'stand')
    if not P then return nil, st end
    local cid = P.PlayerData.citizenid
    if not hasPermit(cid) then return nil, 'You need a valid vendor permit.' end
    purgeStock(cid)
    if stockTotal(cid) >= F.cartCapacity then return nil, 'Your cart is full.' end
    local any = false
    for _, p in ipairs(F.products) do
        if VF.Count(src, p.item) > 0 then any = true break end
    end
    if not any then return nil, 'You have nothing to load onto the cart.' end
    if VF.RateLimited(src, 'f_load', 1500) then return nil, MSG.tooSoon end
    return { duration = F.loadMs, label = 'Loading the cart...', anim = 'assemble', extra = {} }
end

Begin.f_serve = function(src)
    local P, st = atStation(src, 'stand')
    if not P then return nil, st end
    local cid = P.PlayerData.citizenid
    if not hasPermit(cid) then return nil, 'You need a valid vendor permit.' end
    if VF.CapLeft(cid, BUCKET, F.serve.hourlyCap) <= 0 then return nil, 'No more customers for you this hour.' end
    purgeStock(cid)
    if #stockByItem(cid) == 0 then return nil, 'Your cart is empty.' end
    if VF.RateLimited(src, 'f_serve', F.serve.cooldownMs) then return nil, 'No customer is waiting yet.' end
    return { duration = F.serve.durationMs, label = 'Serving a customer...', anim = 'handover', extra = {} }
end

RegisterNetEvent('vbrp-farming:vendor:begin', function(action, arg)
    local src = source
    if type(action) ~= 'string' or not Begin[action] then return end
    if VF.RateLimited(src, 'fbegin', F.rateMs) then return idle(src) end
    if VF.ActiveFor(src) then return reject(src, MSG.busy) end
    local ok, spec, msg = pcall(Begin[action], src, arg)
    if not ok then
        print(('^1[vbrp-farming] begin %s failed: %s^0'):format(action, tostring(spec)))
        return reject(src, MSG.error)
    end
    if not spec then return reject(src, msg) end
    local nonce, why = VF.IssueNonce(src, action, spec.duration, spec.extra)
    if not nonce then return reject(src, why) end
    TriggerClientEvent('vbrp-farming:client:start', src, nonce, spec.label, spec.duration, spec.anim, false)
end)

-- ---------------------------------------------------------------------------
--  FINISHERS
-- ---------------------------------------------------------------------------
local function reg(action, fn)
    VF.Finishers[action] = function(src, entry, skill)
        local ok, err = pcall(fn, src, entry, skill)
        idle(src)
        if not ok then error(err, 0) end
    end
end

reg('f_cook', function(src, entry)
    local P = atStation(src, 'grill')
    if not P then return VF.Notify(src, MSG.tooFar, 'error') end
    if not hasPermit(P.PlayerData.citizenid) then return VF.Notify(src, 'You need a valid vendor permit.', 'error') end
    local r = F.recipes[entry.extra.recipe]
    if not r then return VF.Notify(src, MSG.error, 'error') end
    for item, n in pairs(r.inputs) do
        if not VF.Has(src, item, n) then return VF.Notify(src, 'You are missing ingredients.', 'error') end
    end
    if not VF.CanCarry(src, r.output.item, r.output.count) then return VF.Notify(src, MSG.noRoom, 'error') end
    local taken = {}
    for item, n in pairs(r.inputs) do
        if VF.Take(src, item, n, 'vendor-cook') then
            taken[#taken + 1] = { item = item, n = n }
        else
            for _, t in ipairs(taken) do VF.Give(src, t.item, t.n, 'vendor-cook-rollback') end
            return VF.Notify(src, 'You are missing ingredients.', 'error')
        end
    end
    if not VF.Give(src, r.output.item, r.output.count, 'vendor-cook') then
        for _, t in ipairs(taken) do VF.Give(src, t.item, t.n, 'vendor-cook-rollback') end
        return VF.Notify(src, MSG.noRoom, 'error')
    end
    VF.Notify(src, ('Cooked %d x %s.'):format(r.output.count, r.label), 'success')
end)

reg('f_load', function(src)
    local P = atStation(src, 'stand')
    if not P then return VF.Notify(src, MSG.tooFar, 'error') end
    local cid = P.PlayerData.citizenid
    if not hasPermit(cid) then return VF.Notify(src, 'You need a valid vendor permit.', 'error') end
    purgeStock(cid)
    local room = F.cartCapacity - stockTotal(cid)
    local loaded = 0
    for _, p in ipairs(F.products) do
        if room <= 0 then break end
        local n = math.min(VF.Count(src, p.item), room)
        if n > 0 and VF.Take(src, p.item, n, 'vendor-load') then
            local id = MySQL.insert.await('INSERT INTO vbrp_vendor_stock (citizenid, item, qty, expires_at) VALUES (?, ?, ?, ?)', { cid, p.item, n, os.time() + p.freshMinutes * 60 })
            if id then
                loaded = loaded + n
                room = room - n
            else
                VF.Give(src, p.item, n, 'vendor-load-rollback')
            end
        end
    end
    if loaded > 0 then VF.Notify(src, ('Loaded %d items onto your cart.'):format(loaded), 'success')
    else VF.Notify(src, 'Nothing could be loaded.', 'error') end
end)

reg('f_serve', function(src)
    local P = atStation(src, 'stand')
    if not P then return VF.Notify(src, MSG.tooFar, 'error') end
    local cid = P.PlayerData.citizenid
    if not hasPermit(cid) then return VF.Notify(src, 'You need a valid vendor permit.', 'error') end
    if VF.CapLeft(cid, BUCKET, F.serve.hourlyCap) <= 0 then return VF.Notify(src, 'No more customers for you this hour.', 'error') end
    local now = os.time()
    local rows = MySQL.query.await('SELECT id, item, qty FROM vbrp_vendor_stock WHERE citizenid = ? AND expires_at > ? AND qty > 0 ORDER BY expires_at', { cid, now }) or {}
    local weights, total = {}, 0
    for _, row in ipairs(rows) do
        local p = productByItem[row.item]
        if p and not weights[row.item] then weights[row.item] = p.weight; total = total + p.weight end
    end
    if total <= 0 then return VF.Notify(src, 'Your cart is empty.', 'error') end
    local roll, chosen = math.random() * total, nil
    for _, p in ipairs(F.products) do
        local w = weights[p.item]
        if w then
            roll = roll - w
            if roll <= 0 then chosen = p break end
        end
    end
    if not chosen then
        for _, p in ipairs(F.products) do if weights[p.item] then chosen = p break end end
    end
    local rowId
    for _, row in ipairs(rows) do if row.item == chosen.item then rowId = row.id break end end
    local claimed = MySQL.update.await('UPDATE vbrp_vendor_stock SET qty = qty - 1 WHERE id = ? AND citizenid = ? AND qty >= 1 AND expires_at > ?', { rowId, cid, now })
    if claimed ~= 1 then return VF.Notify(src, MSG.error, 'error') end
    local price = chosen.price * (F.serve.priceVar.min + math.random() * (F.serve.priceVar.max - F.serve.priceVar.min))
    local tip = 0
    if VF.Chance(F.serve.tipChance) then
        tip = price * (F.serve.tipMult.min + math.random() * (F.serve.tipMult.max - F.serve.tipMult.min))
    end
    local amount = math.max(1, VF.Round(price + tip))
    local paid = VF.PayCapped(src, cid, BUCKET, F.serve.hourlyCap, amount, 'vendor-serve')
    if paid <= 0 then
        MySQL.update.await('UPDATE vbrp_vendor_stock SET qty = qty + 1 WHERE id = ?', { rowId })
        return VF.Notify(src, 'No more customers for you this hour.', 'error')
    end
    VF.Notify(src, ('Sold a %s for $%d%s.'):format(chosen.label, paid, tip > 0 and ' (tip included)' or ''), 'success')
end)

-- ---------------------------------------------------------------------------
--  Callbacks
-- ---------------------------------------------------------------------------
VF.Callback('vbrp-farming:cb:vendorInfo', function(src, station)
    if type(station) ~= 'string' or not F.stations[station] then return false, MSG.error end
    if VF.RateLimited(src, 'f_info', 400) then return false, MSG.tooSoon end
    local P, st = atStation(src, station)
    if not P then return false, st end
    local cid = P.PlayerData.citizenid
    local info = { permit = permitSeconds(cid) }
    if station == 'supplier' then
        info.permitPrice, info.permitHours = F.permit.price, F.permit.hours
        local list = {}
        for _, e in ipairs(F.supplies) do list[#list + 1] = { item = e.item, label = e.label, price = e.price, max = e.max } end
        info.items = list
    elseif station == 'grill' then
        local list = {}
        for key, r in pairs(F.recipes) do
            local parts = {}
            for item, n in pairs(r.inputs) do parts[#parts + 1] = ('%d %s (have %d)'):format(n, itemLabel(item), VF.Count(src, item)) end
            list[#list + 1] = { key = key, label = r.label, needs = table.concat(parts, ', ') }
        end
        table.sort(list, function(a, b) return a.key < b.key end)
        info.recipes = list
    elseif station == 'stand' then
        purgeStock(cid)
        local now = os.time()
        local list = {}
        for _, row in ipairs(stockByItem(cid)) do
            local p = productByItem[row.item]
            list[#list + 1] = { label = p and p.label or row.item, qty = tonumber(row.qty) or 0, freshFor = math.max(0, (tonumber(row.exp) or now) - now) }
        end
        info.stock = list
        info.capacity = F.cartCapacity
        info.capLeft = VF.CapLeft(cid, BUCKET, F.serve.hourlyCap)
    end
    return true, info
end)

VF.Callback('vbrp-farming:cb:vendorBuy', function(src, item, qty)
    if type(item) ~= 'string' or not VF.Finite(qty) then return false, MSG.error end
    if VF.RateLimited(src, 'f_buy', 500) then return false, MSG.tooSoon end
    local P, st = atStation(src, 'supplier')
    if not P then return false, st end
    if not hasPermit(P.PlayerData.citizenid) then return false, 'You need a valid vendor permit first.' end
    local entry
    for _, e in ipairs(F.supplies) do if e.item == item then entry = e break end end
    if not entry then return false, MSG.error end
    qty = math.floor(qty)
    if qty < 1 or qty > entry.max then return false, MSG.error end
    if not VF.CanCarry(src, item, qty) then return false, MSG.noRoom end
    local total = entry.price * qty
    if not VF.Charge(src, total, 'vendor-supplies') then return false, MSG.noMoney end
    if not VF.Give(src, item, qty, 'vendor-supplies') then
        P.Functions.AddMoney('cash', total, 'vendor-supplies-refund')
        return false, MSG.noRoom
    end
    return true, ('Bought %d x %s for $%d.'):format(qty, entry.label, total)
end)

VF.Callback('vbrp-farming:cb:vendorPermit', function(src)
    if VF.RateLimited(src, 'f_permit', 1500) then return false, MSG.tooSoon end
    local P, st = atStation(src, 'supplier')
    if not P then return false, st end
    local cid = P.PlayerData.citizenid
    local left = permitSeconds(cid)
    if left + F.permit.hours * 3600 > F.permit.maxStackHours * 3600 then return false, 'Your permit is already valid for long enough.' end
    if not VF.Charge(src, F.permit.price, 'vendor-permit') then return false, MSG.noMoney end
    local newExp = os.time() + left + F.permit.hours * 3600
    local ok = MySQL.insert.await('INSERT INTO vbrp_vendor_permits (citizenid, expires_at) VALUES (?, ?) ON DUPLICATE KEY UPDATE expires_at = VALUES(expires_at)', { cid, newExp })
    if ok == nil then
        P.Functions.AddMoney('cash', F.permit.price, 'vendor-permit-refund')
        return false, MSG.error
    end
    return true, ('Permit valid for %d more hours.'):format(math.floor((left + F.permit.hours * 3600) / 3600))
end)
