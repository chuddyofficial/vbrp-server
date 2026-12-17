-- ============================================================================
--  vbrp-scavenge  -  server
--  Flow:  client asks (model hash + coords)  ->  server validates and issues a nonce
--         client runs the animation + progress bar  ->  client reports completion (nonce only)
--         server re-validates, rolls loot and hands it out  ->  client gets cooldown/effects.
--  Nothing the client sends decides a reward, a cooldown or a duration.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

-- ---------------------------------------------------------------------------
--  STATE (memory only; swept every minute, per-player entries cleared on drop)
-- ---------------------------------------------------------------------------
local typeByHash    = {} -- [uint32 model hash] = container type name
local searched      = {} -- [containerKey] = { expires = os.time(), by = citizenid }
local searchedCount = 0
local busy          = {} -- [containerKey] = nonce of the search currently in progress
local playerNext    = {} -- [src] = GetGameTimer() ms before which no new search may start
local hourly        = {} -- [citizenid] = { start = os.time(), count = n }   (kept across relog on purpose)
local noiseLast     = {} -- [src] = os.time() of last noise alert
local M = Config.Messages

-- ---------------------------------------------------------------------------
--  SMALL HELPERS
-- ---------------------------------------------------------------------------
local function notify(src, msg, nType)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary')
end

local function deny(src, reason, msg, key, remaining)
    Utils.Dbg(('deny %s -> %s'):format(tostring(src), reason))
    TriggerClientEvent('vbrp-scavenge:client:denied', src, reason, msg, key, remaining)
end

local function buildModelMap()
    typeByHash = {}
    local total = 0
    for typeName, ct in pairs(Config.Containers) do
        if ct.enabled ~= false then
            for _, model in ipairs(ct.models or {}) do
                local h = Utils.NormHash(joaat(model))
                if h then
                    if typeByHash[h] and typeByHash[h] ~= typeName then
                        print(('^3[vbrp-scavenge] model "%s" is listed in both "%s" and "%s"; keeping "%s"^0'):format(model, typeByHash[h], typeName, typeByHash[h]))
                    elseif not typeByHash[h] then
                        typeByHash[h] = typeName
                        total = total + 1
                    end
                end
            end
        end
    end
    return total
end

local function cooldownSecondsFor(ct)
    return math.floor((tonumber(ct.cooldownMinutes) or Config.Cooldowns.containerMinutes) * 60)
end

-- ---------------------------------------------------------------------------
--  SKILL
-- ---------------------------------------------------------------------------
local function getSkillData(Player)
    local meta = Player.PlayerData.metadata[Config.Skill.metadataKey]
    if type(meta) ~= 'table' then meta = {} end
    meta.xp = math.max(0, tonumber(meta.xp) or 0)
    return meta
end

local function levelIndexFor(xp)
    local idx = 1
    for i, level in ipairs(Config.Skill.levels) do
        if xp >= level.xp then idx = i end
    end
    return idx
end

local function getSkillMods(meta)
    local mods = { level = 1, label = 'Beginner', time = 1.0, extraRoll = 0.0, rare = 1.0, empty = 1.0, injury = 1.0 }
    if not Config.Skill.enabled then return mods end

    local idx = levelIndexFor(meta.xp)
    local tier = Config.Skill.levels[idx]
    if not tier then return mods end

    local caps = Config.Skill.caps
    mods.level = idx
    mods.label = tier.label or ('Level ' .. idx)
    mods.time = math.max(caps.minTimeMultiplier, tonumber(tier.timeMultiplier) or 1.0)
    mods.extraRoll = Utils.Clamp(tonumber(tier.extraRollChance) or 0.0, 0.0, caps.maxExtraRollChance)
    mods.rare = Utils.Clamp(tonumber(tier.rareMultiplier) or 1.0, 1.0, caps.maxRareMultiplier)
    mods.empty = math.max(caps.minEmptyMultiplier, tonumber(tier.emptyMultiplier) or 1.0)
    mods.injury = math.max(caps.minInjuryMultiplier, tonumber(tier.injuryMultiplier) or 1.0)
    return mods
end

-- Mutates `meta` in place; the caller persists it with saveSkillData once per action.
local function addXp(src, meta, amount)
    if not Config.Skill.enabled or amount <= 0 then return end
    local before = levelIndexFor(meta.xp)
    meta.xp = math.min(Config.Skill.maxXp, meta.xp + amount)
    local after = levelIndexFor(meta.xp)
    if after > before and Config.Skill.notifyLevelUp then
        local tier = Config.Skill.levels[after]
        notify(src, M.levelUp:format(tier and tier.label or tostring(after)), 'success')
    end
