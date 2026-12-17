-- ============================================================================
--  vbrp-hunting  -  server (authoritative): animal registry/caps/cleanup, licence, skinning, butcher, poaching, XP
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

local animals = {}      -- [netId] = { species, zone, owner, t, deadAt, skinned }
local zoneStatus = {}   -- [zoneId] = 'open'|'closed'|'protected'
local zonesById = {}
local pending = {}      -- [src] = { nonce, netId, tier, t, species }
local lastPoach = {}    -- [src] = os.time()
local rate = {}         -- [src..key] = { n, t }
local streak = {}       -- [src] = { tiers... } last 10
local cache = {}        -- [citizenid] = { xp, kills }

for _, z in ipairs(Config.Zones) do zonesById[z.id] = z zoneStatus[z.id] = z.status end

-- ---------------------------------------------------------------------------
--  helpers
-- ---------------------------------------------------------------------------
local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 5000) end

local function rateOK(src, key, max, windowSec)
    local k = src .. ':' .. key
    local r = rate[k]
    local now = os.time()
    if not r or now - r.t >= windowSec then rate[k] = { n = 1, t = now } return true end
    if r.n >= max then return false end
    r.n = r.n + 1
    return true
end

local function inv() return exports['qb-inventory'] end
local function countItem(src, item)
    local ok, n = pcall(function() return inv():GetItemCount(src, item) end)
    return (ok and tonumber(n)) or 0
end
local function removeItem(src, item, n, why)
    local ok, r = pcall(function() return inv():RemoveItem(src, item, n, false, why or 'vbrp-hunting') end)
    return ok and r == true
end
local function canAdd(src, item, n)
    local ok, r = pcall(function() return inv():CanAddItem(src, item, n) end)
    return ok and r == true
end
local function addItem(src, item, n, info, why)
    local ok, r = pcall(function() return inv():AddItem(src, item, n, false, info or false, why or 'vbrp-hunting') end)
    return ok and r == true
end

local function getPlayer(src) return QBCore.Functions.GetPlayer(src) end

local function isStaff(src)
    if src == 0 then return true end
    return QBCore.Functions.HasPermission(src, Config.StaffPermission) == true
end

local function dist3(a, b) return #(vector3(a.x, a.y, a.z) - vector3(b.x, b.y, b.z)) end

local function playerNear(src, pos, reach)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return dist3(GetEntityCoords(ped), pos) <= reach
end

local function zoneAt(pos)
    for _, z in ipairs(Config.Zones) do
        local dx, dy = pos.x - z.coords.x, pos.y - z.coords.y
        if math.sqrt(dx * dx + dy * dy) <= z.radius then return z end
    end
    return nil
end

-- ---------------------------------------------------------------------------
--  DB / progression
-- ---------------------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_hunting (
        citizenid VARCHAR(64) NOT NULL PRIMARY KEY,
        xp INT NOT NULL DEFAULT 0,
        kills INT NOT NULL DEFAULT 0
    )]])
end)

local function getData(cid)
    if cache[cid] then return cache[cid] end
    local row = MySQL.single.await('SELECT xp, kills FROM vbrp_hunting WHERE citizenid = ?', { cid })
    cache[cid] = { xp = row and row.xp or 0, kills = row and row.kills or 0 }
    return cache[cid]
end

local function saveData(cid)
    local d = cache[cid]
    if not d then return end
    MySQL.update('INSERT INTO vbrp_hunting (citizenid, xp, kills) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE xp = VALUES(xp), kills = VALUES(kills)', { cid, d.xp, d.kills })
end

local function levelOf(xp) return math.min(Config.XP.maxLevel, math.floor(xp / Config.XP.perLevel) + 1) end

AddEventHandler('playerDropped', function()
    local src = source
    pending[src], lastPoach[src], streak[src] = nil, nil, nil
    local P = getPlayer(src)
    if P then
        local cid = P.PlayerData.citizenid
        if cache[cid] then saveData(cid) cache[cid] = nil end
    end
end)

