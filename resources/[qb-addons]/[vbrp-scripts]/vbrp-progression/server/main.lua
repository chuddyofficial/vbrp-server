-- vbrp-progression: achievements, level rewards, titles, perks, state for /progress.
-- Everything is server-authoritative; clients only send intent (claim X, select title Y).
local QBCore = exports['qb-core']:GetCoreObject()

VP = {}
VP.QBCore = QBCore
VP.ready = false

-- ---------------------------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------------------------
local function econ(name, ...)
    local ex = exports['vbrp-economy']
    local args = { ... }
    local ok, a, b, c = pcall(function() return ex[name](ex, table.unpack(args)) end)
    if not ok then
        print(('[vbrp-progression] economy call %s failed: %s'):format(name, tostring(a)))
        return nil
    end
    return a, b, c
end
VP.econ = econ

local function now() return os.time() end
VP.now = now

local function isInt(n) return type(n) == 'number' and n == n and n % 1 == 0 and n > -2 ^ 53 and n < 2 ^ 53 end
VP.isInt = isInt

local function cidOf(src)
    local p = QBCore.Functions.GetPlayer(src)
    return p and p.PlayerData.citizenid or nil, p
end
VP.cidOf = cidOf

local function srcOf(cid)
    local p = QBCore.Functions.GetPlayerByCitizenId(cid)
    return p and p.PlayerData.source or nil
end
VP.srcOf = srcOf

-- economy target: source number when online (never ambiguous), citizenid string otherwise
local function target(cid) return srcOf(cid) or cid end
VP.target = target

local function toast(cid, kind, title, msg, ms)
    local s = srcOf(cid)
    if s then TriggerClientEvent('vbrp:client:toast', s, kind, title, msg or '', ms or 6000) end
end
VP.toast = toast

local nameCache = {}
function VP.charName(cid)
    if nameCache[cid] then return nameCache[cid] end
    local row = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ? COLLATE utf8mb4_unicode_ci', { cid })
    local name = 'Unknown'
    if row and row.charinfo then
        local ok, ci = pcall(json.decode, row.charinfo)
        if ok and type(ci) == 'table' then
            local f, l = tostring(ci.firstname or ''), tostring(ci.lastname or '')
            if f ~= '' then name = f .. (l ~= '' and (' ' .. l:sub(1, 1) .. '.') or '') end
        end
    end
    nameCache[cid] = name
    return name
end

