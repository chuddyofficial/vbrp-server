-- Beach Coins. ALWAYS atomic in SQL; nothing about coins is cached in memory.
E = E or {}

local function ensureWalletRow(cid)
    MySQL.update.await('INSERT IGNORE INTO vbrp_wallet (citizenid) VALUES (?)', { cid })
end

local function readCoins(cid)
    return tonumber(MySQL.scalar.await('SELECT coins FROM vbrp_wallet WHERE citizenid = ?', { cid })) or 0
end

function E.GetCoins(src)
    if not E.waitReady() then return 0 end
    local cid = E.resolve(src)
    if not cid then return 0 end
    return readCoins(cid)
end

function E.GetWallet(src)
    if not E.waitReady() then return nil end
    local cid = E.resolve(src)
    if not cid then return nil end
    local row = MySQL.single.await('SELECT coins, lifetime_earned, lifetime_spent FROM vbrp_wallet WHERE citizenid = ?', { cid })
    row = row or { coins = 0, lifetime_earned = 0, lifetime_spent = 0 }
    return { coins = tonumber(row.coins) or 0, lifetimeEarned = tonumber(row.lifetime_earned) or 0, lifetimeSpent = tonumber(row.lifetime_spent) or 0 }
end

local function validAmount(src, amount, what)
    if not E.isInt(amount) or amount <= 0 or amount > Config.MaxCoinsPerCall then
        E.Flag(src, 'coins_' .. what .. '_invalid_amount', tostring(amount), 2)
        return false
    end
    return true
end

local function logChange(cid, num, kind, amount, balance, reason, actor)
    if Config.LogCoins then
        local isAdd = kind == 'add'
        E.Log('economy', isAdd and 'Coins added' or 'Coins removed', {
            { name = 'Citizen', value = cid, inline = true },
            { name = 'Player', value = num and E.nameOf(num) or '(offline)', inline = true },
            { name = isAdd and 'Added' or 'Removed', value = ('%s BC'):format(E.fmtNum(amount)), inline = true },
            { name = 'Balance', value = ('%s BC'):format(E.fmtNum(balance)), inline = true },
            { name = 'Actor', value = E.actorString(actor) or 'system', inline = true },
            { name = 'Reason', value = E.cleanStr(reason, 255) or '-', inline = false },
        }, isAdd and 3066993 or 15158332)
    end
    if actor ~= nil then
        E.Audit(actor, 'coins.' .. kind, cid, { amount = amount, balance = balance, reason = reason }, 1)
    end
end

-- AddCoins(src, amount, reason, actor) -> ok, newBalance
function E.AddCoins(src, amount, reason, actor)
    if not validAmount(src, amount, 'add') then return false, 0, 'invalid_amount' end
    if not E.waitReady() then return false, 0, 'db_not_ready' end
    local cid, num = E.resolve(src)
    if not cid then return false, 0, 'no_player' end
    reason = E.cleanStr(reason or 'unspecified', 255)

    local balance = E.withLock('coins:' .. cid, function()
        MySQL.update.await(
            'INSERT INTO vbrp_wallet (citizenid, coins, lifetime_earned) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE coins = coins + VALUES(coins), lifetime_earned = lifetime_earned + VALUES(lifetime_earned)',
            { cid, amount, amount })
        local bal = readCoins(cid)
        E.WriteTransaction(cid, 'add', amount, bal, reason, actor)
        return bal
    end)

    logChange(cid, num, 'add', amount, balance, reason, actor)
    if Config.ToastCoins then
        E.toast(num, 'reward', ('+%s Beach Coins'):format(E.fmtNum(amount)), reason, 5000)
    end
    return true, balance
end

-- RemoveCoins(src, amount, reason, actor) -> ok, newBalance (on failure: false, currentBalance, reason)
function E.RemoveCoins(src, amount, reason, actor)
    if not validAmount(src, amount, 'remove') then return false, 0, 'invalid_amount' end
    if not E.waitReady() then return false, 0, 'db_not_ready' end
    local cid, num = E.resolve(src)
    if not cid then return false, 0, 'no_player' end
    reason = E.cleanStr(reason or 'unspecified', 255)

    local ok, balance = E.withLock('coins:' .. cid, function()
        ensureWalletRow(cid)
        local affected = MySQL.update.await(
            'UPDATE vbrp_wallet SET coins = coins - ?, lifetime_spent = lifetime_spent + ? WHERE citizenid = ? AND coins >= ?',
            { amount, amount, cid, amount })
        local bal = readCoins(cid)
        if not affected or affected < 1 then return false, bal end
        E.WriteTransaction(cid, 'remove', -amount, bal, reason, actor)
        return true, bal
    end)

    if not ok then return false, balance, 'insufficient_funds' end
    logChange(cid, num, 'remove', amount, balance, reason, actor)
    return true, balance
end

-- GetTransactions({ citizenid?, kind?, limit? (<=200), offset? }) -> rows (newest first)
function E.GetTransactions(filter)
    if not E.waitReady() then return {} end
    filter = type(filter) == 'table' and filter or {}
    local where, params = {}, {}
    if filter.citizenid ~= nil then
        local cid = E.resolve(filter.citizenid)
        if not cid then return {} end
        where[#where + 1] = 'citizenid = ?'
        params[#params + 1] = cid
    end
    if type(filter.kind) == 'string' then
        where[#where + 1] = 'kind = ?'
        params[#params + 1] = filter.kind
    end
    local limit = math.max(1, math.min(200, math.floor(tonumber(filter.limit) or 50)))
    local offset = math.max(0, math.floor(tonumber(filter.offset) or 0))
    params[#params + 1] = limit
    params[#params + 1] = offset
    local sql = 'SELECT id, citizenid, kind, amount, balance_after, reason, actor, UNIX_TIMESTAMP(created_at) AS created_ts FROM vbrp_transactions' ..
        (#where > 0 and (' WHERE ' .. table.concat(where, ' AND ')) or '') .. ' ORDER BY id DESC LIMIT ? OFFSET ?'
    return MySQL.query.await(sql, params) or {}
end

-- GetAudit({ action?, target?, minSeverity?, limit? (<=200), offset? }) -> rows (newest first)
function E.GetAudit(filter)
    if not E.waitReady() then return {} end
    filter = type(filter) == 'table' and filter or {}
    local where, params = {}, {}
    if type(filter.action) == 'string' then where[#where + 1] = 'action LIKE ?'; params[#params + 1] = filter.action .. '%' end
    if type(filter.target) == 'string' then where[#where + 1] = 'target = ?'; params[#params + 1] = filter.target end
    if tonumber(filter.minSeverity) then where[#where + 1] = 'severity >= ?'; params[#params + 1] = math.floor(tonumber(filter.minSeverity)) end
    local limit = math.max(1, math.min(200, math.floor(tonumber(filter.limit) or 50)))
    local offset = math.max(0, math.floor(tonumber(filter.offset) or 0))
    params[#params + 1] = limit
    params[#params + 1] = offset
    local sql = 'SELECT id, UNIX_TIMESTAMP(created_at) AS created_ts, actor, action, target, detail, severity FROM vbrp_audit' ..
        (#where > 0 and (' WHERE ' .. table.concat(where, ' AND ')) or '') .. ' ORDER BY id DESC LIMIT ? OFFSET ?'
    return MySQL.query.await(sql, params) or {}
end
