Doors = {}

local function inList(list, value)
    if type(list) ~= 'table' or value == nil then return false end
    for _, v in pairs(list) do
        if v == value then return true end
    end
    return false
end

-- Door lists are often typed with the job names of other servers ('police', 'ambulance'); this server's jobs are lspd / ems / lsfd.
-- A door that lists the old name still opens for the matching job here.
local JOB_ALIASES = { police = 'lspd', ambulance = 'ems', fire = 'lsfd', fbi = 'fbi' }

local function jobGrade(jobs, name)
    if jobs[name] ~= nil then return jobs[name] end
    for listed, grade in pairs(jobs) do
        if JOB_ALIASES[listed] == name then return grade end
    end
    return nil
end

--- Whether a player may lock/unlock a door through its access list.
--- The client uses it only to pick the prompt text; the server is the one that enforces it.
---@param door table door with `access` and `settings`
---@param playerData table QBCore PlayerData
---@param hasItem fun(name: string): boolean|nil item check (server: inventory, client: PlayerData.items)
---@return boolean
function Doors.HasAccess(door, playerData, hasItem)
    local access = door.access
    if type(access) ~= 'table' or type(playerData) ~= 'table' then return false end
    local onDutyOnly = type(door.settings) == 'table' and door.settings.onDutyOnly == true

    local job = playerData.job
    if job and job.grade then
        local level = tonumber(job.grade.level) or 0
        local jobs, jobTypes = access.jobs, access.jobTypes
        local jobAllowed = (type(jobs) == 'table' and jobGrade(jobs, job.name) ~= nil and level >= (tonumber(jobGrade(jobs, job.name)) or 0))
            or (type(jobTypes) == 'table' and job.type ~= nil and jobTypes[job.type] ~= nil and level >= (tonumber(jobTypes[job.type]) or 0))
        -- on duty only applies to job access: a gang or a named citizen has no duty to be on
        if jobAllowed and (not onDutyOnly or job.onduty) then return true end
    end

    local gang = playerData.gang
    if gang and gang.grade and type(access.gangs) == 'table' and access.gangs[gang.name] ~= nil then
        if (tonumber(gang.grade.level) or 0) >= (tonumber(access.gangs[gang.name]) or 0) then return true end
    end

    if inList(access.citizenids, playerData.citizenid) then return true end

    if hasItem and type(access.items) == 'table' then
        for _, item in pairs(access.items) do
            if type(item) == 'string' and hasItem(item) then return true end
        end
    end

    return false
end

--- Smallest distance from a position to any part of a door.
---@param door table door with `parts` = { { x, y, z }, ... }
---@param pos vector3
---@return number
function Doors.Distance(door, pos)
    local best = math.huge
    for _, part in ipairs(door.parts or {}) do
        local d = #(pos - vector3(part.x, part.y, part.z))
        if d < best then best = d end
    end
    return best
end
