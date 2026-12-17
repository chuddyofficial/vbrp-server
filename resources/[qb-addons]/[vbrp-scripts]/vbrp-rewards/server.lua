local QBCore = exports['qb-core']:GetCoreObject()
local RES = GetCurrentResourceName()

local S = {}        -- src -> session { cid, row, lastPos, lastMove, lastInput, statSecs, dirty, busy, lastReq }
local ready = false

MySQL.ready(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_rewards (
        citizenid VARCHAR(64) NOT NULL PRIMARY KEY,
        streak INT NOT NULL DEFAULT 0,
        last_claim INT NOT NULL DEFAULT 0,
        playtime_seconds BIGINT NOT NULL DEFAULT 0,
        claimed_milestones TEXT NULL
    )]])
    ready = true
end)

-- ---------------------------------------------------------------- helpers
local function today()
    return (os.time() + (Config.DayOffsetHours or 0) * 3600) // 86400
end

local function secondsToReset()
    local nextDay = (today() + 1) * 86400 - (Config.DayOffsetHours or 0) * 3600
    return math.max(0, nextDay - os.time())
end

local function econ() return exports['vbrp-economy'] end
local function inv() return exports['qb-inventory'] end

local function itemLabel(name)
    local it = QBCore.Shared.Items[name]
    return it and it.label or name
end

