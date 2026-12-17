-- ============================================================================
--  vbrp-careers  -  server / progression core
--  Exports: RegisterCareer, AddXP, GetProgress, GetPayMult
--  Event:   vbrp-careers:server:ready  (fired once the database table exists; registering before or after is fine)
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

Careers = Careers or {}

local Defs     = {}   -- [key] = { key, label, job, levels = { { xp, title, payMult, grade }, ... } }
local DefOrder = {}   -- registration order, for /careers
local Cache    = {}   -- [src] = { cid = string, xp = { [key] = number }, dirty = { [key] = true }, loadedAt }
local dbReady  = false

local function dbg(...)
    if Config.Debug then print('^3[vbrp-careers]^0', ...) end
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function notify(src, msg, nType, ms)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', ms or 6000)
end
Careers.Notify = notify

-- ---------------------------------------------------------------------------
--  Definition handling
-- ---------------------------------------------------------------------------
local function levelOf(def, xp)
    local idx = 1
    for i = 1, #def.levels do
        if xp >= def.levels[i].xp then idx = i else break end
    end
    return idx
end

local function validateDef(key, def)
    if type(key) ~= 'string' or key == '' or #key > 50 then return nil, 'key must be a non-empty string (max 50)' end
    if type(def) ~= 'table' then return nil, 'definition must be a table' end
    if type(def.levels) ~= 'table' or #def.levels < 1 then return nil, 'levels must be a non-empty list' end

    local clean = { key = key, label = tostring(def.label or key), job = def.job, levels = {} }
    local last = -1
    for i, lv in ipairs(def.levels) do
        local xp = tonumber(lv.xp)
        if not xp or xp < 0 or xp <= last then return nil, ('level %d: xp must be ascending'):format(i) end
        last = xp
        clean.levels[i] = {
            xp      = math.floor(xp),
            title   = tostring(lv.title or ('Level ' .. i)),
            payMult = tonumber(lv.payMult) or 1.0,
            grade   = lv.grade ~= nil and tonumber(lv.grade) or nil,
        }
    end
    return clean
end

