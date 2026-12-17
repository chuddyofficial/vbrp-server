-- ============================================================================
--  vbrp-minerefinery / server: buyers (selling), price board, statistics
--  The client sends only the buyer key and {item = qty}; prices, counts, distance, caps are all decided here.
-- ============================================================================
local QBCore = R.QBCore
local selling = {} -- [src] = true while a sale is processed

local function buyerSet(buyer)
    local s = {}
    for _, item in ipairs(buyer.accepts) do s[item] = true end
    return s
end

local function prog(src)
    return { mining = R.Progress(src, 'mining'), refining = R.Progress(src, 'refining') }
end

local function priceList(buyer, src)
    local list = {}
    for _, item in ipairs(buyer.accepts) do
        local def = Config.Items[item]
        if def then
            local p, b = R.Price(item) or def.price, R.BasePrice(item) or def.price
            list[#list + 1] = { item = item, label = R.Label(item), tier = def.tier, price = p, base = b,
                change = b > 0 and math.floor((p / b - 1) * 1000 + 0.5) / 10 or 0, have = src and R.Count(src, item) or 0 }
        end
    end
    local order = { common = 1, uncommon = 2, rare = 3, legendary = 4 }
    table.sort(list, function(a, b)
        if order[a.tier] ~= order[b.tier] then return order[a.tier] < order[b.tier] end
        return a.price < b.price
    end)
    return list
end

QBCore.Functions.CreateCallback('vbrp-refinery:cb:buyerInfo', function(src, cb, key)
    local P = R.Player(src)
    if not P or not R.Ready or type(key) ~= 'string' then return cb({ ok = false, msg = 'Unavailable.' }) end
    local buyer = Config.Buyers[key]
    if not buyer then R.Flag(src, 'bad_buyer', tostring(key), 1) return cb({ ok = false, msg = 'Unavailable.' }) end
    if not R.RateOk(src, 'info', 3, 6) then return cb({ ok = false, msg = 'Slow down.' }) end
    if not R.Near(src, buyer.coords, buyer.radius + 2.0) then return cb({ ok = false, msg = 'You are too far away.' }) end
    cb({ ok = true, mode = 'buyer', key = key, label = buyer.label, office = buyer.contracts == true, stats = buyer.stats == true,
        items = priceList(buyer, src), progress = prog(src), coins = tonumber(R.E('GetCoins', src)) or 0, maxQty = Config.MaxSellQty })
end)

