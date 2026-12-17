Lockers = {}

--- Whether a player may use a locker. Used by the client to decide which options to show and by the server,
--- which is the one that actually enforces it.
---@param locker table definition with an `access` table, see config.lua
---@param playerData table QBCore PlayerData
---@return boolean
function Lockers.HasAccess(locker, playerData)
    local access = locker.access
    if type(access) ~= 'table' or type(playerData) ~= 'table' then return false end

    local job = playerData.job
    if job and job.grade then
        local level = tonumber(job.grade.level) or 0
        local jobAllowed = (access.jobs and access.jobs[job.name] ~= nil and level >= access.jobs[job.name])
            or (access.jobTypes and job.type ~= nil and access.jobTypes[job.type] ~= nil and level >= access.jobTypes[job.type])
        if jobAllowed and (not locker.onDutyOnly or job.onduty) then return true end
    end

    local gang = playerData.gang
    if gang and gang.grade and access.gangs and access.gangs[gang.name] ~= nil then
        if (tonumber(gang.grade.level) or 0) >= access.gangs[gang.name] then return true end
    end

    return false
end
