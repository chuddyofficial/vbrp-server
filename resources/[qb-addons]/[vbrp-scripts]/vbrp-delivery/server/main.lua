-- ============================================================================
--  vbrp-delivery  -  server. Routes, stops, parcels, van, timing and pay are all decided here.
--  Flow: depot 'start' (van + parcels + route) -> client shows the current stop -> deliver (nonce action) -> server
--  re-validates position / parcel / travel time -> pays the stop and advances the route.
-- ============================================================================
local RES = 'vbrp-delivery'
local QBCore = exports['qb-core']:GetCoreObject()
local D, V, R, P, X, AN = Config.Depot, Config.Van, Config.Route, Config.Pay, Config.XP, Config.Anti
local depotPos = vec3(D.coords.x, D.coords.y, D.coords.z)

local Routes = {}        -- [citizenid] = { src, stops = { stop... }, idx, startedAt, lastMs, lastPos, van = {...}, earned, delivered }
local Vans = {}          -- [citizenid] = { entity, netId, plate, deposit, src }
local Active, nonceSeq, lastStart, localRate = {}, 0, {}, {}
local Starting = {}      -- [citizenid] = true while a van is being rented (guards double-start during the spawn wait)

local function dbg(...) if Config.Debug then print('^3[' .. RES .. ']^0', ...) end end

local function eco(name, ...)
    local args = { ... }
    local ok, a, b, c = pcall(function()
        local e = exports[Config.Economy]
        return e[name](e, table.unpack(args))
    end)
    if not ok then dbg('economy call failed', name, a) return nil end
    return a, b, c
end
local function flag(src, code, detail, sev) eco('Flag', src, 'delivery_' .. code, detail, sev or 1) end