-- ---------------------------------------------------------------------------
--  licence
-- ---------------------------------------------------------------------------
local function hasLicense(src)
    local P = getPlayer(src)
    if not P then return false end
    local ok, items = pcall(function() return inv():GetItemsByName(src, Config.License.item) end)
    if not ok or type(items) ~= 'table' then return false end
    for _, it in ipairs(items) do
        if it.info and it.info.citizenid == P.PlayerData.citizenid then return true end
    end
    return false
end

local function setMetaLicense(P, val)
    local lic = P.PlayerData.metadata and P.PlayerData.metadata['licences'] or {}
    lic.hunting = val
    P.Functions.SetMetaData('licences', lic)
end

local function npcNear(src, npc) return playerNear(src, vector3(npc.coords.x, npc.coords.y, npc.coords.z), Config.NpcUseDistance + 3.0) end

RegisterNetEvent('vbrp-hunting:server:buyLicense', function()
    local src = source
    local P = getPlayer(src)
    if not P or not rateOK(src, 'buy', 3, 10) then return end
    if not npcNear(src, Config.Ranger) then return end
    if hasLicense(src) then return notify(src, 'You already hold a valid hunting licence.', 'error') end
    local fee = Config.License.fee
    if not canAdd(src, Config.License.item, 1) then return notify(src, 'You cannot carry the licence.', 'error') end
    local paid = false
    if P.Functions.GetMoney('cash') >= fee then paid = P.Functions.RemoveMoney('cash', fee, 'hunting-license')
    elseif P.Functions.GetMoney('bank') >= fee then paid = P.Functions.RemoveMoney('bank', fee, 'hunting-license') end
    if not paid then return notify(src, ('A hunting licence costs $%d.'):format(fee), 'error') end
    local ci = P.PlayerData.charinfo or {}
    local info = { citizenid = P.PlayerData.citizenid, name = ((ci.firstname or '') .. ' ' .. (ci.lastname or '')), issued = os.date('%Y-%m-%d') }
    if not addItem(src, Config.License.item, 1, info, 'hunting licence') then
        P.Functions.AddMoney('cash', fee, 'hunting-license-refund')
        return notify(src, 'Could not issue the licence.', 'error')
    end
    setMetaLicense(P, true)
    notify(src, 'Hunting licence issued. Stay inside the open hunting zones.', 'success')
end)