-- Stats panel + full price board (mine office)
QBCore.Functions.CreateCallback('vbrp-refinery:cb:profile', function(src, cb, key)
    local P = R.Player(src)
    if not P or not R.Ready or type(key) ~= 'string' then return cb({ ok = false }) end
    local buyer = Config.Buyers[key]
    if not buyer or not buyer.stats then return cb({ ok = false }) end
    if not R.RateOk(src, 'info', 3, 6) then return cb({ ok = false, msg = 'Slow down.' }) end
    if not R.Near(src, buyer.coords, buyer.radius + 2.0) then return cb({ ok = false, msg = 'You are too far away.' }) end
    local profile = R.E('GetProfile', src) or {}
    local stats = {}
    local rawStats = profile.stats or {}
    for k, v in pairs(rawStats) do
        if type(k) == 'string' and (k:match('^mining_') or k:match('^refinery_') or k:match('^ore_') or k:match('^gems_') or k:match('^contracts_') or k == 'contracts_done') then
            stats[#stats + 1] = { key = k, value = tonumber(v) or 0 }
        end
    end
    table.sort(stats, function(a, b) return a.key < b.key end)
    local board = {}
    for item, def in pairs(Config.Items) do
        local p, b = R.Price(item) or def.price, R.BasePrice(item) or def.price
        board[#board + 1] = { item = item, label = R.Label(item), tier = def.tier, price = p, base = b, change = b > 0 and math.floor((p / b - 1) * 1000 + 0.5) / 10 or 0 }
    end
    local order = { common = 1, uncommon = 2, rare = 3, legendary = 4 }
    table.sort(board, function(a, b)
        if order[a.tier] ~= order[b.tier] then return order[a.tier] < order[b.tier] end
        return a.price < b.price
    end)
    cb({ ok = true, progress = prog(src), coins = tonumber(profile.coins) or 0, stats = stats, board = board,
        milestones = Config.Milestones, sold = tonumber(rawStats.refinery_sold_value) or 0, contractsDone = tonumber(rawStats.contracts_done) or 0 })
end)

-- ---------------------------------------------------------------------------
--  Selling
-- ---------------------------------------------------------------------------
local function logSale(P, buyer, lines, total, legendary)
    local parts = {}
    for _, l in ipairs(lines) do parts[#parts + 1] = ('%dx %s ($%d)'):format(l.qty, R.Label(l.item), l.qty * l.price) end
    R.E('Log', 'mining', legendary and 'Legendary refinery sale' or 'Large refinery sale', {
        { name = 'Player', value = R.PlayerName(P), inline = true },
        { name = 'Buyer', value = buyer.label, inline = true },
        { name = 'Total', value = '$' .. total, inline = true },
        { name = 'Items', value = table.concat(parts, ', '), inline = false },
    }, legendary and 16755246 or 3066993)
end

local function rewards(src, P, lines, total)
    local cid = P.PlayerData.citizenid
    -- first-time sale of each tier -> Beach Coins
    local seen, bc = {}, 0
    for _, l in ipairs(lines) do
        local tier = Config.Items[l.item].tier
        if not seen[tier] then
            seen[tier] = true
            if R.ClaimFlag(cid, 'first:' .. tier) then
                local coins = Config.Tiers[tier].firstBC
                local ok = R.E('AddCoins', src, coins, 'refinery:first_sale:' .. tier)
                if ok then bc = bc + coins end
            end
        end
    end
    local totalSold = R.E('IncStat', src, 'refinery_sold_value', total)
    totalSold = tonumber(totalSold) or 0
    for _, m in ipairs(Config.Milestones) do
        if totalSold >= m.value and R.ClaimFlag(cid, 'milestone:' .. m.value) then
            local ok = R.E('AddCoins', src, m.bc, 'refinery:milestone:' .. m.value)
            if ok then
                bc = bc + m.bc
                R.Notify(src, 'reward', 'Refinery milestone', ('$%d sold in total. +%d BC'):format(m.value, m.bc), 6500)
            end
        end
    end
    return bc
end

QBCore.Functions.CreateCallback('vbrp-refinery:cb:sell', function(src, cb, key, sel)
    local P = R.Player(src)
    if not P or not R.Ready then return cb({ ok = false, msg = 'Unavailable.' }) end
    if type(key) ~= 'string' or Config.Buyers[key] == nil then
        R.Flag(src, 'sell_bad_buyer', tostring(key), 2)
        return cb({ ok = false, msg = 'Unavailable.' })
    end
    local buyer = Config.Buyers[key]
    if not R.RateOk(src, 'sell', Config.SellRateLimit.window, Config.SellRateLimit.calls) then return cb({ ok = false, msg = 'Slow down.' }) end
    if not R.Near(src, buyer.coords, buyer.radius + 2.0) then
        R.Flag(src, 'sell_far', key, 2)
        return cb({ ok = false, msg = 'You are too far from the buyer.' })
    end
    if selling[src] then return cb({ ok = false, msg = 'One sale at a time.' }) end
    local meta = P.PlayerData.metadata or {}
    if meta.isdead or meta.inlaststand or meta.ishandcuffed then return cb({ ok = false, msg = 'Not right now.' }) end

    local accepts = buyerSet(buyer)
    local want = {} -- item -> requested qty (or true for all)
    if sel == 'all' then
        for _, item in ipairs(buyer.accepts) do want[item] = Config.MaxSellQty end
    elseif type(sel) == 'table' then
        local n = 0
        for item, q in pairs(sel) do
            n = n + 1
            if n > 40 or type(item) ~= 'string' then R.Flag(src, 'sell_bad_sel', 'malformed selection', 2) return cb({ ok = false, msg = 'Invalid request.' }) end
            if not accepts[item] then R.Flag(src, 'sell_bad_item', ('%s at %s'):format(item, key), 2) return cb({ ok = false, msg = 'This buyer does not take that.' }) end
            local qi = R.Int(q, 1, Config.MaxSellQty)
            if not qi then R.Flag(src, 'sell_bad_qty', ('%s=%s'):format(item, tostring(q)), 2) return cb({ ok = false, msg = 'Invalid quantity.' }) end
            want[item] = qi
        end
    else
        return cb({ ok = false, msg = 'Invalid request.' })
    end

    selling[src] = true
    local function done(res) selling[src] = nil cb(res) end

    local lines, total = {}, 0
    local items = {}
    for item in pairs(want) do items[#items + 1] = item end
    table.sort(items)
    for _, item in ipairs(items) do
        local have = R.Count(src, item)
        local qty = math.min(want[item], have)
        local price = R.Price(item)
        if qty > 0 and price then
            lines[#lines + 1] = { item = item, qty = qty, price = price }
            total = total + qty * price
        end
    end
    if #lines == 0 then return done({ ok = false, msg = 'You have nothing this buyer wants.' }) end

    -- hourly sell cap (partial sale if the remaining allowance is smaller than the total)
    local allowed, remaining = R.E('CheckPayoutCap', src, Config.PayoutSource, total)
    if allowed ~= true then
        remaining = tonumber(remaining) or 0
        if remaining < 1 then return done({ ok = false, msg = 'You have reached the hourly sales limit. Try again later.' }) end
        local trimmed, t = {}, 0
        for _, l in ipairs(lines) do
            local fit = math.min(l.qty, math.floor((remaining - t) / l.price))
            if fit > 0 then trimmed[#trimmed + 1] = { item = l.item, qty = fit, price = l.price }; t = t + fit * l.price end
        end
        if t < 1 then return done({ ok = false, msg = 'Hourly sales limit reached. Try again later.' }) end
        local ok2 = R.E('CheckPayoutCap', src, Config.PayoutSource, t)
        if ok2 ~= true then return done({ ok = false, msg = 'Hourly sales limit reached. Try again later.' }) end
        lines, total = trimmed, t
    end

    -- take the goods
    local removed = {}
    for _, l in ipairs(lines) do
        if R.Inv('RemoveItem', src, l.item, l.qty, false, 'vbrp-refinery:sale') then
            removed[#removed + 1] = l
        else
            for _, r in ipairs(removed) do R.Inv('AddItem', src, r.item, r.qty, false, false, 'vbrp-refinery:rollback') end
            return done({ ok = false, msg = 'Could not take your items. Nothing was sold.' })
        end
    end
    -- pay
    local paid = P.Functions.AddMoney('cash', total, 'vbrp-refinery-sale')
    if not paid then
        for _, r in ipairs(removed) do R.Inv('AddItem', src, r.item, r.qty, false, false, 'vbrp-refinery:rollback') end
        return done({ ok = false, msg = 'Payment failed. Nothing was sold.' })
    end

    local legendary = false
    local units = 0
    for _, l in ipairs(lines) do
        R.AddSupply(l.item, l.qty)
        units = units + l.qty
        if Config.Items[l.item].tier == 'legendary' then legendary = true end
    end
    local bc = rewards(src, P, lines, total)
    if total >= Config.BigSaleLog or legendary then logSale(P, buyer, lines, total, legendary) end
    R.Notify(src, 'success', 'Sold', ('%d items for $%d%s'):format(units, total, bc > 0 and (' (+%d BC)'):format(bc) or ''), 5000)
    done({ ok = true, total = total, units = units, bc = bc, msg = ('Sold %d items for $%d'):format(units, total) })
end)

AddEventHandler('playerDropped', function() selling[source] = nil end)
