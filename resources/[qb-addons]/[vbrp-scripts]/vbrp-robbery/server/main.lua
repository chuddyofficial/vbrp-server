local QBCore = exports['qb-core']:GetCoreObject()

local cd = {}          -- ['storeId:kindKey'] = ready_at (os.time)
local locks = {}       -- ['storeId:kindKey'] = { src, token, startMs, minMs, expires, store, kind, index, method, tool }
local playerLock = {}  -- [src] = key
local playerCd = {}    -- [citizenid] = ready_at
local lastReq = {}     -- [src] = { [name] = ms }

local UNARMED = GetHashKey('WEAPON_UNARMED')
local BAD_GROUPS = { [-728555052] = true, [-1609580060] = true, [1548507267] = true }

-- ---------------------------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------------------------
local function dbg(...) if Config.Debug then print('[vbrp-robbery]', ...) end end

local function rate(src, name)
    local t = lastReq[src]
    if not t then t = {}; lastReq[src] = t end
    local now = GetGameTimer()
    if t[name] and now - t[name] < Config.RateLimitMs then return false end
    t[name] = now
    return true
end

local function notify(src, msg, typ)
    if not src or src <= 0 then print('[vbrp-robbery] ' .. tostring(msg)); return end
    TriggerClientEvent('ox_lib:notify', src, { title = 'Robbery', description = msg, type = typ or 'inform' })
end

local function makeToken()
    return ('%x%x%x'):format(math.random(0, 0x7FFFFFFF), math.random(0, 0x7FFFFFFF), GetGameTimer())
end

local function keyOf(storeId, kind, index)
    return storeId .. ':' .. Config.KindKey(kind, index)
end

local function targetCoords(store, kind, index)
    if kind == 'safe' then return store.safe end
    return store.registers[index]
end

local function releaseLock(key)
    local l = locks[key]
    if l then
        if playerLock[l.src] == key then playerLock[l.src] = nil end
        locks[key] = nil
    end
end

local function setCooldown(storeId, kindKey, seconds)
    local key = storeId .. ':' .. kindKey
    local ready = os.time() + seconds
    cd[key] = ready
    MySQL.insert('INSERT INTO vbrp_robbery_cd (store_id, kind, ready_at) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE ready_at = VALUES(ready_at)',
        { storeId, kindKey, ready })
end

local function countPolice()
    local n = 0
    for _, p in pairs(QBCore.Functions.GetQBPlayers()) do
        local job = p.PlayerData.job
        if job and job.type == 'leo' and job.onduty then n = n + 1 end
    end
    return n
end

local function hasItem(src, name)
    local ok, r = pcall(function() return exports['qb-inventory']:HasItem(src, name, 1) end)
    if ok and r ~= nil then return r and true or false end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false end
    local it = P.Functions.GetItemByName(name)
    return it ~= nil and (it.amount or 0) >= 1
end

local function giveItem(src, name, amount, info, reason)
    local ok, r = pcall(function()
        if exports['qb-inventory']:CanAddItem(src, name, amount) == false then return false end
        return exports['qb-inventory']:AddItem(src, name, amount, false, info or false, reason or 'vbrp-robbery')
    end)
    return ok and r == true
end

local function takeItem(src, name)
    pcall(function() exports['qb-inventory']:RemoveItem(src, name, 1, false, 'vbrp-robbery: tool broke') end)
end

local function isArmed(ped)
    local w = GetSelectedPedWeapon(ped)
    if not w or w == 0 or w == UNARMED then return false end
    if not Config.RequireFirearm then return true end
    local ok, grp = pcall(GetWeapontypeGroup, w)
    if ok and grp and BAD_GROUPS[grp] then return false end
    return true
end

local function playerState(src, Player, coords)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false, 'No ped.' end
    local md = Player.PlayerData.metadata or {}
    if md.isdead or md.inlaststand or GetEntityHealth(ped) <= 101 then return false, 'You are in no state to do that.' end
    if md.ishandcuffed then return false, 'You are cuffed.' end
    if GetVehiclePedIsIn(ped, false) ~= 0 then return false, 'Get out of the vehicle.' end
    local pc = GetEntityCoords(ped)
    if #(pc - coords) > Config.MaxDistance then return false, 'You are too far away.' end
    return true, nil, ped
