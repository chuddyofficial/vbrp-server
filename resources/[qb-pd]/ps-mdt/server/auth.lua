-- Authorisation --

local function isDojJob(jobName)
    if not jobName or not Config.DojJobs then return false end
    for _, name in ipairs(Config.DojJobs) do
        if name == jobName then return true end
    end
    return false
end

-- Last-resort boss check: read the player's CURRENT grade straight from
-- QBCore and cross-reference it against that job's OWN grade definition
-- (Shared.Jobs[jobName].grades[gradeKey].isboss) instead of trusting whatever
-- shape ps.isBoss()/ps.getJobData() hand back. This exists because on some
-- ps_lib/framework combinations the bridge's grade table doesn't carry the
-- 'isboss' field through, which silently locks bosses (e.g. Chief of Police,
-- grade 18) out of anything gated by CheckPermission even though their job
-- definition clearly marks that grade as boss.
local function isBossViaQBCore(source)
    local ok, QBCore = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if not ok or not QBCore or not QBCore.Functions then return false end

    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or not Player.PlayerData or not Player.PlayerData.job then return false end

    local job = Player.PlayerData.job
    -- QBCore's own Player.PlayerData.job.isboss is the most direct source of
    -- truth: it's computed by QBCore itself from the job's grade definition
    -- at login/job-change time, so it can't drift from what's actually
    -- configured even if other bridges mis-map the grade shape.
    if job.isboss == true then return true end

    local jobName = job.name
    local gradeKey = job.grade and (job.grade.level or job.grade.value) or nil
    if not jobName or gradeKey == nil then return false end

    local jobDef = QBCore.Shared and QBCore.Shared.Jobs and QBCore.Shared.Jobs[jobName]
    local gradeDef = jobDef and jobDef.grades and jobDef.grades[tostring(gradeKey)]
    return gradeDef ~= nil and gradeDef.isboss == true
end

function CheckAuth(source)
    -- Never feed an invalid/offline source into the framework bridge: some
    -- bridges index the player object without a nil-check and raise a non-string
    -- error ("attempt to index a nil value (local player)"). If that happens
    -- inside a NUI callback it never replies, and the UI hangs until it times
    -- out. Fail closed instead of crashing.
    if not source or (tonumber(source) or 0) <= 0 then
        return false
    end

    local ok, jobType, jobName = pcall(function()
        return ps.getJobType(source), ps.getJobName(source)
    end)
    if not ok then
        return false
    end

    ps.debug('Checking MDT Authorization')
    local dojCheck = isDojJob(jobName) or (Config.DojJobType and jobType == Config.DojJobType)
    if jobType ~= Config.PoliceJobType and jobType ~= Config.MedicalJobType and not dojCheck then
        ps.debug('Access Denied for ID: ' .. tostring(source) .. ', not an authorized job type')
        return false
    end

    -- Police (not EMS/DOJ) must be carrying their department-issued tablet
    if jobType == Config.PoliceJobType then
        local hasTablet = exports['qb-inventory']:HasItem(source, 'police_tablet')
        if not hasTablet then
            -- an on-duty officer whose duty kit did not issue the tablet (kit failed, full inventory earlier, item added after clock-in) gets one now
            local qbPlayer = exports['qb-core']:GetPlayer(source)
            local onDuty = qbPlayer and qbPlayer.PlayerData and qbPlayer.PlayerData.job and qbPlayer.PlayerData.job.onduty
            if onDuty then
                hasTablet = exports['qb-inventory']:AddItem(source, 'police_tablet', 1, false, {}, 'ps-mdt:autoissue')
            end
        end
        if not hasTablet then
            ps.debug('Access Denied for ID: ' .. tostring(source) .. ', missing police_tablet item')
            return false
        end
    end

    ps.debug('Access Granted for ID: ' .. tostring(source) .. ', job type: ' .. tostring(jobType))
    return true
end

