E = E or {}
E.ready = false
E.schemaVersion = 0

-- Keep in sync with install.sql and migrations/001_base.sql
local MIGRATIONS = {
    [1] = {
        [[CREATE TABLE IF NOT EXISTS `vbrp_progress` (
          `citizenid` VARCHAR(50) NOT NULL,
          `track` VARCHAR(32) NOT NULL,
          `xp` BIGINT NOT NULL DEFAULT 0,
          `rep` INT NOT NULL DEFAULT 0,
          `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
          PRIMARY KEY (`citizenid`, `track`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_wallet` (
          `citizenid` VARCHAR(50) NOT NULL,
          `coins` BIGINT NOT NULL DEFAULT 0,
          `lifetime_earned` BIGINT NOT NULL DEFAULT 0,
          `lifetime_spent` BIGINT NOT NULL DEFAULT 0,
          PRIMARY KEY (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_transactions` (
          `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          `citizenid` VARCHAR(50) NOT NULL,
          `kind` VARCHAR(24) NOT NULL,
          `amount` BIGINT NOT NULL,
          `balance_after` BIGINT NOT NULL DEFAULT 0,
          `reason` VARCHAR(255) DEFAULT NULL,
          `actor` VARCHAR(80) DEFAULT NULL,
          `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (`id`),
          KEY `idx_tx_citizen` (`citizenid`, `id`),
          KEY `idx_tx_created` (`created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_stats` (
          `citizenid` VARCHAR(50) NOT NULL,
          `stat` VARCHAR(64) NOT NULL,
          `value` BIGINT NOT NULL DEFAULT 0,
          PRIMARY KEY (`citizenid`, `stat`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_achievements` (
          `citizenid` VARCHAR(50) NOT NULL,
          `achievement` VARCHAR(64) NOT NULL,
          `unlocked_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (`citizenid`, `achievement`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_settings` (
          `k` VARCHAR(100) NOT NULL,
          `v` LONGTEXT DEFAULT NULL,
          `updated_by` VARCHAR(80) DEFAULT NULL,
          `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
          PRIMARY KEY (`k`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_boosters` (
          `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
          `citizenid` VARCHAR(50) NOT NULL,
          `kind` VARCHAR(24) NOT NULL,
          `multiplier` DECIMAL(6,2) NOT NULL DEFAULT 1.00,
          `expires_at` BIGINT NOT NULL,
          `source` VARCHAR(80) DEFAULT NULL,
          PRIMARY KEY (`id`),
          KEY `idx_boost_citizen` (`citizenid`),
          KEY `idx_boost_expires` (`expires_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_audit` (
          `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          `actor` VARCHAR(80) DEFAULT NULL,
          `action` VARCHAR(64) NOT NULL,
          `target` VARCHAR(80) DEFAULT NULL,
          `detail` LONGTEXT DEFAULT NULL,
          `severity` TINYINT NOT NULL DEFAULT 0,
          PRIMARY KEY (`id`),
          KEY `idx_audit_created` (`created_at`),
          KEY `idx_audit_action` (`action`),
          KEY `idx_audit_target` (`target`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
        [[CREATE TABLE IF NOT EXISTS `vbrp_payouts` (
          `citizenid` VARCHAR(50) NOT NULL,
          `source` VARCHAR(48) NOT NULL,
          `hour_bucket` BIGINT NOT NULL,
          `amount` BIGINT NOT NULL DEFAULT 0,
          PRIMARY KEY (`citizenid`, `source`, `hour_bucket`),
          KEY `idx_payout_bucket` (`hour_bucket`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    },
    -- Future schema changes: add [2] = { 'ALTER TABLE ...' } here AND a migrations/002_*.sql file.
}
E.TABLES = { 'vbrp_progress', 'vbrp_wallet', 'vbrp_transactions', 'vbrp_stats', 'vbrp_achievements',
             'vbrp_settings', 'vbrp_boosters', 'vbrp_audit', 'vbrp_payouts' }

local pendingAudit = {}
local readyCbs = {}

function E.onReady(fn)
    if E.ready then fn() else readyCbs[#readyCbs + 1] = fn end
end

function E.waitReady()
    local waited = 0
    while not E.ready and waited < 60000 do
        Wait(50)
        waited = waited + 50
    end
    return E.ready
end

local function migrate()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_schema` (
        `version` INT NOT NULL,
        `applied_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`version`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])

    local current = MySQL.scalar.await('SELECT COALESCE(MAX(version), 0) FROM vbrp_schema') or 0
    local target = 0
    for v in pairs(MIGRATIONS) do if v > target then target = v end end

    for v = current + 1, target do
        for _, stmt in ipairs(MIGRATIONS[v] or {}) do
            MySQL.query.await(stmt)
        end
        MySQL.insert.await('INSERT IGNORE INTO vbrp_schema (version) VALUES (?)', { v })
        print(('^2[vbrp-economy] applied schema migration %d^7'):format(v))
    end
    E.schemaVersion = target
end

CreateThread(function()
    while GetResourceState('oxmysql') ~= 'started' do Wait(250) end
    MySQL.ready(function()
        local ok, err = pcall(migrate)
        if not ok then
            print(('^1[vbrp-economy] DATABASE SETUP FAILED: %s^7'):format(tostring(err)))
            return
        end

        -- housekeeping
        MySQL.update('DELETE FROM vbrp_boosters WHERE expires_at <= ?', { os.time() })
        MySQL.update('DELETE FROM vbrp_payouts WHERE hour_bucket < ?', { (os.time() // 3600) - Config.PayoutKeepHours })
        if (Config.TransactionKeepDays or 0) > 0 then
            MySQL.update('DELETE FROM vbrp_transactions WHERE created_at < (NOW() - INTERVAL ? DAY)', { Config.TransactionKeepDays })
        end
        if (Config.AuditKeepDays or 0) > 0 then
            MySQL.update('DELETE FROM vbrp_audit WHERE created_at < (NOW() - INTERVAL ? DAY)', { Config.AuditKeepDays })
        end

        E.ready = true
        for _, row in ipairs(pendingAudit) do
            MySQL.insert('INSERT INTO vbrp_audit (actor, action, target, detail, severity) VALUES (?, ?, ?, ?, ?)', row)
        end
        pendingAudit = {}
        for _, cb in ipairs(readyCbs) do
            local okc, e2 = pcall(cb)
            if not okc then print(('^1[vbrp-economy] ready callback error: %s^7'):format(tostring(e2))) end
        end
        readyCbs = {}
        print(('^2[vbrp-economy] ready (schema v%d)^7'):format(E.schemaVersion))
    end)
end)

-- ---------------------------------------------------------------------------------------------
-- audit + transactions writers
-- ---------------------------------------------------------------------------------------------

-- Audit(actor, action, target, detail, severity): non-blocking.
function E.Audit(actor, action, target, detail, severity)
    if type(detail) == 'table' then detail = E.encode(detail) end
    local row = {
        E.cleanStr(E.actorString(actor), 80),
        E.cleanStr(action or 'unknown', 64),
        E.cleanStr(target, 80),
        detail ~= nil and E.cleanStr(detail, 60000) or nil,
        math.max(0, math.min(3, math.floor(tonumber(severity) or 0))),
    }
    if not E.ready then
        if #pendingAudit < 500 then pendingAudit[#pendingAudit + 1] = row end
        return
    end
    MySQL.insert('INSERT INTO vbrp_audit (actor, action, target, detail, severity) VALUES (?, ?, ?, ?, ?)', row)
end

-- Ledger row (awaits; called inside the wallet lock).
function E.WriteTransaction(citizenid, kind, amount, balanceAfter, reason, actor)
    return MySQL.insert.await(
        'INSERT INTO vbrp_transactions (citizenid, kind, amount, balance_after, reason, actor) VALUES (?, ?, ?, ?, ?, ?)',
        { citizenid, E.cleanStr(kind, 24), amount, balanceAfter or 0, E.cleanStr(reason, 255), E.actorString(actor) })
end