end

local function saveSkillData(Player, meta)
    Player.Functions.SetMetaData(Config.Skill.metadataKey, meta)
end

-- per-player daily rare cap (stored in the same metadata table)
local function playerRareAllowed(meta)
    if not Config.Rare.enabled then return false end
    if meta.rareDay ~= os.date('%Y-%m-%d') then return true end
    return (tonumber(meta.rareCount) or 0) < Config.Rare.perPlayerPerDay
end

local function playerRareRecord(meta)
    local today = os.date('%Y-%m-%d')
    if meta.rareDay ~= today then
        meta.rareDay = today
        meta.rareCount = 0
    end
    meta.rareCount = (tonumber(meta.rareCount) or 0) + 1
end

-- ---------------------------------------------------------------------------
--  TRACKING TABLES
-- ---------------------------------------------------------------------------
local function hourlyState(citizenid, create)
    local t = os.time()
    local h = hourly[citizenid]
    if h and (t - h.start) >= Config.Cooldowns.hourlyWindowSeconds then
        hourly[citizenid] = nil
        h = nil
    end
    if not h and create then
        h = { start = t, count = 0 }
        hourly[citizenid] = h
    end
    return h
end

local function sweep()
    local t = os.time()
    for key, rec in pairs(searched) do
        if rec.expires <= t then
            searched[key] = nil
            searchedCount = searchedCount - 1
        end
    end
    for key, nonce in pairs(busy) do
        if not Validation.IsNonceActive(nonce) then busy[key] = nil end
    end
    for citizenid, h in pairs(hourly) do
        if (t - h.start) >= Config.Cooldowns.hourlyWindowSeconds then hourly[citizenid] = nil end
    end
    for src, ts in pairs(noiseLast) do
        if (t - ts) > 300 then noiseLast[src] = nil end
    end
end

local function markSearched(key, expires, citizenid)
    if not searched[key] then searchedCount = searchedCount + 1 end
    searched[key] = { expires = expires, by = citizenid }
end

local function isInVehicle(ped)
    local ok, veh = pcall(GetVehiclePedIsIn, ped, false)
    return ok and veh and veh ~= 0
end

local function isIncapacitated(Player)
    local md = Player.PlayerData.metadata
    return md.isdead or md.inlaststand or md.ishandcuffed
end

-- ---------------------------------------------------------------------------
--  LOGGING (rare finds only)
-- ---------------------------------------------------------------------------
local function logRare(src, Player, item, amount, typeName)
    local what = Loot.Describe({ { item = item, amount = amount } })
    local who = ('%s (citizenid: %s | id: %s)'):format(Player.PlayerData.name or 'unknown', Player.PlayerData.citizenid, src)
    if Config.Logging.console then
        print(('^2[vbrp-scavenge] RARE FIND: %s found %s in a %s^0'):format(who, what, typeName))
    end
    if Config.Logging.discord then
        TriggerEvent('qb-log:server:CreateLog', Config.Logging.channel, 'Scavenge: Rare Find', 'orange',
            ('**%s** found **%s** in a **%s**'):format(who, what, typeName))
    end
end

-- ---------------------------------------------------------------------------
--  NOISE
-- ---------------------------------------------------------------------------
local function alertNearby(src, origin)
    local cfg = Config.Failures.noise
    local t = os.time()
    if noiseLast[src] and (t - noiseLast[src]) < cfg.throttleSeconds then return end
    noiseLast[src] = t

    notify(src, M.noiseSelf, 'error')
    for _, id in ipairs(GetPlayers()) do
        local pid = tonumber(id)
        if pid and pid ~= src then
            local ped = GetPlayerPed(pid)
            if ped and ped ~= 0 and #(GetEntityCoords(ped) - origin) <= cfg.radius then
                notify(pid, M.noiseHeard, 'primary')
            end
        end
    end
end