-- Check if a player has a specific permission (by job + grade lookup)
function CheckPermission(source, permName)
    if not source or not permName then return false end

    -- Boss always has all permissions
    local bossExportResult = ps.isBoss and ps.isBoss(source)
    if Config.Debug then
        ps.debug(('[perm] source=%s permName=%s ps.isBoss()=%s'):format(tostring(source), tostring(permName), tostring(bossExportResult)))
    end
    if bossExportResult then return true end

    local jobData = ps.getJobData and ps.getJobData(source) or nil
    local isBoss = false
    local gradeValue = 0

    if Config.Debug then
        ps.debug(('[perm] source=%s jobData=%s'):format(tostring(source), json.encode(jobData or 'nil')))
    end

    if jobData and jobData.grade then
        if type(jobData.grade) == 'table' then
            gradeValue = jobData.grade.level or jobData.grade.grade or jobData.grade.rank or jobData.grade.value or jobData.grade.id or 0
            isBoss = jobData.grade.isboss == true or jobData.grade.isBoss == true or jobData.grade.boss == true
        else
            gradeValue = jobData.grade
        end
    end

    if not isBoss then
        isBoss = isBossViaQBCore(source)
    end

    if Config.Debug then
        ps.debug(('[perm] source=%s resolved gradeValue=%s isBoss=%s'):format(tostring(source), tostring(gradeValue), tostring(isBoss)))
    end

    if isBoss then return true end

    local jobName = ps.getJobName(source) or 'lspd'
    local gradeStr = tostring(gradeValue)

    -- Check database
    local row = MySQL.single.await('SELECT permissions FROM mdt_permission_roles WHERE job = ? AND grade = ?', { jobName, tonumber(gradeStr) })
    if row and row.permissions then
        local ok, decoded = pcall(json.decode, row.permissions)
        if ok and type(decoded) == 'table' then
            for _, p in ipairs(decoded) do
                if p == permName then return true end
            end
            -- Grade rows saved before 'applications_manage' existed can never contain it,
            -- so that one permission still falls back to the config defaults below.
            if permName ~= 'applications_manage' then return false end
        end
    end

    -- Check config defaults
    local defaults = Config and Config.PermissionDefaults and Config.PermissionDefaults[jobName]
    if defaults and defaults[gradeStr] then
        for _, p in ipairs(defaults[gradeStr]) do
            if p == permName then return true end
        end
    end

    return false
end

local function upsertProfileSession(src, action)
    if not src then return end
    local citizenid = ps.getIdentifier(src)
    if not citizenid then return end

    local fullName = ps.getPlayerName(src)
    local callsign = ps.getMetadata(src, 'callsign')
    local job = ps.getJobData and ps.getJobData(src) or nil
    local jobName = job and job.name or ps.getJobName(src)
    local jobGrade = job and job.grade and job.grade.name or ps.getJobGradeName(src)

    local ok, profileId = pcall(EnsureProfileData,
        citizenid,
        fullName,
        callsign,
        callsign,
        jobGrade,
        jobName
    )

    if not ok or not profileId then
        ps.warn('Failed to upsert profile session for ' .. tostring(citizenid) .. ': ' .. tostring(profileId))
        return
    end

    if action == 'login' then
        -- Wrap all login operations in a single transaction to prevent race conditions
        local okTx, errTx = pcall(MySQL.transaction.await, {
            {
                query = [[
                    UPDATE mdt_profile_sessions
                    SET logout_at = NOW()
                    WHERE profile_id = ? AND logout_at IS NULL
                ]],
                values = { profileId }
            },
            {
                query = [[
                    INSERT INTO mdt_profile_sessions (profile_id, citizenid, source, login_at)
                    VALUES (?, ?, ?, NOW())
                ]],
                values = { profileId, citizenid, src }
            },
            {
                query = 'UPDATE mdt_profiles SET last_login_at = NOW() WHERE id = ?',
                values = { profileId }
            },
        })
        if not okTx then
            ps.warn('Failed to create login session (transaction): ' .. tostring(errTx))
        end
    elseif action == 'logout' then
        local okTx, errTx = pcall(MySQL.transaction.await, {
            {
                query = [[
                    UPDATE mdt_profile_sessions
                    SET logout_at = NOW()
                    WHERE profile_id = ? AND logout_at IS NULL
                    ORDER BY id DESC
                    LIMIT 1
                ]],
                values = { profileId }
            },
            {
                query = 'UPDATE mdt_profiles SET last_logout_at = NOW() WHERE id = ?',
                values = { profileId }
            },
        })
        if not okTx then
            ps.warn('Failed to update logout session (transaction): ' .. tostring(errTx))
        end
    end
end

