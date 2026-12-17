-- ═══════════════════════════════════════════
--  BUSINESS MANAGEMENT (server)
-- ═══════════════════════════════════════════

local Businesses = {} -- runtime state keyed by business id: { balance, employees, activeClocks }

local function ensureLoaded(businessId)
    if Businesses[businessId] then return Businesses[businessId] end

    local balance = Config.UseDatabase and DB.GetBalance(businessId) or 0
    local employees = {}

    if Config.UseDatabase then
        for _, row in ipairs(DB.GetEmployees(businessId)) do
            employees[row.identifier] = { identifier = row.identifier, name = row.name, grade = row.grade }
        end
    end

    Businesses[businessId] = { balance = balance, employees = employees, activeClocks = {} }
    return Businesses[businessId]
end

local function getPlayerContext(source)
    local player = Framework.GetPlayer(source)
    if not player then return nil end
    local job = Framework.GetJob(player)
    local business = Utils.GetBusinessByJob(job.name)
    if not business then return nil end
    return player, job, business
end

local function requirePermission(source, permission)
    local player, job, business = getPlayerContext(source)
    if not player then return nil end
    if not Utils.HasPermission(job.grade, business, permission) then return nil end
    return player, job, business
end

-- ── Callbacks consumed by the tablet UI (client/main.lua) ─────────────

CreateThread(function()
    -- Warm up runtime state for all configured businesses on boot.
    for _, biz in ipairs(Config.Businesses) do
        ensureLoaded(biz.id)
    end
end)

RegisterNetEvent('cs-business-manager:server:getOverview', function()
    local source = source
    local player, job, business = getPlayerContext(source)
    if not player then return end

    local state = ensureLoaded(business.id)
    local grades = Utils.GetGrades(business)

    local employeeList = {}
    for _, emp in pairs(state.employees) do
        employeeList[#employeeList + 1] = {
            identifier = emp.identifier,
            name = emp.name,
            grade = emp.grade,
            gradeLabel = grades[emp.grade] and grades[emp.grade].label or "Unknown",
        }
    end

    TriggerClientEvent('cs-business-manager:client:overview', source, {
        business = { id = business.id, label = business.label },
        balance = state.balance,
        grades = grades,
        employees = employeeList,
        myGrade = job.grade,
        canManage = Utils.HasPermission(job.grade, business, "manage"),
        canHire = Utils.HasPermission(job.grade, business, "hire"),
        canFire = Utils.HasPermission(job.grade, business, "fire"),
        canPromote = Utils.HasPermission(job.grade, business, "promote"),
        canWithdraw = Utils.HasPermission(job.grade, business, "withdraw"),
        canDeposit = Utils.HasPermission(job.grade, business, "deposit"),
    })
end)

-- ── Hire / Fire / Promote / Demote ─────────────────────────────────────

RegisterNetEvent('cs-business-manager:server:hire', function(targetId)
    local source = source
    local player, job, business = requirePermission(source, "hire")
    if not player then return end

    targetId = tonumber(targetId)
    local targetPlayer = targetId and Framework.GetPlayer(targetId) or nil
    if not targetPlayer then return Framework.Notify(source, "Player not found", "error") end

    -- SECURITY: recruit must be physically near the caller
    if #(GetEntityCoords(GetPlayerPed(source)) - GetEntityCoords(GetPlayerPed(targetId))) > 15.0 then
        return Framework.Notify(source, "That person is too far away", "error")
    end

    local grades = Utils.GetGrades(business)
    local lowestGrade = 0

    Framework.SetJob(targetPlayer, business.job, lowestGrade)

    local identifier = Framework.GetIdentifier(targetPlayer)
    local name = Framework.GetName(targetPlayer)

    local state = ensureLoaded(business.id)
    state.employees[identifier] = { identifier = identifier, name = name, grade = lowestGrade }
    DB.HireEmployee(business.id, identifier, name, lowestGrade)

    Framework.Notify(targetId, ("You were hired at %s"):format(business.label), "success")
    Framework.Notify(source, ("Hired %s"):format(name), "success")

    Discord.Log("hire", "Employee Hired", {
        Business = business.label,
        Employee = name,
        ["Hired By"] = Framework.GetName(player),
    })
end)

