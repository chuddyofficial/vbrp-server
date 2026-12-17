-- Per-org async mutex, same pattern as qb-banking: every ledger mutation reads-then-writes across
-- MySQL .await yield points, so concurrent managers touching the same ledger need serialization
-- to avoid a double-spend race.
local ledgerLocks = {}

local function withLedgerLock(orgType, orgName, ledgerName, fn)
    local key = orgType .. ':' .. orgName .. ':' .. ledgerName
    while ledgerLocks[key] do
        local p = promise.new()
        ledgerLocks[key][#ledgerLocks[key] + 1] = p
        Citizen.Await(p)
    end
    ledgerLocks[key] = {}

    local ok, result = pcall(fn)

    local waiters = ledgerLocks[key]
    ledgerLocks[key] = nil
    for _, p in ipairs(waiters) do p:resolve(true) end

    if not ok then error(result, 0) end
    return result
end

local function ensureLedger(orgType, orgName, ledgerName)
    MySQL.insert('INSERT INTO mgmt_ledgers (org_type, org_name, ledger_name, balance) VALUES (?, ?, ?, 0) ON DUPLICATE KEY UPDATE ledger_name = ledger_name',
        { orgType, orgName, ledgerName })
end

local validLedgerNames = {}
for _, name in ipairs(Config.Ledgers) do validLedgerNames[name] = true end

function IsValidLedgerName(ledgerName)
    return validLedgerNames[ledgerName] == true
end

function GetLedgerBalance(orgType, orgName, ledgerName)
    ensureLedger(orgType, orgName, ledgerName)
    return MySQL.scalar.await('SELECT balance FROM mgmt_ledgers WHERE org_type = ? AND org_name = ? AND ledger_name = ?',
        { orgType, orgName, ledgerName }) or 0
end
exports('GetLedgerBalance', GetLedgerBalance)

local function generateReceiptId()
    return 'RCP-' .. os.time() .. '-' .. math.random(1000, 9999)
end

-- Records a transaction and adjusts the ledger balance atomically (per-org-ledger locked).
-- delta may be negative. Returns true/false, receiptId.
function ApplyLedgerTransaction(orgType, orgName, ledgerName, delta, txType, reason, citizenid)
    return withLedgerLock(orgType, orgName, ledgerName, function()
        ensureLedger(orgType, orgName, ledgerName)
        local balance = GetLedgerBalance(orgType, orgName, ledgerName)
        if balance + delta < 0 then return false, nil end

        MySQL.update.await('UPDATE mgmt_ledgers SET balance = balance + ? WHERE org_type = ? AND org_name = ? AND ledger_name = ?',
            { delta, orgType, orgName, ledgerName })

        local receiptId = generateReceiptId()
        MySQL.insert.await(
            'INSERT INTO mgmt_transactions (org_type, org_name, ledger_name, type, amount, reason, citizenid, receipt_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            { orgType, orgName, ledgerName, txType, delta, reason, citizenid, receiptId })

        return true, receiptId
    end)
end
exports('ApplyLedgerTransaction', ApplyLedgerTransaction)

QBCore.Functions.CreateCallback('qb-management:server:getFinanceOverview', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb(nil) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'view_reports') then return cb(nil) end

    local ledgers = {}
    for _, ledgerName in ipairs(Config.Ledgers) do
        ledgers[ledgerName] = GetLedgerBalance(data.orgType, data.orgName, ledgerName)
    end

    local todayRevenue = MySQL.scalar.await(
        "SELECT COALESCE(SUM(amount), 0) FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND type IN ('deposit', 'invoice') AND DATE(date) = CURDATE()",
        { data.orgType, data.orgName })
    local todayExpenses = MySQL.scalar.await(
        "SELECT COALESCE(SUM(ABS(amount)), 0) FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND type IN ('withdraw', 'payroll', 'purchase') AND DATE(date) = CURDATE()",
        { data.orgType, data.orgName })

    cb({ ledgers = ledgers, todayRevenue = todayRevenue, todayExpenses = todayExpenses })
end)

QBCore.Functions.CreateCallback('qb-management:server:getTransactions', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'view_reports') then return cb({}) end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(date) * 1000 as date_ms FROM mgmt_transactions WHERE org_type = ? AND org_name = ? ORDER BY date DESC LIMIT 100',
        { data.orgType, data.orgName })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:getAnalytics', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'view_reports') then return cb({}) end

    local days = tonumber(data.days) or 30
    local revenue = MySQL.query.await(
        "SELECT DATE(date) as day, SUM(amount) as total FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND type IN ('deposit', 'invoice') AND date >= DATE_SUB(NOW(), INTERVAL ? DAY) GROUP BY DATE(date) ORDER BY day ASC",
        { data.orgType, data.orgName, days })
    local expenses = MySQL.query.await(
        "SELECT DATE(date) as day, SUM(ABS(amount)) as total FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND type IN ('withdraw', 'payroll', 'purchase') AND date >= DATE_SUB(NOW(), INTERVAL ? DAY) GROUP BY DATE(date) ORDER BY day ASC",
        { data.orgType, data.orgName, days })

    cb({ revenue = revenue, expenses = expenses })
