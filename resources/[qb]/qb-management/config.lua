Config = {}

Config.UseTarget = GetConvar('UseTarget', 'false') == 'true'

-- Every permission a rank can be granted. Bosses (isboss/gang isboss) always have all of these
-- regardless of stored rank permissions -- this list is what's configurable for non-boss ranks.
Config.Permissions = {
    'hire', 'fire', 'promote', 'payroll', 'withdraw', 'deposit',
    'edit_employees', 'view_reports', 'inventory', 'invoices',
    'applications', 'scheduling', 'settings', 'announcements',
}

Config.Locations = {
    lspd = { VBRP.Get('mgmt_lspd') }, -- saved in the database, move it with /placer
    ems = { vector3(311.21, -599.36, 43.29) },
    cardealer = { vector3(-32.94, -1114.64, 26.42) },
    mechanic = { vector3(-347.59, -133.35, 39.01) },
    lsfd = { vector3(311.21, -599.36, 43.29) },
    fbi = { VBRP.Get('mgmt_fbi') },
}

Config.GangLocations = {
    lostmc = { vector3(0, 0, 0) },
    ballas = { vector3(0, 0, 0) },
    vagos = { vector3(0, 0, 0) },
    cartel = { vector3(0, 0, 0) },
    families = { vector3(0, 0, 0) },
}

Config.TimeClock = {
    enabled = true,
    overtimeThresholdHours = 8, -- hours per shift before overtime rate kicks in
    autoClockOutHours = 12,     -- safety: force clock-out if someone forgets (disconnect, crash, etc.)
}

Config.Payroll = {
    -- default rates used when a rank has no explicit mgmt_ranks row yet
    defaultHourlyPay = 15,
    defaultBonusPercent = 0,
    defaultOvertimePercent = 50,
    defaultHolidayPayPercent = 0,
}

Config.Ledgers = { 'checking', 'savings', 'petty_cash', 'payroll_reserve', 'emergency_fund' }

Config.Invoices = {
    defaultDueDays = 3,
}

Config.Inventory = {
    defaultLowStockThreshold = 10,
}

Config.Applications = {
    enabled = true,
}

Config.Achievements = {
    -- achievement key -> { label, condition described for reference; awarding is triggered from code }
    hours_100 = 'Worked 100 Hours',
    perfect_attendance = 'Perfect Attendance',
    employee_of_month = 'Employee of the Month',
    top_seller = 'Top Seller',
    manager_choice = "Manager's Choice",
}

Config.Discord = {
    enabled = true,
    botName = 'Business Management',
}

-- City payroll fund: every paycheck on the server is paid out of this job's 'checking' ledger (see PayCheckFundJob in qb-core/config.lua).
-- It is created once with StartingBalance (never again, even after restarts). The chief restocks it from the finance tab.
Config.PayrollFund = { Job = 'lspd', StartingBalance = 50000000, Reason = 'Initial city payroll funding' }