-- exports('RegisterCareer', function(key, def) ... end)
function Careers.RegisterCareer(key, def)
    local clean, err = validateDef(key, def)
    if not clean then
        print(('^1[vbrp-careers] RegisterCareer(%s) rejected: %s^0'):format(tostring(key), tostring(err)))
        return false
    end
    if not Defs[key] then DefOrder[#DefOrder + 1] = key end
    Defs[key] = clean
    dbg('registered career', key, #clean.levels, 'levels')
    return true
end

-- ---------------------------------------------------------------------------
--  Persistence
-- ---------------------------------------------------------------------------
local function loadFor(src)
    if Cache[src] then return Cache[src] end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    local cid = Player.PlayerData.citizenid
    local entry = { cid = cid, xp = {}, dirty = {}, loadedAt = os.time() }

    if dbReady then
        local rows = MySQL.query.await('SELECT career, xp FROM vbrp_career_progress WHERE citizenid = ?', { cid }) or {}
        for _, row in ipairs(rows) do entry.xp[row.career] = tonumber(row.xp) or 0 end
    end
    if Cache[src] then return Cache[src] end -- another thread finished loading while we waited on the database
    Cache[src] = entry
    return entry
end

local function flush(src, sync)
    local entry = Cache[src]
    if not entry then return end
    for key in pairs(entry.dirty) do
        local xp = entry.xp[key] or 0
        entry.dirty[key] = nil
        local sql = 'INSERT INTO vbrp_career_progress (citizenid, career, xp) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE xp = VALUES(xp)'
        if sync then
            MySQL.query.await(sql, { entry.cid, key, xp })
        else
            MySQL.query(sql, { entry.cid, key, xp })
        end
    end
end

local function flushAll(sync)
    for src in pairs(Cache) do flush(src, sync) end
end

AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local src = Player and Player.PlayerData and Player.PlayerData.source
    if not src then return end
    Cache[src] = nil
    CreateThread(function() loadFor(src) end)
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    flush(src, false)
    Cache[src] = nil
    TriggerEvent('vbrp-careers:internal:playerGone', src)
end)

AddEventHandler('playerDropped', function()
    local src = source
    flush(src, false)
    Cache[src] = nil
    TriggerEvent('vbrp-careers:internal:playerGone', src)
end)

CreateThread(function()
    while true do
        Wait(Config.SaveIntervalSeconds * 1000)
        flushAll(false)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    flushAll(true)
end)

-- ---------------------------------------------------------------------------
--  Promotion
-- ---------------------------------------------------------------------------
local function promote(src, def, levelIdx)
    if not Config.AutoPromote or not def.job then return end
    local lv = def.levels[levelIdx]
    if not lv or lv.grade == nil then return end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    local job = Player.PlayerData.job
    if not job or job.name ~= def.job then return end

    local current = tonumber(job.grade and job.grade.level) or 0
    if lv.grade <= current then return end

    -- the grade must exist in shared/jobs.lua (jobs_patch.lua not merged yet = no promotion, no error)
    local jobData = QBCore.Shared.Jobs[def.job]
    if not (jobData and jobData.grades and jobData.grades[tostring(lv.grade)]) then
        dbg('grade', lv.grade, 'missing for job', def.job)
        return
    end

    local wasOnDuty = job.onduty
    if Player.Functions.SetJob(def.job, tostring(lv.grade)) then
        Player.Functions.SetJobDuty(wasOnDuty and true or false)
        local g = jobData.grades[tostring(lv.grade)]
        notify(src, ('Promoted to %s.'):format(g.name or ('grade ' .. lv.grade)), 'success', 8000)
    end
end

-- Called when a worker clocks in so someone who already has the XP but joined the job later gets the grade.
function Careers.EnsureGrade(src, key)
    local def = Defs[key]
    local entry = loadFor(src)
    if not def or not entry then return end
    promote(src, def, levelOf(def, entry.xp[key] or 0))
end

-- ---------------------------------------------------------------------------
--  Exports
-- ---------------------------------------------------------------------------
-- exports('AddXP', function(src, key, amount) -> newXp, newLevel, leveledUp
function Careers.AddXP(src, key, amount)
    local def = Defs[key]
    if not def then return nil end
    src = tonumber(src)
    amount = tonumber(amount)
    if not src or not amount or amount ~= amount then return nil end
    local entry = loadFor(src)
    if not entry then return nil end

    amount = clamp(math.floor(amount), -Config.MaxXpPerCall, Config.MaxXpPerCall)
    local old = entry.xp[key] or 0
    local oldLevel = levelOf(def, old)
    local new = old + amount
    if new < 0 then new = 0 end
    if amount < 0 and not Config.AllowDelevel then
        new = math.max(new, math.min(old, def.levels[oldLevel].xp))
    end

    entry.xp[key] = new
    entry.dirty[key] = true
    local newLevel = levelOf(def, new)
    local leveledUp = newLevel > oldLevel

    if leveledUp then
        local lv = def.levels[newLevel]
        notify(src, ('%s: you reached level %d, %s.'):format(def.label, newLevel, lv.title), 'success', 9000)
        promote(src, def, newLevel)
    end
    return new, newLevel, leveledUp
end

-- exports('GetProgress', function(src, key) -> { xp, level, title, nextXp, payMult }
function Careers.GetProgress(src, key)
    local def = Defs[key]
    if not def then return nil end
    local entry = loadFor(tonumber(src))
    if not entry then return nil end
    local xp = entry.xp[key] or 0
    local level = levelOf(def, xp)
    local lv = def.levels[level]
    local nextLv = def.levels[level + 1]
    return { xp = xp, level = level, title = lv.title, nextXp = nextLv and nextLv.xp or nil, payMult = lv.payMult }
end

-- exports('GetPayMult', function(src, key) -> number (1.0 when unknown)
function Careers.GetPayMult(src, key)
    local p = Careers.GetProgress(src, key)
    return p and p.payMult or 1.0
end

function Careers.GetDef(key) return Defs[key] end

exports('RegisterCareer', function(key, def) return Careers.RegisterCareer(key, def) end)
exports('AddXP', function(src, key, amount) return Careers.AddXP(src, key, amount) end)
exports('GetProgress', function(src, key) return Careers.GetProgress(src, key) end)
exports('GetPayMult', function(src, key) return Careers.GetPayMult(src, key) end)

-- ---------------------------------------------------------------------------
--  /careers panel data
-- ---------------------------------------------------------------------------
local lastPanel = {}

QBCore.Functions.CreateCallback('vbrp-careers:cb:progress', function(src, cb)
    local now = GetGameTimer()
    if lastPanel[src] and now - lastPanel[src] < 1000 then return cb({}) end
    lastPanel[src] = now

    local list = {}
    for _, key in ipairs(DefOrder) do
        local def = Defs[key]
        local p = Careers.GetProgress(src, key)
        if p then
            local levels = {}
            for i, lv in ipairs(def.levels) do
                levels[i] = { xp = lv.xp, title = lv.title, payMult = lv.payMult }
            end
            local floorXp = def.levels[p.level].xp
            local pct = 100
            if p.nextXp then pct = math.floor((p.xp - floorXp) / math.max(1, p.nextXp - floorXp) * 100) end
            list[#list + 1] = {
                key = key, label = def.label, job = def.job, xp = p.xp, level = p.level, title = p.title,
                nextXp = p.nextXp, payMult = p.payMult, pct = clamp(pct, 0, 100), levels = levels,
            }
        end
    end
    cb(list)
end)

AddEventHandler('playerDropped', function() lastPanel[source] = nil end)

-- ---------------------------------------------------------------------------
--  Start up
-- ---------------------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_career_progress` (
            `citizenid`  VARCHAR(50) NOT NULL,
            `career`     VARCHAR(50) NOT NULL,
            `xp`         INT NOT NULL DEFAULT 0,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`citizenid`, `career`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    dbReady = true

    -- players already online (resource restarted mid-session)
    for _, src in ipairs(GetPlayers()) do
        local s = tonumber(src)
        if s and QBCore.Functions.GetPlayer(s) then
            Cache[s] = nil
            loadFor(s)
        end
    end

    TriggerEvent('vbrp-careers:server:ready')
    print('^2[vbrp-careers] progression core ready^0')
end)
