local function getPlayerContext(source)
    local player = Framework.GetPlayer(source)
    if not player then return nil end
    local job = Framework.GetJob(player)
    return player, job
end

local function openTablet(source)
    local player, job = getPlayerContext(source)
    if not player then return end
    TriggerClientEvent('cs-tablet:client:open', source, Utils.GetAvailableModules(job.name))
end

local function registerUsableItem()
    if not Config.TabletItem then return end

    if Framework.Name == "qb" then
        exports['qb-core']:CreateUseableItem(Config.TabletItem, function(source) openTablet(source) end)
    elseif Framework.Name == "qbox" then
        exports.qbx_core:CreateUseableItem(Config.TabletItem, function(source) openTablet(source) end)
    elseif Framework.Name == "esx" then
        exports['es_extended']:RegisterUsableItem(Config.TabletItem, function(source) openTablet(source) end)
    end
end

CreateThread(function()
    Wait(1000)
    if not Framework.Name then
        print("^1[cs-tablet] No framework detected — resource will not function until Config.Framework is set.^0")
        return
    end
    registerUsableItem()
end)

RegisterNetEvent('cs-tablet:server:openTablet', function()
    openTablet(source)
end)

-- ═══════════════════════════════════════════
--  PROFILE
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-tablet:server:getProfile', function()
    local source = source
    local player, job = getPlayerContext(source)
    if not player then return end

    TriggerClientEvent('cs-tablet:client:profile', source, {
        name = Framework.GetName(player),
        identifier = Framework.GetIdentifier(player),
        job = job,
    })
end)

-- ═══════════════════════════════════════════
--  BANKING
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-tablet:server:getBanking', function()
    local source = source
    local player = Framework.GetPlayer(source)
    if not player then return end

    TriggerClientEvent('cs-tablet:client:banking', source, {
        cash = Framework.GetMoney(player, "cash"),
        bank = Framework.GetMoney(player, "bank"),
    })
end)

RegisterNetEvent('cs-tablet:server:transfer', function(targetId, amount)
    local source = source
    amount = tonumber(amount)
    if not amount or amount ~= amount or amount == math.huge then return end
    amount = math.floor(amount)
    if amount < 1 then return end

    targetId = tonumber(targetId)
    if not targetId or targetId == source then return end

    local player = Framework.GetPlayer(source)
    if not player then return end

    local targetPlayer = Framework.GetPlayer(targetId)
    if not targetPlayer then
        return Framework.Notify(source, "Player not found", "error")
    end

    if Framework.GetMoney(player, "bank") < amount then
        return Framework.Notify(source, "Not enough money", "error")
    end

    Framework.RemoveMoney(player, "bank", amount, "tablet-transfer")
    Framework.AddMoney(targetPlayer, "bank", amount, "tablet-transfer")

    Framework.Notify(source, ("Sent $%d"):format(amount), "success")
    Framework.Notify(targetId, ("Received $%d from %s"):format(amount, Framework.GetName(player)), "success")
end)

-- ═══════════════════════════════════════════
--  BUSINESSES (bridges into cs-business-manager if present)
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-tablet:server:getBusinesses', function()
    local source = source
    local player, job = getPlayerContext(source)
    if not player then return end

    if GetResourceState(Config.BusinessResource) ~= "started" then
        return TriggerClientEvent('cs-tablet:client:businesses', source, { available = false })
    end

    local businessId = Config.BusinessJobMap[job.name]
    if not businessId then
        return TriggerClientEvent('cs-tablet:client:businesses', source, { available = false })
    end

    local balance = exports[Config.BusinessResource]:GetBusinessBalance(businessId)
    TriggerClientEvent('cs-tablet:client:businesses', source, {
        available = true,
        job = job.name,
        balance = balance,
    })
end)

