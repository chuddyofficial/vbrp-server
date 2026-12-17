QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Shared', 'Commands' })
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Shared', 'Commands' }) end) -- live gang changes (vbrp-gangadmin)

Businesses = {} -- Businesses[orgType][orgName] = row from mgmt_businesses
Ranks = {}      -- Ranks[orgType][orgName][grade] = row from mgmt_ranks
SharedMembers = {} -- SharedMembers[orgName][citizenid] = { role, spending_limit, spent_today, spent_reset_at } (org_type='shared' only)

-- Helpers

-- qb-core stores cash/bank inside a single JSON `money` text column, not separate columns -- a
-- naive "UPDATE players SET bank = bank + ?" targets a column that doesn't exist and silently
-- fails (or errors) for offline players. This adjusts the JSON in place. delta may be negative;
-- the update is clamped so an offline balance never goes below 0.
function AdjustOfflinePlayerMoney(citizenid, moneyType, delta)
    MySQL.update.await(
        "UPDATE players SET money = JSON_SET(money, ?, GREATEST(0, JSON_EXTRACT(money, ?) + ?)) WHERE citizenid = ?",
        { '$.' .. moneyType, '$.' .. moneyType, delta, citizenid })
end

-- Shared accounts have no QBCore grade ladder: 'owner' is the boss-equivalent (all permissions,
-- can rename/delete/invite/kick), every other member sits at a single virtual grade 0 governed by
-- mgmt_ranks(org_type='shared', grade=0).permissions -- the exact same permission checkbox system
-- Settings already uses for job/gang ranks.
local SHARED_MEMBER_GRADE = 0

function GetPlayerOrgContext(Player, requestedOrgType, requestedOrgName)
    -- Callers pass the org they think they're acting on; we verify the player actually belongs to it
    -- rather than trusting the client-supplied org blindly.
    if requestedOrgType == 'job' and Player.PlayerData.job.name == requestedOrgName then
        return Player.PlayerData.job.grade.level, Player.PlayerData.job.isboss
    end
    if requestedOrgType == 'gang' and Player.PlayerData.gang.name == requestedOrgName then
        return Player.PlayerData.gang.grade.level, Player.PlayerData.gang.isboss
    end
    if requestedOrgType == 'shared' then
        local member = SharedMembers[requestedOrgName] and SharedMembers[requestedOrgName][Player.PlayerData.citizenid]
        if member then
            return SHARED_MEMBER_GRADE, member.role == 'owner'
        end
    end
    return nil, nil
end

function EnsureBusinessRow(orgType, orgName, label)
    if not Businesses[orgType] then Businesses[orgType] = {} end
    if Businesses[orgType][orgName] then return end

    MySQL.insert.await(
        'INSERT INTO mgmt_businesses (org_type, org_name, label) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE org_name = org_name',
        { orgType, orgName, label or orgName })

    Businesses[orgType][orgName] = MySQL.single.await(
        'SELECT * FROM mgmt_businesses WHERE org_type = ? AND org_name = ?', { orgType, orgName })
end

-- Keeps the stored label in sync with qb-core's shared job/gang definitions (e.g. after an admin
-- edits shared/jobs.lua) without clobbering a boss's custom label once they've set one via Settings.
function SyncBusinessLabel(orgType, orgName, sharedLabel)
    local business = Businesses[orgType] and Businesses[orgType][orgName]
    if not business or business.label_customized == 1 then return end
    if business.label == sharedLabel then return end

    MySQL.update('UPDATE mgmt_businesses SET label = ? WHERE org_type = ? AND org_name = ?', { sharedLabel, orgType, orgName })
    business.label = sharedLabel
end

function GetBusiness(orgType, orgName)
    return Businesses[orgType] and Businesses[orgType][orgName]
end
exports('GetBusiness', GetBusiness)

