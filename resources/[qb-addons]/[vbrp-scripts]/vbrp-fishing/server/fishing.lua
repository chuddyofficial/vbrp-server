-- ============================================================================
--  vbrp-fishing  -  server: rod fishing + net fishing (the server decides EVERY catch)
--  Client flow: startRod/startNet -> server validates -> nonce + timings -> client animates -> finish(nonce, reelWon)
--  The reel mini-game result only nudges the chance (cosmetic); the roll is server side.
-- ============================================================================
local QBCore = VF.QBCore
local R, N, W = Config.Rod, Config.Net, Config.Rewards

VF.Finishers = VF.Finishers or {}     -- [kind] = function(src, Player, action, clientFlag)
VF.Boats = VF.Boats or {}             -- [citizenid] = { entity, netId, plate, deposit, src }  (filled by job.lua)

local Pressure = {}                   -- [zoneId] = { v = number, t = os.time() }
local lastCast, lastNet, catchCount = {}, {}, {}

-- ---------------------------------------------------------------------------
--  helpers
-- ---------------------------------------------------------------------------
local function pressureOf(zoneId)
    local p = Pressure[zoneId]
    if not p then return 0 end
    local now = os.time()
    local v = p.v - math.floor((now - p.t) / R.pressureDecaySec)
    if v <= 0 then Pressure[zoneId] = nil return 0 end
    return v
end

local function addPressure(zoneId, n)
    local v = pressureOf(zoneId) + (n or 1)
    Pressure[zoneId] = { v = v, t = os.time() }
end

--- Time band from the SERVER clock (real hour). VERIFY: in-game time is client side; real hour is a fair stand in.
local function timeBand()
    local h = tonumber(os.date('%H')) or 12
    for _, b in ipairs(Config.TimeBands) do
        if h >= b[1] and h < b[2] then return b[3] end
    end
    return 'night'
end

