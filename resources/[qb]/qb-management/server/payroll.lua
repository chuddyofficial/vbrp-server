local function getUnpaidHoursForCitizen(orgType, orgName, citizenid)
    local seconds = MySQL.scalar.await(
        'SELECT COALESCE(SUM(seconds_worked), 0) FROM mgmt_timeclock WHERE org_type = ? AND org_name = ? AND citizenid = ? AND clock_out IS NOT NULL AND paid = 0',
        { orgType, orgName, citizenid })
    return (seconds or 0) / 3600
end

local function calculatePay(hours, rank)
    local overtimeThreshold = Config.TimeClock.overtimeThresholdHours
    local regularHours = math.min(hours, overtimeThreshold)
    local overtimeHours = math.max(hours - overtimeThreshold, 0)

    local base = regularHours * rank.hourly_pay
    local overtime = overtimeHours * rank.hourly_pay * (1 + (rank.overtime_percent / 100))
    local bonus = (base + overtime) * (rank.bonus_percent / 100)

    return {
        base = math.floor(base),
        overtime = math.floor(overtime),
        bonus = math.floor(bonus),
        total = math.floor(base + overtime + bonus),
    }
end

QBCore.Functions.CreateCallback('qb-management:server:getPayrollPreview', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'payroll') then return cb({}) end

    local employees = GetEmployees(data.orgType, data.orgName)
    local preview = {}

    for _, employee in ipairs(employees) do
        local hours = getUnpaidHoursForCitizen(data.orgType, data.orgName, employee.citizenid)
        if hours > 0 then
            local rank = GetRank(data.orgType, data.orgName, employee.grade)
            local pay = calculatePay(hours, rank)
            preview[#preview + 1] = {
                citizenid = employee.citizenid,
                name = employee.name,
                hours = math.floor(hours * 100) / 100,
                hourlyPay = rank.hourly_pay,
                bonus = pay.bonus,
                overtime = pay.overtime,
                total = pay.total,
            }
        end
    end

    cb(preview)
end)

QBCore.Functions.CreateCallback('qb-management:server:runPayroll', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'payroll') then return cb({ success = false, message = Lang:t('error.access') }) end

    local employees = GetEmployees(data.orgType, data.orgName)
    local totalPaid = 0
    local paidCount = 0

    for _, employee in ipairs(employees) do
        local hours = getUnpaidHoursForCitizen(data.orgType, data.orgName, employee.citizenid)
        if hours > 0 then
            local rank = GetRank(data.orgType, data.orgName, employee.grade)
            local pay = calculatePay(hours, rank)

            if pay.total > 0 then
                local ok = ApplyLedgerTransaction(data.orgType, data.orgName, 'checking', -pay.total, 'payroll',
                    'Payroll: ' .. employee.name, employee.citizenid)

                if ok then
                    MySQL.update('UPDATE mgmt_timeclock SET paid = 1 WHERE org_type = ? AND org_name = ? AND citizenid = ? AND clock_out IS NOT NULL AND paid = 0',
                        { data.orgType, data.orgName, employee.citizenid })

                    MySQL.insert('INSERT INTO mgmt_payroll_log (org_type, org_name, citizenid, hours, hourly_pay, bonus, overtime, total, run_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
                        { data.orgType, data.orgName, employee.citizenid, hours, rank.hourly_pay, pay.bonus, pay.overtime, pay.total, Player.PlayerData.citizenid })

                    local Target = QBCore.Functions.GetPlayerByCitizenId(employee.citizenid)
                    if Target then
                        Target.AddMoney('bank', pay.total, 'Payroll')
                        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('success.paidPayroll', { amount = pay.total }), 'success')
                    else
                        AdjustOfflinePlayerMoney(employee.citizenid, 'bank', pay.total)
                    end

                    TriggerEvent('mgmt:payrollProcessed', data.orgType, data.orgName, employee.citizenid)
                    totalPaid = totalPaid + pay.total
                    paidCount = paidCount + 1
                end
            end
        end
    end

    LogActivity(data.orgType, data.orgName, string.format('Payroll processed: $%s to %s employees', totalPaid, paidCount))
    SendDiscordLog(data.orgType, data.orgName, 'Payroll Processed', string.format('%s ran payroll: $%s paid to %s employees', GetPlayerName(src), totalPaid, paidCount), 15844367)

    cb({ success = true, message = Lang:t('success.payrollRun', { count = paidCount, total = totalPaid }) })
end)

QBCore.Functions.CreateCallback('qb-management:server:getPayrollHistory', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({}) end

    local citizenid = data.citizenid or Player.PlayerData.citizenid
    if citizenid ~= Player.PlayerData.citizenid and not HasPermission(data.orgType, data.orgName, grade, isBoss, 'view_reports') then
        return cb({})
    end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(date) * 1000 as date_ms FROM mgmt_payroll_log WHERE org_type = ? AND org_name = ? AND citizenid = ? ORDER BY date DESC LIMIT 50',
        { data.orgType, data.orgName, citizenid })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:setRankPay', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not isBoss then return cb({ success = false, message = Lang:t('error.access') }) end

    local targetGrade = tonumber(data.grade)
    if not targetGrade then return cb({ success = false, message = Lang:t('error.error') }) end
    -- Rates are clamped so a bad/malicious value can never produce negative pay.
    local function clampRate(v, default, max) return math.max(0, math.min(max, tonumber(v) or default)) end
    local hourlyPay = math.floor(clampRate(data.hourlyPay, Config.Payroll.defaultHourlyPay, 100000))
    local bonusPercent = clampRate(data.bonusPercent, Config.Payroll.defaultBonusPercent, 1000)
    local overtimePercent = clampRate(data.overtimePercent, Config.Payroll.defaultOvertimePercent, 1000)
    local holidayPercent = clampRate(data.holidayPercent, Config.Payroll.defaultHolidayPayPercent, 1000)

    MySQL.insert.await(
        'INSERT INTO mgmt_ranks (org_type, org_name, grade, hourly_pay, bonus_percent, overtime_percent, holiday_pay_percent) VALUES (?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE hourly_pay = ?, bonus_percent = ?, overtime_percent = ?, holiday_pay_percent = ?',
        { data.orgType, data.orgName, targetGrade, hourlyPay, bonusPercent, overtimePercent, holidayPercent, hourlyPay, bonusPercent, overtimePercent, holidayPercent })

    if not Ranks[data.orgType] then Ranks[data.orgType] = {} end
    if not Ranks[data.orgType][data.orgName] then Ranks[data.orgType][data.orgName] = {} end
    Ranks[data.orgType][data.orgName][targetGrade] = MySQL.single.await(
        'SELECT * FROM mgmt_ranks WHERE org_type = ? AND org_name = ? AND grade = ?', { data.orgType, data.orgName, targetGrade })

    cb({ success = true, message = Lang:t('success.rankUpdated') })
end)