local function describe(def)
    local out = {}
    for _, it in ipairs(def.items or {}) do
        out[#out + 1] = { kind = 'item', name = it[1], label = itemLabel(it[1]), amount = it[2] }
    end
    if def.coins and def.coins > 0 then out[#out + 1] = { kind = 'coins', label = 'Beach Coins', amount = def.coins } end
    if def.xp then out[#out + 1] = { kind = 'xp', label = 'XP', amount = def.xp[2] } end
    return out
end

local function logClaim(s, src, kind, what)
    local name = GetPlayerName(src) or '?'
    print(('[vbrp-rewards] %s claim: %s (%s) cid=%s -> %s'):format(kind, name, src, s.cid, what))
    pcall(function()
        econ():Audit(nil, 'rewards.' .. kind, s.cid, { reward = what, streak = s.row.streak }, 0)
    end)
end

local function notify(src, msg, typ)
    TriggerClientEvent('QBCore:Notify', src, msg, typ or 'primary', 6000)
end

-- check inventory room for every item first
local function canCarry(src, def)
    for _, it in ipairs(def.items or {}) do
        local ok, r = pcall(function() return inv():CanAddItem(src, it[1], it[2]) end)
        if not ok or not r then return false, itemLabel(it[1]) end
    end
    return true
end

local function giveAll(src, def, reason)
    for _, it in ipairs(def.items or {}) do
        local ok, r = pcall(function() return inv():AddItem(src, it[1], it[2], false, false, reason) end)
        if not ok or not r then print(('[vbrp-rewards] AddItem failed %s x%s for %s'):format(it[1], it[2], src)) end
    end
    if def.coins and def.coins > 0 then
        pcall(function() econ():AddCoins(src, def.coins, reason) end)
    end
    if def.xp then
        pcall(function() econ():AwardXP(src, def.xp[1], def.xp[2], reason) end)
    end
end

-- ---------------------------------------------------------------- data
local function loadRow(cid)
    local r = MySQL.single.await('SELECT streak, last_claim, playtime_seconds, claimed_milestones FROM vbrp_rewards WHERE citizenid = ?', { cid })
    if not r then
        MySQL.update.await('INSERT IGNORE INTO vbrp_rewards (citizenid, claimed_milestones) VALUES (?, ?)', { cid, '[]' })
        r = { streak = 0, last_claim = 0, playtime_seconds = 0, claimed_milestones = '[]' }
    end
    local ms = {}
    local ok, arr = pcall(json.decode, r.claimed_milestones or '[]')
    if ok and type(arr) == 'table' then for _, h in ipairs(arr) do ms[tonumber(h)] = true end end
    return { streak = tonumber(r.streak) or 0, last = tonumber(r.last_claim) or 0, play = tonumber(r.playtime_seconds) or 0, ms = ms }
end

local function msJson(ms)
    local arr = {}
    for h in pairs(ms) do arr[#arr + 1] = h end
    table.sort(arr)
    return json.encode(arr)
end

local function flush(s)
    if not s.dirty or s.flushing then return end
    s.flushing = true
    s.dirty = false
    local ok = pcall(MySQL.update.await, 'UPDATE vbrp_rewards SET playtime_seconds = ? WHERE citizenid = ?', { s.row.play, s.cid })
    if not ok then s.dirty = true end
    s.flushing = false
end

local function startSession(src)
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return end
    while not ready do Wait(250) end
    local cid = p.PlayerData.citizenid
    local ped = GetPlayerPed(src)
    local c = ped ~= 0 and GetEntityCoords(ped) or vector3(0, 0, 0)
    S[src] = {
        cid = cid, row = loadRow(cid), lastPos = c, lastMove = os.time(),
        lastInput = 0, statSecs = 0, dirty = false, busy = false, lastReq = 0, lastInputAt = 0,
    }
    if Config.PopupOnLogin then
        SetTimeout(Config.PopupDelayMs or 25000, function()
            local s = S[src]
            if s and s.row.last < today() then TriggerClientEvent('vbrp-rewards:client:popup', src) end
        end)
    end
end

local function endSession(src)
    local s = S[src]
    if s then flush(s); S[src] = nil end
end

AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local src = Player and Player.PlayerData and Player.PlayerData.source
    if src then CreateThread(function() startSession(src) end) end
end)
RegisterNetEvent('QBCore:Server:OnPlayerUnload', function(src) endSession(src) end)
AddEventHandler('playerDropped', function() endSession(source) end)

CreateThread(function()
    while not ready do Wait(500) end
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if src and not S[src] then CreateThread(function() startSession(src) end) end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, s in pairs(S) do flush(s) end
end)

-- ---------------------------------------------------------------- playtime
-- client input pings (rate limited); only extends stationary credit, capped by StationaryMaxSeconds
RegisterNetEvent('vbrp-rewards:server:input', function()
    local src = source
    local s = S[src]
    if not s then return end
    local now = os.time()
    if now - s.lastInputAt < (Config.InputReportSeconds or 120) - 5 then return end
    s.lastInputAt = now
    s.lastInput = now
end)

CreateThread(function()
    local tick = Config.TickSeconds or 60
    local lastFlush = os.time()
    while true do
        Wait(tick * 1000)
        local now = os.time()
        for src, s in pairs(S) do
            local ped = GetPlayerPed(src)
            if ped and ped ~= 0 then
                local c = GetEntityCoords(ped)
                if #(c - s.lastPos) >= (Config.MoveMeters or 2.0) then
                    s.lastMove = now
                    s.statSecs = 0
                end
                s.lastPos = c
                local active = false
                if now - s.lastMove < (Config.AfkSeconds or 300) then
                    active = true
                elseif now - s.lastInput < (Config.AfkSeconds or 300) and s.statSecs < (Config.StationaryMaxSeconds or 1200) then
                    active = true
                    s.statSecs = s.statSecs + tick
                end
                if active then
                    s.row.play = s.row.play + tick
                    s.dirty = true
                end
            end
        end
        if now - lastFlush >= (Config.FlushSeconds or 300) then
            lastFlush = now
            for _, s in pairs(S) do flush(s) end
        end
    end
end)

-- ---------------------------------------------------------------- payload
local function buildState(s)
    local td = today()
    local claimedToday = s.row.last == td
    local broken = s.row.last > 0 and (td - s.row.last) > ((Config.GraceDays or 1) + 1)
    local curStreak = broken and 0 or s.row.streak
    local todayDay, claimedUpTo
    if claimedToday then
        claimedUpTo = ((s.row.streak - 1) % 7) + 1
        todayDay = nil
    else
        local nextStreak = curStreak + 1
        todayDay = ((nextStreak - 1) % 7) + 1
        claimedUpTo = todayDay - 1
    end
    local days = {}
    for i = 1, 7 do
        local d = Config.Daily[i]
        local st = 'locked'
        if i <= claimedUpTo then st = 'claimed' elseif i == todayDay then st = 'today' end
        days[i] = { day = i, state = st, rewards = describe(d) }
    end
    local ms = {}
    for _, m in ipairs(Config.Milestones) do
        local need = m.hours * 3600
        ms[#ms + 1] = {
            hours = m.hours, label = m.label, rewards = describe(m),
            reached = s.row.play >= need, claimed = s.row.ms[m.hours] == true,
        }
    end
    return {
        days = days, streak = curStreak, canClaim = not claimedToday, resetIn = secondsToReset(),
        playSeconds = s.row.play, milestones = ms,
    }
end

local function push(src)
    local s = S[src]
    if s then TriggerClientEvent('vbrp-rewards:client:state', src, buildState(s)) end
end

RegisterNetEvent('vbrp-rewards:server:request', function()
    local src = source
    local s = S[src]
    if not s then return notify(src, 'Rewards are still loading, try again in a moment.', 'error') end
    local now = os.time()
    if now - s.lastReq < 1 then return end
    s.lastReq = now
    push(src)
end)

-- ---------------------------------------------------------------- claims
RegisterNetEvent('vbrp-rewards:server:claimDaily', function()
    local src = source
    local s = S[src]
    if not s or s.busy then return end
    s.busy = true
    local ok, err = pcall(function()
        local td = today()
        if s.row.last >= td then return notify(src, 'You already claimed today. Come back after the reset.', 'error') end
        local broken = s.row.last > 0 and (td - s.row.last) > ((Config.GraceDays or 1) + 1)
        local newStreak = (broken and 0 or s.row.streak) + 1
        local day = ((newStreak - 1) % 7) + 1
        local def = Config.Daily[day]
        local can, what = canCarry(src, def)
        if not can then return notify(src, 'Not enough inventory space for ' .. tostring(what) .. '.', 'error') end
        if def.coins and def.coins > 0 then
            local capOk = econ():CheckPayoutCap(src, Config.PayoutSource, def.coins)
            if not capOk then return notify(src, 'Reward limit reached for this hour, try again shortly.', 'error') end
        end
        local affected = MySQL.update.await('UPDATE vbrp_rewards SET streak = ?, last_claim = ? WHERE citizenid = ? AND last_claim < ?',
            { newStreak, td, s.cid, td })
        if not affected or affected < 1 then return notify(src, 'You already claimed today.', 'error') end
        s.row.streak, s.row.last = newStreak, td
        giveAll(src, def, 'vbrp-rewards daily day ' .. day)
        logClaim(s, src, 'daily', ('day %d (streak %d)'):format(day, newStreak))
        notify(src, ('Daily reward claimed: day %d, streak %d.'):format(day, newStreak), 'success')
    end)
    s.busy = false
    if not ok then print('[vbrp-rewards] claimDaily error: ' .. tostring(err)) end
    push(src)
end)

RegisterNetEvent('vbrp-rewards:server:claimMilestone', function(hours)
    local src = source
    local s = S[src]
    hours = tonumber(hours)
    if not s or s.busy or not hours then return end
    s.busy = true
    local ok, err = pcall(function()
        local def
        for _, m in ipairs(Config.Milestones) do if m.hours == hours then def = m break end end
        if not def then return end
        if s.row.ms[hours] then return notify(src, 'Milestone already claimed.', 'error') end
        if s.row.play < hours * 3600 then return notify(src, 'You have not reached that milestone yet.', 'error') end
        local can, what = canCarry(src, def)
        if not can then return notify(src, 'Not enough inventory space for ' .. tostring(what) .. '.', 'error') end
        if def.coins and def.coins > 0 then
            if not econ():CheckPayoutCap(src, Config.PayoutSource, def.coins) then
                return notify(src, 'Reward limit reached for this hour, try again shortly.', 'error')
            end
        end
        s.row.ms[hours] = true
        local affected = MySQL.update.await('UPDATE vbrp_rewards SET claimed_milestones = ?, playtime_seconds = ? WHERE citizenid = ?',
            { msJson(s.row.ms), s.row.play, s.cid })
        if not affected then s.row.ms[hours] = nil return notify(src, 'Could not save, try again.', 'error') end
        giveAll(src, def, 'vbrp-rewards milestone ' .. hours .. 'h')
        logClaim(s, src, 'milestone', hours .. 'h')
        notify(src, ('Playtime milestone claimed: %dh - %s.'):format(hours, def.label), 'success')
    end)
    s.busy = false
    if not ok then print('[vbrp-rewards] claimMilestone error: ' .. tostring(err)) end
    push(src)
end)

-- ---------------------------------------------------------------- commands
QBCore.Commands.Add(Config.Command, 'Open daily rewards and playtime milestones', {}, false, function(source)
    TriggerClientEvent('vbrp-rewards:client:open', source)
end)

QBCore.Commands.Add(Config.AdminCommand, 'Rewards admin: [id] reset | streak [n] | playtime [hours]', {
    { name = 'id', help = 'Server ID' },
    { name = 'action', help = 'reset | streak | playtime' },
    { name = 'value', help = 'number (streak / hours)' },
}, false, function(source, args)
    local target = tonumber(args[1])
    local action = args[2] and args[2]:lower()
    local s = target and S[target]
    if not s then return notify(source, 'Target not loaded.', 'error') end
    local who = GetPlayerName(source) or 'console'
    if action == 'reset' then
        s.row.streak, s.row.last = 0, 0
        MySQL.update.await('UPDATE vbrp_rewards SET streak = 0, last_claim = 0 WHERE citizenid = ?', { s.cid })
    elseif action == 'streak' then
        local n = math.floor(tonumber(args[3]) or -1)
        if n < 0 or n > 1000 then return notify(source, 'Usage: /rewardadmin [id] streak [0-1000]', 'error') end
        -- next claim continues from n (last_claim set to yesterday so today is claimable)
        s.row.streak, s.row.last = n, today() - 1
        MySQL.update.await('UPDATE vbrp_rewards SET streak = ?, last_claim = ? WHERE citizenid = ?', { n, s.row.last, s.cid })
    elseif action == 'playtime' then
        local h = tonumber(args[3])
        if not h or h < 0 or h > 10000 then return notify(source, 'Usage: /rewardadmin [id] playtime [hours]', 'error') end
        s.row.play = math.floor(h * 3600)
        MySQL.update.await('UPDATE vbrp_rewards SET playtime_seconds = ? WHERE citizenid = ?', { s.row.play, s.cid })
    else
        return notify(source, 'Usage: /rewardadmin [id] reset | streak [n] | playtime [hours]', 'error')
    end
    print(('[vbrp-rewards] ADMIN %s (%s): %s -> %s %s'):format(who, source, s.cid, action, tostring(args[3] or '')))
    pcall(function() econ():Audit(source, 'rewards.admin.' .. action, s.cid, { value = args[3] }, 1) end)
    notify(source, 'Done: ' .. action .. ' on ' .. target, 'success')
    push(target)
end, 'admin')
