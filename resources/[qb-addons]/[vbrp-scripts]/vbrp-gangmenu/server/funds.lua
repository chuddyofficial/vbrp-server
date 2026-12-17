-- Gang funds. The money itself lives in the qb-management gang ledger (mgmt_ledgers / mgmt_transactions, org type 'gang').
-- This file adds the rules around it: caps, per-rank and daily withdrawal limits, cooldown, atomic limit reservation.
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

local lastTx = {}  -- [citizenid] = os.time() of the last accepted money transaction

local function bankReady()
    return GetResourceState('qb-management') == 'started'
end

local function ledgerBalance(gang)
    if not bankReady() then return nil end
    local ok, bal = pcall(function() return exports['qb-management']:GetLedgerBalance('gang', gang, Config.Funds.ledger) end)
    if ok then return tonumber(bal) or 0 end
    return nil
end

local function accountAllowed(account)
    if type(account) ~= 'string' then return false end
    for _, a in ipairs(Config.Funds.accounts) do
        if a == account then return true end
    end
    return false
end

--- Citizen id -> display name for a set of ids, without joining across table collations
function VG.NameMap(cids)
    local map, unique, list = {}, {}, {}
    for _, cid in ipairs(cids) do
        if type(cid) == 'string' and not unique[cid] then
            unique[cid] = true
            list[#list + 1] = cid
        end
    end
    if #list == 0 then return map end
    local marks = {}
    for i = 1, #list do marks[i] = '?' end
    local rows = MySQL.query.await('SELECT citizenid, charinfo FROM players WHERE citizenid IN (' .. table.concat(marks, ',') .. ')', list) or {}
    for _, row in ipairs(rows) do
        local ok, ci = pcall(json.decode, row.charinfo or '{}')
        map[row.citizenid] = ok and type(ci) == 'table' and ci.firstname and (ci.firstname .. ' ' .. (ci.lastname or '')) or row.citizenid
    end
    return map
end

local function withdrawnToday(gang, cid)
    local mine = MySQL.scalar.await(
        "SELECT COALESCE(SUM(amount), 0) FROM vbrp_gang_fund_tx WHERE gang = ? AND citizenid = ? AND type = 'withdraw' AND status <> 'failed' AND created_at >= (NOW() - INTERVAL 1 DAY)",
        { gang, cid }) or 0
    local gangTotal = MySQL.scalar.await(
        "SELECT COALESCE(SUM(amount), 0) FROM vbrp_gang_fund_tx WHERE gang = ? AND type = 'withdraw' AND status <> 'failed' AND created_at >= (NOW() - INTERVAL 1 DAY)",
        { gang }) or 0
    return tonumber(mine) or 0, tonumber(gangTotal) or 0
end

function VG.FundsSummary(ctx)
    local canSee = Config.Funds.balanceVisibleToAll or ctx.perms.deposit or ctx.perms.manage_funds or ctx.perms.view_logs
    local mine, gangTotal = withdrawnToday(ctx.gang, ctx.cid)
    local limit = ctx.rank.withdrawLimit
    return {
        balance = canSee and ledgerBalance(ctx.gang) or nil,
        bankOnline = bankReady(),
        canDeposit = ctx.perms.deposit == true,
        canWithdraw = ctx.perms.manage_funds == true and limit > 0,
        minAmount = Config.Funds.minAmount, maxDeposit = Config.Funds.maxDeposit, maxWithdraw = Config.Funds.maxWithdraw,
        rankLimit = limit, usedToday = mine,
        remainingToday = math.max(0, limit - mine),
        gangLimit = Config.Funds.gangDailyLimit or 0, gangUsedToday = gangTotal,
        accounts = Config.Funds.accounts,
        cooldown = Config.Funds.cooldownSeconds,
    }
end

VG.Register('funds.get', {}, function(ctx)
    local result = VG.FundsSummary(ctx)
    local money = ctx.Player.PlayerData.money or {}
    result.wallet = { cash = tonumber(money.cash) or 0, bank = tonumber(money.bank) or 0 }

    result.history = {}
    if (ctx.perms.view_logs or ctx.perms.manage_funds) and bankReady() then
        local rows = MySQL.query.await(
            "SELECT type, amount, reason, citizenid, receipt_id, UNIX_TIMESTAMP(`date`) * 1000 AS t FROM mgmt_transactions WHERE org_type = 'gang' AND org_name = ? AND ledger_name = ? ORDER BY `date` DESC, id DESC LIMIT ?",
            { ctx.gang, Config.Funds.ledger, Config.Funds.historyLimit }) or {}
        local cids = {}
        for _, r in ipairs(rows) do cids[#cids + 1] = r.citizenid end
        local names = VG.NameMap(cids)
        for _, r in ipairs(rows) do
            result.history[#result.history + 1] = {
                type = r.type, amount = tonumber(r.amount) or 0, reason = r.reason, receipt = r.receipt_id,
                who = r.citizenid and (names[r.citizenid] or r.citizenid) or 'System', t = tonumber(r.t),
            }
        end
    end
    return VG.Ok(result)
end)

local function cooldownLeft(cid)
    local left = (lastTx[cid] or 0) + (Config.Funds.cooldownSeconds or 0) - os.time()
    return left > 0 and left or 0
end

VG.Register('funds.deposit', { mutating = true }, function(ctx, data)
    if not ctx.perms.deposit then return VG.Fail('no_permission') end
    if not bankReady() then return VG.Fail('bank_unavailable') end
    local amount = VG.ToInt(type(data) == 'table' and data.amount)
    local account = type(data) == 'table' and data.account
    if not amount or amount < Config.Funds.minAmount then return VG.Fail('invalid_amount') end
    if amount > Config.Funds.maxDeposit then return VG.Fail('over_deposit_cap', { max = Config.Funds.maxDeposit }) end
    if not accountAllowed(account) then return VG.Fail('invalid_account') end
    if cooldownLeft(ctx.cid) > 0 then return VG.Fail('cooldown', { seconds = cooldownLeft(ctx.cid) }) end

    return VG.Lock('funds:' .. ctx.gang, function()
        -- re-read after the lock: the player's money may have changed while this request waited
        local P = QBCore.Functions.GetPlayer(ctx.src)
        if not P then return VG.Fail('no_player') end
        local g = P.PlayerData.gang
        if not g or g.name ~= ctx.gang then return VG.Fail('no_gang') end
        local have = tonumber(P.PlayerData.money[account]) or 0
        if have < amount then return VG.Fail('insufficient_money') end
        if cooldownLeft(ctx.cid) > 0 then return VG.Fail('cooldown', { seconds = cooldownLeft(ctx.cid) }) end

        if not P.Functions.RemoveMoney(account, amount, 'gang-deposit-' .. ctx.gang) then return VG.Fail('insufficient_money') end

        local called, ok, receipt = pcall(function()
            return exports['qb-management']:ApplyLedgerTransaction('gang', ctx.gang, Config.Funds.ledger, amount, 'deposit', ('Deposit by %s'):format(ctx.name):sub(1, 150), ctx.cid)
        end)
        if not called or not ok then
            P.Functions.AddMoney(account, amount, 'gang-deposit-refund-' .. ctx.gang)
            return VG.Fail('failed')
        end

        lastTx[ctx.cid] = os.time()
        MySQL.insert.await("INSERT INTO vbrp_gang_fund_tx (gang, citizenid, type, amount, account, status, receipt) VALUES (?, ?, 'deposit', ?, ?, 'done', ?)",
            { ctx.gang, ctx.cid, amount, account, receipt })
        VG.Log(ctx.gang, ctx.cid, 'fund_deposit', { amount = amount, account = account, receipt = receipt })
        return VG.Ok({ balance = ledgerBalance(ctx.gang), receipt = receipt })
    end)
end)

local RESERVE_SQL = [[
INSERT INTO vbrp_gang_fund_tx (gang, citizenid, type, amount, account, status)
SELECT ?, ?, 'withdraw', ?, ?, 'pending' FROM DUAL
WHERE (SELECT COALESCE(SUM(amount), 0) FROM vbrp_gang_fund_tx WHERE gang = ? AND citizenid = ? AND type = 'withdraw' AND status <> 'failed' AND created_at >= (NOW() - INTERVAL 1 DAY)) + ? <= ?
AND (? = 0 OR (SELECT COALESCE(SUM(amount), 0) FROM vbrp_gang_fund_tx WHERE gang = ? AND type = 'withdraw' AND status <> 'failed' AND created_at >= (NOW() - INTERVAL 1 DAY)) + ? <= ?)
]]

VG.Register('funds.withdraw', { mutating = true }, function(ctx, data)
    if not ctx.perms.manage_funds then return VG.Fail('no_permission') end
    if not bankReady() then return VG.Fail('bank_unavailable') end
    local amount = VG.ToInt(type(data) == 'table' and data.amount)
    local account = type(data) == 'table' and data.account
    if not amount or amount < Config.Funds.minAmount then return VG.Fail('invalid_amount') end
    if amount > Config.Funds.maxWithdraw then return VG.Fail('over_withdraw_cap', { max = Config.Funds.maxWithdraw }) end
    if not accountAllowed(account) then return VG.Fail('invalid_account') end
    local limit = ctx.rank.withdrawLimit
    if limit <= 0 then return VG.Fail('no_withdraw_allowance') end
    if cooldownLeft(ctx.cid) > 0 then return VG.Fail('cooldown', { seconds = cooldownLeft(ctx.cid) }) end

    return VG.Lock('funds:' .. ctx.gang, function()
        local P = QBCore.Functions.GetPlayer(ctx.src)
        if not P then return VG.Fail('no_player') end
        local g = P.PlayerData.gang
        if not g or g.name ~= ctx.gang or tonumber(g.grade and g.grade.level) ~= ctx.level then return VG.Fail('no_gang') end
        if cooldownLeft(ctx.cid) > 0 then return VG.Fail('cooldown', { seconds = cooldownLeft(ctx.cid) }) end

        local gangLimit = Config.Funds.gangDailyLimit or 0
        -- reserve the amount against the daily limits inside one statement: no other request can slip between check and write
        local id = MySQL.insert.await(RESERVE_SQL, {
            ctx.gang, ctx.cid, amount, account,
            ctx.gang, ctx.cid, amount, limit,
            gangLimit, ctx.gang, amount, gangLimit,
        })
        if not id or id == 0 then
            local mine, total = withdrawnToday(ctx.gang, ctx.cid)
            if mine + amount > limit then
                return VG.Fail('over_rank_limit', { remaining = math.max(0, limit - mine) })
            end
            return VG.Fail('over_gang_limit', { remaining = math.max(0, gangLimit - total) })
        end

        local called, result = pcall(function()
            local ok, receipt = exports['qb-management']:ApplyLedgerTransaction('gang', ctx.gang, Config.Funds.ledger, -amount, 'withdraw', ('Withdrawal by %s'):format(ctx.name):sub(1, 150), ctx.cid)
            if not ok then
                MySQL.update.await("UPDATE vbrp_gang_fund_tx SET status = 'failed' WHERE id = ?", { id })
                return VG.Fail('insufficient_funds')
            end

            if not P.Functions.AddMoney(account, amount, 'gang-withdraw-' .. ctx.gang) then
                exports['qb-management']:ApplyLedgerTransaction('gang', ctx.gang, Config.Funds.ledger, amount, 'refund', 'Withdrawal reversed', ctx.cid)
                MySQL.update.await("UPDATE vbrp_gang_fund_tx SET status = 'failed' WHERE id = ?", { id })
                return VG.Fail('failed')
            end

            MySQL.update.await("UPDATE vbrp_gang_fund_tx SET status = 'done', receipt = ? WHERE id = ?", { receipt, id })
            lastTx[ctx.cid] = os.time()
            VG.Log(ctx.gang, ctx.cid, 'fund_withdraw', { amount = amount, account = account, receipt = receipt })
            return VG.Ok({ balance = ledgerBalance(ctx.gang), receipt = receipt })
        end)
        if not called then
            -- the reservation stays 'pending' and keeps counting against the limits; an admin can inspect it
            print(('^1[vbrp-gangmenu] withdrawal %s left pending after an error: %s^0'):format(tostring(id), tostring(result)))
            return VG.Fail('failed')
        end
        return result
    end)
end)

AddEventHandler('playerDropped', function()
    -- cooldowns are keyed by citizenid and expire on their own
end)