RegisterNetEvent('cs-business-manager:server:fire', function(identifier)
    local source = source
    local player, job, business = requirePermission(source, "fire")
    if not player then return end

    local state = ensureLoaded(business.id)
    local emp = state.employees[identifier]
    if not emp then return end

    -- only a boss-grade employee may fire another boss-grade employee
    local fireGrades = Utils.GetGrades(business)
    if fireGrades[emp.grade] and fireGrades[emp.grade].isBoss and not (fireGrades[job.grade] and fireGrades[job.grade].isBoss) then
        return Framework.Notify(source, "You can't fire the owner", "error")
    end

    local targetPlayer = Framework.GetPlayerByIdentifier(identifier)
    -- SECURITY: only reset the job if they still hold this business's job (roster may be stale)
    if targetPlayer and Framework.GetJob(targetPlayer).name == business.job then
        Framework.SetJob(targetPlayer, "unemployed", 0)
        Framework.Notify(targetPlayer.PlayerData and targetPlayer.PlayerData.source or targetPlayer.source, ("You were fired from %s"):format(business.label), "error")
    end

    state.employees[identifier] = nil
    DB.FireEmployee(business.id, identifier)

    Framework.Notify(source, ("Fired %s"):format(emp.name), "success")

    Discord.Log("fire", "Employee Fired", {
        Business = business.label,
        Employee = emp.name,
        ["Fired By"] = Framework.GetName(player),
    })
end)

local function changeGrade(source, identifier, direction)
    local permission = direction > 0 and "promote" or "demote"
    local player, job, business = requirePermission(source, permission)
    if not player then return end

    local state = ensureLoaded(business.id)
    local emp = state.employees[identifier]
    if not emp then return end

    local grades = Utils.GetGrades(business)
    local newGrade = emp.grade + direction
    if not grades[newGrade] then
        return Framework.Notify(source, "No grade available in that direction", "error")
    end

    -- only a boss-grade employee may grant, or change, a boss-grade position (blocks self-promotion to owner)
    local callerIsBoss = grades[job.grade] and grades[job.grade].isBoss
    if not callerIsBoss and ((grades[newGrade] and grades[newGrade].isBoss) or (grades[emp.grade] and grades[emp.grade].isBoss)) then
        return Framework.Notify(source, "Only the owner can change that position", "error")
    end

    emp.grade = newGrade
    DB.SetEmployeeGrade(business.id, identifier, newGrade)

    local targetPlayer = Framework.GetPlayerByIdentifier(identifier)
    -- SECURITY: only touch the player's job if they still hold this business's job
    if targetPlayer and Framework.GetJob(targetPlayer).name == business.job then
        Framework.SetJob(targetPlayer, business.job, newGrade)
    end

    Framework.Notify(source, ("%s is now %s"):format(emp.name, grades[newGrade].label), "success")

    Discord.Log(direction > 0 and "promote" or "demote", direction > 0 and "Employee Promoted" or "Employee Demoted", {
        Business = business.label,
        Employee = emp.name,
        ["New Grade"] = grades[newGrade].label,
        ["Changed By"] = Framework.GetName(player),
    })
end

RegisterNetEvent('cs-business-manager:server:promote', function(identifier)
    changeGrade(source, identifier, 1)
end)

RegisterNetEvent('cs-business-manager:server:demote', function(identifier)
    changeGrade(source, identifier, -1)
end)

-- ── Business account: deposit / withdraw ───────────────────────────────

