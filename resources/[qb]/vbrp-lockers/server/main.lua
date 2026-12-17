local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

local lockers = {}   -- [id] = definition, from config.lua and from the database
local lastOpen = {}  -- [source] = GetGameTimer() of the last accepted open, a basic spam guard

------------------------------------------------------------
-- Loading
------------------------------------------------------------

local function setupDatabase()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_lockers` (
            `id` VARCHAR(32) NOT NULL,
            `label` VARCHAR(60) NOT NULL,
            `x` FLOAT NOT NULL,
            `y` FLOAT NOT NULL,
            `z` FLOAT NOT NULL,
            `heading` FLOAT NOT NULL DEFAULT 0,
            `storage` ENUM('personal','shared') NOT NULL DEFAULT 'personal',
            `slots` INT NOT NULL,
            `weight` INT NOT NULL,
            `access` TEXT NOT NULL,
            `on_duty_only` TINYINT(1) NOT NULL DEFAULT 0,
            `outfits` TINYINT(1) NOT NULL DEFAULT 0,
            `created_by` VARCHAR(50) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
end

local function loadLockers()
    lockers = {}

    for _, def in ipairs(Config.Lockers) do
        lockers[def.id] = {
            id = def.id,
            label = def.label,
            coords = def.coords,
            storage = def.storage,
            slots = def.slots or Config.DefaultSlots,
            weight = def.weight or Config.DefaultWeight,
            access = def.access,
            onDutyOnly = def.onDutyOnly == true,
            outfits = def.outfits == true,
            source = 'config',
        }
    end

    local rows = MySQL.query.await('SELECT * FROM vbrp_lockers') or {}
    for _, row in ipairs(rows) do
        local ok, access = pcall(json.decode, row.access)
        if ok and type(access) == 'table' and not lockers[row.id] then
            lockers[row.id] = {
                id = row.id,
                label = row.label,
                coords = vector4(row.x, row.y, row.z, row.heading),
                storage = row.storage,
                slots = row.slots,
                weight = row.weight,
                access = access,
                onDutyOnly = row.on_duty_only == 1 or row.on_duty_only == true,
                outfits = row.outfits == 1 or row.outfits == true,
                source = 'database',
            }
        end
    end
end

--- What clients need to draw the interaction and hide options the player cannot use.
--- The server still checks access on every open.
local function publicList()
    local list = {}
    for _, locker in pairs(lockers) do
        list[#list + 1] = {
            id = locker.id,
            label = locker.label,
            coords = { x = locker.coords.x, y = locker.coords.y, z = locker.coords.z, w = locker.coords.w },
            storage = locker.storage,
            access = locker.access,
            onDutyOnly = locker.onDutyOnly,
            outfits = locker.outfits,
        }
    end
    return list
end

local function syncClients()
    TriggerClientEvent('vbrp-lockers:client:sync', -1, publicList())
end

CreateThread(function()
    setupDatabase()
    loadLockers()
    local count = 0
    for _ in pairs(lockers) do count = count + 1 end
    print(('[vbrp-lockers] %d locker(s) loaded'):format(count))
    syncClients()
end)

QBCore.Functions.CreateCallback('vbrp-lockers:server:getLockers', function(_, cb)
    cb(publicList())
end)

------------------------------------------------------------
-- Opening
------------------------------------------------------------

RegisterNetEvent('vbrp-lockers:server:open', function(id)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(id) ~= 'string' then return end

    local now = GetGameTimer()
    if lastOpen[src] and (now - lastOpen[src]) < 1000 then return end
    lastOpen[src] = now

    local locker = lockers[id]
    if not locker then return end

    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    local c = locker.coords
    if #(GetEntityCoords(ped) - vector3(c.x, c.y, c.z)) > Config.OpenDistance then return end

    if not Lockers.HasAccess(locker, Player.PlayerData) then
        TriggerClientEvent('QBCore:Notify', src, 'You do not have access to this locker.', 'error')
        return
    end

    -- personal lockers are one stash per member, shared lockers are one stash for everyone with access
    local stashId, label
    if locker.storage == 'personal' then
        stashId = ('locker_%s_%s'):format(locker.id, Player.PlayerData.citizenid)
        label = locker.label .. ' (Personal)'
    else
        stashId = ('locker_%s'):format(locker.id)
        label = locker.label
    end

    exports['qb-inventory']:OpenInventory(src, stashId, { label = label, maxweight = locker.weight, slots = locker.slots })
end)

AddEventHandler('playerDropped', function()
    lastOpen[source] = nil
end)

------------------------------------------------------------
-- Staff commands
------------------------------------------------------------

local function notify(src, message, kind)
    TriggerClientEvent('QBCore:Notify', src, message, kind or 'primary')
end

--- Turns the "who" argument into an access table: `lspd` (a job), `type:leo` (a job type) or `gang:ballas`.
local function parseAccess(who, minGrade)
    local kind, name = who:match('^(%a+):(.+)$')
    if kind == 'type' then return { jobTypes = { [name] = minGrade } } end
    if kind == 'gang' then
        if not QBCore.Shared.Gangs[name] then return nil, ('Unknown gang "%s".'):format(name) end
        return { gangs = { [name] = minGrade } }
    end
    if not QBCore.Shared.Jobs[who] then return nil, ('Unknown job "%s". Use type:<jobtype> for a job type.'):format(who) end
    return { jobs = { [who] = minGrade } }
end

QBCore.Commands.Add('addlocker', 'Create a locker where you stand (Admin Only)', {
    { name = 'id', help = 'Unique name: letters, digits, underscore' },
    { name = 'storage', help = 'personal or shared' },
    { name = 'who', help = 'job name, type:<jobtype> or gang:<gang>' },
    { name = 'mingrade', help = 'Minimum grade level' },
    { name = 'label', help = 'Display name (optional)' },
}, true, function(source, args)
    local id, storage, who = args[1], args[2], args[3]
    local minGrade = math.floor(tonumber(args[4]) or -1)

    if type(id) ~= 'string' or #id > 32 or not id:match('^[%w_]+$') then return notify(source, 'The id must be letters, digits or underscores (max 32).', 'error') end
    if lockers[id] then return notify(source, 'A locker with that id already exists.', 'error') end
    if storage ~= 'personal' and storage ~= 'shared' then return notify(source, 'Storage must be personal or shared.', 'error') end
    if minGrade < 0 then return notify(source, 'The minimum grade must be 0 or higher.', 'error') end

    local access, err = parseAccess(who or '', minGrade)
    if not access then return notify(source, err, 'error') end

    local labelParts = {}
    for i = 5, #args do labelParts[#labelParts + 1] = args[i] end
    local label = #labelParts > 0 and table.concat(labelParts, ' '):sub(1, 60) or id

    local ped = GetPlayerPed(source)
    local pos, heading = GetEntityCoords(ped), GetEntityHeading(ped)
    local Player = QBCore.Functions.GetPlayer(source)

    MySQL.insert.await('INSERT INTO vbrp_lockers (id, label, x, y, z, heading, storage, slots, weight, access, outfits, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { id, label, pos.x, pos.y, pos.z, heading, storage, Config.DefaultSlots, Config.DefaultWeight, json.encode(access), 0, Player and Player.PlayerData.citizenid or 'console' })

    loadLockers()
    syncClients()
    notify(source, ('Locker "%s" created here.'):format(id), 'success')
end, 'admin')

QBCore.Commands.Add('removelocker', 'Remove a locker created in game (Admin Only)', {
    { name = 'id', help = 'Locker id' },
}, true, function(source, args)
    local locker = lockers[args[1] or '']
    if not locker then return notify(source, 'No locker with that id.', 'error') end
    if locker.source ~= 'database' then return notify(source, 'That locker is defined in config.lua; edit it there.', 'error') end

    MySQL.query.await('DELETE FROM vbrp_lockers WHERE id = ?', { locker.id })
    loadLockers()
    syncClients()
    notify(source, ('Locker "%s" removed. Its stored items are kept in the stash and return if you recreate the same id.'):format(locker.id), 'success')
end, 'admin')

QBCore.Commands.Add('listlockers', 'List all lockers (Admin Only)', {}, false, function(source)
    local ids = {}
    for id, locker in pairs(lockers) do ids[#ids + 1] = ('%s (%s)'):format(id, locker.source) end
    table.sort(ids)
    notify(source, #ids > 0 and table.concat(ids, ', ') or 'No lockers.', 'primary')
end, 'admin')