-- ---------------------------------------------------------------------------
--  state callbacks
-- ---------------------------------------------------------------------------
local function perkText(level)
    local t = {}
    t[#t + 1] = ('+%d%% chance to bump kill quality'):format(math.floor((level - 1) * Config.Perks.primeUpgradePerLevel * 100 + 0.5))
    t[#t + 1] = ('+%d%% sale prices'):format(math.floor((level - 1) * Config.Perks.priceBonusPerLevel * 100 + 0.5))
    if level >= Config.Perks.extraMeatLevel then t[#t + 1] = '+1 meat on good kills' end
    return table.concat(t, ', ')
end

lib.callback.register('vbrp-hunting:state', function(src)
    local P = getPlayer(src)
    if not P then return nil end
    local d = getData(P.PlayerData.citizenid)
    local lvl = levelOf(d.xp)
    return {
        license = hasLicense(src), xp = d.xp, kills = d.kills, level = lvl, maxLevel = Config.XP.maxLevel,
        nextXp = lvl < Config.XP.maxLevel and lvl * Config.XP.perLevel or nil,
        perks = perkText(lvl), zones = zoneStatus, fee = Config.License.fee,
    }
end)

-- ---------------------------------------------------------------------------
--  animal registry (client spawns, server validates + caps)
-- ---------------------------------------------------------------------------
local function zoneCount(zid)
    local n = 0
    for _, a in pairs(animals) do if a.zone == zid and not a.deadAt then n = n + 1 end end
    return n
end
local function ownerCount(src)
    local n = 0
    for _, a in pairs(animals) do if a.owner == src and not a.deadAt then n = n + 1 end end
    return n
end

lib.callback.register('vbrp-hunting:register', function(src, netId, species, zid)
    if type(netId) ~= 'number' or type(species) ~= 'string' or type(zid) ~= 'number' then return false end
    local z, sp = zonesById[zid], Config.Species[species]
    if not z or not sp or not z.species[species] then return false end
    if animals[netId] then return false end
    if zoneCount(zid) >= z.cap then return false end
    if ownerCount(src) >= Config.Spawn.perPlayer + 3 then return false end
    local ent = 0
    for _ = 1, 30 do
        ent = NetworkGetEntityFromNetworkId(netId)
        if ent and ent ~= 0 and DoesEntityExist(ent) then break end
        Wait(100)
    end
    if not ent or ent == 0 or not DoesEntityExist(ent) then return false end
    local ok = GetEntityModel(ent) == joaat(sp.model)
    local pos = GetEntityCoords(ent)
    local dx, dy = pos.x - z.coords.x, pos.y - z.coords.y
    if not ok or math.sqrt(dx * dx + dy * dy) > z.radius + 30.0 or not playerNear(src, pos, Config.Spawn.regMaxPlayerDist) then
        DeleteEntity(ent)
        return false
    end
    animals[netId] = { species = species, zone = zid, owner = src, t = os.time() }
    return true
end)

local function killAnimal(netId)
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
    animals[netId] = nil
end

local function anyPlayerNear(pos, reach)
    for _, id in ipairs(GetPlayers()) do
        local ped = GetPlayerPed(tonumber(id))
        if ped and ped ~= 0 and dist3(GetEntityCoords(ped), pos) <= reach then return true end
    end
    return false
end

CreateThread(function()
    while true do
        Wait(20000)
        local now = os.time()
        for netId, a in pairs(animals) do
            local ent = NetworkGetEntityFromNetworkId(netId)
            if not ent or ent == 0 or not DoesEntityExist(ent) then
                animals[netId] = nil
            else
                if not a.deadAt and GetEntityHealth(ent) <= 0 then a.deadAt = now end
                if a.deadAt then
                    if now - a.deadAt > Config.Spawn.deadSec then killAnimal(netId) end
                elseif now - a.t > Config.Spawn.lifeSec or not anyPlayerNear(GetEntityCoords(ent), Config.Spawn.serverDespawn) then
                    killAnimal(netId)
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for netId in pairs(animals) do killAnimal(netId) end
    for cid in pairs(cache) do saveData(cid) end
end)

-- ---------------------------------------------------------------------------
--  poaching
-- ---------------------------------------------------------------------------
--- server decides the reason from the player's position + licence; the client only says "I fired the rifle at an animal"
local function poachReason(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local z = zoneAt(GetEntityCoords(ped))
    if not z then return 'outside the hunting zones' end
    if zoneStatus[z.id] ~= 'open' then return (zoneStatus[z.id] == 'protected') and 'inside a protected reserve' or 'during closed season' end
    if not hasLicense(src) then return 'without a hunting licence' end
    return nil
end

local function applyPoach(src, reason)
    local now = os.time()
    if lastPoach[src] and now - lastPoach[src] < Config.Poach.cooldownSec then return end
    lastPoach[src] = now
    local P = getPlayer(src)
    if not P then return end
    local fine, left = Config.Poach.fine, Config.Poach.fine
    local cash = P.Functions.GetMoney('cash')
    if cash > 0 then
        local take = math.min(cash, left)
        if P.Functions.RemoveMoney('cash', take, 'hunting-poaching-fine') then left = left - take end
    end
    if left > 0 then
        local bank = P.Functions.GetMoney('bank')
        local take = math.min(bank, left)
        if take > 0 and P.Functions.RemoveMoney('bank', take, 'hunting-poaching-fine') then left = left - take end
    end
    notify(src, ('Poaching! You hunted %s. Fined $%d.'):format(reason, fine - left), 'error', 8000)
    if Config.Poach.dispatch then TriggerClientEvent('vbrp-hunting:client:alert', src) end
end

RegisterNetEvent('vbrp-hunting:server:shotAnimal', function()
    local src = source
    if not getPlayer(src) or not rateOK(src, 'poach', 6, 30) then return end
    local reason = poachReason(src)
    if reason then applyPoach(src, reason) end
end)

-- ---------------------------------------------------------------------------
--  skinning
-- ---------------------------------------------------------------------------
local function hasKnife(src)
    if not Config.RequireKnife then return true end
    for _, k in ipairs(Config.Knives) do
        if QBCore.Shared.Items[k] and countItem(src, k) > 0 then return true end
    end
    return false
end

local function isCleanWeapon(h)
    for _, w in ipairs(Config.CleanWeapons) do if w == h then return true end end
    return false
end

local function tierFromBone(bone)
    if type(bone) ~= 'number' or bone ~= bone or bone < 0 or bone > 99999 then return 'poor' end
    bone = math.floor(bone)
    if Config.Bones.prime[bone] then return 'prime' end
    if Config.Bones.good[bone] then return 'good' end
    return 'poor'
end

local function bumpTier(t) if t == 'poor' then return 'good' elseif t == 'good' then return 'prime' end return t end

local function computeTier(src, ent, bone, level)
    local tier = tierFromBone(bone)
    local okc, cause = pcall(GetPedCauseOfDeath, ent)
    cause = okc and cause or 0
    if cause ~= 0 and not isCleanWeapon(cause) then
        tier = 'poor'
    elseif cause == 0 and tier == 'prime' then
        tier = 'good'     -- unknown weapon: no clean-kill bonus
    elseif cause ~= 0 and math.random() < (level - 1) * Config.Perks.primeUpgradePerLevel then
        tier = bumpTier(tier)
    end
    -- anti spoof: nobody gets 8+ prime kills out of 10
    local s = streak[src] or {}
    local primes = 0
    for _, t in ipairs(s) do if t == 'prime' then primes = primes + 1 end end
    if tier == 'prime' and primes >= Config.PrimeStreakLimit then tier = 'good' end
    s[#s + 1] = tier
    if #s > 10 then table.remove(s, 1) end
    streak[src] = s
    return tier
end

RegisterNetEvent('vbrp-hunting:server:skinStart', function(netId, bone)
    local src = source
    local P = getPlayer(src)
    if not P or type(netId) ~= 'number' or not rateOK(src, 'skin', 8, 20) then return end
    if pending[src] and os.time() - pending[src].t < 30 then return end
    local a = animals[netId]
    if not a or a.skinned then return notify(src, 'This carcass cannot be field dressed.', 'error') end
    if a.lock and a.lock.src ~= src and os.time() - a.lock.t < 30 then return notify(src, 'Someone else is already working on this carcass.', 'error') end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then animals[netId] = nil return end
    if GetEntityHealth(ent) > 0 then return notify(src, 'It is still alive.', 'error') end
    if not playerNear(src, GetEntityCoords(ent), 4.5) then return end
    if not hasKnife(src) then return notify(src, 'You need a knife to field dress an animal.', 'error') end
    if Config.MustBeOwnKill then
        local oks, killer = pcall(GetPedSourceOfDeath, ent)
        if oks and killer and killer ~= 0 and killer ~= GetPlayerPed(src) then
            return notify(src, 'This is not your kill.', 'error')
        end
    end
    -- rules: poaching if closed/protected or no licence (carcass stays, nothing is given)
    local z = zonesById[a.zone]
    local why
    if zoneStatus[a.zone] == 'protected' then why = 'inside a protected reserve'
    elseif zoneStatus[a.zone] == 'closed' then why = 'during closed season'
    elseif not hasLicense(src) then why = 'without a hunting licence' end
    if why then
        applyPoach(src, why)
        TriggerClientEvent('vbrp-hunting:client:alert', src)
        return notify(src, 'You cannot take anything from this carcass: ' .. why .. '.', 'error')
    end
    local d = getData(P.PlayerData.citizenid)
    local tier = computeTier(src, ent, bone, levelOf(d.xp))
    local nonce = ('%d-%d-%d'):format(src, math.random(100000, 999999), os.time())
    a.lock = { src = src, t = os.time() }
    pending[src] = { nonce = nonce, netId = netId, tier = tier, t = os.time(), ms = GetGameTimer() }
    TriggerClientEvent('vbrp-hunting:client:skinBegin', src, nonce, Config.SkinMs, Config.Species[a.species].label)
end)

RegisterNetEvent('vbrp-hunting:server:skinCancel', function()
    local src = source
    local p = pending[src]
    if p and animals[p.netId] then animals[p.netId].lock = nil end
    pending[src] = nil
end)

local function roll(r) return math.random(r[1], r[2]) end

RegisterNetEvent('vbrp-hunting:server:skinFinish', function(nonce)
    local src = source
    local P = getPlayer(src)
    local p = pending[src]
    if not P or not p or p.nonce ~= nonce then return end
    pending[src] = nil
    local a = animals[p.netId]
    if not a or a.skinned then return end
    if GetGameTimer() - p.ms < Config.SkinMs - 600 then
        a.lock = nil
        return notify(src, 'You rushed it.', 'error')
    end
    local ent = NetworkGetEntityFromNetworkId(p.netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) or not playerNear(src, GetEntityCoords(ent), 6.0) then a.lock = nil return end
    local y, q = Config.Yield[a.species], Config.Quality[p.tier]
    local d = getData(P.PlayerData.citizenid)
    local lvl = levelOf(d.xp)
    local give = {}
    if y.meat then
        local n = math.floor(roll(y.qty) * q.meat + 0.5)
        if lvl >= Config.Perks.extraMeatLevel and p.tier ~= 'poor' then n = n + 1 end
        give[#give + 1] = { y.meat, math.max(1, n) }
    end
    if y.pelt and math.random() < q.peltChance then give[#give + 1] = { y.pelt, y.peltQty and roll(y.peltQty) or 1 } end
    if y.trophy and math.random() < q.trophyChance then give[#give + 1] = { y.trophy, 1 } end
    for _, g in ipairs(give) do
        if not canAdd(src, g[1], g[2]) then
            a.lock = nil
            return notify(src, 'Your inventory is too full to carry the harvest.', 'error')
        end
    end
    a.skinned = true
    local lines = {}
    for _, g in ipairs(give) do
        if addItem(src, g[1], g[2], nil, 'hunting harvest') then
            lines[#lines + 1] = ('%dx %s'):format(g[2], QBCore.Shared.Items[g[1]] and QBCore.Shared.Items[g[1]].label or g[1])
        end
    end
    local xp = math.floor(Config.Species[a.species].xp * q.xp + 0.5)
    local before = levelOf(d.xp)
    d.xp = d.xp + xp
    d.kills = d.kills + 1
    saveData(P.PlayerData.citizenid)
    killAnimal(p.netId)
    notify(src, ('%s: %s. +%d XP'):format(q.label, #lines > 0 and table.concat(lines, ', ') or 'nothing usable', xp), 'success', 7000)
    if levelOf(d.xp) > before then notify(src, ('Hunting level %d reached! '):format(levelOf(d.xp)) .. perkText(levelOf(d.xp)), 'success', 8000) end
end)

-- ---------------------------------------------------------------------------
--  butcher / fur trader
-- ---------------------------------------------------------------------------
local function driftMult(item)
    local day = os.date('%Y%m%d')
    local h = joaat(day .. ':' .. item)
    local f = ((h % 2001) / 1000.0) - 1.0
    return 1.0 + f * Config.Market.driftPct
end

local function unitPrice(item, level)
    local base = Config.Market.prices[item]
    if not base then return 0 end
    return base * driftMult(item) * (1.0 + (level - 1) * Config.Perks.priceBonusPerLevel)
end

lib.callback.register('vbrp-hunting:market', function(src)
    local P = getPlayer(src)
    if not P or not rateOK(src, 'mkt', 10, 10) then return nil end
    local lvl = levelOf(getData(P.PlayerData.citizenid).xp)
    local list = {}
    for item in pairs(Config.Market.prices) do
        local n = countItem(src, item)
        if n > 0 then
            local it = QBCore.Shared.Items[item]
            list[#list + 1] = { item = item, label = it and it.label or item, count = n, price = math.floor(unitPrice(item, lvl) + 0.5) }
        end
    end
    table.sort(list, function(a, b) return a.item < b.item end)
    return list
end)

RegisterNetEvent('vbrp-hunting:server:sell', function(which)
    local src = source
    local P = getPlayer(src)
    if not P or type(which) ~= 'string' or #which > 32 then return end
    if which ~= 'all' and not Config.Market.prices[which] then return end
    if not rateOK(src, 'sell', 6, 10) then return end
    if not npcNear(src, Config.Butcher) then return end
    local lvl = levelOf(getData(P.PlayerData.citizenid).xp)
    local items = {}
    if which == 'all' then for item in pairs(Config.Market.prices) do items[#items + 1] = item end table.sort(items) else items[1] = which end
    local units, total = 0, 0
    for _, item in ipairs(items) do
        if units >= Config.Market.maxUnitsPerSale then break end
        local n = math.min(countItem(src, item), Config.Market.maxUnitsPerSale - units)
        if n > 0 and removeItem(src, item, n, 'hunting sale') then
            units = units + n
            total = total + math.floor(unitPrice(item, lvl) * n)
        end
    end
    if units <= 0 then return notify(src, 'You have nothing to sell.', 'error') end
    P.Functions.AddMoney('cash', total, 'hunting-sale')
    notify(src, ('Sold %d items for $%d.'):format(units, total), 'success')
end)

-- ---------------------------------------------------------------------------
--  staff: /hunting
-- ---------------------------------------------------------------------------
local function syncZones() TriggerClientEvent('vbrp-hunting:client:zones', -1, zoneStatus) end

lib.callback.register('vbrp-hunting:zones', function() return zoneStatus end)

RegisterCommand('hunting', function(src, args)
    if not isStaff(src) then return end
    local sub = (args[1] or ''):lower()
    local say = function(m) if src == 0 then print('[vbrp-hunting] ' .. m) else notify(src, m, 'primary', 8000) end end
    if sub == 'reset' then
        local n = 0
        for netId in pairs(animals) do killAnimal(netId) n = n + 1 end
        say(('Removed %d animals. They respawn as players enter zones.'):format(n))
    elseif sub == 'tp' and src ~= 0 then
        local z = zonesById[tonumber(args[2])]
        if not z then return say('Usage: /hunting tp <zoneId>') end
        TriggerClientEvent('vbrp-hunting:client:tp', src, z.coords.x, z.coords.y, z.coords.z)
    elseif sub == 'zone' then
        local z, st = zonesById[tonumber(args[2])], (args[3] or ''):lower()
        if not z or (st ~= 'open' and st ~= 'closed' and st ~= 'protected') then return say('Usage: /hunting zone <id> <open|closed|protected>') end
        zoneStatus[z.id] = st
        syncZones()
        say(('%s is now %s.'):format(z.label, st))
    elseif sub == 'list' then
        for _, z in ipairs(Config.Zones) do say(('[%d] %s - %s - %d/%d animals'):format(z.id, z.label, zoneStatus[z.id], zoneCount(z.id), z.cap)) end
    elseif sub == 'xp' then
        local P = getPlayer(tonumber(args[2]) or -1)
        local amt = tonumber(args[3])
        if not P or not amt then return say('Usage: /hunting xp <id> <amount> (negative allowed)') end
        local d = getData(P.PlayerData.citizenid)
        d.xp = math.max(0, d.xp + math.floor(amt))
        saveData(P.PlayerData.citizenid)
        say(('XP now %d (level %d).'):format(d.xp, levelOf(d.xp)))
    elseif sub == 'give' or sub == 'revoke' then
        local id = tonumber(args[2]) or -1
        local P = getPlayer(id)
        if not P then return say('Player not found.') end
        if sub == 'give' then
            local ci = P.PlayerData.charinfo or {}
            addItem(id, Config.License.item, 1, { citizenid = P.PlayerData.citizenid, name = (ci.firstname or '') .. ' ' .. (ci.lastname or ''), issued = os.date('%Y-%m-%d') }, 'staff licence')
            setMetaLicense(P, true)
            say('Licence given.')
        else
            local n = countItem(id, Config.License.item)
            if n > 0 then removeItem(id, Config.License.item, n, 'staff revoke') end
            setMetaLicense(P, false)
            say('Licence revoked.')
        end
    else
        say('/hunting reset | tp <zone> | zone <id> <open|closed|protected> | list | xp <id> <n> | give <id> | revoke <id>')
    end
end, false)
