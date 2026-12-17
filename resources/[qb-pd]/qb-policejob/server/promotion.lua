-- Promotion/demotion request workflow: any officer above Cadet can request a
-- rank change for a subordinate; only isboss-level command staff can approve.
-- Requests are queued in-memory (cleared on restart) and logged to mdt_reports
-- once resolved so there's a permanent record either way.

local PendingRequests = {} -- id -> { requesterCid, targetCitizenId, targetSource, direction, reason }
local nextRequestId = 1

local function getGradeLevels()
    local jobData = QBCore.Shared.Jobs['lspd']
    return jobData and jobData.grades or {}
end

RegisterNetEvent('qb-policejob:server:requestRankChange', function(targetServerId, direction, reason)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return end

    if direction ~= 'promote' and direction ~= 'demote' then return end
    reason = type(reason) == 'string' and reason:sub(1, 300) or ''

    local Target = QBCore.Functions.GetPlayer(tonumber(targetServerId))
    if not Target then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_online'), 'error')
        return
    end
    if Target.PlayerData.job.type ~= 'leo' then return end
    -- cap queued requests per requester so the pending list cannot be flooded
    local queued = 0
    for _, req in pairs(PendingRequests) do
        if req.requesterCid == Player.PlayerData.citizenid then queued = queued + 1 end
    end
    if queued >= 5 then return end
    if Target.PlayerData.job.grade.level >= Player.PlayerData.job.grade.level and not Player.PlayerData.job.isboss then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.rank_too_low'), 'error')
        return
    end

    local id = nextRequestId
    nextRequestId += 1
    PendingRequests[id] = {
        requesterName = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname,
        requesterCid = Player.PlayerData.citizenid,
        targetName = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname,
        targetCitizenId = Target.PlayerData.citizenid,
        targetCurrentGrade = Target.PlayerData.job.grade.level,
        direction = direction, -- 'promote' or 'demote'
        reason = reason or '',
    }

    -- Notify all on-duty command staff (isboss) of the pending request.
    for _, Boss in pairs(QBCore.Functions.GetQBPlayers()) do
        if Boss.PlayerData.job.type == 'leo' and Boss.PlayerData.job.onduty and Boss.PlayerData.job.isboss then
            TriggerClientEvent('QBCore:Notify', Boss.PlayerData.source, Lang:t('info.rank_request_pending', { value = PendingRequests[id].targetName }), 'primary', 8000)
        end
    end
    TriggerClientEvent('QBCore:Notify', src, Lang:t('info.rank_request_submitted'), 'success')
end)

QBCore.Functions.CreateCallback('qb-policejob:server:getPendingRankRequests', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or not Player.PlayerData.job.isboss then return cb({}) end

    local list = {}
    for id, req in pairs(PendingRequests) do
        list[#list + 1] = {
            id = id,
            requesterName = req.requesterName,
            targetName = req.targetName,
            direction = req.direction,
            reason = req.reason,
        }
    end
    cb(list)
end)

RegisterNetEvent('qb-policejob:server:resolveRankRequest', function(requestId, approved)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not Player.PlayerData.job.isboss or Player.PlayerData.job.type ~= 'leo' then return end

    local req = PendingRequests[tonumber(requestId)]
    if not req then return end
    PendingRequests[tonumber(requestId)] = nil

    local resolverName = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname

    if not approved then
        MySQL.insert(
            'INSERT INTO mdt_reports (title, type, contentplaintext, author, authorplaintext) VALUES (?, ?, ?, ?, ?)',
            { 'Rank Change Denied', 'Incident Report',
              ('%s requested a %s for %s (reason: %s). Denied by %s.'):format(req.requesterName, req.direction, req.targetName, req.reason, resolverName),
              Player.PlayerData.citizenid, resolverName })
        return
    end

    local grades = getGradeLevels()
    local newGrade = req.direction == 'promote' and (req.targetCurrentGrade + 1) or (req.targetCurrentGrade - 1)
    if not grades[tostring(newGrade)] then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.no_such_grade'), 'error')
        return
    end

    local Target = QBCore.Functions.GetPlayerByCitizenId(req.targetCitizenId)
    if Target then
        Target.Functions.SetJob('lspd', newGrade)
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('info.rank_changed', { value = grades[tostring(newGrade)].name }), 'success')
    else
        -- Offline rank change: update the stored job JSON directly.
        MySQL.update('UPDATE players SET job = JSON_SET(job, "$.grade.level", ?, "$.grade.name", ?) WHERE citizenid = ?',
            { newGrade, grades[tostring(newGrade)].name, req.targetCitizenId })
    end

    MySQL.insert(
        'INSERT INTO mdt_reports (title, type, contentplaintext, author, authorplaintext) VALUES (?, ?, ?, ?, ?)',
        { 'Rank Change Approved', 'Incident Report',
          ('%s requested a %s for %s (reason: %s). Approved by %s. New rank: %s.'):format(req.requesterName, req.direction, req.targetName, req.reason, resolverName, grades[tostring(newGrade)].name),
          Player.PlayerData.citizenid, resolverName })
end)
