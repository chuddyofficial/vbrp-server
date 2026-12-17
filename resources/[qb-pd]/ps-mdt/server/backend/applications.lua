-- LSPD job applications review (submitted by vbrp_lspd_apply, reviewed here).

-- Set a citizen's job/grade whether they're online or offline. Mirrors the
-- setOfficerJob helper in roster.lua (QBX first, then QBCore), but also
-- handles the fully-offline case via QBCore's offline player + Save path so
-- the job JSON column is always written in the exact shape QBCore expects.
---@return boolean ok
local function grantJob(citizenid, jobName, grade)
    grade = tonumber(grade) or 0

    -- Online path: qbx_core first, then QBCore.
    local onlinePlayer = ps.getPlayerByIdentifier(citizenid)
    if onlinePlayer then
        local targetSrc = onlinePlayer.source or (onlinePlayer.PlayerData and onlinePlayer.PlayerData.source)
        if targetSrc then
            if GetResourceState('qbx_core') == 'started' and exports['qbx_core'] then
                local ok, res = pcall(function()
                    return exports['qbx_core']:SetJob(targetSrc, jobName, grade)
                end)
                if ok and res ~= false then return true end
            end

            local ok, QBCore = pcall(function() return exports['qb-core']:GetCoreObject() end)
            if ok and QBCore and QBCore.Functions then
                local Player = QBCore.Functions.GetPlayer(targetSrc)
                if Player and Player.Functions and Player.Functions.SetJob then
                    local sok = pcall(function() return Player.Functions.SetJob(jobName, grade) end)
                    if sok then return true end
                end
            end
        end
    end

    -- Offline path: use QBCore's own offline player + SetJob + Save so the
    -- job JSON column is written in exactly the shape QBCore expects (see
    -- qb-core/server/player.lua Player:SetJob / Player:Save).
    local ok, QBCore = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if ok and QBCore and QBCore.Functions and QBCore.Functions.GetOfflinePlayerByCitizenId then
        local offlinePlayer = QBCore.Functions.GetOfflinePlayerByCitizenId(citizenid)
        if offlinePlayer and offlinePlayer.Functions and offlinePlayer.Functions.SetJob then
            local sok = pcall(function()
                offlinePlayer.Functions.SetJob(jobName, grade)
                offlinePlayer.Functions.Save()
            end)
            if sok then return true end
        end
    end

    return false
end

-- Notify a citizen in-game if they're currently online. Best-effort only:
-- review must still succeed even if the player disconnects mid-request or no
-- notify path is available.
local function notifyIfOnline(citizenid, message, notifyType)
    local onlinePlayer = ps.getPlayerByIdentifier(citizenid)
    if not onlinePlayer then return end

    local targetSrc = onlinePlayer.source or (onlinePlayer.PlayerData and onlinePlayer.PlayerData.source)
    if not targetSrc then return end

    local ok, QBCore = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if ok and QBCore and QBCore.Functions and QBCore.Functions.Notify then
        local sent = pcall(function() QBCore.Functions.Notify(targetSrc, message, notifyType, 8000) end)
        return sent
    end
end

-- Get applications (optionally filtered by status), newest first.
ps.registerCallback('ps-mdt:server:getApplications', function(source, payload)
    local src = source
    if not CheckAuth(src) then
        ps.debug('[applications] getApplications denied: CheckAuth failed for source ' .. tostring(src))
        return { success = false, message = 'Unauthorized', applications = {} }
    end
    if not CheckPermission(src, 'applications_manage') then
        ps.debug('[applications] getApplications denied: missing applications_manage permission for source ' .. tostring(src))
        return { success = false, message = 'No permission to manage applications', applications = {} }
    end

    payload = payload or {}
    local status = payload.status

    local rows
    if status and status ~= '' and status ~= 'all' then
        rows = MySQL.query.await([[
            SELECT * FROM mdt_applications
            WHERE status = ?
            ORDER BY submitted_at DESC, id DESC
        ]], { status })
    else
        rows = MySQL.query.await([[
            SELECT * FROM mdt_applications
            ORDER BY submitted_at DESC, id DESC
        ]])
    end

    rows = rows or {}
    for i = 1, #rows do
        if rows[i].answers and rows[i].answers ~= '' then
            local ok, decoded = pcall(json.decode, rows[i].answers)
            rows[i].answers = ok and decoded or {}
        else
            rows[i].answers = {}
        end
    end

    -- Global counts across ALL statuses, independent of the filter above, so
    -- the UI's status overview stays accurate no matter which tab is active.
    local counts = { pending = 0, approved = 0, denied = 0 }
    local countRows = MySQL.query.await('SELECT status, COUNT(*) AS total FROM mdt_applications GROUP BY status')
    for _, row in ipairs(countRows or {}) do
        if counts[row.status] ~= nil then
            counts[row.status] = tonumber(row.total) or 0
        end
    end

    return { success = true, applications = rows, counts = counts }
end)