end

local function strMin(sec)
    return ('%d min'):format(math.max(1, math.ceil(sec / 60)))
end

local function rollItems(list)
    local out = {}
    for _, it in ipairs(list or {}) do
        if QBCore.Shared.Items[it.name] and math.random() < it.chance then
            out[#out + 1] = { name = it.name, amount = math.random(it.min, it.max) }
        end
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- police alert
-- ---------------------------------------------------------------------------------------------
local function alertPolice(src, storeId, coords, silent)
    local store = Config.Stores[storeId]
    for _, p in pairs(QBCore.Functions.GetQBPlayers()) do
        local job = p.PlayerData.job
        if job and job.type == 'leo' and job.onduty then
            TriggerClientEvent('vbrp-robbery:client:policeAlert', p.PlayerData.source, store.label, coords, Config.Alert.BlipSeconds)
        end
    end
    -- the robber's own client files the standard ps-dispatch 10-90 call
    TriggerClientEvent('vbrp-robbery:client:dispatch', src, silent)
end

-- ---------------------------------------------------------------------------------------------
-- DB
-- ---------------------------------------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_robbery_cd (
        store_id VARCHAR(48) NOT NULL,
        kind VARCHAR(32) NOT NULL,
        ready_at INT NOT NULL,
        PRIMARY KEY (store_id, kind)
    )]])
    local rows = MySQL.query.await('SELECT store_id, kind, ready_at FROM vbrp_robbery_cd WHERE ready_at > ?', { os.time() }) or {}
    for _, r in ipairs(rows) do cd[r.store_id .. ':' .. r.kind] = tonumber(r.ready_at) end
    dbg('loaded', #rows, 'cooldowns')
end)

-- ---------------------------------------------------------------------------------------------
-- start
-- ---------------------------------------------------------------------------------------------
lib.callback.register('vbrp-robbery:start', function(src, storeId, kind, index, heldUp)
    if not rate(src, 'start') then return { ok = false, msg = 'Slow down.' } end
    if type(storeId) ~= 'string' or (kind ~= 'register' and kind ~= 'safe') then return { ok = false, msg = 'Invalid target.' } end
    local store = Config.Stores[storeId]
    if not store then return { ok = false, msg = 'Invalid store.' } end
    index = tonumber(index) or 1
    index = math.floor(index)
    local coords = targetCoords(store, kind, index)
    if not coords then return { ok = false, msg = 'Invalid target.' } end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return { ok = false, msg = 'No player.' } end
    local cid = Player.PlayerData.citizenid
    local now = os.time()
    local key = keyOf(storeId, kind, index)

    if playerLock[src] then return { ok = false, msg = 'You are already busy.' } end
    local okState, why, ped = playerState(src, Player, coords)
    if not okState then return { ok = false, msg = why } end

    if (playerCd[cid] or 0) > now then
        return { ok = false, msg = 'You are laying low. Try again in ' .. strMin(playerCd[cid] - now) .. '.' }
    end
    if countPolice() < Config.MinPolice then
        return { ok = false, msg = 'Not enough police in the city.' }
    end
    if (cd[key] or 0) > now then
        return { ok = false, msg = kind == 'safe' and 'The safe is empty. Come back later.' or 'The till is empty. Come back later.' }
    end
    local l = locks[key]
    if l and l.expires > now then return { ok = false, msg = 'Someone is already working on that.' } end
    if l then releaseLock(key) end

    local method, tier, tool, duration, minMs
    if kind == 'register' then
        local c = Config.Register
        duration = math.random(c.Duration.min, c.Duration.max)
        if isArmed(ped) then
            method = 'force'
            if heldUp == true and Config.Clerk.Enabled then
                duration = math.floor(duration * c.HoldupFactor)
            end
        elseif hasItem(src, Config.Items.lockpick) or hasItem(src, Config.Items.advancedlockpick) then
            method = 'pick'
            tier = c.LockpickTier
            tool = hasItem(src, Config.Items.lockpick) and Config.Items.lockpick or Config.Items.advancedlockpick
            duration = c.LockpickDuration
        else
            return { ok = false, msg = 'You need a weapon in hand or a lockpick.' }
        end
    else
        local c = Config.Safe
        for _, t in ipairs(c.Tools) do
            if hasItem(src, t.item) then
                method, tier, tool = 'safe', t.tier, t.item
                duration = math.floor(math.random(c.Duration.min, c.Duration.max) * t.speed)
                break
            end
        end
        if not method then return { ok = false, msg = 'You need a drill or a lockpick for the safe.' } end
    end
    minMs = math.floor(duration * 0.85)

    local token = makeToken()
    locks[key] = {
        src = src, token = token, startMs = GetGameTimer(), minMs = minMs, expires = now + Config.AttemptTimeout,
        store = storeId, kind = kind, index = index, method = method, tool = tool, coords = coords,
    }
    playerLock[src] = key

    -- alarm roll at start
    local chance = kind == 'safe' and Config.Alert.SafeStartChance or Config.Alert.RegisterStartChance
    if math.random() < chance then
        locks[key].alerted = true
        alertPolice(src, storeId, coords, math.random() < Config.Alert.SilentChance)
    end

    return { ok = true, token = token, method = method, tier = tier, duration = duration }
end)

