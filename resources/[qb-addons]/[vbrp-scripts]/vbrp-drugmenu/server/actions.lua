-- Write-side handlers. Every one re-validates permission (done by the
-- dispatcher), position, quantities and prices on the server.
DM = DM or {}
DM.write = {}

local QBCore = DM.QBCore
local S = Config.Sales

local function posInt(v, max)
    v = tonumber(v)
    if not v or v ~= v or v ~= math.floor(v) or v < 1 or v > max then return nil end
    return math.floor(v)
end

local function fail(msg) return { ok = false, error = msg } end

local function needSpot(ctx, key)
    if Config.RequireSpot[key] then
        if not DM.atOps(ctx.src, ctx.org.key) then
            return 'You must be at one of your ops spots (owned turf or safehouse) to do this.'
        end
    end
    return nil
end

local function estValue(item, n)
    local p = DM.product(item)
    return p and math.floor(p.price * n) or 0
end

------------------------------------------------------------
-- Stock: deposit / withdraw / distribute
------------------------------------------------------------
DM.write.deposit = function(ctx, p)
    local item = p.item
    if not DM.isStockable(item) or not QBCore.Shared.Items[item] then return fail('That item cannot be stored.') end
    local qty = posInt(p.qty, Config.Stock.maxTransfer)
    if not qty then return fail(('Enter a whole number from 1 to %d.'):format(Config.Stock.maxTransfer)) end
    local err = needSpot(ctx, 'deposit')
    if err then return fail(err) end

    return DM.withLock(ctx.org.key, function()
        if DM.playerCount(ctx.src, item) < qty then return fail('You are not carrying that much.') end
        if DM.stockGet(ctx.org.key, item) + qty > Config.Stock.maxPerItem then
            return fail(('The operation can hold at most %d of this item.'):format(Config.Stock.maxPerItem))
        end
        if not DM.removeFromPlayer(ctx.src, item, qty, 'vbrp-drugmenu:deposit') then return fail('Could not take the items from you.') end
        if not DM.stockAdd(ctx.org.key, item, qty) then
            DM.giveToPlayer(ctx.src, item, qty, 'vbrp-drugmenu:deposit-refund')
            return fail('Database error, items returned.')
        end
        DM.log(ctx.org.key, ctx.cid, 'deposit', item, qty, estValue(item, qty))
        return { ok = true, message = ('Deposited %dx %s.'):format(qty, (DM.itemMeta(item))) }
    end)
end

DM.write.withdraw = function(ctx, p)
    local item = p.item
    if not DM.isStockable(item) or not QBCore.Shared.Items[item] then return fail('Unknown item.') end
    local qty = posInt(p.qty, Config.Stock.maxTransfer)
    if not qty then return fail(('Enter a whole number from 1 to %d.'):format(Config.Stock.maxTransfer)) end
    local err = needSpot(ctx, 'withdraw')
    if err then return fail(err) end

    return DM.withLock(ctx.org.key, function()
        if not DM.stockTake(ctx.org.key, item, qty) then return fail('Not enough in stock.') end
        local given = DM.giveToPlayer(ctx.src, item, qty, 'vbrp-drugmenu:withdraw')
        if given < qty then DM.stockAdd(ctx.org.key, item, qty - given) end
        if given <= 0 then return fail('You cannot carry that.') end
        DM.log(ctx.org.key, ctx.cid, 'withdraw', item, given, estValue(item, given))
        return { ok = true, message = ('Withdrew %dx %s.'):format(given, (DM.itemMeta(item))) }
    end)
end

