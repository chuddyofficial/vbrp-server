-- ============================================================================
--  vbrp-fishing  -  server: fillet station + fish market (server prices with saturation, capped payouts)
-- ============================================================================
local QBCore = VF.QBCore
local M, F = Config.Market, Config.Fillet
local marketPos = vec3(Config.Job.market.coords.x, Config.Job.market.coords.y, Config.Job.market.coords.z)
local filletPos = Config.Job.fillet.coords

local Sat = {}      -- [item] = { v = units, t = os.time() }

local function satOf(item)
    local s = Sat[item]
    if not s then return 0 end
    local v = s.v - math.floor((os.time() - s.t) / M.recoverSecPerUnit)
    if v <= 0 then Sat[item] = nil return 0 end
    return v
end

local function addSat(item, n)
    Sat[item] = { v = satOf(item) + n, t = os.time() }
end

--- price of the next unit given `extra` units already sold in the same sale
local function unitPrice(item, extra, duty)
    local base = M.prices[item]
    if not base then return 0 end
    local frac = math.min(1.0, (satOf(item) + (extra or 0)) / M.saturationCap)
    local mult = 1.0 - (1.0 - M.saturationFloor) * frac
    if duty then mult = mult * Config.Rewards.dutyPriceMult end
    return base * mult
end

local function nearMarket(src) return VF.Near(src, marketPos, Config.Job.market.interactDistance + 3.0, 8.0) end