-- ---------------------------------------------------------------------------------------------
-- finish / fail / cancel
-- ---------------------------------------------------------------------------------------------
local function ownedLock(src, token)
    local key = playerLock[src]
    local l = key and locks[key]
    if not l or l.src ~= src or l.token ~= token then return nil end
    return key, l
end

RegisterNetEvent('vbrp-robbery:server:cancel', function(token)
    local src = source
    local key = ownedLock(src, token)
    if key then releaseLock(key) end
end)

RegisterNetEvent('vbrp-robbery:server:fail', function(token)
    local src = source
    if not rate(src, 'fail') then return end
    local key, l = ownedLock(src, token)
    if not key then return end
    if l.tool and Config.ToolBreakChance[l.tool] and math.random() < Config.ToolBreakChance[l.tool] then
        takeItem(src, l.tool)
        notify(src, 'Your tool snapped.', 'error')
    end
    if not l.alerted and math.random() < 0.5 then
        alertPolice(src, l.store, l.coords, true)
    end
    setCooldown(l.store, Config.KindKey(l.kind, l.index), Config.FailCooldown)
    releaseLock(key)
end)

RegisterNetEvent('vbrp-robbery:server:finish', function(token)
    local src = source
    if not rate(src, 'finish') then return end
    local key, l = ownedLock(src, token)
    if not key then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then releaseLock(key); return end

    if GetGameTimer() - l.startMs < l.minMs then
        releaseLock(key)
        print(('[vbrp-robbery] %s finished too fast (%s)'):format(GetPlayerName(src) or src, key))
        TriggerEvent('qb-log:server:CreateLog', Config.LogChannel, 'Robbery: suspicious', 'red',
            ('%s (%s) finished %s too fast'):format(GetPlayerName(src), Player.PlayerData.citizenid, key))
        return
    end
    local okState, why = playerState(src, Player, l.coords)
    if not okState then releaseLock(key); notify(src, why, 'error'); return end

    local cfg = l.kind == 'safe' and Config.Safe or Config.Register
    local amount = math.random(cfg.Pay.min, cfg.Pay.max)
    amount = math.max(cfg.Pay.min, math.min(cfg.Pay.max, amount))
    local marked = math.random() < cfg.MarkedChance
    local paidAs = 'cash'
    if marked and giveItem(src, Config.Items.markedbills, 1, { worth = amount }, 'store-robbery') then
        paidAs = 'markedbills'
    else
        Player.Functions.AddMoney('cash', amount, 'store-robbery')
    end

    local gotItems = {}
    for _, it in ipairs(rollItems(cfg.Items)) do
        if giveItem(src, it.name, it.amount, false, 'store-robbery') then
            gotItems[#gotItems + 1] = ('%dx %s'):format(it.amount, QBCore.Shared.Items[it.name].label)
        end
    end

    setCooldown(l.store, Config.KindKey(l.kind, l.index), l.kind == 'safe' and Config.Cooldown.safe or Config.Cooldown.register)
    playerCd[Player.PlayerData.citizenid] = os.time() + Config.PlayerCooldown
    local store = Config.Stores[l.store]
    local coords, wasAlerted = l.coords, l.alerted
    releaseLock(key)

    if Config.Alert.ReportOnFinish and not wasAlerted then
        alertPolice(src, l.store, coords, true)
    end

    local msg = ('You got $%d%s'):format(amount, paidAs == 'markedbills' and ' in marked bills' or '')
    if #gotItems > 0 then msg = msg .. ' and ' .. table.concat(gotItems, ', ') end
    notify(src, msg .. '. ' .. Config.CameraLines[math.random(#Config.CameraLines)], 'success')
    TriggerClientEvent('vbrp-robbery:client:getaway', src, Config.GetawaySeconds)

    TriggerEvent('qb-log:server:CreateLog', Config.LogChannel, 'Store robbery', 'red',
        ('**%s** (%s) robbed the %s at **%s** for $%d as %s%s'):format(
            GetPlayerName(src), Player.PlayerData.citizenid, l.kind, store.label, amount, paidAs,
            #gotItems > 0 and (' + ' .. table.concat(gotItems, ', ')) or ''))

    if (Config.GeneralXP or 0) > 0 then
        pcall(function() exports['vbrp-economy']:AwardXP(src, 'general', Config.GeneralXP, 'store-robbery') end)
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local key = playerLock[src]
    if key then releaseLock(key) end
    lastReq[src] = nil
end)

-- expire stale locks
CreateThread(function()
    while true do
        Wait(15000)
        local now = os.time()
        for key, l in pairs(locks) do
            if l.expires <= now then releaseLock(key) end
        end
    end
end)

-- ---------------------------------------------------------------------------------------------
-- staff command
-- ---------------------------------------------------------------------------------------------
QBCore.Commands.Add('robbery', 'Robbery admin: list | reset <storeId|all> | tp <storeId>', {
    { name = 'action', help = 'list | reset | tp' },
    { name = 'store', help = 'store id or all' },
}, false, function(src, args)
    local action = (args[1] or 'list'):lower()
    local now = os.time()
    if action == 'list' then
        local lines = {}
        for id, s in pairs(Config.Stores) do
            local parts = {}
            for i = 1, #s.registers do
                local left = (cd[id .. ':' .. Config.KindKey('register', i)] or 0) - now
                parts[#parts + 1] = ('reg%d:%s'):format(i, left > 0 and strMin(left) or 'ready')
            end
            local sl = (cd[id .. ':safe'] or 0) - now
            parts[#parts + 1] = 'safe:' .. (sl > 0 and strMin(sl) or 'ready')
            lines[#lines + 1] = ('%s (%s) %s'):format(id, s.label, table.concat(parts, ' '))
        end
        table.sort(lines)
        for _, line in ipairs(lines) do
            if src == 0 then print(line) else TriggerClientEvent('chat:addMessage', src, { args = { 'Robbery', line } }) end
        end
        if src ~= 0 then notify(src, #lines .. ' stores listed in chat.') end
    elseif action == 'reset' then
        local target = args[2]
        if not target then return notify(src, 'Usage: /robbery reset <storeId|all>', 'error') end
        local n = 0
        for key in pairs(cd) do
            local id = key:match('^(.-):')
            if target == 'all' or id == target then cd[key] = nil; n = n + 1 end
        end
        if target == 'all' then
            MySQL.query('DELETE FROM vbrp_robbery_cd')
        else
            MySQL.query('DELETE FROM vbrp_robbery_cd WHERE store_id = ?', { target })
        end
        if src == 0 then print('reset ' .. n) else notify(src, 'Cooldowns reset: ' .. n, 'success') end
    elseif action == 'tp' then
        local s = Config.Stores[args[2] or '']
        if not s or src == 0 then return notify(src, 'Unknown store id.', 'error') end
        TriggerClientEvent('vbrp-robbery:client:tp', src, s.registers[1])
    end
end, 'admin')