RegisterNetEvent('cs-business-manager:server:deposit', function(amount)
    local source = source
    amount = tonumber(amount)
    if not amount or amount ~= amount or amount == math.huge then return end
    amount = math.floor(amount)
    if amount < 1 then return end

    local player, job, business = requirePermission(source, "deposit")
    if not player then return end

    if Framework.GetMoney(player, "bank") < amount then
        return Framework.Notify(source, "Not enough money", "error")
    end

    Framework.RemoveMoney(player, "bank", amount, "business-deposit")

    local state = ensureLoaded(business.id)
    state.balance = state.balance + amount
    DB.SetBalance(business.id, state.balance)
    DB.LogTransaction(business.id, Framework.GetIdentifier(player), "deposit", amount, "manual deposit")

    Framework.Notify(source, ("Deposited %s"):format(Utils.FormatMoney(amount)), "success")

    Discord.Log("deposit", "Business Deposit", {
        Business = business.label,
        Amount = Utils.FormatMoney(amount),
        By = Framework.GetName(player),
    })
end)

RegisterNetEvent('cs-business-manager:server:withdraw', function(amount)
    local source = source
    amount = tonumber(amount)
    if not amount or amount ~= amount or amount == math.huge then return end
    amount = math.floor(amount)
    if amount < 1 then return end

    local player, job, business = requirePermission(source, "withdraw")
    if not player then return end

    local state = ensureLoaded(business.id)
    if state.balance < amount then
        return Framework.Notify(source, "Business doesn't have enough funds", "error")
    end

    state.balance = state.balance - amount
    DB.SetBalance(business.id, state.balance)
    DB.LogTransaction(business.id, Framework.GetIdentifier(player), "withdraw", amount, "manual withdraw")

    Framework.AddMoney(player, "bank", amount, "business-withdraw")

    Framework.Notify(source, ("Withdrew %s"):format(Utils.FormatMoney(amount)), "success")

    Discord.Log("withdraw", "Business Withdrawal", {
        Business = business.label,
        Amount = Utils.FormatMoney(amount),
        By = Framework.GetName(player),
    })
end)

-- ── Clock in / out ──────────────────────────────────────────────────────

local function clockIn(source, player, business)
    local state = ensureLoaded(business.id)
    local identifier = Framework.GetIdentifier(player)
    if state.activeClocks[identifier] then return end

    Framework.SetDuty(player, true)
    local entryId = DB.ClockIn(business.id, identifier)
    state.activeClocks[identifier] = entryId or true

    Framework.Notify(source, "Clocked in", "success")
    Discord.Log("clockIn", "Employee Clocked In", { Business = business.label, Employee = Framework.GetName(player) })
end

local function clockOut(source, player, business)
    local state = ensureLoaded(business.id)
    local identifier = Framework.GetIdentifier(player)
    local entryId = state.activeClocks[identifier]
    if not entryId then return end

    Framework.SetDuty(player, false)
    if type(entryId) == "number" then
        DB.ClockOut(business.id, identifier, entryId)
    end
    state.activeClocks[identifier] = nil

    Framework.Notify(source, "Clocked out", "primary")
    Discord.Log("clockOut", "Employee Clocked Out", { Business = business.label, Employee = Framework.GetName(player) })
end

RegisterNetEvent('cs-business-manager:server:clockIn', function()
    local source = source
    local player, job, business = getPlayerContext(source)
    if not player then return end
    clockIn(source, player, business)
end)

RegisterNetEvent('cs-business-manager:server:clockOut', function()
    local source = source
    local player, job, business = getPlayerContext(source)
    if not player then return end
    clockOut(source, player, business)
end)

RegisterNetEvent('cs-business-manager:server:toggleDuty', function()
    local source = source
    local player, job, business = getPlayerContext(source)
    if not player then return end

    local state = ensureLoaded(business.id)
    local identifier = Framework.GetIdentifier(player)

    if state.activeClocks[identifier] then
        clockOut(source, player, business)
    else
        clockIn(source, player, business)
    end
end)

-- ── Exports (for other resources / future scripts) ─────────────────────

exports('GetBusinessBalance', function(businessId)
    local state = ensureLoaded(businessId)
    return state.balance
end)

exports('AddBusinessFunds', function(businessId, amount)
    local state = ensureLoaded(businessId)
    state.balance = state.balance + amount
    DB.SetBalance(businessId, state.balance)
    DB.LogTransaction(businessId, nil, "deposit", amount, "export")
end)