DM.write.distribute = function(ctx, p)
    local item = p.item
    if not DM.isStockable(item) or not QBCore.Shared.Items[item] then return fail('Unknown item.') end
    local qty = posInt(p.qty, Config.Stock.maxDistribute)
    if not qty then return fail(('Enter a whole number from 1 to %d.'):format(Config.Stock.maxDistribute)) end
    if type(p.cid) ~= 'string' or #p.cid > 50 or p.cid == ctx.cid then return fail('Choose another member.') end
    local err = needSpot(ctx, 'distribute')
    if err then return fail(err) end

    local target = QBCore.Functions.GetPlayerByCitizenId(p.cid)
    if not target then return fail('That member is not online.') end
    local tOrg = DM.getOrg(target)
    if not tOrg or tOrg.key ~= ctx.org.key then return fail('That person is not in your operation.') end
    local tSrc = target.PlayerData.source
    local a, b = DM.coords(ctx.src), DM.coords(tSrc)
    if not a or not b or #(a - b) > Config.DistributeRange then
        return fail(('The member must be within %dm of you.'):format(math.floor(Config.DistributeRange)))
    end

    return DM.withLock(ctx.org.key, function()
        if not DM.stockTake(ctx.org.key, item, qty) then return fail('Not enough in stock.') end
        local given = DM.giveToPlayer(tSrc, item, qty, 'vbrp-drugmenu:distribute')
        if given < qty then DM.stockAdd(ctx.org.key, item, qty - given) end
        if given <= 0 then return fail('They cannot carry that.') end
        DM.log(ctx.org.key, ctx.cid, 'distribute', item, given, estValue(item, given), 'to:' .. p.cid)
        TriggerClientEvent('QBCore:Notify', tSrc, ('You received %dx %s from the operation stock.'):format(given, (DM.itemMeta(item))), 'success')
        return { ok = true, message = ('Handed %dx %s over.'):format(given, (DM.itemMeta(item))) }
    end)
end