local trackLabel, trackIds, trackSet = {}, {}, {}
for _, t in ipairs(Config.Tracks) do trackLabel[t.id] = t.label; trackIds[#trackIds + 1] = t.id; trackSet[t.id] = true end
VP.trackSet = trackSet

local function tierName(rep)
    local name = Config.RepTiers[1].name
    for _, t in ipairs(Config.RepTiers) do if rep >= t.min then name = t.name end end
    return name
end

local function itemLabel(name)
    local d = QBCore.Shared.Items[name]
    return d and d.label or name
end

-- ---------------------------------------------------------------------------------------------
-- schema
-- ---------------------------------------------------------------------------------------------
local SCHEMA = {
    [[CREATE TABLE IF NOT EXISTS vbrp_referral_codes (
        citizenid VARCHAR(50) NOT NULL,
        code VARCHAR(16) NOT NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (citizenid),
        UNIQUE KEY uq_code (code)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS vbrp_referrals (
        id INT NOT NULL AUTO_INCREMENT,
        referrer_cid VARCHAR(50) NOT NULL,
        referred_cid VARCHAR(50) NOT NULL,
        code VARCHAR(16) NOT NULL,
        status VARCHAR(16) NOT NULL DEFAULT 'pending',
        stage INT NOT NULL DEFAULT 0,
        coins_paid INT NOT NULL DEFAULT 0,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        rewarded_at TIMESTAMP NULL DEFAULT NULL,
        revoked_at TIMESTAMP NULL DEFAULT NULL,
        revoked_by VARCHAR(64) NULL DEFAULT NULL,
        PRIMARY KEY (id),
        UNIQUE KEY uq_referred (referred_cid),
        KEY idx_referrer (referrer_cid),
        KEY idx_status (status)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS vbrp_level_claims (
        citizenid VARCHAR(50) NOT NULL,
        track VARCHAR(32) NOT NULL,
        level INT NOT NULL,
        claimed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (citizenid, track, level)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS vbrp_prog_profile (
        citizenid VARCHAR(50) NOT NULL,
        first_seen BIGINT NOT NULL DEFAULT 0,
        legacy TINYINT NOT NULL DEFAULT 0,
        active_title VARCHAR(48) NULL DEFAULT NULL,
        welcome_given TINYINT NOT NULL DEFAULT 0,
        PRIMARY KEY (citizenid)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS vbrp_prog_titles (
        citizenid VARCHAR(50) NOT NULL,
        title VARCHAR(48) NOT NULL,
        source VARCHAR(64) NULL DEFAULT NULL,
        unlocked_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (citizenid, title)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS vbrp_prog_perks (
        id INT NOT NULL AUTO_INCREMENT,
        citizenid VARCHAR(50) NOT NULL,
        kind VARCHAR(24) NOT NULL,
        data TEXT NULL,
        uses INT NOT NULL DEFAULT 1,
        expires_at BIGINT NULL DEFAULT NULL,
        source VARCHAR(64) NULL DEFAULT NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_cid (citizenid)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS vbrp_prog_fp (
        citizenid VARCHAR(50) NOT NULL,
        lic_h VARCHAR(64) NULL DEFAULT NULL,
        ip_h VARCHAR(64) NULL DEFAULT NULL,
        ids_h TEXT NULL,
        updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (citizenid),
        KEY idx_lic (lic_h),
        KEY idx_ip (ip_h)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS vbrp_prog_meta (
        k VARCHAR(48) NOT NULL,
        v TEXT NULL,
        PRIMARY KEY (k)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
}

-- ---------------------------------------------------------------------------------------------
-- definition indexes
-- ---------------------------------------------------------------------------------------------
local defById, defsByStat, otherDefs = {}, {}, {}
for _, d in ipairs(Config.Achievements) do
    defById[d.id] = d
    if d.stat then
        defsByStat[d.stat] = defsByStat[d.stat] or {}
        table.insert(defsByStat[d.stat], d)
    else
        otherDefs[#otherDefs + 1] = d
    end
end

-- Build the level reward table once (default + extras + auto titles)
local levelRewardList = {}      -- { {track, level, reward} ... }
local levelRewardMap = {}       -- track -> level -> reward
local function mergeReward(a, b)
    local out = {}
    for k, v in pairs(a or {}) do out[k] = v end
    for k, v in pairs(b or {}) do
        if k == 'coins' then out.coins = (out.coins or 0) + v
        elseif k == 'items' then
            out.items = out.items or {}
            for _, it in ipairs(v) do out.items[#out.items + 1] = it end
        else out[k] = v end
    end
    return out
end
for _, t in ipairs(Config.Tracks) do
    local base = Config.LevelRewards[t.id] or Config.LevelRewards.default
    levelRewardMap[t.id] = {}
    local levels = {}
    for lv in pairs(base) do levels[#levels + 1] = lv end
    local extras = Config.TrackExtras[t.id]
    if extras then for lv in pairs(extras) do if not base[lv] then levels[#levels + 1] = lv end end end
    table.sort(levels)
    for _, lv in ipairs(levels) do
        local r = mergeReward(base[lv], extras and extras[lv])
        if not Config.LevelRewards[t.id] and lv == 50 and not r.title then r.title = 'master_' .. t.id end
        levelRewardMap[t.id][lv] = r
        levelRewardList[#levelRewardList + 1] = { track = t.id, level = lv, reward = r }
    end
end

-- ---------------------------------------------------------------------------------------------
-- reward text + granting
-- ---------------------------------------------------------------------------------------------
local function rewardParts(r)
    local parts = {}
    if not r then return parts end
    if r.coins and r.coins > 0 then parts[#parts + 1] = ('%d BC'):format(r.coins) end
    for _, it in ipairs(r.items or {}) do parts[#parts + 1] = ('%s x%d'):format(itemLabel(it.name), it.count or 1) end
    if r.voucher then parts[#parts + 1] = r.voucher.label or (itemLabel(r.voucher.item) .. ' voucher') end
    if r.booster then
        local kind = r.booster.kind == 'mining_luck' and 'Mining luck' or (r.booster.kind == 'rep' and 'Rep' or 'XP')
        parts[#parts + 1] = ('%s x%s booster, %dm'):format(kind, tostring(r.booster.mult), r.booster.minutes)
    end
    if r.discount then parts[#parts + 1] = ('%d%% shop discount'):format(r.discount.pct) end
    if r.title and Config.Titles[r.title] then parts[#parts + 1] = 'Title: ' .. Config.Titles[r.title][1] end
    return parts
end
VP.rewardParts = rewardParts

local function addPerk(cid, kind, data, uses, expiresAt, source)
    return MySQL.insert.await('INSERT INTO vbrp_prog_perks (citizenid, kind, data, uses, expires_at, source) VALUES (?, ?, ?, ?, ?, ?)',
        { cid, kind, json.encode(data or {}), uses or 1, expiresAt, source })
end

local function itemInfoFor(name)
    local d = QBCore.Shared.Items[name]
    if d and d.unique then return { durability = Config.ToolDurability } end
    return nil
end

-- try to put one item stack in the inventory right now; returns true if added
local function giveItemNow(cid, name, count, info)
    local s = srcOf(cid)
    if not s then return false end
    if not QBCore.Shared.Items[name] then return false end
    local can = exports['qb-inventory']:CanAddItem(s, name, count)
    if not can then return false end
    local ok = exports['qb-inventory']:AddItem(s, name, count, false, info or itemInfoFor(name), 'vbrp-progression')
    return ok and true or false
end

local function grantTitle(cid, title, source)
    if not title or not Config.Titles[title] then return false end
    return MySQL.update.await('INSERT IGNORE INTO vbrp_prog_titles (citizenid, title, source) VALUES (?, ?, ?)', { cid, title, source }) > 0
end

-- Applies a reward table. Never fails halfway: items that do not fit are stashed as perks.
-- returns { parts = {...}, stashed = n }
local function applyReward(cid, r, reason)
    local res = { parts = rewardParts(r), stashed = 0 }
    if not r then return res end
    if r.coins and r.coins > 0 then
        local ok = econ('AddCoins', target(cid), r.coins, reason, 'vbrp-progression')
        if not ok then print(('[vbrp-progression] AddCoins failed for %s (%s)'):format(cid, reason)) end
    end
    for _, it in ipairs(r.items or {}) do
        local count = it.count or 1
        if not giveItemNow(cid, it.name, count, it.info) then
            addPerk(cid, 'item_pending', { name = it.name, count = count, info = it.info or itemInfoFor(it.name) }, 1, nil, reason)
            res.stashed = res.stashed + 1
        end
    end
    if r.voucher then
        addPerk(cid, 'voucher', { item = r.voucher.item, label = r.voucher.label or (itemLabel(r.voucher.item) .. ' voucher') }, 1, nil, reason)
    end
    if r.booster then
        econ('ActivateBooster', target(cid), r.booster.kind, r.booster.mult, r.booster.minutes, reason)
    end
    if r.discount then
        local days = r.discount.days or Config.PerkDefaultDays
        addPerk(cid, 'shop_discount', { pct = r.discount.pct, category = r.discount.category }, 1, now() + days * 86400, reason)
    end
    if r.title then grantTitle(cid, r.title, reason) end
    return res
end
VP.applyReward = applyReward

-- ---------------------------------------------------------------------------------------------
-- achievements engine
-- ---------------------------------------------------------------------------------------------
local unlockedCache = {}   -- cid -> { set = {id=ts}, count = n }

local function loadUnlocked(cid, force)
    local c = unlockedCache[cid]
    if c and not force then return c end
    c = { set = {}, count = 0 }
    local list = econ('GetAchievements', target(cid)) or {}
    for _, a in ipairs(list) do
        if not c.set[a.id] then c.count = c.count + 1 end
        c.set[a.id] = a.unlockedAt or true
    end
    unlockedCache[cid] = c
    return c
end

-- progress snapshot per player (cached within one evaluation pass)
local function snapshot(cid)
    local snap = { tracks = {}, stats = nil }
    for _, id in ipairs(trackIds) do
        local p = econ('GetProgress', target(cid), id)
        snap.tracks[id] = p or { xp = 0, level = 0, rep = 0, repTier = Config.RepTiers[1].name }
    end
    snap.stats = econ('GetStats', target(cid)) or {}
    return snap
end

local function defProgress(def, snap, unlockedCount)
    if def.stat then
        return (snap.stats[def.stat] or 0), def.goal
    elseif def.level then
        local p = snap.tracks[def.level.track]
        return (p and p.level or 0), def.level.level
    elseif def.rep then
        if def.rep.any then
            local best = 0
            for _, p in pairs(snap.tracks) do if (p.rep or 0) > best then best = p.rep end end
            return best, def.rep.min
        end
        local n = 0
        for _, p in pairs(snap.tracks) do if (p.rep or 0) >= def.rep.min then n = n + 1 end end
        return n, def.rep.tracks
    elseif def.levels then
        local n = 0
        for id, p in pairs(snap.tracks) do if id ~= 'general' and (p.level or 0) >= def.levels.level then n = n + 1 end end
        return n, def.levels.tracks
    elseif def.meta then
        return unlockedCount or 0, def.meta
    end
    return 0, 1
end

local unlockQueue = {}
local function unlock(cid, def)
    local c = loadUnlocked(cid)
    if c.set[def.id] then return false end
    local granted = econ('GrantAchievement', target(cid), def.id)
    c.set[def.id] = now()
    if not granted then return false end
    c.count = c.count + 1
    local res = applyReward(cid, def.reward, 'achievement:' .. def.id)
    local msg = #res.parts > 0 and table.concat(res.parts, ', ') or ''
    if res.stashed > 0 then msg = msg .. ' (items waiting in /progress)' end
    toast(cid, 'reward', 'Achievement: ' .. def.name, msg, 7000)
    econ('Log', 'economy', 'Achievement unlocked', {
        { name = 'Citizen', value = cid, inline = true },
        { name = 'Achievement', value = def.id, inline = true },
        { name = 'Reward', value = msg ~= '' and msg or '-', inline = false },
    }, 15844367)
    return true
end

local function evalPass(cid, only)
    local c = loadUnlocked(cid)
    local snap = snapshot(cid)
    local list = only or Config.Achievements
    local anyNew = false
    for _, def in ipairs(list) do
        if not c.set[def.id] and not def.meta then
            local cur, goal = defProgress(def, snap, c.count)
            if cur >= goal and unlock(cid, def) then anyNew = true end
        end
    end
    -- meta achievements depend on the count; repeat until stable
    local guard = 0
    repeat
        local progressed = false
        for _, def in ipairs(Config.Achievements) do
            if def.meta and not c.set[def.id] and c.count >= def.meta and unlock(cid, def) then progressed = true; anyNew = true end
        end
        guard = guard + 1
    until not progressed or guard > 5
    return anyNew
end
VP.evalPass = evalPass

local function onStat(cid, stat, total)
    local defs = defsByStat[stat]
    if not defs then return end
    local c = loadUnlocked(cid)
    local fired = false
    for _, def in ipairs(defs) do
        if not c.set[def.id] and total >= def.goal then
            if unlock(cid, def) then fired = true end
        end
    end
    if fired then evalPass(cid, {}) end -- cascades meta achievements
end

AddEventHandler('vbrp:server:statChanged', function(cid, stat, total)
    if type(cid) ~= 'string' or type(stat) ~= 'string' or type(total) ~= 'number' then return end
    CreateThread(function()
        local ok, err = pcall(onStat, cid, stat, total)
        if not ok then print('[vbrp-progression] statChanged error: ' .. tostring(err)) end
        -- referral stage check on milestones of the referred player's playtime
        if stat == Config.PlaytimeStat and total % 5 == 0 and VP.onReferredProgress then VP.onReferredProgress(cid) end
    end)
end)

AddEventHandler('vbrp:server:levelUp', function(cid, track, newLevel)
    if type(cid) ~= 'string' or not trackSet[tostring(track)] then return end
    CreateThread(function()
        local ok, err = pcall(function()
            evalPass(cid)
            local r = levelRewardMap[track] and levelRewardMap[track][newLevel]
            if r then
                toast(cid, 'info', 'Level reward ready', ('%s level %d: claim it in /progress'):format(trackLabel[track] or track, newLevel), 6000)
            end
        end)
        if not ok then print('[vbrp-progression] levelUp error: ' .. tostring(err)) end
        if VP.onReferredProgress then VP.onReferredProgress(cid) end
    end)
end)

-- periodic sweep (rep tiers have no event) + playtime tick
CreateThread(function()
    while not VP.ready do Wait(1000) end
    local sinceSweep = 0
    while true do
        Wait(Config.PlaytimeTickSeconds * 1000)
        sinceSweep = sinceSweep + Config.PlaytimeTickSeconds
        local players = QBCore.Functions.GetQBPlayers()
        for src, p in pairs(players) do
            if p and p.PlayerData and p.PlayerData.citizenid then
                econ('IncStat', src, Config.PlaytimeStat, 1)
            end
        end
        if sinceSweep >= Config.SweepSeconds then
            sinceSweep = 0
            for _, p in pairs(QBCore.Functions.GetQBPlayers()) do
                if p and p.PlayerData and p.PlayerData.citizenid then
                    local ok, err = pcall(evalPass, p.PlayerData.citizenid)
                    if not ok then print('[vbrp-progression] sweep error: ' .. tostring(err)) end
                end
            end
        end
    end
end)

-- ---------------------------------------------------------------------------------------------
-- profile / titles / perks
-- ---------------------------------------------------------------------------------------------
function VP.ensureProfile(cid)
    MySQL.update.await('INSERT IGNORE INTO vbrp_prog_profile (citizenid, first_seen) VALUES (?, UNIX_TIMESTAMP())', { cid })
end

local function listTitles(cid)
    local owned = {}
    for _, r in ipairs(MySQL.query.await('SELECT title FROM vbrp_prog_titles WHERE citizenid = ?', { cid }) or {}) do owned[r.title] = true end
    local list = {}
    for id, t in pairs(Config.Titles) do list[#list + 1] = { id = id, label = t[1], rarity = t[2], owned = owned[id] == true } end
    table.sort(list, function(a, b)
        if a.owned ~= b.owned then return a.owned end
        return a.label < b.label
    end)
    return list
end

local function activeTitle(cid)
    local row = MySQL.single.await('SELECT active_title FROM vbrp_prog_profile WHERE citizenid = ?', { cid })
    local id = row and row.active_title
    if id and Config.Titles[id] then return id, Config.Titles[id][1] end
    return nil, nil
end

local function listPerks(cid)
    local rows = MySQL.query.await(
        'SELECT id, kind, data, uses, expires_at FROM vbrp_prog_perks WHERE citizenid = ? AND uses > 0 AND (expires_at IS NULL OR expires_at > ?) ORDER BY id',
        { cid, now() }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local ok, data = pcall(json.decode, r.data or '{}')
        if not ok or type(data) ~= 'table' then data = {} end
        local label
        if r.kind == 'shop_discount' then label = ('%d%% off one shop purchase'):format(tonumber(data.pct) or 0)
        elseif r.kind == 'voucher' then label = data.label or 'Tool voucher'
        elseif r.kind == 'item_pending' then label = ('%s x%d'):format(itemLabel(data.name or '?'), tonumber(data.count) or 1)
        else label = r.kind end
        out[#out + 1] = { id = r.id, kind = r.kind, label = label, data = data, uses = r.uses, expiresAt = r.expires_at }
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- level rewards
-- ---------------------------------------------------------------------------------------------
local function claimSet(cid)
    local set = {}
    for _, r in ipairs(MySQL.query.await('SELECT track, level FROM vbrp_level_claims WHERE citizenid = ?', { cid }) or {}) do
        set[r.track .. ':' .. r.level] = true
    end
    return set
end

local claiming = {}
local function claimLevel(cid, track, level)
    if not trackSet[track] then return false, 'Unknown track.' end
    if not isInt(level) then return false, 'Invalid level.' end
    local r = levelRewardMap[track] and levelRewardMap[track][level]
    if not r then return false, 'No reward at that level.' end
    local p = econ('GetProgress', target(cid), track)
    if not p or (p.level or 0) < level then return false, 'Level not reached yet.' end
    local key = cid .. track .. level
    if claiming[key] then return false, 'Already claiming.' end
    claiming[key] = true
    local affected = MySQL.update.await('INSERT IGNORE INTO vbrp_level_claims (citizenid, track, level) VALUES (?, ?, ?)', { cid, track, level })
    if affected < 1 then claiming[key] = nil; return false, 'Already claimed.' end
    local res = applyReward(cid, r, ('level_reward:%s:%d'):format(track, level))
    claiming[key] = nil
    econ('Log', 'economy', 'Level reward claimed', {
        { name = 'Citizen', value = cid, inline = true },
        { name = 'Track', value = track .. ' L' .. level, inline = true },
        { name = 'Reward', value = table.concat(res.parts, ', '), inline = false },
    }, 3066993)
    local msg = table.concat(res.parts, ', ')
    if res.stashed > 0 then msg = msg .. ' (some items are waiting in your reward stash)' end
    return true, msg
end

-- ---------------------------------------------------------------------------------------------
-- state for the NUI
-- ---------------------------------------------------------------------------------------------
local function repInfo(rep)
    local idx = 1
    for i, t in ipairs(Config.RepTiers) do if rep >= t.min then idx = i end end
    local cur = Config.RepTiers[idx]
    local nxt = Config.RepTiers[idx + 1]
    local pct = 1
    if nxt then pct = (rep - cur.min) / (nxt.min - cur.min) end
    return { tier = cur.name, tierIndex = idx, nextTier = nxt and nxt.name or nil, nextAt = nxt and nxt.min or nil, pct = pct, tiers = #Config.RepTiers }
end

local function buildState(src)
    local cid = cidOf(src)
    if not cid then return nil end
    VP.ensureProfile(cid)
    local profile = econ('GetProfile', src) or {}
    local snap = snapshot(cid)
    local c = loadUnlocked(cid, true)

    local tracks = {}
    for _, t in ipairs(Config.Tracks) do
        local p = snap.tracks[t.id]
        local ri = repInfo(p.rep or 0)
        tracks[#tracks + 1] = {
            id = t.id, label = t.label, xp = p.xp or 0, level = p.level or 0, levelXp = p.levelXp or 0,
            nextLevelXp = p.nextLevelXp or 0, maxed = p.maxed or false, rep = p.rep or 0, rep_info = ri,
        }
    end

    local stats = {}
    for _, s in ipairs(Config.StatLabels) do
        stats[#stats + 1] = { id = s.id, label = s.label, group = s.group, kind = s.kind, value = snap.stats[s.id] or 0 }
    end

    local achievements = {}
    for _, def in ipairs(Config.Achievements) do
        local cur, goal = defProgress(def, snap, c.count)
        local ts = c.set[def.id]
        achievements[#achievements + 1] = {
            id = def.id, name = def.name, desc = def.desc, group = def.group, rarity = def.rarity,
            track = def.track, cur = math.min(cur, goal), goal = goal, unlocked = ts ~= nil,
            unlockedAt = (type(ts) == 'number') and ts or nil, reward = rewardParts(def.reward),
        }
    end

    local claims = claimSet(cid)
    local rewards = {}
    for _, e in ipairs(levelRewardList) do
        local lvl = snap.tracks[e.track].level or 0
        local st = claims[e.track .. ':' .. e.level] and 'claimed' or (lvl >= e.level and 'claimable' or 'locked')
        rewards[#rewards + 1] = { track = e.track, level = e.level, state = st, reward = rewardParts(e.reward) }
    end

    local at, atLabel = activeTitle(cid)
    local boosters = {}
    for _, b in ipairs(profile.boosters or {}) do
        boosters[#boosters + 1] = { kind = b.kind, multiplier = b.multiplier, remaining = b.remaining, expiresAt = b.expiresAt }
    end

    return {
        coins = profile.coins or 0,
        citizenid = cid,
        name = VP.charName(cid),
        playtime = snap.stats[Config.PlaytimeStat] or 0,
        activeTitle = at, activeTitleLabel = atLabel,
        tracks = tracks, stats = stats, achievements = achievements,
        achievementsUnlocked = c.count, achievementsTotal = #Config.Achievements,
        levelRewards = rewards, titles = listTitles(cid), perks = listPerks(cid), boosters = boosters,
        referral = VP.referralState and VP.referralState(src, cid) or nil,
    }
end
VP.buildState = buildState

-- ---------------------------------------------------------------------------------------------
-- callbacks (all validated + rate-limited)
-- ---------------------------------------------------------------------------------------------
local function guard(src, key, window, max)
    local cid = cidOf(src)
    if not cid then return nil end
    if econ('RateLimit', src, key, window, max) ~= true then return nil, true end
    return cid
end
VP.guard = guard

QBCore.Functions.CreateCallback('vbrp-prog:cb:state', function(src, cb)
    local cid, limited = guard(src, 'prog_state', 5, 6)
    if not cid then return cb({ ok = false, error = limited and 'Slow down.' or 'Not loaded.' }) end
    cb({ ok = true, state = buildState(src) })
end)

QBCore.Functions.CreateCallback('vbrp-prog:cb:claimLevel', function(src, cb, track, level)
    local cid, limited = guard(src, 'prog_claim', 10, 6)
    if not cid then return cb({ ok = false, error = limited and 'Slow down.' or 'Not loaded.' }) end
    if type(track) ~= 'string' or type(level) ~= 'number' then return cb({ ok = false, error = 'Invalid request.' }) end
    local ok, msg = claimLevel(cid, track, level)
    cb({ ok = ok, message = ok and msg or nil, error = (not ok) and msg or nil, state = buildState(src) })
end)

QBCore.Functions.CreateCallback('vbrp-prog:cb:claimAll', function(src, cb)
    local cid, limited = guard(src, 'prog_claimall', 10, 3)
    if not cid then return cb({ ok = false, error = limited and 'Slow down.' or 'Not loaded.' }) end
    local n = 0
    for _, e in ipairs(levelRewardList) do
        local okc = claimLevel(cid, e.track, e.level)
        if okc then n = n + 1 end
    end
    cb({ ok = n > 0, message = n > 0 and ('Claimed %d reward%s.'):format(n, n == 1 and '' or 's') or nil,
         error = n == 0 and 'Nothing to claim.' or nil, state = buildState(src) })
end)

QBCore.Functions.CreateCallback('vbrp-prog:cb:setTitle', function(src, cb, titleId)
    local cid, limited = guard(src, 'prog_title', 10, 6)
    if not cid then return cb({ ok = false, error = limited and 'Slow down.' or 'Not loaded.' }) end
    if titleId ~= nil and (type(titleId) ~= 'string' or not Config.Titles[titleId]) then return cb({ ok = false, error = 'Unknown title.' }) end
    if titleId then
        local own = MySQL.scalar.await('SELECT 1 FROM vbrp_prog_titles WHERE citizenid = ? AND title = ?', { cid, titleId })
        if not own then return cb({ ok = false, error = 'You have not unlocked that title.' }) end
    end
    VP.ensureProfile(cid)
    MySQL.update.await('UPDATE vbrp_prog_profile SET active_title = ? WHERE citizenid = ?', { titleId, cid })
    cb({ ok = true, message = titleId and ('Title set: ' .. Config.Titles[titleId][1]) or 'Title cleared.', state = buildState(src) })
end)

QBCore.Functions.CreateCallback('vbrp-prog:cb:claimPerk', function(src, cb, perkId)
    local cid, limited = guard(src, 'prog_perk', 10, 6)
    if not cid then return cb({ ok = false, error = limited and 'Slow down.' or 'Not loaded.' }) end
    if not isInt(perkId) or perkId < 1 then return cb({ ok = false, error = 'Invalid request.' }) end
    local row = MySQL.single.await('SELECT id, kind, data, uses FROM vbrp_prog_perks WHERE id = ? AND citizenid = ?', { perkId, cid })
    if not row or row.uses < 1 then return cb({ ok = false, error = 'Not available.' }) end
    local ok, data = pcall(json.decode, row.data or '{}')
    if not ok or type(data) ~= 'table' then return cb({ ok = false, error = 'Corrupt reward.' }) end
    local name, count, info
    if row.kind == 'voucher' then name, count = data.item, 1
    elseif row.kind == 'item_pending' then name, count, info = data.name, tonumber(data.count) or 1, data.info
    else return cb({ ok = false, error = 'That perk is used in the shop.' }) end
    if type(name) ~= 'string' or not QBCore.Shared.Items[name] or not isInt(count) or count < 1 then return cb({ ok = false, error = 'Invalid item.' }) end
    local can, why = exports['qb-inventory']:CanAddItem(src, name, count)
    if not can then return cb({ ok = false, error = why == 'weight' and 'Too heavy: free up some weight first.' or 'Inventory full.' }) end
    -- consume atomically first, give second; restore on failure
    local took = MySQL.update.await('UPDATE vbrp_prog_perks SET uses = uses - 1 WHERE id = ? AND citizenid = ? AND uses > 0', { perkId, cid })
    if took < 1 then return cb({ ok = false, error = 'Already claimed.' }) end
    local added = exports['qb-inventory']:AddItem(src, name, count, false, info or itemInfoFor(name), 'vbrp-progression')
    if not added then
        MySQL.update.await('UPDATE vbrp_prog_perks SET uses = uses + 1 WHERE id = ? AND citizenid = ?', { perkId, cid })
        return cb({ ok = false, error = 'Could not add the item.' })
    end
    cb({ ok = true, message = ('%s x%d added to your inventory.'):format(itemLabel(name), count), state = buildState(src) })
end)

-- ---------------------------------------------------------------------------------------------
-- commands / lifecycle
-- ---------------------------------------------------------------------------------------------
local function openFor(src, tab)
    local cid, limited = guard(src, 'prog_open', 5, 4)
    if not cid then
        if limited then TriggerClientEvent('vbrp:client:toast', src, 'error', 'Slow down', 'Try again in a moment.', 3000) end
        return
    end
    TriggerClientEvent('vbrp-prog:client:open', src, tab or 'overview', buildState(src))
end
VP.openFor = openFor

RegisterCommand('progress', function(src)
    if src == 0 then return end
    openFor(src, 'overview')
end, false)

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local cid = player and player.PlayerData and player.PlayerData.citizenid
    if not cid then return end
    unlockedCache[cid] = nil
    CreateThread(function()
        VP.ensureProfile(cid)
        if VP.onPlayerLoaded then VP.onPlayerLoaded(player) end
        Wait(8000)
        pcall(evalPass, cid)
    end)
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    local cid = cidOf(src)
    if cid then unlockedCache[cid] = nil; nameCache[cid] = nil end
end)

CreateThread(function()
    local deadline = GetGameTimer() + 60000
    while GetResourceState('vbrp-economy') ~= 'started' and GetGameTimer() < deadline do Wait(500) end
    for _, q in ipairs(SCHEMA) do MySQL.query.await(q) end
    -- mark every pre-existing character as legacy so they cannot redeem referral codes
    local seeded = MySQL.scalar.await("SELECT v FROM vbrp_prog_meta WHERE k = 'legacy_seeded'")
    if not seeded then
        MySQL.update.await('INSERT IGNORE INTO vbrp_prog_profile (citizenid, first_seen, legacy) SELECT citizenid, 0, 1 FROM players')
        MySQL.update.await("INSERT IGNORE INTO vbrp_prog_meta (k, v) VALUES ('legacy_seeded', ?)", { tostring(now()) })
    end
    if VP.initReferral then VP.initReferral() end
    VP.ready = true
    print(('[vbrp-progression] ready: %d achievements, %d level rewards'):format(#Config.Achievements, #levelRewardList))
    -- characters already online when the resource (re)starts
    for _, p in pairs(QBCore.Functions.GetQBPlayers()) do
        local cid = p and p.PlayerData and p.PlayerData.citizenid
        if cid then
            VP.ensureProfile(cid)
            if VP.onPlayerLoaded then VP.onPlayerLoaded(p) end
        end
    end
end)

-- ---------------------------------------------------------------------------------------------
-- exports
-- ---------------------------------------------------------------------------------------------
exports('ListAchievementDefs', function()
    local out = {}
    for _, d in ipairs(Config.Achievements) do
        out[#out + 1] = {
            id = d.id, name = d.name, desc = d.desc, group = d.group, rarity = d.rarity,
            stat = d.stat, goal = d.goal, level = d.level, rep = d.rep, levels = d.levels, meta = d.meta,
            reward = d.reward, rewardText = rewardParts(d.reward),
        }
    end
    return out
end)

exports('GetLevelRewards', function()
    local out = {}
    for _, e in ipairs(levelRewardList) do
        out[#out + 1] = { track = e.track, level = e.level, reward = e.reward, rewardText = rewardParts(e.reward) }
    end
    return out
end)

-- perks for vbrp-shop: GetPerks(src, kind?) / ConsumePerk(src, perkId) / RefundPerk(src, perkId)
exports('GetPerks', function(src, kind)
    local cid = type(src) == 'number' and cidOf(src) or src
    if type(cid) ~= 'string' then return {} end
    local out = {}
    for _, p in ipairs(listPerks(cid)) do
        if not kind or p.kind == kind then out[#out + 1] = p end
    end
    return out
end)

exports('ConsumePerk', function(src, perkId)
    local cid = type(src) == 'number' and cidOf(src) or src
    if type(cid) ~= 'string' or not isInt(perkId) then return false end
    local row = MySQL.single.await('SELECT data, kind FROM vbrp_prog_perks WHERE id = ? AND citizenid = ?', { perkId, cid })
    if not row or row.kind ~= 'shop_discount' then return false end
    local took = MySQL.update.await(
        'UPDATE vbrp_prog_perks SET uses = uses - 1 WHERE id = ? AND citizenid = ? AND uses > 0 AND (expires_at IS NULL OR expires_at > ?)',
        { perkId, cid, now() })
    if took < 1 then return false end
    local ok, data = pcall(json.decode, row.data or '{}')
    return true, ok and data or {}
end)

exports('RefundPerk', function(src, perkId)
    local cid = type(src) == 'number' and cidOf(src) or src
    if type(cid) ~= 'string' or not isInt(perkId) then return false end
    return MySQL.update.await("UPDATE vbrp_prog_perks SET uses = uses + 1 WHERE id = ? AND citizenid = ? AND kind = 'shop_discount' AND uses < 1", { perkId, cid }) > 0
end)

exports('GetTitle', function(src)
    local cid = type(src) == 'number' and cidOf(src) or src
    if type(cid) ~= 'string' then return nil end
    local id, label = activeTitle(cid)
    return label, id
end)