local function pickSpecies(zone, level)
    local band = timeBand()
    local total, list = 0, {}
    for item, w in pairs(zone.weights) do
        local sp = Config.Species[item]
        if sp and level >= sp.minLevel and level >= 0 then
            local weight = w * ((sp.time and sp.time[band]) or 1.0)
            if weight > 0 then
                list[#list + 1] = { item = item, w = weight }
                total = total + weight
            end
        end
    end
    if total <= 0 then return nil end
    table.sort(list, function(a, b) return a.item < b.item end)
    local roll = math.random() * total
    for _, e in ipairs(list) do
        roll = roll - e.w
        if roll <= 0 then return e.item end
    end
    return list[#list].item
end

local function horiz(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

local function inZone(src, zone, slack)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    if horiz(c, zone.center) > zone.radius + (slack or 0.0) then return false end
    if zone.kind == 'shore' and math.abs(c.z - zone.center.z) > Config.Anti.zTolerance then return false end
    return true
end

local function idle(src) TriggerClientEvent('vbrp-fishing:client:idle', src) end

local function milestone(src, Player, added)
    if added <= 0 then return end
    local total = VF.Eco('GetStat', src, 'fish_caught')
    total = tonumber(total) or 0
    local every = W.milestoneEvery
    if every and every > 0 and math.floor(total / every) > math.floor((total - added) / every) then
        VF.Eco('AddCoins', src, W.milestoneCoins, 'fishing:milestone')
        VF.Toast(src, 'reward', 'Fishing', ('Milestone: %d fish caught! +%d BC'):format(math.floor(total / every) * every, W.milestoneCoins), 6000)
    end
end

local function awardCatch(src, Player, items, xpBase, tunaCount)
    -- items = { [item] = qty }
    local fish = 0
    for _, q in pairs(items) do fish = fish + q end
    if fish <= 0 then return end
    local mult = VF.IsOnDutyFisher(Player) and W.dutyXpMult or 1.0
    local xp = math.floor(xpBase * mult + 0.5)
    local res = VF.Eco('AwardXP', src, Config.Track, xp, 'fishing:catch')
    if W.generalXpShare and W.generalXpShare > 0 then
        local gx = math.floor(xp * W.generalXpShare)
        if gx > 0 then VF.Eco('AwardXP', src, 'general', gx, 'fishing:catch') end
    end
    VF.Eco('IncStat', src, 'fish_caught', fish)
    if tunaCount and tunaCount > 0 then VF.Eco('IncStat', src, 'fishing_tuna', tunaCount) end
    local cid = Player.PlayerData.citizenid
    local before = catchCount[cid] or 0
    catchCount[cid] = before + fish
    local repAdd = math.floor(catchCount[cid] / W.repEveryCatches) - math.floor(before / W.repEveryCatches)
    if tunaCount and tunaCount > 0 then repAdd = repAdd + W.repTuna end
    if repAdd > 0 then VF.Eco('AwardRep', src, Config.Track, math.min(repAdd, 5), 'fishing:catch') end
    milestone(src, Player, fish)
    return res
end

local function itemLabel(item)
    local d = QBCore.Shared.Items[item]
    return d and d.label or item
end

-- ---------------------------------------------------------------------------
--  Rod
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-fishing:server:startRod', function(zoneId)
    local src = source
    local Player = VF.GetPlayer(src)
    if not Player then return end
    if type(zoneId) ~= 'string' or #zoneId > 40 or not Config.ZoneById[zoneId] or Config.ZoneById[zoneId].kind ~= 'shore' then
        VF.Flag(src, 'bad_rod_zone', tostring(zoneId):sub(1, 24), 2)
        return idle(src)
    end
    local fail = function(msg) if msg then VF.Toast(src, 'error', 'Fishing', msg, 4000) end idle(src) end
    local ok, why = VF.CanStart(src)
    if not ok then return idle(src) end
    if not VF.Capable(Player, false) then return idle(src) end
    local ped = GetPlayerPed(src)
    local zone = Config.ZoneById[zoneId]
    if not inZone(src, zone, 2.0) then VF.Flag(src, 'far_zone', zoneId, 1) return fail(Config.Text.notInZone) end
    local lv = VF.Level(src)
    if lv < (zone.minLevel or 0) then return fail(Config.Text.needLevel:format(zone.minLevel)) end
    local now = GetGameTimer()
    if lastCast[src] and now - lastCast[src] < Config.Anti.castCooldownMs then return fail(Config.Text.onCooldown) end
    local slot = VF.FindRod(src)
    if not slot then return fail(Config.Text.needRod) end
    if VF.Count(src, 'fishing_bait') < 1 then return fail(Config.Text.needBait) end
    local biteMs = math.random(R.biteMs[1], R.biteMs[2])
    local reelMs = math.random(R.reelMs[1], R.reelMs[2])
    local a = VF.BeginAction(src, 'rod', biteMs + reelMs, { zoneId = zoneId, slot = slot, pos = GetEntityCoords(ped) })
    TriggerClientEvent('vbrp-fishing:client:rodStart', src, a.nonce, biteMs, reelMs)
end)

VF.Finishers.rod = function(src, Player, a, reelWon)
    local zone = Config.ZoneById[a.zoneId]
    local function done(msg, kind) if msg then VF.Toast(src, kind or 'error', 'Fishing', msg, 4000) end idle(src) end
    if not VF.Capable(Player, false) then return done() end
    local ped = GetPlayerPed(src)
    local pc = GetEntityCoords(ped)
    if horiz(pc, a.pos) > Config.Anti.moveTolerance + 1.5 then return done('You moved away from your line.') end
    if not inZone(src, zone, 3.0) then return done(Config.Text.notInZone) end
    -- the rod must still be in the same slot with life left
    local okI, it = pcall(function() return VF.Inv():GetItemBySlot(src, a.slot) end)
    if not okI or not it or it.name ~= 'fishing_rod' then return done(Config.Text.needRod) end
    if not VF.RemoveItem(src, 'fishing_bait', 1, 'vbrp-fishing: bait') then return done(Config.Text.needBait) end
    lastCast[src] = GetGameTimer()

    local lv = VF.Level(src)
    local chance = R.baseChance + R.levelBonusPerLevel * lv
    if reelWon ~= true then chance = chance * 0.3 end
    chance = math.min(chance, R.maxChance)
    local p = pressureOf(a.zoneId)
    chance = chance * math.max(R.pressureFloor, 1.0 - p / R.pressureScale)
    addPressure(a.zoneId, 1)

    local pct = VF.WearRod(src, a.slot, R.wear)
    if pct <= 0 then VF.Toast(src, 'error', 'Fishing', Config.Text.broke:format('Fishing Rod'), 5000)
    elseif pct <= 25 then VF.Toast(src, 'info', 'Fishing', Config.Text.wearWarn:format('Fishing Rod', pct), 4000) end

    if math.random() > chance then return done('Nothing this time. The fish got away.', 'info') end
    local item = pickSpecies(zone, lv)
    if not item then return done('Nothing is biting.', 'info') end
    if not VF.CanAdd(src, item, 1) then return done(Config.Text.invFull) end
    if not VF.AddItem(src, item, 1, nil, 'vbrp-fishing: catch') then return done(Config.Text.invFull) end
    awardCatch(src, Player, { [item] = 1 }, Config.Species[item].xp, item == 'fish_tuna' and 1 or 0)
    VF.Eco('LogAggregate', 'economy', 'Fish caught', VF.NameOf(Player), { rod = 1 }, 3447003)
    VF.Toast(src, 'success', 'Fishing', ('You caught a %s!'):format(itemLabel(item)), 4000)
    idle(src)
end

-- ---------------------------------------------------------------------------
--  Net (from the rental boat)
-- ---------------------------------------------------------------------------
local function ownBoat(src, Player)
    local t = VF.Boats[Player.PlayerData.citizenid]
    if not t or not t.entity or not DoesEntityExist(t.entity) then return nil end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    if GetVehiclePedIsIn(ped, false) ~= t.entity then return nil end
    return t
end

RegisterNetEvent('vbrp-fishing:server:startNet', function(zoneId)
    local src = source
    local Player = VF.GetPlayer(src)
    if not Player then return end
    if type(zoneId) ~= 'string' or #zoneId > 40 or not Config.ZoneById[zoneId] or Config.ZoneById[zoneId].kind ~= 'deep' then
        VF.Flag(src, 'bad_net_zone', tostring(zoneId):sub(1, 24), 2)
        return idle(src)
    end
    local fail = function(msg) if msg then VF.Toast(src, 'error', 'Fishing', msg, 4000) end idle(src) end
    if not VF.CanStart(src) then return idle(src) end
    if not VF.Capable(Player, true) then return idle(src) end
    local zone = Config.ZoneById[zoneId]
    local boat = ownBoat(src, Player)
    if not boat then return fail('Use your rented boat for net fishing.') end
    if not inZone(src, zone, 0.0) then VF.Flag(src, 'far_net_zone', zoneId, 1) return fail('You are not in a net fishing area.') end
    local lv = VF.Level(src)
    local need = math.max(N.minLevel, zone.minLevel or 0)
    if lv < need then return fail(Config.Text.needLevel:format(need)) end
    local speed = GetEntitySpeed(boat.entity)
    if type(speed) == 'number' and speed > N.maxBoatSpeed then return fail('Slow the boat down to haul the net.') end
    local now = GetGameTimer()
    if lastNet[src] and now - lastNet[src] < Config.Anti.netCooldownMs then return fail(Config.Text.onCooldown) end
    if VF.Count(src, 'fishing_net') < 1 then return fail(Config.Text.needNet) end
    local a = VF.BeginAction(src, 'net', N.durationMs, { zoneId = zoneId })
    TriggerClientEvent('vbrp-fishing:client:netStart', src, a.nonce, N.durationMs, 'Hauling the net...')
end)

VF.Finishers.net = function(src, Player, a)
    local zone = Config.ZoneById[a.zoneId]
    local function done(msg, kind) if msg then VF.Toast(src, kind or 'error', 'Fishing', msg, 4000) end idle(src) end
    if not VF.Capable(Player, true) then return done() end
    local boat = ownBoat(src, Player)
    if not boat then return done('You left your boat.') end
    if not inZone(src, zone, 5.0) then return done('You drifted out of the fishing area.') end
    local speed = GetEntitySpeed(boat.entity)
    if type(speed) == 'number' and speed > N.maxBoatSpeed + 2.0 then return done('The boat was moving; the net fouled.') end
    if VF.Count(src, 'fishing_net') < 1 then return done(Config.Text.needNet) end
    lastNet[src] = GetGameTimer()

    local lv = VF.Level(src)
    local rolls = math.random(N.fish[1], N.fish[2])
    if VF.IsOnDutyFisher(Player) and VF.JobGrade(Player) >= N.gradeBonusAt then rolls = rolls + 1 end
    rolls = math.min(rolls, Config.Anti.maxFishPerAction)

    local items, xp, got, tuna = {}, N.xpBase, 0, 0
    for _ = 1, rolls do
        local item = pickSpecies(zone, lv)
        if item and VF.CanAdd(src, item, (items[item] or 0) + 1) then
            items[item] = (items[item] or 0) + 1
            xp = xp + N.xpPerFish
            got = got + 1
            if item == 'fish_tuna' then tuna = tuna + 1 end
        end
    end
    if math.random() < N.tearChance then
        if VF.RemoveItem(src, 'fishing_net', 1, 'vbrp-fishing: net tore') then
            VF.Toast(src, 'error', 'Fishing', 'The net tore on the haul!', 4000)
        end
    end
    if got <= 0 then return done(Config.Text.invFull) end
    local added, okAll = {}, true
    for item, q in pairs(items) do
        if VF.AddItem(src, item, q, nil, 'vbrp-fishing: net') then added[#added + 1] = { item, q } else okAll = false end
    end
    if not okAll then
        -- keep what fit; recompute the real totals
        local real, realXp, realTuna, n = {}, N.xpBase, 0, 0
        for _, ad in ipairs(added) do
            real[ad[1]] = ad[2]
            n = n + ad[2]
            realXp = realXp + N.xpPerFish * ad[2]
            if ad[1] == 'fish_tuna' then realTuna = realTuna + ad[2] end
        end
        if n <= 0 then return done(Config.Text.invFull) end
        items, xp, got, tuna = real, realXp, n, realTuna
    end
    VF.Eco('IncStat', src, 'fishing_hauls', 1)
    awardCatch(src, Player, items, xp, tuna)
    VF.Eco('LogAggregate', 'economy', 'Fish caught', VF.NameOf(Player), { net_hauls = 1, fish = got }, 3447003)
    VF.Toast(src, 'success', 'Fishing', ('Net hauled in: %d fish.'):format(got), 4500)
    idle(src)
end

-- ---------------------------------------------------------------------------
--  finish dispatcher (shared by rod / net / fillet)
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-fishing:server:finish', function(nonce, flag)
    local src = source
    local Player = VF.GetPlayer(src)
    if not Player then return end
    local act = VF.Active[src]
    local kind = act and act.kind
    if not kind or not VF.Finishers[kind] then
        VF.Flag(src, 'finish_no_action', 'finish without action', 2)
        return
    end
    local a = VF.TakeAction(src, nonce, kind)
    if not a then return idle(src) end
    VF.Finishers[kind](src, Player, a, flag == true)
end)

function VF.NameOf(Player)
    local ci = Player.PlayerData.charinfo
    return ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or Player.PlayerData.citizenid
end

-- stats window: /fishing
QBCore.Commands.Add('fishing', 'Show your fishing level and stats', {}, false, function(src)
    local Player = VF.GetPlayer(src)
    if not Player then return end
    if not VF.RateOK(src, 'fishing_stats', 10, 3) then return end
    local p = VF.Progress(src)
    local function stat(s) return tonumber(VF.Eco('GetStat', src, s)) or 0 end
    TriggerClientEvent('vbrp-fishing:client:stats', src, {
        level = p.level, xp = p.xp, nextLevelXp = p.nextLevelXp, rep = p.rep, repTier = p.repTier,
        fish = stat('fish_caught'), tuna = stat('fishing_tuna'), hauls = stat('fishing_hauls'), fillets = stat('fishing_fillets'),
        onDuty = VF.IsOnDutyFisher(Player),
    })
end)

AddEventHandler('playerDropped', function()
    local src = source
    lastCast[src], lastNet[src] = nil, nil
end)

-- startup validation
CreateThread(function()
    Wait(2500)
    local bad = {}
    local function chk(i) if not QBCore.Shared.Items[i] then bad[#bad + 1] = i end end
    for _, i in ipairs({ 'fishing_rod', 'fishing_bait', 'fishing_net', 'fish_fillet' }) do chk(i) end
    for i in pairs(Config.Species) do chk(i) end
    for i in pairs(Config.Market.prices) do chk(i) end
    if #bad > 0 then print('^1[vbrp-fishing] unknown item ids in config: ' .. table.concat(bad, ', ') .. '^7') end
end)
