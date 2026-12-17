-- Read-only aggregates for the business console Overview/People/Payroll views.
-- Everything here is a SELECT (parameterised) or reads in-memory config; nothing writes, nothing
-- moves money. Each block is gated by the same HasPermission checks the single-purpose callbacks use,
-- so a block the caller may not see is simply absent from the reply.

local lastCall = {}

local function num(v) return tonumber(v) or 0 end

QBCore.Functions.CreateCallback('qb-management:server:consoleSummary', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player or type(data) ~= 'table' then return cb(nil) end

    -- Cheap flood guard: the NUI refreshes on tab switches, never more than once a second.
    local now = GetGameTimer()
    if lastCall[source] and now - lastCall[source] < 800 then return cb(nil) end
    lastCall[source] = now

    local orgType, orgName = data.orgType, data.orgName
    local grade, isBoss = GetPlayerOrgContext(Player, orgType, orgName)
    if not grade then return cb(nil) end

    local function can(p) return HasPermission(orgType, orgName, grade, isBoss, p) end
    local isShared = orgType == 'shared'
    local canReports = can('view_reports')
    -- `today` is the database's own calendar date, so the chart's day axis lines up with the grouped
    -- `day` strings below regardless of the player's or the host's timezone.
    local out = {
        serverTime = os.time() * 1000,
        today = MySQL.scalar.await("SELECT DATE_FORMAT(CURDATE(), '%Y-%m-%d')"),
        config = {},
    }

    -- Static config the UI needs (no secrets).
    out.config = {
        overtimeThresholdHours = Config.TimeClock.overtimeThresholdHours,
        autoClockOutHours = Config.TimeClock.autoClockOutHours,
        timeclockEnabled = Config.TimeClock.enabled,
        ledgers = Config.Ledgers,
        permissions = Config.Permissions,
        achievements = Config.Achievements,
        defaultLowStock = Config.Inventory.defaultLowStockThreshold,
        applicationsEnabled = Config.Applications.enabled,
        defaultPay = Config.Payroll.defaultHourlyPay,
        defaultDueDays = Config.Invoices.defaultDueDays,
        discordEnabled = Config.Discord.enabled,
    }

    if canReports then
        out.ledgers = {}
        for _, ledgerName in ipairs(Config.Ledgers) do
            out.ledgers[ledgerName] = GetLedgerBalance(orgType, orgName, ledgerName)
        end

        -- Daily totals for the last 30 days, split by transaction type and ledger. Amounts are signed
        -- exactly as stored (credits positive, debits negative); the UI decides how to present them.
        out.flows = MySQL.query.await(
            "SELECT DATE_FORMAT(date, '%Y-%m-%d') AS day, type, ledger_name, SUM(amount) AS total, COUNT(*) AS n FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND date >= DATE_SUB(CURDATE(), INTERVAL 59 DAY) GROUP BY DATE_FORMAT(date, '%Y-%m-%d'), type, ledger_name ORDER BY day ASC",
            { orgType, orgName }) or {}
    end

    if not isShared and canReports then
        out.people = {}
        out.people.hours = MySQL.query.await(
            "SELECT citizenid, COALESCE(SUM(seconds_worked), 0) AS total, " ..
            "COALESCE(SUM(CASE WHEN clock_in >= DATE_SUB(NOW(), INTERVAL 7 DAY) THEN seconds_worked ELSE 0 END), 0) AS week, " ..
            "COALESCE(SUM(CASE WHEN clock_in >= DATE_SUB(NOW(), INTERVAL 14 DAY) AND clock_in < DATE_SUB(NOW(), INTERVAL 7 DAY) THEN seconds_worked ELSE 0 END), 0) AS prev_week, " ..
            "COALESCE(SUM(CASE WHEN DATE(clock_in) = CURDATE() THEN seconds_worked ELSE 0 END), 0) AS today " ..
            "FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? GROUP BY citizenid",
            { orgType, orgName }) or {}
        out.people.onClock = MySQL.query.await(
            'SELECT citizenid, UNIX_TIMESTAMP(clock_in) * 1000 AS in_ms FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND clock_out IS NULL',
            { orgType, orgName }) or {}
    end

    if not isShared and (canReports or can('edit_employees')) then
        out.performance = {}
        out.performance.scores = MySQL.query.await(
            'SELECT citizenid, AVG((attendance + professionalism + activity + teamwork) / 4.0) AS score, COUNT(*) AS reviews FROM mgmt_reviews WHERE org_type = ? AND org_name = ? GROUP BY citizenid',
            { orgType, orgName }) or {}
        out.performance.warnings = MySQL.query.await(
            'SELECT citizenid, COUNT(*) AS n FROM mgmt_warnings WHERE org_type = ? AND org_name = ? GROUP BY citizenid',
            { orgType, orgName }) or {}
        out.performance.achievements = MySQL.query.await(
            'SELECT citizenid, COUNT(*) AS n FROM mgmt_achievements WHERE org_type = ? AND org_name = ? GROUP BY citizenid',
            { orgType, orgName }) or {}
    end

    if can('invoices') then
        out.invoiceStats = MySQL.query.await(
            'SELECT status, COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total FROM mgmt_invoices WHERE org_type = ? AND org_name = ? GROUP BY status',
            { orgType, orgName }) or {}
    end

    if not isShared and can('applications') then
        out.applicationStats = MySQL.query.await(
            'SELECT status, COUNT(*) AS n FROM mgmt_applications WHERE org_type = ? AND org_name = ? GROUP BY status',
            { orgType, orgName }) or {}
    end

    if not isShared then
        out.shiftsNext7 = num(MySQL.scalar.await(
            'SELECT COUNT(*) FROM mgmt_shifts WHERE org_type = ? AND org_name = ? AND starts_at >= NOW() AND starts_at < DATE_ADD(NOW(), INTERVAL 7 DAY)',
            { orgType, orgName }))
        if can('scheduling') then
            out.pendingLeave = num(MySQL.scalar.await(
                "SELECT COUNT(*) FROM mgmt_leave_requests WHERE org_type = ? AND org_name = ? AND status = 'pending'",
                { orgType, orgName }))
        end
        if can('inventory') then
            out.pendingPurchases = num(MySQL.scalar.await(
                "SELECT COUNT(*) FROM mgmt_purchase_orders WHERE org_type = ? AND org_name = ? AND status = 'pending'",
                { orgType, orgName }))
        end
    end

    if not isShared and (can('payroll') or canReports) then
        -- Payroll runs have no batch id; rows written by one run land within a second or two of each
        -- other, so a run is approximated as "same runner, same minute".
        out.payrollRuns = MySQL.query.await(
            'SELECT FLOOR(UNIX_TIMESTAMP(date) / 60) * 60000 AS run_ms, run_by, COUNT(*) AS employees, COALESCE(SUM(total), 0) AS total, COALESCE(SUM(hours), 0) AS hours, COALESCE(SUM(bonus), 0) AS bonus, COALESCE(SUM(overtime), 0) AS overtime FROM mgmt_payroll_log WHERE org_type = ? AND org_name = ? GROUP BY run_by, FLOOR(UNIX_TIMESTAMP(date) / 60) ORDER BY run_ms DESC LIMIT 12',
            { orgType, orgName }) or {}

        local sharedTable = orgType == 'job' and QBCore.Shared.Jobs[orgName] or (QBCore.Shared.Gangs and QBCore.Shared.Gangs[orgName])
        local grades = sharedTable and sharedTable.grades
        local payTable = {}
        if grades then
            for gradeLevel, gradeData in pairs(grades) do
                local level = tonumber(gradeLevel)
                local rank = GetRank(orgType, orgName, level)
                payTable[#payTable + 1] = {
                    grade = level,
                    name = gradeData.name,
                    isboss = gradeData.isboss or false,
                    hourlyPay = num(rank.hourly_pay),
                    bonusPercent = num(rank.bonus_percent),
                    overtimePercent = num(rank.overtime_percent),
                    holidayPercent = num(rank.holiday_pay_percent),
                }
            end
            table.sort(payTable, function(a, b) return a.grade < b.grade end)
        end
        out.payTable = payTable
    end

    -- Names for citizen ids that appear in this organisation's own records (invoice recipients,
    -- ledger actors, scheduled staff, applicants, announcement authors). Never an arbitrary lookup.
    if can('invoices') or canReports or can('scheduling') or can('applications') or can('announcements') then
        -- players.citizenid is utf8mb4_general_ci while the mgmt_* tables are utf8mb4_unicode_ci, and MariaDB refuses to
        -- compare the two without an explicit collation. A failure here must not take the whole summary down.
        local okRows, rows = pcall(MySQL.query.await,
            "SELECT citizenid, JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')) AS fn, JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname')) AS ln FROM players WHERE citizenid COLLATE utf8mb4_unicode_ci IN (" ..
            "SELECT citizenid FROM mgmt_invoices WHERE org_type = ? AND org_name = ? " ..
            "UNION SELECT citizenid FROM mgmt_transactions WHERE org_type = ? AND org_name = ? AND citizenid IS NOT NULL " ..
            "UNION SELECT citizenid FROM mgmt_shifts WHERE org_type = ? AND org_name = ? " ..
            "UNION SELECT citizenid FROM mgmt_applications WHERE org_type = ? AND org_name = ? " ..
            "UNION SELECT author FROM mgmt_announcements WHERE org_type = ? AND org_name = ?) LIMIT 500",
            { orgType, orgName, orgType, orgName, orgType, orgName, orgType, orgName, orgType, orgName })
        if not okRows or type(rows) ~= 'table' then
            print(('^1[qb-management] could not load names for the console summary: %s^0'):format(tostring(rows)))
            rows = {}
        end
        local names = {}
        for _, r in ipairs(rows) do
            names[r.citizenid] = ((r.fn or '') .. ' ' .. (r.ln or '')):gsub('^%s+', ''):gsub('%s+$', '')
        end
        out.names = names
    end

    cb(out)
end)

AddEventHandler('playerDropped', function()
    lastCall[source] = nil
end)