------------------------------------------------------------
-- Processing
------------------------------------------------------------
DM.write.procStart = function(ctx, p)
    local r = DM.recipeByKey[p.recipe]
    if not r then return fail('Unknown recipe.') end
    local batches = posInt(p.batches, r.maxBatches)
    if not batches then return fail(('Batches must be 1 to %d.'):format(r.maxBatches)) end
    local err = needSpot(ctx, 'processStart')
    if err then return fail(err) end
    local k = ctx.org.key

    return DM.withLock(k, function()
        local row = DM.orgRow(k)
        local level = DM.levelInfo(row.xp)
        if level < r.minLevel then return fail(('Requires drug reputation level %d.'):format(r.minLevel)) end
        local queued = MySQL.scalar.await("SELECT COUNT(*) FROM vbrp_drug_jobs WHERE gang = ? AND state = 'queued'", { k }) or 0
        if queued >= DM.slotCount(level) then return fail('All processing slots are busy.') end

        local taken = {}
        for item, need in pairs(r.inputs) do
            local n = need * batches
            if DM.stockTake(k, item, n) then
                taken[#taken + 1] = { item = item, n = n }
            else
                for _, t in ipairs(taken) do DM.stockAdd(k, t.item, t.n) end
                return fail('Not enough supplies in stock for that many batches.')
            end
        end

        local out = r.output.amount * batches
        if r.yieldBonus then out = math.floor(out * (1 + DM.bonuses(level).yield) + 0.5) end
        local readyAt = os.time() + r.timeSec * batches
        local id = MySQL.insert.await('INSERT INTO vbrp_drug_jobs (gang, citizenid, recipe, batches, out_item, out_amount, ready_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
            { k, ctx.cid, r.key, batches, r.output.item, out, readyAt })
        if not id then
            for _, t in ipairs(taken) do DM.stockAdd(k, t.item, t.n) end
            return fail('Database error, supplies returned.')
        end
        DM.log(k, ctx.cid, 'process_start', r.output.item, out, estValue(r.output.item, out), r.key .. ' x' .. batches)
        return { ok = true, message = ('Started %s x%d. Ready in %d s.'):format(r.label, batches, r.timeSec * batches) }
    end)
end

DM.write.procCollect = function(ctx, p)
    local id = posInt(p.id, 2147483647)
    if not id then return fail('Invalid job.') end
    local err = needSpot(ctx, 'processCollect')
    if err then return fail(err) end
    local k = ctx.org.key

    return DM.withLock(k, function()
        local job = MySQL.single.await("SELECT * FROM vbrp_drug_jobs WHERE id = ? AND gang = ? AND state = 'queued'", { id, k })
        if not job then return fail('Job not found or already collected.') end
        local now = os.time()
        if job.ready_at > now then return fail('This batch is still processing.') end
        if DM.stockGet(k, job.out_item) + job.out_amount > Config.Stock.maxPerItem then
            return fail('Stock for that item is full. Sell or withdraw some first.')
        end
        local affected = MySQL.update.await("UPDATE vbrp_drug_jobs SET state = 'collected' WHERE id = ? AND gang = ? AND state = 'queued' AND ready_at <= ?", { id, k, now })
        if affected ~= 1 then return fail('Job not found or already collected.') end
        if not DM.stockAdd(k, job.out_item, job.out_amount) then
            MySQL.update.await("UPDATE vbrp_drug_jobs SET state = 'queued' WHERE id = ?", { id })
            return fail('Database error.')
        end
        local r = DM.recipeByKey[job.recipe]
        local xp = r and (r.xp * job.batches) or 0
        local gained = DM.addXp(k, xp)
        DM.log(k, ctx.cid, 'process_collect', job.out_item, job.out_amount, 0, 'job ' .. id)
        return { ok = true, message = ('Collected %dx %s into stock (+%d rep).'):format(job.out_amount, (DM.itemMeta(job.out_item)), gained) }
    end)
end

------------------------------------------------------------
-- Selling
------------------------------------------------------------
local sellStamp = {}

DM.write.sell = function(ctx, p)
    local item = p.item
    local product = DM.product(item)
    if not product or not QBCore.Shared.Items[item] then return fail('That cannot be sold here.') end
    local qty = posInt(p.qty, S.maxUnitsPerSale)
    if not qty then return fail(('Enter a whole number from 1 to %d.'):format(S.maxUnitsPerSale)) end
    if not DM.atBuyer(ctx.src) then return fail('You must be at a buyer or sell point.') end

    local now = os.time()
    local last = sellStamp[ctx.cid]
    if last and (now - last) < S.perPlayerCooldownSec then
        return fail(('Wait %d s before the next deal.'):format(S.perPlayerCooldownSec - (now - last)))
    end

    local k = ctx.org.key
    return DM.withLock(k, function()
        local row = DM.orgRow(k)
        local level = DM.levelInfo(row.xp)
        if level < (product.minLevel or 0) then return fail(('Requires drug reputation level %d.'):format(product.minLevel)) end

        local heat = DM.heatNow(row)
        local soldHour = DM.soldLastHour(item)
        local unit = DM.unitPrice(product, level, soldHour)

        local seized = 0
        local chance = DM.seizeChance(heat)
        if chance > 0 and math.random() < chance then
            seized = math.min(qty, math.max(1, math.floor(qty * Config.Heat.seizeFraction + 0.5)))
        end
        local payable = qty - seized

        local gross = math.floor(unit * payable + 0.5)
        local used = DM.orgGrossLastHour(k)
        if used + gross > S.hourlyGrossCap then
            return fail(('Your operation hit its hourly sales limit. About $%d of room left.'):format(math.max(0, S.hourlyGrossCap - used)))
        end

        if not DM.stockTake(k, item, qty) then return fail('Not enough in stock.') end

        local fee = math.floor(gross * S.feePct / 100)
        local net = gross - fee
        local paid = true
        if net > 0 then
            if S.payout == 'gang' and ctx.org.type == 'gang' and GetResourceState('qb-management') == 'started' then
                local called, res = pcall(function()
                    return exports['qb-management']:ApplyLedgerTransaction('gang', k, S.gangLedger, net, 'deposit', 'Drug menu sales', nil)
                end)
                paid = called and res and true or false
            else
                paid = ctx.Player.Functions.AddMoney('cash', net, 'vbrp-drugmenu-sale') and true or false
            end
        end
        if not paid then
            DM.stockAdd(k, item, qty)
            return fail('Payment failed, stock restored.')
        end

        sellStamp[ctx.cid] = now
        DM.log(k, ctx.cid, 'sell', item, payable, gross, ('net %d fee %d'):format(net, fee))
        if seized > 0 then
            DM.log(k, ctx.cid, 'seized', item, seized, math.floor(unit * seized + 0.5), 'police seizure')
        end
        if math.random(100) <= S.dispatchChance then
            TriggerClientEvent('vbrp-drugmenu:client:dispatch', ctx.src)
        end
        DM.addHeat(k, (product.heat or 0) * qty)
        DM.addXp(k, gross / Config.Reputation.xpPerGross)

        local msg = ('Sold %dx %s for $%d (fee $%d).'):format(payable, (DM.itemMeta(item)), net, fee)
        if seized > 0 then msg = msg .. (' %d units were seized.'):format(seized) end
        return { ok = true, message = msg, warn = seized > 0 }
    end)
end

------------------------------------------------------------
-- Supplies
------------------------------------------------------------
DM.write.buySupply = function(ctx, p)
    local def = DM.supplyByItem[p.item]
    if not def or not QBCore.Shared.Items[def.item] then return fail('That supply is not sold.') end
    local qty = posInt(p.qty, def.maxPerBuy)
    if not qty then return fail(('Enter a whole number from 1 to %d.'):format(def.maxPerBuy)) end
    local err = needSpot(ctx, 'buySupplies')
    if err then return fail(err) end
    local k = ctx.org.key

    return DM.withLock(k, function()
        local row = DM.orgRow(k)
        local level = DM.levelInfo(row.xp)
        local unit = math.max(1, math.ceil(def.price * (1 - DM.bonuses(level).discount)))
        local total = unit * qty

        local used = tonumber(MySQL.scalar.await("SELECT COALESCE(SUM(amount), 0) FROM vbrp_drug_log WHERE gang = ? AND action = 'supply_buy' AND item = ? AND created_at >= (NOW() - INTERVAL 1 HOUR)", { k, def.item })) or 0
        if used + qty > def.hourlyCap then
            return fail(('The supplier has only %d more of this for you this hour.'):format(math.max(0, def.hourlyCap - used)))
        end
        if DM.stockGet(k, def.item) + qty > Config.Stock.maxPerItem then
            return fail('Your stock of this item would exceed its limit.')
        end
        if not ctx.Player.Functions.RemoveMoney('cash', total, 'vbrp-drugmenu-supplies') then
            return fail(('You need $%d in cash.'):format(total))
        end
        if not DM.stockAdd(k, def.item, qty) then
            ctx.Player.Functions.AddMoney('cash', total, 'vbrp-drugmenu-supplies-refund')
            return fail('Database error, money refunded.')
        end
        DM.log(k, ctx.cid, 'supply_buy', def.item, qty, total)
        return { ok = true, message = ('Bought %dx %s for $%d.'):format(qty, (DM.itemMeta(def.item)), total) }
    end)
end

------------------------------------------------------------
-- Permissions (boss only)
------------------------------------------------------------
DM.write.savePerm = function(ctx, p)
    if not DM.hasPerm(ctx.org, 'manage_perms') then return fail('Only the boss can change permissions.') end
    if type(p.perm) ~= 'string' or not DM.permDefs[p.perm] then return fail('Unknown permission.') end
    local maxGrade = 0
    local src
    if ctx.org.type == 'gang' then src = QBCore.Shared.Gangs[ctx.org.key] else src = QBCore.Shared.Jobs[(ctx.org.key:gsub('^job:', ''))] end
    if src and src.grades then
        for lvl in pairs(src.grades) do maxGrade = math.max(maxGrade, tonumber(lvl) or 0) end
    end
    local grade = tonumber(p.grade)
    if not grade or grade ~= math.floor(grade) or grade < 0 or grade > maxGrade then return fail('Invalid rank.') end

    return DM.withLock(ctx.org.key, function()
        MySQL.update.await('INSERT INTO vbrp_drug_perms (gang, perm, min_grade) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE min_grade = ?',
            { ctx.org.key, p.perm, grade, grade })
        DM.invalidatePerms(ctx.org.key)
        DM.log(ctx.org.key, ctx.cid, 'perm_change', '', 0, 0, ('%s=%d'):format(p.perm, grade))
        return { ok = true, message = 'Permission updated.' }
    end)
end