-- ---------------------------------------------------------------------------
--  REQUEST: client wants to start searching
-- ---------------------------------------------------------------------------
local function handleRequest(src, Player, modelHash, coords)
    if type(coords) == 'table' then
        coords = vector3(tonumber(coords.x) or 0.0, tonumber(coords.y) or 0.0, tonumber(coords.z) or 0.0)
    end
    if type(coords) ~= 'vector3' or not (Utils.IsFiniteNumber(coords.x) and Utils.IsFiniteNumber(coords.y) and Utils.IsFiniteNumber(coords.z)) then
        Validation.Flag(src, 'search request with invalid coordinates')
        return deny(src, 'invalid', M.generic)
    end

    -- the server maps the model hash to a container type; unknown models are rejected
    local hash = Utils.NormHash(modelHash)
    local typeName = hash and typeByHash[hash]
    local ct = typeName and Config.Containers[typeName]
    if not ct then
        Validation.Flag(src, ('search request for unknown model hash %s'):format(tostring(modelHash)))
        return deny(src, 'unknown', M.generic)
    end

    if isIncapacitated(Player) then return deny(src, 'state', M.cannotNow) end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return deny(src, 'noped', M.error) end
    if isInVehicle(ped) then return deny(src, 'vehicle', M.inVehicle) end

    local dist = #(GetEntityCoords(ped) - coords)
    if dist > Config.Server.maxDistance then
        if dist > Config.Server.maxDistance * 3.0 then
            Validation.Flag(src, ('search requested from %.1fm away'):format(dist))
        end
        return deny(src, 'far', M.tooFar)
    end

    local t = os.time()
    local ms = GetGameTimer()
    if playerNext[src] and ms < playerNext[src] then return deny(src, 'cooldown', M.slowDown) end

    local citizenid = Player.PlayerData.citizenid
    local hs = hourlyState(citizenid, false)
    if hs and hs.count >= Config.Cooldowns.hourlyCap then
        local minutes = math.max(1, math.ceil((hs.start + Config.Cooldowns.hourlyWindowSeconds - t) / 60))
        return deny(src, 'hourly', M.hourlyCap:format(minutes))
    end

    local key = Utils.ContainerKey(coords.x, coords.y, coords.z, Config.Server.keyGrid)

    local rec = searched[key]
    if rec then
        if rec.expires > t then
            return deny(src, 'searched', M.alreadySearched:format(ct.label:lower()), key, rec.expires - t)
        end
        searched[key] = nil
        searchedCount = searchedCount - 1
    end

    local reserved = busy[key]
    if reserved and Validation.IsNonceActive(reserved) and Validation.GetNonceOwner(reserved) ~= src then
        return deny(src, 'busy', M.busy)
    end

    if searchedCount >= Config.Server.maxTrackedContainers then
        sweep()
        if searchedCount >= Config.Server.maxTrackedContainers then
            print('^1[vbrp-scavenge] maxTrackedContainers reached; refusing new searches until entries expire^0')
            return deny(src, 'full', M.error)
        end
    end

    local meta = getSkillData(Player)
    local mods = getSkillMods(meta)
    local base = Utils.RandInt(ct.searchTime and ct.searchTime.min or 6000, ct.searchTime and ct.searchTime.max or 8000)
    local duration = Utils.Clamp(math.floor(base * mods.time), Config.Server.minSearchMs, Config.Server.maxSearchMs)

    local nonce = Validation.IssueNonce(src, 'search', duration, { key = key, typeName = typeName, coords = coords })
    busy[key] = nonce

    Utils.Dbg(('start %s type=%s key=%s duration=%dms level=%d'):format(src, typeName, key, duration, mods.level))
    TriggerClientEvent('vbrp-scavenge:client:start', src, nonce, duration, typeName, key)
end

RegisterNetEvent('vbrp-scavenge:server:request', function(modelHash, coords)
    local src = source
    if not Validation.CheckRateLimit(src) then return end
    if not Config.Enabled then return deny(src, 'disabled', M.disabled) end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local ok, err = pcall(handleRequest, src, Player, modelHash, coords)
    if not ok then
        print(('^1[vbrp-scavenge] request failed for %s: %s^0'):format(src, tostring(err)))
        deny(src, 'error', M.error)
    end
end)

-- ---------------------------------------------------------------------------
--  CANCEL: client stopped the progress bar
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-scavenge:server:cancel', function(nonce)
    local src = source
    if not Validation.CheckRateLimit(src) then return end

    local entry = Validation.Release(src, nonce)
    if not entry or entry.action ~= 'search' then return end

    local key = entry.extra and entry.extra.key
    if key and busy[key] == nonce then busy[key] = nil end
    playerNext[src] = GetGameTimer() + 1500
end)