-- Approve a pending application: grants the LSPD job/grade and marks reviewed.
ps.registerCallback('ps-mdt:server:approveApplication', function(source, payload)
    local src = source
    if not CheckAuth(src) then return { success = false, message = 'Unauthorized' } end
    if not CheckPermission(src, 'applications_manage') then
        return { success = false, message = 'No permission to manage applications' }
    end

    payload = payload or {}
    local id = tonumber(payload.id)
    if not id then
        return { success = false, message = 'Missing application id' }
    end

    local application = MySQL.single.await('SELECT id, citizenid, status FROM mdt_applications WHERE id = ?', { id })
    if not application then
        return { success = false, message = 'Application not found' }
    end

    -- Re-verify status is still pending to prevent double-processing races
    -- (e.g. two managers approving/denying the same application at once).
    if application.status ~= 'pending' then
        return { success = false, message = 'This application has already been reviewed' }
    end

    local citizenid = application.citizenid
    local jobName = (Config and Config.PoliceJobs and Config.PoliceJobs[1]) or 'lspd'
    local grade = 1 -- Police Recruit

    local reviewerName = ps.getPlayerName and ps.getPlayerName(src) or ('Source ' .. tostring(src))

    -- Claim the application first. Only one reviewer can flip it out of 'pending',
    -- so the job can never be granted twice by two people approving at once.
    local updated = MySQL.update.await([[
        UPDATE mdt_applications
        SET status = 'approved', reviewed_at = NOW(), reviewed_by = ?, applicant_notified = 0
        WHERE id = ? AND status = 'pending'
    ]], { reviewerName, id })

    if not updated or updated == 0 then
        return { success = false, message = 'Application was already processed by someone else' }
    end

    if not grantJob(citizenid, jobName, grade) then
        -- Put it back in the queue so staff can retry instead of losing the application.
        MySQL.update.await([[
            UPDATE mdt_applications
            SET status = 'pending', reviewed_at = NULL, reviewed_by = NULL, applicant_notified = 1
            WHERE id = ? AND status = 'approved'
        ]], { id })
        return { success = false, message = 'Failed to grant job (citizen not found / framework error). The application is still pending.' }
    end

    if ps.auditLog then
        ps.auditLog(src, 'application_approved', 'applications', citizenid, {
            applicationId = id,
            job = jobName,
            grade = grade,
        })
    end

    if notifyIfOnline(citizenid, 'Your LSPD application has been approved. Welcome to the department!', 'success') then
        MySQL.update('UPDATE mdt_applications SET applicant_notified = 1 WHERE id = ?', { id })
    end

    return { success = true, message = 'Application approved and job granted' }
end)

-- Deny a pending application, with optional review notes.
ps.registerCallback('ps-mdt:server:denyApplication', function(source, payload)
    local src = source
    if not CheckAuth(src) then return { success = false, message = 'Unauthorized' } end
    if not CheckPermission(src, 'applications_manage') then
        return { success = false, message = 'No permission to manage applications' }
    end

    payload = payload or {}
    local id = tonumber(payload.id)
    if not id then
        return { success = false, message = 'Missing application id' }
    end

    local notes = payload.notes
    if type(notes) ~= 'string' then notes = notes and tostring(notes) or nil end
    if notes and #notes > 2000 then notes = notes:sub(1, 2000) end

    local application = MySQL.single.await('SELECT id, citizenid, status FROM mdt_applications WHERE id = ?', { id })
    if not application then
        return { success = false, message = 'Application not found' }
    end

    if application.status ~= 'pending' then
        return { success = false, message = 'This application has already been reviewed' }
    end

    local reviewerName = ps.getPlayerName and ps.getPlayerName(src) or ('Source ' .. tostring(src))

    local updated = MySQL.update.await([[
        UPDATE mdt_applications
        SET status = 'denied', reviewed_at = NOW(), denied_at = NOW(), reviewed_by = ?, review_notes = ?, applicant_notified = 0
        WHERE id = ? AND status = 'pending'
    ]], { reviewerName, notes, id })

    if not updated or updated == 0 then
        return { success = false, message = 'Application was already processed by someone else' }
    end

    if ps.auditLog then
        ps.auditLog(src, 'application_denied', 'applications', application.citizenid, {
            applicationId = id,
            notes = notes,
        })
    end

    local denyMsg = 'Your LSPD application was denied. You may re-apply after the cooldown period.'
    if notes and notes ~= '' then denyMsg = denyMsg .. ' Reviewer notes: ' .. notes end
    if notifyIfOnline(application.citizenid, denyMsg, 'error') then
        MySQL.update('UPDATE mdt_applications SET applicant_notified = 1 WHERE id = ?', { id })
    end

    return { success = true, message = 'Application denied' }
end)