-- ═══════════════════════════════════════════
--  MDT: citizen / vehicle lookup
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-tablet:server:searchCitizens', function(query)
    local source = source
    local player, job = getPlayerContext(source)
    if not player or not Utils.CanAccessModule("citizens", job.name) then return end
    if not Config.UseDatabase or not query or query == "" then
        return TriggerClientEvent('cs-tablet:client:citizenResults', source, {})
    end

    local like = "%" .. query .. "%"
    local results = {}

    if Framework.Name == "esx" then
        -- Flat firstname/lastname/dateofbirth/phone_number columns only exist on
        -- older ESX / community forks — mainline esx_legacy dropped them from
        -- `users` in favor of per-character metadata with no fixed schema.
        -- Fall back gracefully instead of hard-failing on servers without them.
        local ok, rows = pcall(function()
            return MySQL.query.await(
                "SELECT identifier, firstname, lastname, dateofbirth, phone_number FROM users WHERE firstname LIKE ? OR lastname LIKE ? LIMIT 20",
                { like, like }
            )
        end)

        if ok and rows then
            for _, row in ipairs(rows) do
                results[#results + 1] = {
                    identifier = row.identifier,
                    name = ("%s %s"):format(row.firstname or "", row.lastname or ""),
                    dob = row.dateofbirth,
                    phone = row.phone_number,
                }
            end
        elseif not ok then
            print("^3[cs-tablet] Citizen lookup: your ESX `users` table has no firstname/lastname columns (mainline esx_legacy schema). Adapt server/main.lua's searchCitizens query to your server's character/metadata storage.^0")
        end
    else
        local rows = MySQL.query.await(
            "SELECT citizenid, charinfo FROM players WHERE JSON_EXTRACT(charinfo, '$.firstname') LIKE ? OR JSON_EXTRACT(charinfo, '$.lastname') LIKE ? LIMIT 20",
            { like, like }
        )
        for _, row in ipairs(rows or {}) do
            local ok, charinfo = pcall(json.decode, row.charinfo)
            if ok and charinfo then
                results[#results + 1] = {
                    identifier = row.citizenid,
                    name = ("%s %s"):format(charinfo.firstname or "", charinfo.lastname or ""),
                    dob = charinfo.birthdate,
                    phone = charinfo.phone,
                }
            end
        end
    end

    local warrantsById = {}
    for _, res in ipairs(results) do
        warrantsById[res.identifier] = DB.GetWarrantsForIdentifier(res.identifier)
    end

    TriggerClientEvent('cs-tablet:client:citizenResults', source, { results = results, warrants = warrantsById })
end)

RegisterNetEvent('cs-tablet:server:searchVehicles', function(plate)
    local source = source
    local player, job = getPlayerContext(source)
    if not player or not Utils.CanAccessModule("vehicles", job.name) then return end
    if not Config.UseDatabase or not plate or plate == "" then
        return TriggerClientEvent('cs-tablet:client:vehicleResults', source, {})
    end

    local like = "%" .. plate .. "%"
    local isEsx = Framework.Name == "esx"
    local table_ = isEsx and "owned_vehicles" or "player_vehicles"
    local ownerColumn = isEsx and "owner" or "citizenid"

    local rows = MySQL.query.await(
        ("SELECT plate, vehicle, %s AS owner FROM %s WHERE plate LIKE ? LIMIT 20"):format(ownerColumn, table_),
        { like }
    )

    TriggerClientEvent('cs-tablet:client:vehicleResults', source, rows or {})
end)

-- ═══════════════════════════════════════════
--  WARRANTS
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-tablet:server:getWarrants', function()
    local source = source
    local player, job = getPlayerContext(source)
    if not player or not Utils.CanAccessModule("warrants", job.name) then return end
    TriggerClientEvent('cs-tablet:client:warrants', source, DB.GetWarrants())
end)

RegisterNetEvent('cs-tablet:server:createWarrant', function(targetIdentifier, targetName, reason)
    local source = source
    local player, job = getPlayerContext(source)
    if not player or not Utils.CanAccessModule("warrants", job.name) then return end
    if not targetIdentifier or not reason or reason == "" then return end

    DB.CreateWarrant(targetIdentifier, targetName, reason, Framework.GetIdentifier(player), Framework.GetName(player))
    Framework.Notify(source, "Warrant issued", "success")

    Discord.Log("warrant", "Warrant Issued", {
        Target = targetName,
        Reason = reason,
        ["Issued By"] = Framework.GetName(player),
    })

    TriggerClientEvent('cs-tablet:client:warrants', source, DB.GetWarrants())
end)

RegisterNetEvent('cs-tablet:server:clearWarrant', function(warrantId)
    local source = source
    local player, job = getPlayerContext(source)
    if not player or not Utils.CanAccessModule("warrants", job.name) then return end

    DB.ClearWarrant(warrantId)
    TriggerClientEvent('cs-tablet:client:warrants', source, DB.GetWarrants())
end)