-- ---------------------------------------------------------------------------
--  COMPLETE: roll and hand out the reward
-- ---------------------------------------------------------------------------
local function processSearch(src, Player, extra)
    local ct = Config.Containers[extra.typeName]
    if not ct then return end

    local citizenid = Player.PlayerData.citizenid
    local meta = getSkillData(Player)
    local mods = getSkillMods(meta)
    local F = ct.failures or {}
    local failuresOn = Config.Failures.enabled
    local label = ct.label:lower()

    -- the container is spent from the moment the search completes, whatever the outcome
    local cooldown = cooldownSecondsFor(ct)
    markSearched(extra.key, os.time() + cooldown, citizenid)
    playerNext[src] = GetGameTimer() + math.floor(Config.Cooldowns.playerSeconds * 1000)
    local hs = hourlyState(citizenid, true)
    hs.count = hs.count + 1

    local rat = failuresOn and Utils.Chance(F.rat)
    local cut = failuresOn and not rat and Utils.Chance((F.cut or 0) * mods.injury)
    local noise = failuresOn and Utils.Chance(F.noise)

    local xp = 0
    local rareName = nil

    if rat then
        notify(src, M.rat:format(label), 'error')
        TriggerClientEvent('vbrp-scavenge:client:rat', src)
        xp = Config.Skill.xpPerEmpty
    else
        local result = Loot.RollContainer(ct, mods)
        local gaveAny = false

        if result.empty then
            notify(src, M.nothing, 'primary')
            xp = Config.Skill.xpPerEmpty
        else
            local gave, left = Loot.Give(src, Player, result.entries, 'vbrp-scavenge:' .. extra.typeName)
            if #gave > 0 then
                gaveAny = true
                notify(src, M.found:format(Loot.Describe(gave)), 'success')
            end
            if #left > 0 then
                notify(src, M.full:format(Loot.Describe(left)), 'error')
            end
            if not gaveAny and #left == 0 then notify(src, M.nothing, 'primary') end
            xp = gaveAny and Config.Skill.xpPerLoot or Config.Skill.xpPerEmpty

            -- rare roll only on a container that actually held something
            if playerRareAllowed(meta) then
                local rare = Loot.RollRare(ct, mods)
                if rare then
                    local rGave, rLeft = Loot.Give(src, Player, { rare }, 'vbrp-scavenge:rare:' .. extra.typeName)
                    if #rGave > 0 then
                        Loot.RecordRare(rare.item)
                        playerRareRecord(meta)
                        xp = xp + Config.Skill.xpPerRare
                        rareName = rare.item
                        notify(src, M.rareFound:format(Loot.Describe(rGave)), 'success')
                        logRare(src, Player, rare.item, rGave[1].amount, extra.typeName)
                    end
                    if #rLeft > 0 then
                        notify(src, M.full:format(Loot.Describe(rLeft)), 'error')
                    end
                end
            end
        end
    end

    if cut then
        local dmg = Utils.RandInt(Config.Failures.cut.damage.min, Config.Failures.cut.damage.max)
        notify(src, M.cut, 'error')
        TriggerClientEvent('vbrp-scavenge:client:hurt', src, dmg)
    end

    if noise then
        local ped = GetPlayerPed(src)
        local origin = (ped and ped ~= 0) and GetEntityCoords(ped) or extra.coords
        alertNearby(src, origin)
    end

    addXp(src, meta, xp)
    saveSkillData(Player, meta)

    Utils.Dbg(('complete %s type=%s rat=%s cut=%s noise=%s rare=%s xp+%d'):format(src, extra.typeName, tostring(rat), tostring(cut), tostring(noise), tostring(rareName), xp))
    TriggerClientEvent('vbrp-scavenge:client:result', src, extra.key, cooldown)
end

