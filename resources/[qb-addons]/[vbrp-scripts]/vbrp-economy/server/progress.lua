-- XP / rep / levels, stats, achievements, boosters.
-- In-memory cache per citizen with write-behind (interval, level-up, drop, resource stop).
-- Mutations are synchronous once the entry is loaded (no yield points), so no lost updates.
E = E or {}
local QBCore = E.QBCore

local cache = {}   -- citizenid -> entry
-- entry = { tracks = {[track] = {xp, rep, dirty}}, stats = {[stat]=n}, statDirty = {}, ach = {[id]=ts},
--           boosters = { {id, kind, multiplier, expires, source} }, last = os.time() }

local function newTrack() return { xp = 0, rep = 0, dirty = false } end

function E.CacheSize()
    local n = 0
    for _ in pairs(cache) do n = n + 1 end
    return n
end

local function isOnline(cid)
    local ok, p = pcall(QBCore.Functions.GetPlayerByCitizenId, cid)
    return ok and p ~= nil
end

local function ensure(cid)
    local e = cache[cid]
    if e then e.last = os.time(); return e end
    E.withLock('load:' .. cid, function()
        if cache[cid] then return end
        local entry = { tracks = {}, stats = {}, statDirty = {}, ach = {}, boosters = {}, last = os.time() }

        for _, r in ipairs(MySQL.query.await('SELECT track, xp, rep FROM vbrp_progress WHERE citizenid = ?', { cid }) or {}) do
            entry.tracks[r.track] = { xp = tonumber(r.xp) or 0, rep = tonumber(r.rep) or 0, dirty = false }
        end
        for _, r in ipairs(MySQL.query.await('SELECT stat, value FROM vbrp_stats WHERE citizenid = ?', { cid }) or {}) do
            entry.stats[r.stat] = tonumber(r.value) or 0
        end
        for _, r in ipairs(MySQL.query.await('SELECT achievement, UNIX_TIMESTAMP(unlocked_at) AS ts FROM vbrp_achievements WHERE citizenid = ?', { cid }) or {}) do
            entry.ach[r.achievement] = tonumber(r.ts) or 0
        end
        for _, r in ipairs(MySQL.query.await('SELECT id, kind, multiplier, expires_at, source FROM vbrp_boosters WHERE citizenid = ? AND expires_at > ?', { cid, os.time() }) or {}) do
            entry.boosters[#entry.boosters + 1] = { id = r.id, kind = r.kind, multiplier = tonumber(r.multiplier) or 1.0, expires = tonumber(r.expires_at) or 0, source = r.source }
        end
        cache[cid] = entry
    end)
    e = cache[cid]
    if e then e.last = os.time() end
    return e
end

local function getTrack(entry, track)
    local t = entry.tracks[track]
    if not t then t = newTrack(); entry.tracks[track] = t end
    return t
end

-- ---------------------------------------------------------------------------------------------
-- persistence
-- ---------------------------------------------------------------------------------------------
local function flushEntry(cid, entry)
    -- tracks
    local rows, params, names = {}, {}, {}
    for track, t in pairs(entry.tracks) do
        if t.dirty then
            rows[#rows + 1] = '(?, ?, ?, ?)'
            params[#params + 1] = cid
            params[#params + 1] = track
            params[#params + 1] = t.xp
            params[#params + 1] = t.rep
            names[#names + 1] = track
            t.dirty = false
        end
    end
    if #rows > 0 then
        local ok, err = pcall(MySQL.update.await,
            'INSERT INTO vbrp_progress (citizenid, track, xp, rep) VALUES ' .. table.concat(rows, ',') ..
            ' ON DUPLICATE KEY UPDATE xp = VALUES(xp), rep = VALUES(rep)', params)
        if not ok then
            for _, track in ipairs(names) do entry.tracks[track].dirty = true end
            print(('^1[vbrp-economy] progress flush failed for %s: %s^7'):format(cid, tostring(err)))
        end
    end

    -- stats
    local srows, sparams, snames = {}, {}, {}
    for stat in pairs(entry.statDirty) do
        srows[#srows + 1] = '(?, ?, ?)'
        sparams[#sparams + 1] = cid
        sparams[#sparams + 1] = stat
        sparams[#sparams + 1] = entry.stats[stat] or 0
        snames[#snames + 1] = stat
    end
    if #srows > 0 then
        entry.statDirty = {}
        local ok, err = pcall(MySQL.update.await,
            'INSERT INTO vbrp_stats (citizenid, stat, value) VALUES ' .. table.concat(srows, ',') ..
            ' ON DUPLICATE KEY UPDATE value = VALUES(value)', sparams)
        if not ok then
            for _, stat in ipairs(snames) do entry.statDirty[stat] = true end
            print(('^1[vbrp-economy] stats flush failed for %s: %s^7'):format(cid, tostring(err)))
        end
    end
end

local function entryDirty(entry)
    for _, t in pairs(entry.tracks) do if t.dirty then return true end end
    return next(entry.statDirty) ~= nil
end

-- Flush one citizen (or everyone). evictMode: nil = keep cache, 'idle' = drop clean entries of offline
-- players idle > 5 min, 'force' = drop every clean entry (player dropped / shutdown).
function E.FlushProgress(onlyCid, evictMode)
    local now = os.time()
    local list = {}
    for cid in pairs(cache) do
        if not onlyCid or cid == onlyCid then list[#list + 1] = cid end
    end
    for _, cid in ipairs(list) do
        local entry = cache[cid]
        if entry then
            if entryDirty(entry) then flushEntry(cid, entry) end
            -- re-check after the write yielded: new awards may have landed meanwhile
            if cache[cid] == entry and not entryDirty(entry) then
                if evictMode == 'force' then
                    cache[cid] = nil
                elseif evictMode == 'idle' and now - entry.last > 300 and not isOnline(cid) then
                    cache[cid] = nil
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- boosters
-- ---------------------------------------------------------------------------------------------
local function activeBoosterMult(entry, kind)
    local best, t = 1.0, os.time()
    for _, b in ipairs(entry.boosters) do
        if b.kind == kind and b.expires > t and b.multiplier > best then best = b.multiplier end
    end
    return best
end

local function boosterList(entry)
    local out, t = {}, os.time()
    for _, b in ipairs(entry.boosters) do
        if b.expires > t then
            out[#out + 1] = { id = b.id, kind = b.kind, multiplier = b.multiplier, expiresAt = b.expires, remaining = b.expires - t, source = b.source }
        end
    end
    return out
end

function E.ActivateBooster(src, kind, multiplier, minutes, source)
    if not E.waitReady() then return { ok = false, error = 'db_not_ready' } end
    if type(kind) ~= 'string' or not Config.BoosterKinds[kind] then return { ok = false, error = 'invalid_kind' } end
    if not E.isFinite(multiplier) or multiplier < 1.0 or multiplier > Config.MaxBoosterMultiplier then return { ok = false, error = 'invalid_multiplier' } end
    if not E.isFinite(minutes) or minutes <= 0 or minutes > Config.MaxBoosterMinutes then return { ok = false, error = 'invalid_minutes' } end
    local cid, num = E.resolve(src)
    if not cid then return { ok = false, error = 'no_player' } end
    multiplier = math.floor(multiplier * 100 + 0.5) / 100
    local seconds = math.floor(minutes * 60)
    local sourceStr = E.cleanStr(source or 'unknown', 80)

    local entry = ensure(cid)
    local result
    E.withLock('boost:' .. cid, function()
        local t = os.time()
        local existing
        for _, b in ipairs(entry.boosters) do
            if b.kind == kind and b.expires > t then
                if not existing or b.multiplier > existing.multiplier then existing = b end
            end
        end
        if existing then
            -- highest multiplier wins, durations extend
            local newMult = math.max(existing.multiplier, multiplier)
            local newExp = existing.expires + seconds
            MySQL.update.await('UPDATE vbrp_boosters SET multiplier = ?, expires_at = ?, source = ? WHERE id = ?', { newMult, newExp, sourceStr, existing.id })
            existing.multiplier, existing.expires, existing.source = newMult, newExp, sourceStr
            result = existing
        else
            local id = MySQL.insert.await('INSERT INTO vbrp_boosters (citizenid, kind, multiplier, expires_at, source) VALUES (?, ?, ?, ?, ?)',
                { cid, kind, multiplier, t + seconds, sourceStr })
            result = { id = id, kind = kind, multiplier = multiplier, expires = t + seconds, source = sourceStr }
            entry.boosters[#entry.boosters + 1] = result
        end
    end)

    E.Audit(nil, 'booster.activate', cid, { kind = kind, multiplier = result.multiplier, minutes = minutes, source = sourceStr }, 0)
    E.Log('economy', 'Booster activated', {
        { name = 'Citizen', value = cid, inline = true },
        { name = 'Kind', value = kind, inline = true },
        { name = 'Multiplier', value = ('x%s'):format(tostring(result.multiplier)), inline = true },
        { name = 'Added', value = ('%s min'):format(tostring(minutes)), inline = true },
        { name = 'Source', value = sourceStr or '-', inline = true },
    }, 3447003)
    E.toast(num, 'reward', 'Booster active', ('%s x%s for %d more minutes'):format(kind, tostring(result.multiplier), math.floor((result.expires - os.time()) / 60)), 5000)
    return { ok = true, kind = kind, multiplier = result.multiplier, expiresAt = result.expires, remaining = result.expires - os.time() }
end

function E.GetBoosters(src)
    local cid = E.resolve(src)
    if not cid or not E.waitReady() then return {} end
    return boosterList(ensure(cid))
end

function E.GetBoosterMultiplier(src, kind)
    local cid = E.resolve(src)
    if not cid or not E.waitReady() then return 1.0 end
    return activeBoosterMult(ensure(cid), kind)
end

CreateThread(function()
    while true do
        Wait(30000)
        if E.ready then
            local t = os.time()
            for cid, entry in pairs(cache) do
                local keep, expiredKinds = {}, {}
                for _, b in ipairs(entry.boosters) do
                    if b.expires > t then keep[#keep + 1] = b else expiredKinds[#expiredKinds + 1] = b.kind end
                end
                if #expiredKinds > 0 then
                    entry.boosters = keep
                    local ok, p = pcall(QBCore.Functions.GetPlayerByCitizenId, cid)
                    if ok and p and p.PlayerData then
                        for _, k in ipairs(expiredKinds) do E.toast(p.PlayerData.source, 'info', 'Booster expired', k .. ' booster has ended', 4000) end
                    end
                end
            end
            pcall(MySQL.update.await, 'DELETE FROM vbrp_boosters WHERE expires_at <= ?', { t })
        end
    end
end)

-- ---------------------------------------------------------------------------------------------
-- XP / rep
-- ---------------------------------------------------------------------------------------------
local function label(track) return (track:sub(1, 1):upper() .. track:sub(2)) end

local function clampMult(m)
    if not E.isFinite(m) or m < 0 then return 1.0 end
    if m > 100 then return 100.0 end
    return m
end

function E.XpMultiplier(cid, track, entry)
    local g = clampMult(E.GetNumberSetting('xp.multiplier', 1.0))
    local tr = clampMult(E.GetNumberSetting('xp.multiplier.' .. track, 1.0))
    local b = entry and activeBoosterMult(entry, 'xp') or 1.0
    return g * tr * b
end

local function awardCommon(src, track, amount, cap, what)
    if not E.waitReady() then return nil, { ok = false, error = 'db_not_ready' } end
    if type(track) ~= 'string' or not E.trackSet[track] then
        E.Flag(src, what .. '_invalid_track', tostring(track), 1)
        return nil, { ok = false, error = 'invalid_track' }
    end
    if not E.isFinite(amount) or amount < 0 then
        E.Flag(src, what .. '_invalid_amount', ('track=%s amount=%s'):format(track, tostring(amount)), 2)
        return nil, { ok = false, error = 'invalid_amount' }
    end
    if amount > cap then
        E.Flag(src, what .. '_over_cap', ('track=%s amount=%s cap=%s'):format(track, tostring(amount), tostring(cap)), 2)
        return nil, { ok = false, error = 'over_cap' }
    end
    local cid, num = E.resolve(src)
    if not cid then return nil, { ok = false, error = 'no_player' } end
    return cid, nil, num
end

function E.AwardXP(src, track, amount, reason)
    local cid, errRes, num = awardCommon(src, track, amount, Config.MaxXPPerCall, 'xp')
    if not cid then return errRes end
    reason = E.cleanStr(reason or '', 80)

    local entry = ensure(cid)
    local t = getTrack(entry, track)
    local mult = E.XpMultiplier(cid, track, entry)
    local gained = E.round(amount * mult)
    if gained < 1 and amount > 0 and mult > 0 then gained = 1 end

    local oldLevel = E.LevelForXp(t.xp)
    if gained > 0 then
        t.xp = t.xp + gained
        t.dirty = true
    end
    local newLevel = E.LevelForXp(t.xp)
    local leveledUp = newLevel > oldLevel

    if leveledUp then
        for lvl = oldLevel + 1, newLevel do
            TriggerEvent('vbrp:server:levelUp', cid, track, lvl)
        end
        CreateThread(function() E.FlushProgress(cid) end)   -- persist on level-up
        E.toast(num, 'level', 'Level up!', ('%s level %d'):format(label(track), newLevel), 6000)
        if newLevel >= (Config.LogLevelUpMin or 10) then
            E.Log('economy', 'Level up', {
                { name = 'Citizen', value = cid, inline = true },
                { name = 'Track', value = track, inline = true },
                { name = 'Level', value = tostring(newLevel), inline = true },
            }, 15844367)
        else
            E.LogAggregate('economy', 'Level-ups', cid, { levels = newLevel - oldLevel })
        end
    end
    if gained > 0 and Config.ToastXP and not leveledUp then
        E.toast(num, 'info', ('+%d XP'):format(gained), label(track), 2500)
    end
    if gained >= (Config.LogXPLarge or 200) then
        E.Log('economy', 'Large XP award', {
            { name = 'Citizen', value = cid, inline = true },
            { name = 'Track', value = track, inline = true },
            { name = 'Gained', value = tostring(gained), inline = true },
            { name = 'Base / mult', value = ('%s x%s'):format(tostring(amount), tostring(mult)), inline = true },
            { name = 'Reason', value = (reason ~= '' and reason or '-'), inline = false },
        }, 3066993)
    elseif gained > 0 then
        E.LogAggregate('economy', 'XP awards', cid, { xp = gained })
    end

    return { ok = true, gained = gained, xp = t.xp, level = newLevel, leveledUp = leveledUp, multiplier = mult }
end

function E.AwardRep(src, track, amount, reason)
    local cid, errRes, num = awardCommon(src, track, amount, Config.MaxRepPerCall, 'rep')
    if not cid then return errRes end

    local entry = ensure(cid)
    local t = getTrack(entry, track)
    local mult = clampMult(E.GetNumberSetting('rep.multiplier', 1.0)) * activeBoosterMult(entry, 'rep')
    local gained = E.round(amount * mult)
    if gained < 1 and amount > 0 and mult > 0 then gained = 1 end

    local _, oldTierIdx = E.RepTier(t.rep)
    local newRep = math.min(Config.MaxRep, math.max(0, t.rep + gained))
    gained = newRep - t.rep
    if gained ~= 0 then
        t.rep = newRep
        t.dirty = true
    end
    local tier, tierIdx = E.RepTier(t.rep)
    if tierIdx > oldTierIdx then
        E.toast(num, 'reward', 'Reputation up', ('%s: %s'):format(label(track), tier), 5000)
        CreateThread(function() E.FlushProgress(cid) end)
        E.LogAggregate('economy', 'Reputation tier-ups', cid, { tierups = 1 })
    elseif gained > 0 and Config.ToastRep then
        E.toast(num, 'info', ('+%d rep'):format(gained), label(track), 2500)
    end
    return { ok = true, rep = t.rep, tier = tier, tierIndex = tierIdx, gained = gained }
end

local function describeTrack(t)
    local d = E.DescribeXp(t.xp)
    local tier = E.RepTier(t.rep)
    return { xp = t.xp, level = d.level, levelXp = d.levelXp, nextLevelXp = d.nextLevelXp, maxed = d.maxed, rep = t.rep, repTier = tier }
end

function E.GetProgress(src, track)
    if type(track) ~= 'string' or not E.trackSet[track] then return nil end
    if not E.waitReady() then return nil end
    local cid = E.resolve(src)
    if not cid then return nil end
    local entry = ensure(cid)
    return describeTrack(entry.tracks[track] or newTrack())
end

function E.GetProfile(src)
    if not E.waitReady() then return nil end
    local cid = E.resolve(src)
    if not cid then return nil end
    local entry = ensure(cid)
    local tracks = {}
    for _, track in ipairs(Config.Tracks) do
        tracks[track] = describeTrack(entry.tracks[track] or newTrack())
    end
    local stats = {}
    for k, v in pairs(entry.stats) do stats[k] = v end
    return {
        citizenid = cid,
        coins = E.GetCoins(cid),
        general = tracks.general,
        tracks = tracks,
        boosters = boosterList(entry),
        stats = stats,
    }
end

-- ---------------------------------------------------------------------------------------------
-- stats
-- ---------------------------------------------------------------------------------------------
function E.IncStat(src, stat, n)
    if n == nil then n = 1 end
    if not E.validKey(stat, 64) then return nil, 'invalid_stat' end
    if not E.isInt(n) or n <= 0 or n > Config.MaxStatIncrement then
        E.Flag(src, 'stat_invalid_increment', ('stat=%s n=%s'):format(tostring(stat), tostring(n)), 2)
        return nil, 'invalid_amount'
    end
    if not E.waitReady() then return nil, 'db_not_ready' end
    local cid = E.resolve(src)
    if not cid then return nil, 'no_player' end
    local entry = ensure(cid)
    local total = (entry.stats[stat] or 0) + n
    entry.stats[stat] = total
    entry.statDirty[stat] = true
    TriggerEvent('vbrp:server:statChanged', cid, stat, total)
    return total
end

function E.GetStat(src, stat)
    if not E.validKey(stat, 64) or not E.waitReady() then return 0 end
    local cid = E.resolve(src)
    if not cid then return 0 end
    return ensure(cid).stats[stat] or 0
end

function E.GetStats(src)
    if not E.waitReady() then return {} end
    local cid = E.resolve(src)
    if not cid then return {} end
    local out = {}
    for k, v in pairs(ensure(cid).stats) do out[k] = v end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- achievements (storage only; definitions live in vbrp-progression)
-- ---------------------------------------------------------------------------------------------
function E.GrantAchievement(src, id)
    if not E.validKey(id, 64) or not E.waitReady() then return false end
    local cid = E.resolve(src)
    if not cid then return false end
    local entry = ensure(cid)
    if entry.ach[id] then return false end
    local granted = false
    E.withLock('ach:' .. cid, function()
        if entry.ach[id] then return end
        local affected = MySQL.update.await('INSERT IGNORE INTO vbrp_achievements (citizenid, achievement) VALUES (?, ?)', { cid, id })
        entry.ach[id] = os.time()
        granted = (affected or 0) > 0
    end)
    if granted then E.Audit(nil, 'achievement.grant', cid, { id = id }, 0) end
    return granted
end

function E.HasAchievement(src, id)
    if not E.validKey(id, 64) or not E.waitReady() then return false end
    local cid = E.resolve(src)
    if not cid then return false end
    return ensure(cid).ach[id] ~= nil
end

-- array of { id = <achievement id>, unlockedAt = <unix seconds> }, oldest first
function E.GetAchievements(src)
    if not E.waitReady() then return {} end
    local cid = E.resolve(src)
    if not cid then return {} end
    local out = {}
    for id, ts in pairs(ensure(cid).ach) do out[#out + 1] = { id = id, unlockedAt = ts } end
    table.sort(out, function(a, b) if a.unlockedAt == b.unlockedAt then return a.id < b.id end return a.unlockedAt < b.unlockedAt end)
    return out
end

-- Drop a citizen's cache entry after flushing (player dropped / character unloaded).
function E.UnloadCitizen(cid)
    if not cid then return end
    E.FlushProgress(cid, 'force')
    E.FlushPayouts(cid, true)
end