-- NUI-bound copy of a business row. The Discord webhook is a secret: it is never sent to a client
-- (every employee can open the menu), only a boolean saying whether one is configured.
function SanitizeBusinessForNui(business)
    if not business then return nil end
    local copy = {}
    for k, v in pairs(business) do copy[k] = v end
    copy.discord_webhook_set = (business.discord_webhook ~= nil and business.discord_webhook ~= '')
    copy.discord_webhook = nil
    return copy
end

-- Reads the grade's own `payment` field from QBCore.Shared.Jobs/Gangs, so a rank that has never
-- been explicitly configured in the management menu still defaults to what the job already pays,
-- instead of an unrelated flat number. Shared accounts have no QBCore grade table, so this is
-- always nil for them and payroll/time-clock simply doesn't apply there.
local function GetSharedGradePayment(orgType, orgName, grade)
    if orgType == 'shared' then return nil end
    local table_ = orgType == 'job' and QBCore.Shared.Jobs[orgName] or (QBCore.Shared.Gangs and QBCore.Shared.Gangs[orgName])
    local gradeData = table_ and table_.grades and table_.grades[tostring(grade)]
    return gradeData and gradeData.payment or nil
end

function GetRank(orgType, orgName, grade)
    local rankTable = Ranks[orgType] and Ranks[orgType][orgName]
    if rankTable and rankTable[grade] then return rankTable[grade] end
    return {
        hourly_pay = GetSharedGradePayment(orgType, orgName, grade) or Config.Payroll.defaultHourlyPay,
        bonus_percent = Config.Payroll.defaultBonusPercent,
        overtime_percent = Config.Payroll.defaultOvertimePercent,
        holiday_pay_percent = Config.Payroll.defaultHolidayPayPercent,
        permissions = '{}',
    }
end

-- Bosses always have every permission. Non-boss ranks need it explicitly granted in mgmt_ranks.
function HasPermission(orgType, orgName, grade, isBoss, permission)
    if isBoss then return true end
    local rank = GetRank(orgType, orgName, grade)
    local ok, perms = pcall(json.decode, rank.permissions or '{}')
    if not ok or not perms then return false end
    return perms[permission] == true
end
exports('HasPermission', HasPermission)

function LogActivity(orgType, orgName, message)
    MySQL.insert('INSERT INTO mgmt_activity_log (org_type, org_name, message) VALUES (?, ?, ?)', { orgType, orgName, message })
end

function SendDiscordLog(orgType, orgName, title, description, color)
    if not Config.Discord.enabled then return end
    local business = GetBusiness(orgType, orgName)
    if not business or not business.discord_webhook or business.discord_webhook == '' then return end

    PerformHttpRequest(business.discord_webhook, function() end, 'POST', json.encode({
        username = Config.Discord.botName,
        embeds = { {
            title = title,
            description = description,
            color = color or 3447003,
            footer = { text = business.label },
            timestamp = os.date('!%Y-%m-%dT%H:%M:%S'),
        } },
    }), { ['Content-Type'] = 'application/json' })
end

-- Kept for compatibility with resources/logging setups that already listen for qb-log events.
function CompatLog(resource, action, color, message)
    TriggerEvent('qb-log:server:CreateLog', resource, action, color, message)
end

-- Employees

local function GetSharedAccountMembers(orgName)
    local members = SharedMembers[orgName] or {}
    local result = {}

    for citizenid, member in pairs(members) do
        local charRow = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ?', { citizenid })
        local ok, charinfo = charRow and pcall(json.decode, charRow.charinfo) or false, nil
        local Target = QBCore.Functions.GetPlayerByCitizenId(citizenid)
        result[#result + 1] = {
            citizenid = citizenid,
            name = ok and (charinfo.firstname .. ' ' .. charinfo.lastname) or citizenid,
            grade = SHARED_MEMBER_GRADE,
            gradeName = member.role == 'owner' and 'Owner' or 'Member',
            isboss = member.role == 'owner',
            online = Target ~= nil,
        }
    end

    table.sort(result, function(a, b) return (a.isboss and 1 or 0) > (b.isboss and 1 or 0) end)
    return result
end