end)

QBCore.Functions.CreateCallback('qb-management:server:depositFunds', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'deposit') then return cb({ success = false, message = Lang:t('error.access') }) end

    local amount = tonumber(data.amount)
    local ledgerName = data.ledgerName or 'checking'
    if not amount or amount <= 0 then return cb({ success = false, message = Lang:t('error.amount') }) end
    if not IsValidLedgerName(ledgerName) then return cb({ success = false, message = Lang:t('error.error') }) end
    if Player.PlayerData.money.cash < amount then return cb({ success = false, message = Lang:t('error.money') }) end

    Player.RemoveMoney('cash', amount, 'Business deposit')
    local ok, receiptId = ApplyLedgerTransaction(data.orgType, data.orgName, ledgerName, amount, 'deposit', data.reason or 'Manual deposit', Player.PlayerData.citizenid)
    if not ok then
        Player.AddMoney('cash', amount, 'Refund: deposit failed')
        return cb({ success = false, message = Lang:t('error.error') })
    end

    LogActivity(data.orgType, data.orgName, string.format('Deposit $%s (%s)', amount, ledgerName))
    SendDiscordLog(data.orgType, data.orgName, 'Deposit', string.format('%s deposited $%s into %s', GetPlayerName(src), amount, ledgerName), 3066993)
    cb({ success = true, message = Lang:t('success.deposit'), receiptId = receiptId })
end)

QBCore.Functions.CreateCallback('qb-management:server:withdrawFunds', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'withdraw') then return cb({ success = false, message = Lang:t('error.access') }) end

    local amount = tonumber(data.amount)
    local ledgerName = data.ledgerName or 'checking'
    if not amount or amount <= 0 then return cb({ success = false, message = Lang:t('error.amount') }) end
    if not IsValidLedgerName(ledgerName) then return cb({ success = false, message = Lang:t('error.error') }) end

    if data.orgType == 'shared' and not CheckAndConsumeSharedSpendingLimit(data.orgName, Player.PlayerData.citizenid, amount) then
        return cb({ success = false, message = Lang:t('error.spendingLimit') })
    end

    local ok, receiptId = ApplyLedgerTransaction(data.orgType, data.orgName, ledgerName, -amount, 'withdraw', data.reason or 'Manual withdrawal', Player.PlayerData.citizenid)
    if not ok then return cb({ success = false, message = Lang:t('error.money') }) end

    Player.AddMoney('cash', amount, 'Business withdrawal')
    LogActivity(data.orgType, data.orgName, string.format('Withdraw $%s (%s)', amount, ledgerName))
    SendDiscordLog(data.orgType, data.orgName, 'Withdrawal', string.format('%s withdrew $%s from %s', GetPlayerName(src), amount, ledgerName), 15158332)
    cb({ success = true, message = Lang:t('success.withdraw'), receiptId = receiptId })
end)