-- ═══════════════════════════════════════════
--  REPORTS
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-tablet:server:getReports', function()
    local source = source
    local player, job = getPlayerContext(source)
    if not player or not Utils.CanAccessModule("reports", job.name) then return end
    TriggerClientEvent('cs-tablet:client:reports', source, DB.GetReports())
end)

RegisterNetEvent('cs-tablet:server:createReport', function(title, content)
    local source = source
    local player, job = getPlayerContext(source)
    if not player or not Utils.CanAccessModule("reports", job.name) then return end
    if not title or title == "" or not content or content == "" then return end

    local caseNumber = DB.NextCaseNumber()
    DB.CreateReport(caseNumber, title, content, Framework.GetIdentifier(player), Framework.GetName(player), job.name)

    Framework.Notify(source, ("Report filed: %s"):format(caseNumber), "success")

    Discord.Log("report", "Report Filed", {
        Case = caseNumber,
        Title = title,
        Author = Framework.GetName(player),
    })

    TriggerClientEvent('cs-tablet:client:reports', source, DB.GetReports())
end)

-- ═══════════════════════════════════════════
--  NOTES (private, per-player)
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-tablet:server:getNotes', function()
    local source = source
    local player = Framework.GetPlayer(source)
    if not player then return end
    TriggerClientEvent('cs-tablet:client:notes', source, DB.GetNotes(Framework.GetIdentifier(player)))
end)

RegisterNetEvent('cs-tablet:server:addNote', function(title, content)
    local source = source
    local player = Framework.GetPlayer(source)
    if not player then return end
    if not title or title == "" or not content or content == "" then return end

    DB.AddNote(Framework.GetIdentifier(player), title, content)
    TriggerClientEvent('cs-tablet:client:notes', source, DB.GetNotes(Framework.GetIdentifier(player)))
end)

RegisterNetEvent('cs-tablet:server:deleteNote', function(noteId)
    local source = source
    local player = Framework.GetPlayer(source)
    if not player then return end

    DB.DeleteNote(Framework.GetIdentifier(player), noteId)
    TriggerClientEvent('cs-tablet:client:notes', source, DB.GetNotes(Framework.GetIdentifier(player)))
end)

-- ═══════════════════════════════════════════
--  ANNOUNCEMENTS
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-tablet:server:getAnnouncements', function()
    local source = source
    TriggerClientEvent('cs-tablet:client:announcements', source, DB.GetAnnouncements())
end)

RegisterNetEvent('cs-tablet:server:postAnnouncement', function(title, content)
    local source = source
    local player, job = getPlayerContext(source)
    if not player then return end
    -- Only jobs with access to the "mdt" or "dispatch" modules (or bosses) may post;
    -- adjust to your own staff/job policy as needed.
    if not (Utils.CanAccessModule("mdt", job.name) or job.isBoss) then
        return Framework.Notify(source, "You can't post announcements", "error")
    end
    if not title or title == "" or not content or content == "" then return end

    DB.CreateAnnouncement(title, content, Framework.GetName(player))

    Discord.Log("announcement", "Announcement Posted", {
        Title = title,
        By = Framework.GetName(player),
    })

    local all = DB.GetAnnouncements()
    TriggerClientEvent('cs-tablet:client:announcements', -1, all)
end)

-- ═══════════════════════════════════════════
--  DISPATCH
-- ═══════════════════════════════════════════

local lastDispatchAt = {}

RegisterNetEvent('cs-tablet:server:sendDispatch', function(alertType, message, coords)
    local source = source
    local player, job = getPlayerContext(source)
    if not player then return end

    -- anyone can send dispatch alerts: rate limit per player and keep the text bounded
    local nowMs = GetGameTimer()
    if lastDispatchAt[source] and (nowMs - lastDispatchAt[source]) < 5000 then return end
    lastDispatchAt[source] = nowMs
    if type(message) == 'string' then message = message:sub(1, 200) else message = nil end
    if type(alertType) ~= 'string' then alertType = nil else alertType = alertType:sub(1, 32) end

    local payload = {
        type = alertType,
        message = message,
        coords = coords,
        sender = Framework.GetName(player),
        job = job.name,
        time = os.date("%H:%M:%S"),
    }

    for _, jobName in ipairs(Config.Dispatch.Jobs) do
        for _, target in ipairs(Framework.GetOnDutyPlayers(jobName)) do
            local targetSource = target.PlayerData and target.PlayerData.source or target.source
            if targetSource then
                TriggerClientEvent('cs-tablet:client:dispatchAlert', targetSource, payload)
            end
        end
    end
end)