-- FiveManage log helper for duty logging
local function SendDutyLog(officerName, citizenid, action, jobName)
    if not FiveManageQueueLog then return end

    FiveManageQueueLog({
        action = action == 'login' and 'mdt_clock_in' or 'mdt_clock_out',
        category = 'duty',
        message = (action == 'login' and 'Clock In' or 'Clock Out') .. ': ' .. (officerName or 'Unknown'),
        metadata = {
            officer = officerName or 'Unknown',
            citizenid = citizenid or 'N/A',
            department = jobName or 'Unknown',
            time = os.date('%Y-%m-%d %H:%M:%S')
        }
    })
end

RegisterNetEvent('ps-mdt:server:trackLogin', function()
    local src = source
    upsertProfileSession(src, 'login')
    if ps.auditLog then
        ps.auditLog(src, 'mdt_login', 'profile', ps.getIdentifier(src), {})
    end
    -- FiveManage duty log
    local officerName = ps.getPlayerName(src) or 'Unknown'
    local citizenid = ps.getIdentifier(src) or 'N/A'
    local jobName = ps.getJobName(src) or 'Unknown'
    SendDutyLog(officerName, citizenid, 'login', jobName)
end)

RegisterNetEvent('ps-mdt:server:trackLogout', function()
    local src = source
    upsertProfileSession(src, 'logout')
    if ps.auditLog then
        ps.auditLog(src, 'mdt_logout', 'profile', ps.getIdentifier(src), {})
    end
    -- FiveManage duty log
    local officerName = ps.getPlayerName(src) or 'Unknown'
    local citizenid = ps.getIdentifier(src) or 'N/A'
    local jobName = ps.getJobName(src) or 'Unknown'
    SendDutyLog(officerName, citizenid, 'logout', jobName)
end)

AddEventHandler('playerDropped', function()
    local src = source
    upsertProfileSession(src, 'logout')
end)

ps.registerCallback('ps-mdt' .. ':server:checkAuth', function(source)
    local civAccess = Config.CivilianAccess and Config.CivilianAccess.enabled
    local isAuthed = CheckAuth(source)
    if isAuthed then
        return isAuthed
    end

    -- If not LEO/EMS but civilian access is enabled, return civilian flag
    if civAccess then
        return { isCivilian = true }
    end

    return false
end)

-- Get the current player's permissions based on their job + grade
ps.registerCallback('ps-mdt' .. ':server:getMyPermissions', function(source)
    local src = source
    if not CheckAuth(src) then return { permissions = {} } end

    local jobName = ps.getJobName(src) or 'lspd'
    local jobData = ps.getJobData and ps.getJobData(src) or nil
    local gradeValue = 0
    local isBoss = false

    if jobData and jobData.grade then
        if type(jobData.grade) == 'table' then
            gradeValue = jobData.grade.level or jobData.grade.grade or jobData.grade.rank or jobData.grade.value or jobData.grade.id or 0
            isBoss = jobData.grade.isboss == true or jobData.grade.isBoss == true or jobData.grade.boss == true
        else
            gradeValue = jobData.grade
        end
    end

    -- Boss gets all permissions
    if isBoss or (ps.isBoss and ps.isBoss(src)) or isBossViaQBCore(src) then
        local allPerms = (Config and Config.ManagementPermissions) or {}
        return { permissions = allPerms, isBoss = true }
    end

    local gradeStr = tostring(gradeValue)

    -- Check database for stored permissions
    local row = MySQL.single.await('SELECT permissions FROM mdt_permission_roles WHERE job = ? AND grade = ?', { jobName, tonumber(gradeStr) })
    if row and row.permissions then
        local ok, decoded = pcall(json.decode, row.permissions)
        if ok and type(decoded) == 'table' then
            -- Keep in step with CheckPermission: a saved row cannot hide the default 'applications_manage'.
            local d = Config and Config.PermissionDefaults and Config.PermissionDefaults[jobName]
            local grantsApps = false
            for _, p in ipairs((d and d[gradeStr]) or {}) do
                if p == 'applications_manage' then grantsApps = true break end
            end
            if grantsApps then
                local has = false
                for _, p in ipairs(decoded) do
                    if p == 'applications_manage' then has = true break end
                end
                if not has then decoded[#decoded + 1] = 'applications_manage' end
            end
            return { permissions = decoded, isBoss = false }
        end
    end

    -- Check config defaults
    local defaults = Config and Config.PermissionDefaults and Config.PermissionDefaults[jobName]
    if defaults and defaults[gradeStr] then
        return { permissions = defaults[gradeStr], isBoss = false }
    end

    -- No permissions found for this grade
    return { permissions = {}, isBoss = false }
end)