function GetEmployees(orgType, orgName)
    if orgType == 'shared' then
        return GetSharedAccountMembers(orgName)
    end

    local column = orgType == 'job' and 'job' or 'gang'
    local players = MySQL.query.await("SELECT citizenid, charinfo, " .. column .. " FROM players WHERE " .. column .. " LIKE ?", { '%"' .. orgName .. '"%' })
    local employees = {}

    for _, row in ipairs(players) do
        local ok, orgData = pcall(json.decode, row[column])
        if ok and orgData and orgData.name == orgName then
            local ok2, charinfo = pcall(json.decode, row.charinfo)
            local Target = QBCore.Functions.GetPlayerByCitizenId(row.citizenid)
            employees[#employees + 1] = {
                citizenid = row.citizenid,
                name = ok2 and (charinfo.firstname .. ' ' .. charinfo.lastname) or row.citizenid,
                grade = orgData.grade.level,
                gradeName = orgData.grade.name,
                isboss = orgData.isboss or false,
                online = Target ~= nil,
            }
        end
    end

    table.sort(employees, function(a, b) return a.grade > b.grade end)
    return employees
end
exports('GetEmployees', GetEmployees)

-- Enforces per-member spending limits on shared accounts. Owners are unlimited; a member's
-- spending_limit == 0 also means unlimited (same convention as qb-banking's original design).
function CheckAndConsumeSharedSpendingLimit(orgName, citizenid, amount)
    local member = SharedMembers[orgName] and SharedMembers[orgName][citizenid]
    if not member then return true end
    if member.role == 'owner' then return true end
    if member.spending_limit <= 0 then return true end

    local now = os.time()
    if now - member.spent_reset_at >= 86400 then
        member.spent_today = 0
        member.spent_reset_at = now
    end

    if member.spent_today + amount > member.spending_limit then
        return false
    end

    member.spent_today = member.spent_today + amount
    MySQL.update('UPDATE mgmt_account_members SET spent_today = ?, spent_reset_at = FROM_UNIXTIME(?) WHERE org_name = ? AND citizenid = ?',
        { member.spent_today, member.spent_reset_at, orgName, citizenid })
    return true
end
exports('CheckAndConsumeSharedSpendingLimit', CheckAndConsumeSharedSpendingLimit)

-- Startup

CreateThread(function()
    local businesses = MySQL.query.await('SELECT * FROM mgmt_businesses')
    for _, b in ipairs(businesses) do
        if not Businesses[b.org_type] then Businesses[b.org_type] = {} end
        Businesses[b.org_type][b.org_name] = b
    end

    local ranks = MySQL.query.await('SELECT * FROM mgmt_ranks')
    for _, r in ipairs(ranks) do
        if not Ranks[r.org_type] then Ranks[r.org_type] = {} end
        if not Ranks[r.org_type][r.org_name] then Ranks[r.org_type][r.org_name] = {} end
        Ranks[r.org_type][r.org_name][r.grade] = r
    end

    local sharedMembers = MySQL.query.await('SELECT *, UNIX_TIMESTAMP(spent_reset_at) as spent_reset_ts FROM mgmt_account_members')
    for _, m in ipairs(sharedMembers) do
        if not SharedMembers[m.org_name] then SharedMembers[m.org_name] = {} end
        SharedMembers[m.org_name][m.citizenid] = {
            role = m.role,
            spending_limit = m.spending_limit,
            spent_today = m.spent_today,
            spent_reset_at = m.spent_reset_ts,
        }
    end

    for jobName, jobData in pairs(QBCore.Shared.Jobs) do
        if jobName ~= 'unemployed' then
            EnsureBusinessRow('job', jobName, jobData.label)
            SyncBusinessLabel('job', jobName, jobData.label)
        end
    end
    if QBCore.Shared.Gangs then
        for gangName, gangData in pairs(QBCore.Shared.Gangs) do
            if gangName ~= 'none' then
                EnsureBusinessRow('gang', gangName, gangData.label)
                SyncBusinessLabel('gang', gangName, gangData.label)
            end
        end
    end
end)
