local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end)

-- Shared with server/admin.lua. `doors` is never reassigned, only cleared, so both files keep the same table.
DoorStore = { doors = {}, ready = false }
local doors = DoorStore.doors   -- [id] = door, includes the keypad code (never sent to clients)

local lastAction = {}  -- [source] = GetGameTimer() of the last accepted request, spam guard
local failures = {}    -- [source] = { [doorId] = { count = n, lockedUntil = os.time() } }

------------------------------------------------------------
-- Database
------------------------------------------------------------

local function setupDatabase()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_doors` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `name` VARCHAR(60) NOT NULL,
            `doors` LONGTEXT NOT NULL,
            `lock_type` VARCHAR(16) NOT NULL DEFAULT 'standard',
            `locked` TINYINT(1) NOT NULL DEFAULT 1,
            `access` LONGTEXT NOT NULL,
            `code` VARCHAR(8) DEFAULT NULL,
            `settings` LONGTEXT NOT NULL,
            `created_by` VARCHAR(50) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
end

local function decode(value, fallback)
    if type(value) ~= 'string' or value == '' then return fallback end
    local ok, result = pcall(json.decode, value)
    if ok and type(result) == 'table' then return result end
    return fallback
end

local function clamp(n, lo, hi)
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

--- Fills in defaults and clamps ranges, so a hand-edited row can never break the clients.
function DoorStore.NormalizeSettings(s, lockType)
    s = type(s) == 'table' and s or {}
    local relock = tonumber(s.autoLockSeconds)
    if relock == nil then relock = lockType == 'keypad' and Config.DefaultKeypadRelock or 0 end
    return {
        maxDistance = clamp(tonumber(s.maxDistance) or Config.DefaultMaxDistance, 1.0, 15.0),
        autoLockSeconds = math.floor(clamp(relock, 0, 3600)),
        slides = s.slides == true,
        garage = s.garage == true,
        onDutyOnly = s.onDutyOnly == true,
        alertJob = (type(s.alertJob) == 'string' and s.alertJob ~= '') and s.alertJob or nil,
    }
end

local function fromRow(row)
    local parts = {}
    for _, p in ipairs(decode(row.doors, {})) do
        local model, x, y, z = tonumber(p.model), tonumber(p.x), tonumber(p.y), tonumber(p.z)
        if model and x and y and z then
            parts[#parts + 1] = { model = math.floor(model), x = x, y = y, z = z, heading = tonumber(p.heading) or 0.0 }
        end
    end
    if #parts == 0 then return nil end

    local lockType = row.lock_type == 'keypad' and 'keypad' or 'standard'
    local code = (type(row.code) == 'string' and row.code ~= '') and row.code or nil
    return {
        id = tonumber(row.id),
        name = tostring(row.name or ('Door ' .. tostring(row.id))),
        parts = parts,
        lockType = lockType,
        locked = row.locked == true or tonumber(row.locked) == 1,  -- oxmysql may hand TINYINT(1) back as a boolean
        access = decode(row.access, {}),
        code = code,
        settings = DoorStore.NormalizeSettings(decode(row.settings, {}), lockType),
        createdBy = row.created_by,
        relockToken = 0,
    }
end

--- What clients get: everything except the keypad code.
function DoorStore.Public(door)
    return {
        id = door.id,
        name = door.name,
        parts = door.parts,
        lockType = door.lockType,
        locked = door.locked,
        access = door.access,
        hasCode = door.code ~= nil,
        settings = door.settings,
    }
end

function DoorStore.List()
    local list = {}
    for _, door in pairs(doors) do list[#list + 1] = DoorStore.Public(door) end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function DoorStore.SyncAll(target)
    TriggerClientEvent('vbrp-doorlock:client:sync', target or -1, DoorStore.List())
end

--- Accepts a numeric id (or a numeric string) or a door name (case-insensitive).
function DoorStore.Find(nameOrId)
    local id = tonumber(nameOrId)
    if id and doors[id] then return doors[id] end
    if type(nameOrId) ~= 'string' then return nil end
    local wanted, found = nameOrId:lower(), nil
    for _, door in pairs(doors) do
        if door.name:lower() == wanted and (not found or door.id < found.id) then found = door end
    end
    return found
end

------------------------------------------------------------
-- Lock state
------------------------------------------------------------

local function scheduleRelock(door)
    local seconds = door.settings.autoLockSeconds
    if door.locked or seconds <= 0 then return end
    local token = door.relockToken
    SetTimeout(seconds * 1000, function()
        -- a newer lock change or an admin edit (new table) cancels this timer
        if doors[door.id] == door and door.relockToken == token and not door.locked then
            DoorStore.SetLocked(door, true)
        end
    end)
end

function DoorStore.SetLocked(door, locked)
    locked = locked == true
    door.relockToken = (door.relockToken or 0) + 1
    if door.locked ~= locked then
        door.locked = locked
        MySQL.update('UPDATE `vbrp_doors` SET `locked` = ? WHERE `id` = ?', { locked and 1 or 0, door.id })
        TriggerClientEvent('vbrp-doorlock:client:setState', -1, door.id, locked)
    end
    -- re-arming on an already unlocked door is intended: a correct code restarts the relock countdown
    scheduleRelock(door)
end

--- Replaces (or adds) one door from its database row and re-arms its relock timer.
function DoorStore.Reload(id)
    local row = MySQL.single.await('SELECT * FROM `vbrp_doors` WHERE `id` = ?', { id })
    local door = row and fromRow(row)
    doors[id] = door
    if door then scheduleRelock(door) end
    return door
end

function DoorStore.Remove(id)
    doors[id] = nil
end

local function loadDoors()
    for k in pairs(doors) do doors[k] = nil end
    local rows = MySQL.query.await('SELECT * FROM `vbrp_doors`') or {}
    for _, row in ipairs(rows) do
        local door = fromRow(row)
        if door then
            doors[door.id] = door
            -- a door that auto relocks should not come back open after a restart
            if not door.locked and door.settings.autoLockSeconds > 0 then DoorStore.SetLocked(door, true) end
        else
            print(('[vbrp-doorlock] door %s has no valid parts and was skipped'):format(tostring(row.id)))
        end
    end
end

CreateThread(function()
    setupDatabase()
    loadDoors()
    DoorStore.ready = true
    local count = 0
    for _ in pairs(doors) do count = count + 1 end
    print(('[vbrp-doorlock] %d door(s) loaded'):format(count))
    DoorStore.SyncAll()
end)

QBCore.Functions.CreateCallback('vbrp-doorlock:server:getDoors', function(_, cb)
    local waited = 0
    while not DoorStore.ready and waited < 15000 do
        Wait(250)
        waited = waited + 250
    end
    cb(DoorStore.List())
end)

------------------------------------------------------------
-- Player requests
------------------------------------------------------------

local function notify(src, message, kind)
    TriggerClientEvent('QBCore:Notify', src, message, kind or 'primary')
end
DoorStore.Notify = notify

local function itemChecker(Player)
    return function(name)
        local ok, item = pcall(Player.Functions.GetItemByName, name)
        return ok and type(item) == 'table' and (tonumber(item.amount) or tonumber(item.count) or 0) > 0
    end
end

local function isAuthorised(door, Player)
    return Doors.HasAccess(door, Player.PlayerData, itemChecker(Player))
end

--- Shared checks for every request: a real player, a real door, not spamming, standing at the door.
local function validateRequest(src, doorId)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil, nil, 'invalid' end
    local door = doors[tonumber(doorId) or -1]
    if not door then return nil, nil, 'invalid' end

    local now = GetGameTimer()
    if lastAction[src] and (now - lastAction[src]) < Config.ActionCooldownMs then return nil, nil, 'slow' end
    lastAction[src] = now

    local ped = GetPlayerPed(src)
    if ped == 0 then return nil, nil, 'invalid' end
    if Doors.Distance(door, GetEntityCoords(ped)) > door.settings.maxDistance + Config.DistanceMargin then
        return nil, nil, 'far'
    end
    return Player, door
end

RegisterNetEvent('vbrp-doorlock:server:toggle', function(doorId)
    local src = source
    local Player, door, err = validateRequest(src, doorId)
    if not Player then
        if err == 'far' then notify(src, 'You are too far from the door.', 'error') end
        return
    end

    local authorised = isAuthorised(door, Player)
    if door.lockType == 'keypad' then
        -- anyone at an open keypad door may shut it; opening it needs the code, or access with bypass
        if door.locked and not (authorised and door.access.bypass == true) then
            return notify(src, 'Enter the code on the keypad.', 'error')
        end
    elseif not authorised then
        return notify(src, 'You do not have the keys to this door.', 'error')
    end

    DoorStore.SetLocked(door, not door.locked)
end)

local function alertJob(door, src)
    local jobType = door.settings.alertJob
    if not jobType then return end
    local coords = GetEntityCoords(GetPlayerPed(src))
    local text = ('Repeated wrong codes on the keypad at %s'):format(door.name)
    -- police:server:policeAlert reads the coords from `source`, which is not a player when the server
    -- triggers it, so the alert would land at 0,0,0. Sending the same client event qb-policejob uses
    -- keeps the real location; if qb-policejob is not running, a plain notify is sent instead.
    local policeJob = GetResourceState('qb-policejob') == 'started'
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local job = P.PlayerData and P.PlayerData.job
        if job and (job.type == jobType or job.name == jobType) and job.onduty then
            local target = P.PlayerData.source
            pcall(function()
                if policeJob then
                    TriggerClientEvent('police:client:policeAlert', target, coords, text)
                else
                    notify(target, text, 'error')
                end
            end)
        end
    end
end

QBCore.Functions.CreateCallback('vbrp-doorlock:server:tryCode', function(src, cb, doorId, code)
    if type(code) ~= 'string' or #code < 1 or #code > 8 or not code:match('^%d+$') then
        return cb({ ok = false, reason = 'invalid' })
    end
    local Player, door, err = validateRequest(src, doorId)
    if not Player then return cb({ ok = false, reason = err }) end
    if door.lockType ~= 'keypad' or not door.code then return cb({ ok = false, reason = 'invalid' }) end

    failures[src] = failures[src] or {}
    local record = failures[src][door.id] or { count = 0, lockedUntil = 0 }
    failures[src][door.id] = record

    local now = os.time()
    if record.lockedUntil > now then
        return cb({ ok = false, reason = 'lockout', seconds = record.lockedUntil - now })
    end

    if code == door.code then
        failures[src][door.id] = nil
        DoorStore.SetLocked(door, false)
        return cb({ ok = true, relock = door.settings.autoLockSeconds })
    end

    record.count = record.count + 1
    if record.count >= Config.MaxWrongCodes then
        record.count = 0
        record.lockedUntil = now + Config.LockoutSeconds
        alertJob(door, src)
        return cb({ ok = false, reason = 'lockout', seconds = Config.LockoutSeconds })
    end
    cb({ ok = false, reason = 'wrong', left = Config.MaxWrongCodes - record.count })
end)

AddEventHandler('playerDropped', function()
    lastAction[source] = nil
    failures[source] = nil
end)

------------------------------------------------------------
-- Exports for other resources (heists, jobs)
------------------------------------------------------------

--- Toggles a door, or sets it when `locked` is given. Returns true when the door exists.
exports('ToggleDoor', function(nameOrId, locked)
    local door = DoorStore.Find(nameOrId)
    if not door then return false end
    if locked == nil then locked = not door.locked end
    DoorStore.SetLocked(door, locked == true)
    return true
end)

exports('SetDoorLocked', function(nameOrId, locked)
    local door = DoorStore.Find(nameOrId)
    if not door then return false end
    DoorStore.SetLocked(door, locked == true)
    return true
end)

--- Public data only; the keypad code stays inside this resource.
exports('GetDoor', function(nameOrId)
    local door = DoorStore.Find(nameOrId)
    return door and DoorStore.Public(door) or nil
end)

exports('IsDoorLocked', function(nameOrId)
    local door = DoorStore.Find(nameOrId)
    if not door then return nil end
    return door.locked
end)