RegisterNetEvent('vbrp-scavenge:server:complete', function(nonce)
    local src = source
    if not Validation.CheckRateLimit(src) then return end

    local ok, entry = Validation.RedeemNonce(src, nonce, 'search')
    if not ok then
        Utils.Dbg(('complete rejected for %s: %s'):format(src, tostring(entry)))
        return
    end

    local extra = entry.extra or {}
    if extra.key and busy[extra.key] == nonce then busy[extra.key] = nil end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not extra.key or not extra.coords then return end

    local function abort(msg)
        notify(src, msg, 'error')
        TriggerClientEvent('vbrp-scavenge:client:result', src, nil, nil)
    end

    if isIncapacitated(Player) then return abort(M.cannotNow) end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    if isInVehicle(ped) then return abort(M.inVehicle) end
    if #(GetEntityCoords(ped) - extra.coords) > Config.Server.completeDistance then
        Validation.Flag(src, 'moved away from the container during a search')
        return abort(M.tooFar)
    end

    local rec = searched[extra.key]
    if rec and rec.expires > os.time() then return abort(M.alreadySearched:format((Config.Containers[extra.typeName] or { label = 'container' }).label:lower())) end

    local pOk, err = pcall(processSearch, src, Player, extra)
    if not pOk then
        print(('^1[vbrp-scavenge] processSearch failed for %s: %s^0'):format(src, tostring(err)))
        TriggerClientEvent('vbrp-scavenge:client:result', src, nil, nil)
    end
end)

-- ---------------------------------------------------------------------------
--  LEFTOVER FOOD (use handler for the leftover_food item)
-- ---------------------------------------------------------------------------
if Config.Leftovers.enabled then
    QBCore.Functions.CreateUseableItem(Config.Leftovers.item, function(source, _item)
        local src = source
        if not Validation.CheckRateLimit(src) then return end

        local Player = QBCore.Functions.GetPlayer(src)
        if not Player then return end
        if isIncapacitated(Player) then return notify(src, M.cantEat, 'error') end
        if not exports['qb-inventory']:HasItem(src, Config.Leftovers.item, 1) then return end

        local nonce = Validation.IssueNonce(src, 'eat', Config.Leftovers.time, {})
        TriggerClientEvent('vbrp-scavenge:client:eat', src, nonce, Config.Leftovers.time)
    end)

    RegisterNetEvent('vbrp-scavenge:server:finishEat', function(nonce)
        local src = source
        if not Validation.CheckRateLimit(src) then return end

        local ok = Validation.RedeemNonce(src, nonce, 'eat')
        if not ok then return end

        local Player = QBCore.Functions.GetPlayer(src)
        if not Player or isIncapacitated(Player) then return end

        -- the item is only consumed now, and only if it is really still in the inventory
        if not exports['qb-inventory']:RemoveItem(src, Config.Leftovers.item, 1, false, 'vbrp-scavenge:eat') then return end

        local gain = Utils.RandInt(Config.Leftovers.hunger.min, Config.Leftovers.hunger.max)
        local md = Player.PlayerData.metadata
        local newHunger = Utils.Clamp((tonumber(md.hunger) or 0) + gain, 0, 100)
        Player.Functions.SetMetaData('hunger', newHunger)
        TriggerClientEvent('hud:client:UpdateNeeds', src, newHunger, md.thirst)

        if Utils.Chance(Config.Leftovers.sickChance) then
            notify(src, M.ateSick, 'error')
            TriggerClientEvent('vbrp-scavenge:client:hurt', src, Utils.RandInt(Config.Leftovers.sickDamage.min, Config.Leftovers.sickDamage.max))
        else
            notify(src, M.ateOk, 'primary')
        end
    end)
end

-- ---------------------------------------------------------------------------
--  /scavenging
-- ---------------------------------------------------------------------------
if Config.Skill.enabled and Config.Skill.command then
    QBCore.Commands.Add(Config.Skill.command, 'Check your scavenging skill', {}, false, function(source)
        local Player = QBCore.Functions.GetPlayer(source)
        if not Player then return end
        local meta = getSkillData(Player)
        local mods = getSkillMods(meta)
        notify(source, M.skillInfo:format(mods.label, math.floor(meta.xp)), 'primary')
    end)
end

-- ---------------------------------------------------------------------------
--  LIFECYCLE
-- ---------------------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    Validation.ClearPlayer(src)
    playerNext[src] = nil
    noiseLast[src] = nil
    -- reservations held by this player point at nonces that no longer exist; release them now
    for key, nonce in pairs(busy) do
        if not Validation.IsNonceActive(nonce) then busy[key] = nil end
    end
end)

CreateThread(function()
    while true do
        Wait(60000)
        sweep()
    end
end)

-- startup (runs synchronously at load, before any client event can arrive)
Loot.Build()
Loot.LoadRareState()
do
    local models = buildModelMap()
    local types = 0
    for _ in pairs(Config.Containers) do types = types + 1 end
    print(('^2[vbrp-scavenge] ready: %d container models across %d container types^0'):format(models, types))
end
