-- ═══════════════════════════════════════════
--  PERSISTENCE
-- ═══════════════════════════════════════════
-- No-op stubs first, so the rest of the resource can call these whether or not the database is enabled
-- (they used to be undefined when Config.UseDatabase = false, which crashed every successful unscrew).
function Persistence_BumpStat() end
function Persistence_AddXp() end
function Persistence_GetStats(_, cb) cb({ hydrants_opened = 0, liters_drunk = 0, bursts_caused = 0, xp = 0 }) end
function Persistence_Flush() end

if not Config.UseDatabase then return end

-- Additive only: the same schema as sql/cs-hydrant.sql, created if missing so a fresh server works without
-- importing the file by hand. Existing tables/rows are never altered.
local SCHEMA = {
    [[CREATE TABLE IF NOT EXISTS `cs_hydrants` (
        `coords_key` VARCHAR(64) NOT NULL PRIMARY KEY,
        `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,
        `district_id` VARCHAR(32) NOT NULL DEFAULT 'default',
        `state` VARCHAR(16) NOT NULL DEFAULT 'Closed',
        `pressure` FLOAT NOT NULL DEFAULT 100,
        `quality` FLOAT NOT NULL DEFAULT 100,
        `locked_by` VARCHAR(64) DEFAULT NULL,
        `opened_by` VARCHAR(64) DEFAULT NULL,
        `opened_at` BIGINT DEFAULT NULL,
        `updated_at` BIGINT NOT NULL DEFAULT 0
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `cs_hydrant_districts` (
        `district_id` VARCHAR(32) NOT NULL PRIMARY KEY,
        `supply_pressure` FLOAT NOT NULL DEFAULT 100,
        `outage` TINYINT(1) NOT NULL DEFAULT 0,
        `updated_at` BIGINT NOT NULL DEFAULT 0
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `cs_hydrant_stats` (
        `citizenid` VARCHAR(64) NOT NULL PRIMARY KEY,
        `hydrants_opened` INT NOT NULL DEFAULT 0,
        `liters_drunk` INT NOT NULL DEFAULT 0,
        `bursts_caused` INT NOT NULL DEFAULT 0,
        `xp` INT NOT NULL DEFAULT 0
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
}

local STAT_COLUMNS = { hydrants_opened = true, liters_drunk = true, bursts_caused = true }

local function ensureSchema()
    for _, sql in ipairs(SCHEMA) do
        local ok, err = pcall(MySQL.query.await, sql, {})
        if not ok then
            print(("^1[cs-hydrant] schema check failed: %s^0"):format(tostring(err)))
        end
    end
end

local function loadHydrants()
    local rows = MySQL.query.await('SELECT * FROM cs_hydrants', {})
    if not rows then return end

    local nowMs = GetGameTimer()
    for _, row in ipairs(rows) do
        local coords = vector3(row.x + 0.0, row.y + 0.0, row.z + 0.0)
        local state = row.state
        if not HydrantState[state] then state = HydrantState.Closed end

        local district = Config.UseDistrictSupply and Districts_Resolve(coords) or Config.DefaultDistrict -- re-resolve: districts may have been edited since the row was saved
        local opened = state == HydrantState.Open or state == HydrantState.Jammed
        local hydrant = {
            coords = coords,
            key = row.coords_key,
            districtId = district.id,
            state = state,
            pressure = row.pressure,
            quality = row.quality,
            lockedBy = (row.locked_by ~= nil and row.locked_by ~= '') and row.locked_by or nil,
            openedBy = (row.opened_by ~= nil and row.opened_by ~= '') and row.opened_by or nil,
            -- opened_at was a GetGameTimer() value of the previous server run, meaningless now.
            -- Restart the open timer so persisted open hydrants still auto-close.
            openedAt = opened and nowMs or nil,
            dirty = false,
            rev = 1,
        }
        if state == HydrantState.Burst or state == HydrantState.Jammed then
            hydrant.brokenAt = nowMs
        end
        State_Register(hydrant)
    end

    print(("^2[cs-hydrant] Loaded %d persisted hydrant(s)^0"):format(#rows))
end

local function loadDistricts()
    local rows = MySQL.query.await('SELECT * FROM cs_hydrant_districts', {})
    if not rows then return end

    for _, row in ipairs(rows) do
        DistrictSupply[row.district_id] = {
            pressure = row.supply_pressure,
            outage = row.outage == 1,
            load = 0,
        }
    end
end

local function saveDirtyHydrants()
    local toSave = {}
    for _, hydrant in pairs(Hydrants) do
        if hydrant.dirty then
            toSave[#toSave + 1] = hydrant
            hydrant.dirty = false
        end
    end

    if #toSave == 0 then return end

    local queries = {}
    for _, h in ipairs(toSave) do
        queries[#queries + 1] = {
            query = [[
                INSERT INTO cs_hydrants (coords_key, x, y, z, district_id, state, pressure, quality, locked_by, opened_by, opened_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON DUPLICATE KEY UPDATE
                    state = VALUES(state), pressure = VALUES(pressure), quality = VALUES(quality),
                    district_id = VALUES(district_id),
                    locked_by = VALUES(locked_by), opened_by = VALUES(opened_by), opened_at = VALUES(opened_at),
                    updated_at = VALUES(updated_at)
            ]],
            values = {
                h.key, h.coords.x, h.coords.y, h.coords.z, h.districtId, h.state,
                -- no nil inside the array (a table with holes does not survive the trip to oxmysql): '' / 0 stand in for NULL
                h.pressure, h.quality, h.lockedBy or '', h.openedBy or '', h.openedAt or 0, os.time(),
            },
        }
    end

    local ok, result = pcall(MySQL.transaction.await, queries)
    if not ok or result == false then
        -- keep the rows dirty so the next interval retries instead of silently losing the change
        for _, h in ipairs(toSave) do h.dirty = true end
        print(("^1[cs-hydrant] saving %d hydrant(s) failed: %s^0"):format(#toSave, tostring(ok and "transaction returned false" or result)))
    end
end

local function saveDistricts()
    for districtId, supply in pairs(DistrictSupply) do
        MySQL.query([[
            INSERT INTO cs_hydrant_districts (district_id, supply_pressure, outage, updated_at)
            VALUES (?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE supply_pressure = VALUES(supply_pressure), outage = VALUES(outage), updated_at = VALUES(updated_at)
        ]], { districtId, supply.pressure, supply.outage and 1 or 0, os.time() })
    end
end

-- Fire-and-forget (async): these run inside net event handlers and must not block them on a DB round trip.
function Persistence_BumpStat(citizenid, column, amount)
    if not STAT_COLUMNS[column] then return end
    amount = amount or 1
    MySQL.query(([[
        INSERT INTO cs_hydrant_stats (citizenid, %s)
        VALUES (?, ?)
        ON DUPLICATE KEY UPDATE %s = %s + VALUES(%s)
    ]]):format(column, column, column, column), { citizenid, amount })
end

function Persistence_AddXp(citizenid, amount)
    MySQL.query([[
        INSERT INTO cs_hydrant_stats (citizenid, xp)
        VALUES (?, ?)
        ON DUPLICATE KEY UPDATE xp = xp + VALUES(xp)
    ]], { citizenid, amount })
end

function Persistence_GetStats(citizenid, cb)
    MySQL.query('SELECT * FROM cs_hydrant_stats WHERE citizenid = ?', { citizenid }, function(rows)
        cb(rows and rows[1] or { hydrants_opened = 0, liters_drunk = 0, bursts_caused = 0, xp = 0 })
    end)
end

function Persistence_Flush()
    saveDirtyHydrants()
    saveDistricts()
end

CreateThread(function()
    -- wait for oxmysql instead of a blind sleep
    local waited = 0
    while GetResourceState('oxmysql') ~= 'started' and waited < 30000 do
        Wait(250)
        waited = waited + 250
    end
    Wait(500)

    ensureSchema()
    local ok, err = pcall(function()
        loadHydrants()
        loadDistricts()
    end)
    if not ok then
        print(("^1[cs-hydrant] loading persisted state failed: %s^0"):format(tostring(err)))
    end
    State_MarkReady()
end)

CreateThread(function()
    while true do
        Wait(Config.PersistSaveInterval)
        if Hydrants_Ready then
            Persistence_Flush()
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Persistence_Flush()
end)