QBCore.Functions.CreateCallback('qb-management:server:transferLedger', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'withdraw') then return cb({ success = false, message = Lang:t('error.access') }) end

    local amount = tonumber(data.amount)
    if not amount or amount <= 0 then return cb({ success = false, message = Lang:t('error.amount') }) end
    if data.fromLedger == data.toLedger then return cb({ success = false, message = Lang:t('error.error') }) end

    if not IsValidLedgerName(data.fromLedger) or not IsValidLedgerName(data.toLedger) then
        return cb({ success = false, message = Lang:t('error.error') })
    end

    if data.orgType == 'shared' and not CheckAndConsumeSharedSpendingLimit(data.orgName, Player.PlayerData.citizenid, amount) then
        return cb({ success = false, message = Lang:t('error.spendingLimit') })
    end

    local ok = ApplyLedgerTransaction(data.orgType, data.orgName, data.fromLedger, -amount, 'transfer', 'Transfer to ' .. data.toLedger, Player.PlayerData.citizenid)
    if not ok then return cb({ success = false, message = Lang:t('error.money') }) end

    local ok2 = ApplyLedgerTransaction(data.orgType, data.orgName, data.toLedger, amount, 'transfer', 'Transfer from ' .. data.fromLedger, Player.PlayerData.citizenid)
    if not ok2 then
        -- Should be unreachable (a credit never fails the balance-floor check), but never leave
        -- money debited from one ledger with nowhere credited if it somehow does.
        ApplyLedgerTransaction(data.orgType, data.orgName, data.fromLedger, amount, 'transfer', 'Refund: transfer failed', Player.PlayerData.citizenid)
        return cb({ success = false, message = Lang:t('error.error') })
    end

    LogActivity(data.orgType, data.orgName, string.format('Transferred $%s: %s -> %s', amount, data.fromLedger, data.toLedger))
    cb({ success = true, message = Lang:t('success.transfer') })
end)

-- Admin/testing utility: credit a business ledger directly with no player money involved, e.g. to
-- seed a fresh business's checking balance so the dashboard/finance tabs aren't stuck at zero.
-- Usage: /mgmtseed <job|gang> <orgName> <amount> [ledgerName]
QBCore.Commands.Add('mgmtseed', 'Seed a business ledger with starting funds (admin only)',
    { { name = 'orgType', help = 'job or gang' }, { name = 'orgName', help = 'e.g. police' }, { name = 'amount', help = 'e.g. 50000' }, { name = 'ledgerName', help = 'optional, default checking' } },
    true, function(source, args)
        local src = source
        local orgType = args[1]
        local orgName = args[2]
        local amount = tonumber(args[3])
        local ledgerName = args[4] or 'checking'

        if orgType ~= 'job' and orgType ~= 'gang' then
            return TriggerClientEvent('QBCore:Notify', src, 'orgType must be "job" or "gang"', 'error')
        end
        if not amount or amount <= 0 then
            return TriggerClientEvent('QBCore:Notify', src, 'Invalid amount', 'error')
        end
        if not IsValidLedgerName(ledgerName) then
            return TriggerClientEvent('QBCore:Notify', src, 'Invalid ledger name', 'error')
        end
        if not GetBusiness(orgType, orgName) then
            return TriggerClientEvent('QBCore:Notify', src, ('No such %s: %s'):format(orgType, orgName), 'error')
        end

        local ok, receiptId = ApplyLedgerTransaction(orgType, orgName, ledgerName, amount, 'deposit', 'Admin seed', nil)
        if not ok then
            return TriggerClientEvent('QBCore:Notify', src, 'Failed to seed ledger', 'error')
        end

        LogActivity(orgType, orgName, string.format('Admin seeded $%s into %s', amount, ledgerName))
        TriggerClientEvent('QBCore:Notify', src, ('Seeded $%s into %s %s (%s) — receipt %s'):format(amount, orgType, orgName, ledgerName, receiptId), 'success')
    end, 'admin')

-- One-time starting balance for the city payroll fund. Guarded by a ledger entry so restarts never add it again.
CreateThread(function()
    local fund = Config.PayrollFund
    if not fund or not fund.Job or (fund.StartingBalance or 0) <= 0 then return end
    Wait(5000) -- let oxmysql connect and the tables exist
    local done = MySQL.scalar.await('SELECT id FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND reason = ? LIMIT 1',
        { 'job', fund.Job, fund.Reason })
    if done then return end
    local ok = ApplyLedgerTransaction('job', fund.Job, 'checking', fund.StartingBalance, 'transfer', fund.Reason, nil)
    print(ok and ('^2[qb-management] City payroll fund created: %s starts with $%d^7'):format(fund.Job, fund.StartingBalance)
              or '^1[qb-management] Could not create the city payroll fund^7')
end)