local function rateOK(src, key, window, max)
    local r = eco('RateLimit', src, key, window, max)
    if r ~= nil then return r == true end
    local now, k = GetGameTimer(), tostring(src) .. key
    local fresh = {}
    for _, t in ipairs(localRate[k] or {}) do if now - t < window * 1000 then fresh[#fresh + 1] = t end end
    if #fresh >= max then localRate[k] = fresh return false end
    fresh[#fresh + 1] = now
    localRate[k] = fresh
    return true
end

local function toast(src, kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerClientEvent('vbrp:client:toast', src, kind, title, msg, ms or 5000)
    else
        TriggerClientEvent('QBCore:Notify', src, (title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or 'primary', ms or 5000)
    end
end

local function getPlayer(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

local function capable(Player)
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return false end
    local ped = GetPlayerPed(Player.PlayerData.source)
    return ped and ped ~= 0
end

local function horiz(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

local function near(src, coords, reach, ztol)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    if horiz(c, coords) > reach then return false end
    ztol = ztol or 12.0
    if math.abs(c.z - coords.z) > ztol then return false end
    if eco('NearCoords', src, vec3(coords.x, coords.y, coords.z), reach + ztol + 1.0) == false then return false end
    return true
end

local function level(src)
    local p = eco('GetProgress', src, Config.Track)
    return (p and tonumber(p.level)) or 0
end

local function cidOf(Player) return Player.PlayerData.citizenid end
local function alive(e) return e and e ~= 0 and DoesEntityExist(e) end
local function nameOf(Player)
    local ci = Player.PlayerData.charinfo
    return ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or cidOf(Player)
end

local function inv() return exports['qb-inventory'] end
local function count(src, item)
    local ok, n = pcall(function() return inv():GetItemCount(src, item) end)
    return (ok and tonumber(n)) or 0
end
local function canAdd(src, item, amount)
    local ok, r = pcall(function() return inv():CanAddItem(src, item, amount) end)
    return ok and r == true
end
local function addItem(src, item, amount, info)
    local ok, r = pcall(function() return inv():AddItem(src, item, amount, false, info or false, RES) end)
    return ok and r == true
end
local function removeItem(src, item, amount)
    local ok, r = pcall(function() return inv():RemoveItem(src, item, amount, false, RES) end)
    return ok and r == true
end

-- actions ------------------------------------------------------------------------
local function newNonce()
    nonceSeq = nonceSeq + 1
    return ('%x%06x%06x'):format(nonceSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end
local function getActive(src)
    local a = Active[src]
    if a and GetGameTimer() > a.startedAt + a.duration + AN.nonceTtlExtraSec * 1000 then Active[src] = nil return nil end
    return a
end
local function canStart(src)
    if getActive(src) then return false end
    local now = GetGameTimer()
    if lastStart[src] and now - lastStart[src] < AN.startGapMs then return false end
    if not rateOK(src, RES .. '_start', AN.rateWindowSec, AN.rateMax) then return false end
    lastStart[src] = now
    return true
end
local function idle(src) TriggerClientEvent(RES .. ':client:idle', src) end

RegisterNetEvent(RES .. ':server:cancel', function(nonce)
    local src = source
    local a = Active[src]
    if a and type(nonce) == 'string' and a.nonce == nonce then Active[src] = nil end
end)

-- ---------------------------------------------------------------------------
--  Routes
-- ---------------------------------------------------------------------------
local function stopPayload(route)
    local s = route.stops[route.idx]
    if not s then return nil end
    return {
        stop = { x = s.coords.x, y = s.coords.y, z = s.coords.z, label = s.label, radius = R.stopRadius },
        idx = route.idx, total = #route.stops, earned = route.earned,
        netId = route.van and route.van.netId or nil, plate = route.van and route.van.plate or nil,
    }
end

local function sendRoute(src, route)
    TriggerClientEvent(RES .. ':client:route', src, route and stopPayload(route) or nil)
end

local function buildStops(lv, from)
    local n = math.min(R.maxStops, R.baseStops + math.floor(lv / R.levelPerExtraStop))
    local pool = {}
    for _, s in ipairs(Config.Stops) do pool[#pool + 1] = s end
    for i = #pool, 2, -1 do local j = math.random(1, i) pool[i], pool[j] = pool[j], pool[i] end
    local picked = {}
    for i = 1, math.min(n, #pool) do picked[#picked + 1] = pool[i] end
    -- nearest-neighbour order from the depot so the route is sensible
    local ordered, pos = {}, from
    while #picked > 0 do
        local bi, bd = 1, math.huge
        for i, s in ipairs(picked) do
            local d = horiz(s.coords, pos)
            if d < bd then bi, bd = i, d end
        end
        local s = table.remove(picked, bi)
        ordered[#ordered + 1] = s
        pos = s.coords
    end
    return ordered
end

local function clearRoute(cid, removeParcels, src)
    local r = Routes[cid]
    Routes[cid] = nil
    if removeParcels and src and GetPlayerName(src) then
        local have = count(src, 'parcel_box')
        if have > 0 then removeItem(src, 'parcel_box', have) end
    end
    if src and GetPlayerName(src) then sendRoute(src, nil) end
    return r
end

local function dropVan(cid)
    local v = Vans[cid]
    if v and alive(v.entity) then DeleteEntity(v.entity) end
    Vans[cid] = nil
end

-- ---------------------------------------------------------------------------
--  Depot
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback(RES .. ':cb:depot', function(src, cb)
    local Player = getPlayer(src)
    if not Player then return cb(nil) end
    if not rateOK(src, RES .. '_depot_cb', 10, 6) then return cb(nil) end
    local cid = cidOf(Player)
    local lv = level(src)
    local route = Routes[cid]
    local van = Vans[cid]
    cb({
        level = lv, hasVan = van ~= nil and alive(van.entity), deposit = V.deposit,
        stops = math.min(R.maxStops, R.baseStops + math.floor(lv / R.levelPerExtraStop)),
        route = route and { idx = route.idx, total = #route.stops, earned = route.earned } or nil,
    })
end)

local ACTIONS = { start = true, abandon = true, ['return'] = true }

RegisterNetEvent(RES .. ':server:depot', function(action)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    if type(action) ~= 'string' or not ACTIONS[action] then flag(src, 'bad_depot_action', tostring(action):sub(1, 24), 2) return end
    if not rateOK(src, RES .. '_depot', 10, 5) then return end
    if not capable(Player) then return end
    if not near(src, depotPos, D.interactDistance + AN.depotReach, 8.0) then flag(src, 'far_depot', action, 2) return end
    local cid = cidOf(Player)
    local van = Vans[cid]
    if van and not alive(van.entity) then Vans[cid] = nil van = nil end
    local route = Routes[cid]

    if action == 'start' then
        if route then return toast(src, 'error', D.label, 'Finish or abandon your current route first.', 5000) end
        if Starting[cid] then return end
        Starting[cid] = true
        local okStart, err = pcall(function()
        local lv = level(src)
        if not van then
            if (Player.Functions.GetMoney('cash') or 0) < V.deposit then
                return toast(src, 'error', D.label, ('Van deposit is $%d cash.'):format(V.deposit), 5000)
            end
            if not Player.Functions.RemoveMoney('cash', V.deposit, 'vbrp-delivery-deposit') then
                return toast(src, 'error', D.label, 'Could not take the deposit.', 5000)
            end
            local sp = D.vanSpawn
            local veh = CreateVehicleServerSetter(joaat(V.model), 'automobile', sp.x, sp.y, sp.z, sp.w)
            local waited = 0
            while (not veh or veh == 0 or not DoesEntityExist(veh)) and waited < 5000 do Wait(100) waited = waited + 100 end
            if not veh or veh == 0 or not DoesEntityExist(veh) then
                Player.Functions.AddMoney('cash', V.deposit, 'vbrp-delivery-deposit-refund')
                return toast(src, 'error', D.label, 'No van available right now. Deposit refunded.', 5000)
            end
            local plate = ('DLV%05d'):format(math.random(0, 99999))
            SetVehicleNumberPlateText(veh, plate)
            van = { entity = veh, netId = NetworkGetNetworkIdFromEntity(veh), plate = plate, deposit = V.deposit, src = src }
            Vans[cid] = van
        end
        van.src = src
        local stops = buildStops(lv, depotPos)
        if #stops == 0 then return toast(src, 'error', D.label, 'No routes available.', 4000) end
        -- parcels: as many as the player can carry (at least 2)
        local want = #stops
        local have = count(src, 'parcel_box')
        if have > 0 then removeItem(src, 'parcel_box', have) end     -- stale parcels from an old route are not valid
        local give = want
        while give > 0 and not canAdd(src, 'parcel_box', give) do give = give - 1 end
        if give < 2 then return toast(src, 'error', D.label, Config.Text.invFull, 5000) end
        while #stops > give do table.remove(stops) end
        if not addItem(src, 'parcel_box', give) then return toast(src, 'error', D.label, Config.Text.invFull, 5000) end
        route = {
            src = src, stops = stops, idx = 1, startedAt = os.time(), lastMs = GetGameTimer(), lastPos = depotPos,
            van = van, earned = 0, delivered = 0, parcels = give,
        }
        Routes[cid] = route
        TriggerClientEvent(RES .. ':client:van', src, van.netId, van.plate)
        sendRoute(src, route)
        toast(src, 'success', D.label, ('%d parcels loaded. Follow the marker. Van %s.'):format(give, van.plate), 7000)
        end)
        Starting[cid] = nil
        if not okStart then dbg('start failed', err) end

    elseif action == 'abandon' then
        if not route then return end
        clearRoute(cid, true, src)
        toast(src, 'info', D.label, 'Route abandoned. Parcels returned.', 5000)

    elseif action == 'return' then
        if not van then return end
        if route then return toast(src, 'error', D.label, 'Finish or abandon your route first.', 5000) end
        if horiz(GetEntityCoords(van.entity), D.vanSpawn) > D.returnRadius then
            return toast(src, 'error', D.label, 'Bring the van back to the depot first.', 5000)
        end
        local eng = GetVehicleEngineHealth(van.entity)
        local fee = 0
        if type(eng) == 'number' and eng < 900 then fee = math.floor((1.0 - math.max(eng, 0) / 1000.0) * V.damageFeeMax) end
        fee = math.min(fee, van.deposit)
        local refund = van.deposit - fee
        dropVan(cid)
        if refund > 0 then Player.Functions.AddMoney('cash', refund, 'vbrp-delivery-deposit-refund') end
        TriggerClientEvent(RES .. ':client:van', src, nil, nil)
        toast(src, 'success', D.label, ('Van returned. Refund $%d%s.'):format(refund, fee > 0 and (' (damage fee $' .. fee .. ')') or ''), 6000)
    end
end)

-- ---------------------------------------------------------------------------
--  Deliver one parcel (nonce action)
-- ---------------------------------------------------------------------------
local function checkStop(src, Player, slack)
    local route = Routes[cidOf(Player)]
    if not route then return nil, 'You have no active route.' end
    if os.time() - route.startedAt > R.maxSec then return nil, 'Your route has expired.' end
    local s = route.stops[route.idx]
    if not s then return nil, 'Route finished.' end
    if not near(src, s.coords, R.stopRadius + (slack or 0.0), R.zTolerance + 4.0) then return nil, 'Get closer to the delivery spot.' end
    if count(src, 'parcel_box') < 1 then return nil, 'You are out of parcels.' end
    return route, s
end

RegisterNetEvent(RES .. ':server:deliver', function()
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    local fail = function(msg) if msg then toast(src, 'error', Config.Title, msg, 4000) end idle(src) end
    if not canStart(src) then return idle(src) end
    if not capable(Player) then return idle(src) end
    local route, s = checkStop(src, Player, 0.0)
    if not route then
        if s ~= 'You have no active route.' then flag(src, 'deliver_far', tostring(s), 1) end
        return fail(s)
    end
    local nonce = newNonce()
    Active[src] = { nonce = nonce, startedAt = GetGameTimer(), duration = R.deliverMs, idx = route.idx }
    TriggerClientEvent(RES .. ':client:deliverStart', src, nonce, R.deliverMs)
end)

RegisterNetEvent(RES .. ':server:finish', function(nonce)
    local src = source
    local Player = getPlayer(src)
    if not Player then return end
    local a = Active[src]
    if type(nonce) ~= 'string' or #nonce > 40 then flag(src, 'bad_nonce', 'type/length', 2) return end
    if not a or a.nonce ~= nonce then flag(src, 'nonce_mismatch', 'deliver', 2) return end
    Active[src] = nil
    local elapsed = GetGameTimer() - a.startedAt
    if elapsed > a.duration + AN.nonceTtlExtraSec * 1000 then return idle(src) end
    if elapsed < a.duration * AN.minElapsedFactor then
        flag(src, 'too_fast', ('elapsed=%d need=%d'):format(elapsed, a.duration), 2)
        return idle(src)
    end
    local cid = cidOf(Player)
    local function done(msg, kind) if msg then toast(src, kind or 'error', Config.Title, msg, 5000) end idle(src) end
    if not capable(Player) then return done() end
    local route, s = checkStop(src, Player, 3.0)
    if not route then return done(s) end
    if route.idx ~= a.idx then return done() end

    -- travel plausibility: the leg cannot be faster than top speed
    local legDist = horiz(s.coords, route.lastPos)
    local legSec = (GetGameTimer() - route.lastMs) / 1000.0
    if legSec < legDist / R.topSpeed then
        flag(src, 'leg_too_fast', ('d=%.0f t=%.1f'):format(legDist, legSec), 3)
        return done('Delivery could not be verified.')
    end

    if not removeItem(src, 'parcel_box', 1) then return done('You are out of parcels.') end

    local lv = level(src)
    local raw = (P.base + (legDist / 1000.0) * P.perKm) * (1.0 + math.min(P.levelBonusMax, lv * P.levelBonusPerLevel))
    if legSec <= legDist / P.avgSpeed + P.slackSec then raw = raw * (1.0 + P.onTimeBonusPct) end
    local pay = math.max(P.minPerStop, math.min(P.maxPerStop, math.floor(raw + 0.5)))
    local last = route.idx >= #route.stops
    if last then pay = pay + P.routeBonus end
    local paid = 0
    if eco('CheckPayoutCap', src, Config.PayoutSource, pay) == true then
        Player.Functions.AddMoney('cash', pay, 'vbrp-delivery-stop')
        paid = pay
    else
        toast(src, 'info', Config.Title, 'Dispatch cannot pay out any more right now.', 5000)
    end

    route.earned = route.earned + paid
    route.delivered = route.delivered + 1
    route.lastMs, route.lastPos = GetGameTimer(), s.coords
    eco('IncStat', src, 'deliveries_completed', 1)
    local xp = X.perStop + (last and X.routeBonus or 0)
    eco('AwardXP', src, Config.Track, xp, 'delivery:stop')
    local gx = math.floor(xp * X.generalShare)
    if gx > 0 then eco('AwardXP', src, 'general', gx, 'delivery:stop') end
    if last or math.random() < 0.3 then eco('AwardRep', src, Config.Track, X.rep, 'delivery:stop') end
    eco('LogAggregate', 'economy', 'Deliveries', nameOf(Player), { stops = 1, cash = paid }, 15844367)

    if last then
        local total = route.earned
        clearRoute(cid, true, src)
        toast(src, 'success', Config.Title, ('Route complete! Total $%d. Return the van to the depot for your deposit.'):format(total), 8000)
    else
        route.idx = route.idx + 1
        sendRoute(src, route)
        toast(src, 'success', Config.Title, ('Delivered%s. %d left.'):format(paid > 0 and (' - $' .. paid) or '', #route.stops - route.idx + 1), 4000)
    end
    idle(src)
end)

-- ---------------------------------------------------------------------------
--  Clean up / expiry
-- ---------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(30000)
        for cid, r in pairs(Routes) do
            if os.time() - r.startedAt > R.maxSec then
                local src = r.src
                Routes[cid] = nil
                if src and GetPlayerName(src) then
                    local have = count(src, 'parcel_box')
                    if have > 0 then removeItem(src, 'parcel_box', have) end
                    sendRoute(src, nil)
                    toast(src, 'error', Config.Title, 'Your route expired.', 6000)
                end
            end
        end
        for cid, v in pairs(Vans) do
            if not alive(v.entity) then
                Vans[cid] = nil
                if v.src and GetPlayerName(v.src) then
                    toast(v.src, 'error', Config.Title, 'Your van is gone. The deposit is lost.', 7000)
                    TriggerClientEvent(RES .. ':client:van', v.src, nil, nil)
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    lastStart[src], Active[src] = nil, nil
    local Player = QBCore.Functions.GetPlayer(src)
    local cid = Player and Player.PlayerData and Player.PlayerData.citizenid
    if not cid then
        for k, v in pairs(Vans) do if v.src == src then cid = k break end end
    end
    if cid then
        Routes[cid] = nil
        dropVan(cid)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for cid in pairs(Vans) do dropVan(cid) end
end)

QBCore.Commands.Add('vbrpdeliverypos', 'Print your coordinates (admin, delivery setup)', {}, false, function(src)
    if src == 0 then return end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    TriggerClientEvent('chat:addMessage', src, { args = { RES, ('vec4(%.1f, %.1f, %.1f, %.1f)'):format(c.x, c.y, c.z, h) } })
end, 'admin')

CreateThread(function()
    Wait(2000)
    if not QBCore.Shared.Items['parcel_box'] then print('^1[' .. RES .. '] item parcel_box is missing from items.lua^7') end
end)
