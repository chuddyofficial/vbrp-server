-- Access control: five additive methods (everyone / ace / groups / jobs /
-- identifiers), always checked server-side. A player passes as soon as the
-- first enabled method says yes.

Access = {}

local function hasAce(src, perm)
    return IsPlayerAceAllowed(src, perm)
end

local function getJob(src)
    if Config.Framework == 'esx' and ESX then
        local xPlayer = ESX.GetPlayerFromId(src)
        if xPlayer and xPlayer.job then return xPlayer.job.name, xPlayer.job.grade or 0 end
    elseif Config.Framework == 'qb' and QBCore then
        local player = QBCore.Functions.GetPlayer(src)
        if player and player.PlayerData.job then
            local job = player.PlayerData.job
            return job.name, (job.grade and job.grade.level) or 0
        end
    elseif Config.Framework == 'qbx' then
        local ok, player = pcall(function() return exports.qbx_core:GetPlayer(src) end)
        if ok and player and player.PlayerData.job then
            local job = player.PlayerData.job
            return job.name, (job.grade and job.grade.level) or 0
        end
    end
    return nil, 0
end

local function inGroup(src, name)
    if hasAce(src, name) or hasAce(src, 'group.' .. name)
        or hasAce(src, 'qbcore.' .. name) or hasAce(src, 'qbx.' .. name) then
        return true
    end
    if Config.Framework == 'esx' and ESX then
        local xPlayer = ESX.GetPlayerFromId(src)
        if xPlayer and xPlayer.getGroup and xPlayer.getGroup() == name then return true end
    elseif Config.Framework == 'qb' and QBCore then
        local ok, res = pcall(function() return QBCore.Functions.HasPermission(src, name) end)
        if ok and res then return true end
    elseif Config.Framework == 'qbx' then
        local ok, res = pcall(function() return exports.qbx_core:HasPermission(src, name) end)
        if ok and res then return true end
    end
    return false
end

function Access.Check(src, kind)
    local cfg = Config.Access and Config.Access[kind]
    if not cfg then return kind == 'creator' end

    if cfg.everyone and cfg.everyone.enabled then return true end

    if cfg.ace and cfg.ace.enabled then
        for _, perm in ipairs(cfg.ace.permissions or {}) do
            if hasAce(src, perm) then return true end
        end
        if cfg.ace.acceptOwnerAces ~= false then
            for _, perm in ipairs(cfg.ace.ownerAces or { 'command', 'txadmin.everything', 'group.admin' }) do
                if hasAce(src, perm) then return true end
            end
        end
    end

    if cfg.groups and cfg.groups.enabled then
        for _, name in ipairs(cfg.groups.list or {}) do
            if inGroup(src, name) then return true end
        end
    end

    if cfg.jobs and cfg.jobs.enabled then
        local jobName, grade = getJob(src)
        if jobName and cfg.jobs.list and cfg.jobs.list[jobName] ~= nil then
            if grade >= (cfg.jobs.list[jobName] or 0) then return true end
        end
    end

    if cfg.identifiers and cfg.identifiers.enabled then
        for i = 0, GetNumPlayerIdentifiers(src) - 1 do
            local id = GetPlayerIdentifier(src, i)
            for _, want in ipairs(cfg.identifiers.list or {}) do
                if id == want then return true end
            end
        end
    end

    return false
end