-- ---------------------------------------------------------------------------
--  State for the market / fillet menus
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-fishing:cb:market', function(src, cb)
    local Player = VF.GetPlayer(src)
    if not Player then return cb(nil) end
    if not VF.RateOK(src, 'fishing_market_cb', 10, 6) then return cb(nil) end
    local duty = VF.IsOnDutyFisher(Player)
    local sellable, est = {}, 0
    for item in pairs(M.prices) do
        local n = VF.Count(src, item)
        if n > 0 then
            local value = 0
            for i = 0, math.min(n, M.maxUnitsPerSale) - 1 do value = value + unitPrice(item, i, duty) end
            sellable[#sellable + 1] = { item = item, count = n, price = math.floor(unitPrice(item, 0, duty) + 0.5) }
            est = est + math.floor(value)
        end
    end
    table.sort(sellable, function(a, b) return a.item < b.item end)
    local canFillet = {}
    for item, y in pairs(F.yield) do
        local n = VF.Count(src, item)
        if n > 0 then canFillet[#canFillet + 1] = { item = item, count = n, yield = y } end
    end
    table.sort(canFillet, function(a, b) return a.item < b.item end)
    cb({ sellable = sellable, estimate = est, fillet = canFillet, onDuty = duty })
end)

-- ---------------------------------------------------------------------------
--  Fillet (nonce action)
-- ---------------------------------------------------------------------------
local function filletPlan(src)
    local plan, total = {}, 0
    local order = {}
    for item in pairs(F.yield) do order[#order + 1] = item end
    table.sort(order)
    for _, item in ipairs(order) do
        if total >= F.maxPerAction then break end
        local n = math.min(VF.Count(src, item), F.maxPerAction - total)
        if n > 0 then plan[#plan + 1] = { item = item, n = n, out = F.yield[item] * n } total = total + n end
    end
    return plan, total
end

RegisterNetEvent('vbrp-fishing:server:fillet', function()
    local src = source
    local Player = VF.GetPlayer(src)
    if not Player then return end
    local fail = function(msg) if msg then VF.Toast(src, 'error', 'Fillet station', msg, 4000) end TriggerClientEvent('vbrp-fishing:client:idle', src) end
    if not VF.CanStart(src) then return TriggerClientEvent('vbrp-fishing:client:idle', src) end
    if not VF.Capable(Player, false) then return TriggerClientEvent('vbrp-fishing:client:idle', src) end
    if not VF.Near(src, filletPos, Config.Job.fillet.interactDistance + 3.0, 8.0) then
        VF.Flag(src, 'far_fillet', 'fillet', 2)
        return fail(Config.Text.tooFar)
    end
    local _, total = filletPlan(src)
    if total <= 0 then return fail('You have no fish to fillet (crabs cannot be filleted).') end
    local a = VF.BeginAction(src, 'fillet', F.durationMs, {})
    TriggerClientEvent('vbrp-fishing:client:filletStart', src, a.nonce, F.durationMs, 'Filleting fish...')
end)

VF.Finishers = VF.Finishers or {}
VF.Finishers.fillet = function(src, Player)
    local function done(msg, kind) if msg then VF.Toast(src, kind or 'error', 'Fillet station', msg, 4000) end TriggerClientEvent('vbrp-fishing:client:idle', src) end
    if not VF.Capable(Player, false) then return done() end
    if not VF.Near(src, filletPos, Config.Job.fillet.interactDistance + 4.0, 8.0) then return done(Config.Text.tooFar) end
    local plan, total = filletPlan(src)
    if total <= 0 then return done('You have no fish to fillet.') end
    local removed, added, ok, fillets = {}, 0, true, 0
    for _, p in ipairs(plan) do
        if VF.RemoveItem(src, p.item, p.n, 'vbrp-fishing: fillet') then removed[#removed + 1] = p else ok = false break end
    end
    local function rollback() for _, r in ipairs(removed) do VF.AddItem(src, r.item, r.n, nil, 'vbrp-fishing: rollback') end end
    if not ok then rollback() return done('Could not take the fish.') end
    for _, p in ipairs(removed) do fillets = fillets + p.out end
    if not VF.CanAdd(src, 'fish_fillet', fillets) or not VF.AddItem(src, 'fish_fillet', fillets, nil, 'vbrp-fishing: fillet') then
        rollback()
        return done(Config.Text.invFull)
    end
    VF.Eco('IncStat', src, 'fishing_fillets', fillets)
    VF.Eco('AwardXP', src, Config.Track, F.xp, 'fishing:fillet')
    VF.Toast(src, 'success', 'Fillet station', ('%d fish filleted into %d fillets.'):format(total, fillets), 4500)
    TriggerClientEvent('vbrp-fishing:client:idle', src)
end

-- ---------------------------------------------------------------------------
--  Market sale
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-fishing:server:sell', function(which)
    local src = source
    local Player = VF.GetPlayer(src)
    if not Player then return end
    if type(which) ~= 'string' or #which > 32 then return end
    if which ~= 'all' and not M.prices[which] then VF.Flag(src, 'bad_sell_item', which:sub(1, 24), 2) return end
    if not VF.RateOK(src, 'fishing_sell', 10, 4) then return end
    if not VF.Capable(Player, true) then return end
    if not nearMarket(src) then VF.Flag(src, 'far_market', which, 2) return end
    local duty = VF.IsOnDutyFisher(Player)
    local list = {}
    if which == 'all' then for item in pairs(M.prices) do list[#list + 1] = item end table.sort(list) else list[1] = which end
    local plan, units, value = {}, 0, 0
    for _, item in ipairs(list) do
        if units >= M.maxUnitsPerSale then break end
        local n = math.min(VF.Count(src, item), M.maxUnitsPerSale - units)
        if n > 0 and QBCore.Shared.Items[item] then
            local v = 0
            for i = 0, n - 1 do v = v + unitPrice(item, i, duty) end
            plan[#plan + 1] = { item = item, n = n }
            units, value = units + n, value + v
        end
    end
    if units <= 0 then return VF.Toast(src, 'error', 'Fish market', 'You have nothing to sell.', 4000) end
    local pay = math.floor(value)
    if VF.Eco('CheckPayoutCap', src, 'fishing_sell', pay) ~= true then
        return VF.Toast(src, 'error', 'Fish market', 'The market cannot pay out any more right now. Come back later.', 5000)
    end
    local soldUnits, soldValue = 0, 0
    for _, p in ipairs(plan) do
        if VF.RemoveItem(src, p.item, p.n, 'vbrp-fishing: sale') then
            for i = 0, p.n - 1 do soldValue = soldValue + unitPrice(p.item, i, duty) end
            addSat(p.item, p.n)
            soldUnits = soldUnits + p.n
        end
    end
    if soldUnits <= 0 then return VF.Toast(src, 'error', 'Fish market', 'Could not take the goods.', 4000) end
    pay = math.floor(soldValue)
    if pay > 0 then Player.Functions.AddMoney('cash', pay, 'vbrp-fishing-sale') end
    local xp = math.floor(soldUnits / 10)
    if xp > 0 then VF.Eco('AwardXP', src, Config.Track, math.min(xp, 20), 'fishing:sale') end
    VF.Eco('LogAggregate', 'economy', 'Fish market sales', VF.NameOf(Player), { items = soldUnits, cash = pay }, 3447003)
    VF.Toast(src, 'success', 'Fish market', ('Sold %d items for $%d.'):format(soldUnits, pay), 5000)
end)
