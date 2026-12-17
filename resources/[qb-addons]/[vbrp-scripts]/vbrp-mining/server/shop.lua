-- ============================================================================
--  vbrp-mining  -  server: gear shop + basic ore buyer at the foreman / mine office
--  Both are instant transactions (no nonce): validated by distance, rate limit, server prices, server inventory.
-- ============================================================================
local QBCore = VM.QBCore
local foremanPos = vec3(Config.Job.foreman.coords.x, Config.Job.foreman.coords.y, Config.Job.foreman.coords.z)
local shopByItem = {}
for _, e in ipairs(Config.ToolShop) do shopByItem[e.item] = e end

local function nearOffice(src)
    return VM.Near(src, foremanPos, Config.Job.foreman.interactDistance + 3.0, 8.0)
end

local function label(item)
    local d = QBCore.Shared.Items[item]
    return d and d.label or item
end

-- ---------------------------------------------------------------------------
--  Buy gear
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-mining:server:buy', function(item)
    local src = source
    local Player = VM.GetPlayer(src)
    if not Player then return end
    if type(item) ~= 'string' or #item > 32 then return VM.Flag(src, 'bad_buy_args', 'type', 2) end
    local entry = shopByItem[item]
    if not entry then return VM.Flag(src, 'bad_buy_item', item:sub(1, 32), 2) end
    if not VM.RateOK(src, 'mining_shop', Config.ShopRateWindowSec, Config.ShopRateMax) then return end
    if not VM.Capable(Player, true) then return end
    if not nearOffice(src) then return VM.Flag(src, 'far_shop', item, 2) end

    local level = VM.MiningLevel(src)
    if level < (entry.minLevel or 0) then
        return VM.Toast(src, 'error', 'Foreman', Config.Text.needLevel:format(entry.minLevel), 4000)
    end
    local def = QBCore.Shared.Items[item]
    if not def then return end
    if not VM.CanAdd(src, item, 1) then return VM.Toast(src, 'error', 'Foreman', Config.Text.invFull, 4000) end
    if (Player.Functions.GetMoney('cash') or 0) < entry.price then
        return VM.Toast(src, 'error', 'Foreman', ('That costs $%d cash.'):format(entry.price), 4000)
    end
    if not Player.Functions.RemoveMoney('cash', entry.price, 'vbrp-mining-gear') then
        return VM.Toast(src, 'error', 'Foreman', 'Payment failed.', 4000)
    end
    local info = nil
    local tool = Config.Tools[item]
    if tool then info = { durability = tool.maxDurability } end
    local ok, res = pcall(function() return VM.Inv():AddItem(src, item, 1, false, info, 'vbrp-mining: gear shop') end)
    if not ok or res ~= true then
        Player.Functions.AddMoney('cash', entry.price, 'vbrp-mining-gear-refund')
        return VM.Toast(src, 'error', 'Foreman', Config.Text.invFull, 4000)
    end
    VM.Toast(src, 'success', 'Foreman', ('Bought %s for $%d.'):format(label(item), entry.price), 4000)
end)

-- ---------------------------------------------------------------------------
--  Basic ore buyer
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-mining:server:sell', function(which)
    local src = source
    local Player = VM.GetPlayer(src)
    if not Player then return end
    if not Config.BasicBuyer.Enabled then return end
    if type(which) ~= 'string' or #which > 32 then return VM.Flag(src, 'bad_sell_args', 'type', 2) end
    local prices = Config.BasicBuyer.prices
    if which ~= 'all' and not prices[which] then return VM.Flag(src, 'bad_sell_item', which:sub(1, 32), 2) end
    if not VM.RateOK(src, 'mining_sell', 20, 6) then return end
    if not VM.Capable(Player, true) then return end
    if not nearOffice(src) then return VM.Flag(src, 'far_buyer', which, 2) end

    local list, units, total = {}, 0, 0
    for item, price in pairs(prices) do
        if which == 'all' or which == item then
            local have = VM.Count(src, item)
            local n = math.min(have, Config.BasicBuyer.maxUnitsPerSale - units)
            if n > 0 then
                list[#list + 1] = { item = item, n = n, price = price }
                units = units + n
                total = total + n * price
            end
        end
    end
    if #list == 0 then return VM.Toast(src, 'error', 'Ore buyer', 'You have nothing I buy.', 4000) end

    -- payout cap first (it records only when allowed); if capped, trim the sale to what is left this hour
    local okCap, remaining = VM.Eco('CheckPayoutCap', src, 'mining_buyer', total)
    if okCap ~= true then
        remaining = tonumber(remaining) or 0
        if remaining <= 0 then
            return VM.Toast(src, 'error', 'Ore buyer', 'I am out of cash for now. Come back later.', 5000)
        end
        table.sort(list, function(a, b) return a.price > b.price end)
        local left, trimmed, newTotal = remaining, {}, 0
        for _, e in ipairs(list) do
            local n = math.min(e.n, math.floor(left / e.price))
            if n > 0 then
                trimmed[#trimmed + 1] = { item = e.item, n = n, price = e.price }
                left = left - n * e.price
                newTotal = newTotal + n * e.price
            end
        end
        if newTotal <= 0 then return VM.Toast(src, 'error', 'Ore buyer', 'I am out of cash for now. Come back later.', 5000) end
        local ok2 = VM.Eco('CheckPayoutCap', src, 'mining_buyer', newTotal)
        if ok2 ~= true then return VM.Toast(src, 'error', 'Ore buyer', 'I am out of cash for now. Come back later.', 5000) end
        list, total = trimmed, newTotal
    end

    -- take the ore, then pay for what was actually taken
    local paid, sold = 0, 0
    for _, e in ipairs(list) do
        local ok, removed = pcall(function() return VM.Inv():RemoveItem(src, e.item, e.n, false, 'vbrp-mining: sold to buyer') end)
        if ok and removed then
            paid = paid + e.n * e.price
            sold = sold + e.n
        end
    end
    if paid <= 0 then return VM.Toast(src, 'error', 'Ore buyer', 'Could not take your ore.', 4000) end
    Player.Functions.AddMoney('cash', paid, 'vbrp-mining-buyer')
    VM.Toast(src, 'success', 'Ore buyer', ('Sold %d ore for $%d.'):format(sold, paid), 5000)
    local ci = Player.PlayerData.charinfo
    VM.Eco('LogAggregate', 'mining', 'Basic ore buyer', ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or Player.PlayerData.citizenid,
        { units = sold, cash = paid }, 10066329)
end)
