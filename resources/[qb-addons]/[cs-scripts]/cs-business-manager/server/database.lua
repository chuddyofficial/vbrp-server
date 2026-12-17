-- ═══════════════════════════════════════════
--  DATABASE LAYER (oxmysql)
-- ═══════════════════════════════════════════
-- All queries are no-ops (falling back to in-memory state managed by the
-- calling module) when Config.UseDatabase is false.

DB = {}

function DB.GetBalance(businessId)
    if not Config.UseDatabase then return nil end
    local row = MySQL.single.await('SELECT balance FROM business_accounts WHERE business_id = ?', { businessId })
    if not row then
        MySQL.insert.await('INSERT INTO business_accounts (business_id, balance) VALUES (?, ?)', { businessId, 0 })
        return 0
    end
    return row.balance
end

function DB.SetBalance(businessId, amount)
    if not Config.UseDatabase then return end
    MySQL.query.await('INSERT INTO business_accounts (business_id, balance) VALUES (?, ?) ON DUPLICATE KEY UPDATE balance = ?', { businessId, amount, amount })
end

function DB.LogTransaction(businessId, identifier, txType, amount, reason)
    if not Config.UseDatabase then return end
    MySQL.insert('INSERT INTO business_transactions (business_id, identifier, type, amount, reason) VALUES (?, ?, ?, ?, ?)', {
        businessId, identifier, txType, amount, reason,
    })
end

function DB.GetEmployees(businessId)
    if not Config.UseDatabase then return {} end
    return MySQL.query.await('SELECT * FROM business_employees WHERE business_id = ? ORDER BY grade DESC', { businessId }) or {}
end

function DB.GetEmployee(businessId, identifier)
    if not Config.UseDatabase then return nil end
    return MySQL.single.await('SELECT * FROM business_employees WHERE business_id = ? AND identifier = ?', { businessId, identifier })
end

function DB.HireEmployee(businessId, identifier, name, grade)
    if not Config.UseDatabase then return end
    MySQL.insert.await('INSERT INTO business_employees (business_id, identifier, name, grade) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE grade = ?', {
        businessId, identifier, name, grade, grade,
    })
end

function DB.FireEmployee(businessId, identifier)
    if not Config.UseDatabase then return end
    MySQL.query.await('DELETE FROM business_employees WHERE business_id = ? AND identifier = ?', { businessId, identifier })
end

function DB.SetEmployeeGrade(businessId, identifier, grade)
    if not Config.UseDatabase then return end
    MySQL.query.await('UPDATE business_employees SET grade = ? WHERE business_id = ? AND identifier = ?', { grade, businessId, identifier })
end

function DB.ClockIn(businessId, identifier)
    if not Config.UseDatabase then return nil end
    return MySQL.insert.await('INSERT INTO business_timeclock (business_id, identifier, clock_in) VALUES (?, ?, NOW())', { businessId, identifier })
end

function DB.ClockOut(businessId, identifier, entryId)
    if not Config.UseDatabase then return end
    MySQL.query.await('UPDATE business_timeclock SET clock_out = NOW() WHERE id = ?', { entryId })
end
