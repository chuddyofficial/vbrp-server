-- ============================================================================
--  vbrp-trucking  -  server: dispatcher, company truck + trailer, contracts, route verification, payout
--  The server spawns the rig, samples the trailer every few seconds (distance travelled, teleports, damage) and
--  computes the pay itself. The client only asks for things and plays the unload progress bar.
-- ============================================================================
local QBCore = VT.QBCore
local J, D, T, P, A = Config.Job, Config.Depot, Config.Truck, Config.Pay, Config.Anti

local dispatcherPos = vec3(D.dispatcher.coords.x, D.dispatcher.coords.y, D.dispatcher.coords.z)
local bayPos = vec3(D.truckSpawn.x, D.truckSpawn.y, D.truckSpawn.z)

local Rigs = {}      -- [citizenid] = { src, truck, truckNet, plate, deposit, trailer, trailerNet, contract }
local Boards = {}    -- [citizenid] = { at = os.time(), offers = { {id, class, dest, ...} } }
local Taking = {}    -- [citizenid] = true while a rig is being spawned (guards double-take during the spawn wait)

local function cidOf(Player) return Player.PlayerData.citizenid end
local function alive(e) return e and e ~= 0 and DoesEntityExist(e) end

local function gradeForLevel(lv)
    local g = 0
    for _, row in ipairs(J.grades) do if lv >= row[1] then g = row[2] end end
    return g
end

local function onDuty(Player)
    local job = Player.PlayerData.job
    return job and job.name == J.name and job.onduty == true
end

local function horiz(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

local function levelBonus(lv) return 1.0 + math.min(P.levelBonusMax, lv * P.levelBonusPerLevel) end

local function estimatePay(class, routeDist, lv)
    local raw = (class.base + (routeDist / 1000.0) * class.perKm) * levelBonus(lv)
    return math.max(P.minPay, math.min(P.maxPay, math.floor(raw + 0.5)))
end

local function readFuel(veh)
    local ok, v = pcall(function() return Entity(veh).state.fuel end)    -- VERIFY: the fuel script must keep state.fuel
    if ok and type(v) == 'number' then return v end
    return nil
end

-- ---------------------------------------------------------------------------
--  Contract board (per player, server generated)
-- ---------------------------------------------------------------------------
local function buildBoard(Player, lv)
    local classes = {}
    for _, id in ipairs(Config.ClassOrder) do
        if lv >= Config.Classes[id].minLevel then classes[#classes + 1] = id end
    end
    local dests = {}
    for _, d in ipairs(Config.Destinations) do
        if horiz(d.coords, bayPos) >= Config.MinRouteDist then dests[#dests + 1] = d end
    end
    local offers = {}
    if #classes == 0 or #dests == 0 then return { at = os.time(), offers = offers } end
    local usedDest = {}
    for i = 1, Config.Board.offers do
        local cid = classes[math.random(1, #classes)]
        local d
        for _ = 1, 6 do
            d = dests[math.random(1, #dests)]
            if not usedDest[d.id] then break end
        end
        usedDest[d.id] = true
        local class = Config.Classes[cid]
        local dist = horiz(d.coords, bayPos)
        offers[#offers + 1] = { id = i, class = cid, dest = d.id, dist = dist, pay = estimatePay(class, dist, lv) }
    end
    return { at = os.time(), offers = offers }
end

local function getBoard(Player, lv)
    local cid = cidOf(Player)
    local b = Boards[cid]
    if not b or os.time() - b.at > Config.Board.ttlSec then
        b = buildBoard(Player, lv)
        Boards[cid] = b
    end
    return b
end

local DestById = {}
for _, d in ipairs(Config.Destinations) do DestById[d.id] = d end

-- ---------------------------------------------------------------------------
--  Depot state (menu)
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-trucking:cb:depot', function(src, cb)
    local Player = VT.GetPlayer(src)
    if not Player then return cb(nil) end
    if not VT.RateOK(src, 'trucking_depot_cb', 10, 6) then return cb(nil) end
    local lv = VT.Level(src)
    local job = Player.PlayerData.job or {}
    local grade = gradeForLevel(lv)
    local gj = QBCore.Shared.Jobs[J.name] and QBCore.Shared.Jobs[J.name].grades[tostring(grade)]
    local rig = Rigs[cidOf(Player)]
    local out = {
        level = lv, isTrucker = job.name == J.name, onDuty = onDuty(Player),
        canSignOn = job.name == 'unemployed' or job.name == J.name,
        gradeName = gj and gj.name or '', deposit = T.deposit,
        hasRig = rig ~= nil and alive(rig.truck), offers = {}, contract = nil,
    }
    if rig and rig.contract then
        local c = rig.contract
        local class, dest = Config.Classes[c.class], DestById[c.dest]
        out.contract = { class = class.label, dest = dest.label, pay = c.estPay, minutes = math.max(0, math.floor((Config.Board.maxSec - (os.time() - c.startedAt)) / 60)) }
    elseif onDuty(Player) then
        for _, o in ipairs(getBoard(Player, lv).offers) do
            local class, dest = Config.Classes[o.class], DestById[o.dest]
            out.offers[#out.offers + 1] = { id = o.id, class = class.label, icon = class.icon, dest = dest.label, km = math.floor(o.dist / 100 + 0.5) / 10, pay = o.pay }
        end
    end
    cb(out)
end)

-- ---------------------------------------------------------------------------
--  Vehicle helpers
-- ---------------------------------------------------------------------------
local function waitEntity(veh)
    local waited = 0
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and waited < 5000 do Wait(100) waited = waited + 100 end
    return veh and veh ~= 0 and DoesEntityExist(veh)
end

local function bayBlocked()
    local ok, list = pcall(GetAllVehicles)
    if not ok or type(list) ~= 'table' then return false end
    for _, v in ipairs(list) do
        if DoesEntityExist(v) then
            local c = GetEntityCoords(v)
            if horiz(c, bayPos) < D.bayClearRadius then return true end
        end
    end
    return false
end

local function spawnTrailer(truck, model)
    local c, h = GetEntityCoords(truck), GetEntityHeading(truck)
    local rad = math.rad(h)
    local fx, fy = -math.sin(rad), math.cos(rad)
    local x, y = c.x - fx * D.trailerGap, c.y - fy * D.trailerGap
    local tr = CreateVehicleServerSetter(joaat(model), 'trailer', x, y, c.z, h)
    if not waitEntity(tr) then return nil end
    return tr
end

local function dropRig(cid, keepTruck)
    local r = Rigs[cid]
    if not r then return end
    if alive(r.trailer) then DeleteEntity(r.trailer) end
    r.trailer, r.trailerNet, r.contract = nil, nil, nil
    if not keepTruck then
        if alive(r.truck) then DeleteEntity(r.truck) end
        Rigs[cid] = nil
    end
end

local function clearClient(src)
    if src and GetPlayerName(src) then TriggerClientEvent('vbrp-trucking:client:rig', src, nil) end
end

local function nearDispatcher(src)
    return VT.Near(src, dispatcherPos, D.dispatcher.interactDistance + 3.0, 8.0)
end

local function giveManifest(src, class, dest)
    local info = { cargo = class.label, destination = dest.label }
    VT.AddItem(src, 'freight_manifest', 1, info, 'vbrp-trucking: manifest')
end
local function takeManifest(src)
    if VT.Count(src, 'freight_manifest') > 0 then VT.RemoveItem(src, 'freight_manifest', 1, 'vbrp-trucking: manifest done') end
end

-- ---------------------------------------------------------------------------
--  Depot actions: duty_on, duty_off, quit, take, cancel, return
-- ---------------------------------------------------------------------------
local ACTIONS = { duty_on = true, duty_off = true, quit = true, take = true, cancel = true, ['return'] = true }

RegisterNetEvent('vbrp-trucking:server:depot', function(action, arg)
    local src = source
    local Player = VT.GetPlayer(src)
    if not Player then return end
    if type(action) ~= 'string' or not ACTIONS[action] then
        VT.Flag(src, 'bad_depot_action', tostring(action):sub(1, 24), 2)
        return
    end
    if not VT.RateOK(src, 'trucking_depot', 10, 5) then return end
    if not VT.Capable(Player) then return end
    if not nearDispatcher(src) then VT.Flag(src, 'far_dispatcher', action, 2) return end
    local cid = cidOf(Player)
    local job = Player.PlayerData.job or {}
    local rig = Rigs[cid]
    if rig and not alive(rig.truck) then
        -- truck vanished: deposit is forfeited
        dropRig(cid)
        rig = nil
        clearClient(src)
    end

    if action == 'duty_on' then
        if job.name ~= J.name and job.name ~= 'unemployed' then
            return VT.Toast(src, 'error', 'Dispatcher', 'Leave your current job first.', 5000)
        end
        local grade = gradeForLevel(VT.Level(src))
        if job.name ~= J.name or (job.grade and tonumber(job.grade.level) ~= grade) then
            Player.Functions.SetJob(J.name, grade)
        end
        Player.Functions.SetJobDuty(true)
        VT.Toast(src, 'success', 'Dispatcher', 'You are on shift. Pick a contract from the board.', 5000)

    elseif action == 'duty_off' then
        if job.name == J.name then
            if rig then return VT.Toast(src, 'error', 'Dispatcher', 'Return your truck first.', 5000) end
            Player.Functions.SetJobDuty(false)
            VT.Toast(src, 'info', 'Dispatcher', 'Shift ended.', 4000)
        end

    elseif action == 'quit' then
        if job.name ~= J.name then return end
        if rig then return VT.Toast(src, 'error', 'Dispatcher', 'Return your truck first.', 5000) end
        Player.Functions.SetJob('unemployed', 0)
        VT.Toast(src, 'info', 'Dispatcher', 'You left the haulage crew.', 4000)

    elseif action == 'take' then
        if not onDuty(Player) then return VT.Toast(src, 'error', 'Dispatcher', 'Clock in as a trucker first.', 5000) end
        if not VT.Int(arg) or arg < 1 or arg > Config.Board.offers then VT.Flag(src, 'bad_offer', tostring(arg):sub(1, 12), 2) return end
        if rig and rig.contract then return VT.Toast(src, 'error', 'Dispatcher', 'Finish or cancel your current contract first.', 5000) end
        if Taking[cid] then return end
        Taking[cid] = true
        local okTake, errTake = pcall(function()
        local lv = VT.Level(src)
        local board = Boards[cid]
        if not board or os.time() - board.at > Config.Board.ttlSec then
            return VT.Toast(src, 'error', 'Dispatcher', 'That board has expired. Open it again.', 5000)
        end
        local offer
        for _, o in ipairs(board.offers) do if o.id == arg then offer = o end end
        if not offer then return VT.Toast(src, 'error', 'Dispatcher', 'That contract is gone.', 4000) end
        local class, dest = Config.Classes[offer.class], DestById[offer.dest]
        if lv < class.minLevel then return VT.Toast(src, 'error', 'Dispatcher', ('You need trucking level %d.'):format(class.minLevel), 4000) end
        if not VT.CanAdd(src, 'freight_manifest', 1) then return VT.Toast(src, 'error', 'Dispatcher', Config.Text.invFull, 4000) end

        local newRig = false
        if not rig then
            if bayBlocked() then return VT.Toast(src, 'error', 'Dispatcher', 'The truck bay is blocked. Try again in a moment.', 5000) end
            if (Player.Functions.GetMoney('cash') or 0) < T.deposit then
                return VT.Toast(src, 'error', 'Dispatcher', ('Truck deposit is $%d cash.'):format(T.deposit), 5000)
            end
            if not Player.Functions.RemoveMoney('cash', T.deposit, 'vbrp-trucking-deposit') then
                return VT.Toast(src, 'error', 'Dispatcher', 'Could not take the deposit.', 5000)
            end
            local sp = D.truckSpawn
            local truck = CreateVehicleServerSetter(joaat(T.model), 'automobile', sp.x, sp.y, sp.z, sp.w)
            if not waitEntity(truck) then
                Player.Functions.AddMoney('cash', T.deposit, 'vbrp-trucking-deposit-refund')
                return VT.Toast(src, 'error', 'Dispatcher', 'No truck available right now. Deposit refunded.', 5000)
            end
            local plate = ('TRK%05d'):format(math.random(0, 99999))
            SetVehicleNumberPlateText(truck, plate)
            pcall(function() Entity(truck).state:set('fuel', T.fuel.startPct, true) end)
            rig = { src = src, truck = truck, truckNet = NetworkGetNetworkIdFromEntity(truck), plate = plate, deposit = T.deposit, startFuel = T.fuel.startPct }
            Rigs[cid] = rig
            newRig = true
        else
            -- re-using the rented truck: it must be at the depot
            if horiz(GetEntityCoords(rig.truck), bayPos) > D.returnRadius then
                return VT.Toast(src, 'error', 'Dispatcher', 'Bring the truck back to the depot to take a new contract.', 5000)
            end
        end

        rig.src = src
        local trailer = spawnTrailer(rig.truck, class.trailer)
        if not trailer then
            if newRig then
                DeleteEntity(rig.truck) Rigs[cid] = nil
                Player.Functions.AddMoney('cash', T.deposit, 'vbrp-trucking-deposit-refund')
                clearClient(src)
            end
            return VT.Toast(src, 'error', 'Dispatcher', 'No trailer available for that cargo right now.', 5000)
        end
        local tc = GetEntityCoords(trailer)
        rig.trailer, rig.trailerNet = trailer, NetworkGetNetworkIdFromEntity(trailer)
        rig.contract = {
            class = offer.class, dest = offer.dest, routeDist = offer.dist, estPay = offer.pay,
            startedAt = os.time(), startMs = GetGameTimer(), lastPos = tc, lastMs = GetGameTimer(),
            travelled = 0.0, teleports = 0, minBody = 1000.0, farSamples = 0,
        }
        Boards[cid] = nil
        giveManifest(src, class, dest)
        TriggerClientEvent('vbrp-trucking:client:rig', src, {
            truckNet = rig.truckNet, trailerNet = rig.trailerNet, plate = rig.plate,
            dest = { x = dest.coords.x, y = dest.coords.y, z = dest.coords.z, radius = dest.radius, label = dest.label },
            class = class.label, fuel = T.fuel.startPct, newRig = newRig,
        })
        VT.Toast(src, 'success', 'Dispatcher', ('%s to %s. Couple the trailer and go. Pay up to about $%d.'):format(class.label, dest.label, offer.pay), 8000)
        end)
        Taking[cid] = nil
        if not okTake then VT.Dbg('take failed', errTake) end

    elseif action == 'cancel' then
        if not rig or not rig.contract then return end
        if horiz(GetEntityCoords(rig.truck), bayPos) > D.returnRadius then
            return VT.Toast(src, 'error', 'Dispatcher', 'Bring the truck back to the depot to cancel.', 5000)
        end
        local fee = math.floor(rig.deposit * T.cancelFeePct)
        local refund = rig.deposit - fee
        dropRig(cid)
        takeManifest(src)
        if refund > 0 then Player.Functions.AddMoney('cash', refund, 'vbrp-trucking-cancel-refund') end
        clearClient(src)
        VT.Toast(src, 'info', 'Dispatcher', ('Contract cancelled. Refund $%d (cancel fee $%d).'):format(refund, fee), 6000)

    elseif action == 'return' then
        if not rig then return end
        if rig.contract then return VT.Toast(src, 'error', 'Dispatcher', 'Finish or cancel your contract first.', 5000) end
        if horiz(GetEntityCoords(rig.truck), bayPos) > D.returnRadius then
            return VT.Toast(src, 'error', 'Dispatcher', 'Bring the truck back to the bay first.', 5000)
        end
        local eng = GetVehicleEngineHealth(rig.truck)
        local dmgFee = 0
        if type(eng) == 'number' and eng < 900 then dmgFee = math.floor((1.0 - math.max(eng, 0) / 1000.0) * T.damageFeeMax) end
        local fuelFee = 0
        local fuel = readFuel(rig.truck)
        if fuel then
            local floor = T.fuel.startPct - T.fuel.freeUsagePct
            if fuel < floor then fuelFee = math.min(T.fuel.maxFee, math.floor((floor - fuel) * T.fuel.feePerPct)) end
        end
        local fee = math.min(rig.deposit, dmgFee + fuelFee)
        local refund = rig.deposit - fee
        dropRig(cid)
        if refund > 0 then Player.Functions.AddMoney('cash', refund, 'vbrp-trucking-deposit-refund') end
        clearClient(src)
        VT.Toast(src, 'success', 'Dispatcher', ('Truck returned. Refund $%d%s.'):format(refund, fee > 0 and (' (fees $' .. fee .. ')') or ''), 6000)
    end
end)

-- ---------------------------------------------------------------------------
--  Route sampling (server clock): distance, teleports, damage, renter presence, expiry
-- ---------------------------------------------------------------------------
local function cancelContract(cid, rig, reason)
    local src = rig.src
    dropRig(cid)
    if src and GetPlayerName(src) then
        takeManifest(src)
        clearClient(src)
        VT.Toast(src, 'error', 'Freight', reason, 8000)
    end
    VT.Eco('Log', 'economy', 'Trucking contract voided', { { name = 'Citizen', value = tostring(cid), inline = true }, { name = 'Reason', value = reason, inline = true } }, 15158332)
end

CreateThread(function()
    while true do
        Wait(A.sampleSec * 1000)
        local now = GetGameTimer()
        for cid, rig in pairs(Rigs) do
            if not alive(rig.truck) then
                cancelContract(cid, rig, 'Your company truck is gone. The deposit is lost.')
            elseif rig.contract then
                local c = rig.contract
                if not alive(rig.trailer) then
                    cancelContract(cid, rig, 'Your trailer is gone. Contract failed.')
                elseif os.time() - c.startedAt > Config.Board.maxSec then
                    cancelContract(cid, rig, 'The contract timed out. Truck and trailer were recalled.')
                else
                    local pos = GetEntityCoords(rig.trailer)
                    local dt = math.max(0.5, (now - c.lastMs) / 1000.0)
                    local d = #(pos - c.lastPos)
                    if d / dt > A.maxSpeed and d > 60.0 then
                        c.teleports = c.teleports + 1
                        VT.Flag(rig.src, 'trailer_jump', ('d=%.0f dt=%.1f'):format(d, dt), 2)
                    else
                        c.travelled = c.travelled + d
                    end
                    c.lastPos, c.lastMs = pos, now
                    local body = GetVehicleBodyHealth(rig.trailer)
                    if type(body) == 'number' and body < c.minBody then c.minBody = math.max(0.0, body) end
                    -- renter presence
                    local ped = rig.src and GetPlayerPed(rig.src)
                    if not ped or ped == 0 then
                        c.farSamples = c.farSamples + 1
                    elseif horiz(GetEntityCoords(ped), pos) > A.maxPlayerFromTrailer then
                        c.farSamples = c.farSamples + 1
                    else
                        c.farSamples = 0
                    end
                    if c.farSamples >= A.farGraceSamples then
                        cancelContract(cid, rig, 'You left the freight behind. Contract cancelled.')
                    end
                end
            end
        end
    end
end)

-- ---------------------------------------------------------------------------
--  Unload / sign-off at the destination
-- ---------------------------------------------------------------------------
local function unloadCheck(src, Player, final)
    local cid = cidOf(Player)
    local rig = Rigs[cid]
    if not rig or not rig.contract then return nil, 'You have no active contract.' end
    if not alive(rig.truck) or not alive(rig.trailer) then return nil, 'Your rig is not here.' end
    local dest = DestById[rig.contract.dest]
    local tpos = GetEntityCoords(rig.trailer)
    if horiz(tpos, dest.coords) > dest.radius then return nil, 'Park the trailer inside the delivery area.' end
    if math.abs(tpos.z - dest.coords.z) > 25.0 then return nil, 'Park the trailer inside the delivery area.' end
    if horiz(GetEntityCoords(rig.truck), dest.coords) > dest.radius + 20.0 then return nil, 'Bring the truck with the trailer.' end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or horiz(GetEntityCoords(ped), tpos) > A.unloadReach + (final and 6.0 or 0.0) then
        return nil, 'Stand next to the trailer.'
    end
    return rig, dest
end

RegisterNetEvent('vbrp-trucking:server:startUnload', function()
    local src = source
    local Player = VT.GetPlayer(src)
    if not Player then return end
    local fail = function(msg) if msg then VT.Toast(src, 'error', 'Freight', msg, 4000) end TriggerClientEvent('vbrp-trucking:client:idle', src) end
    if not VT.CanStart(src) then return TriggerClientEvent('vbrp-trucking:client:idle', src) end
    if not VT.Capable(Player) or not onDuty(Player) then return fail('Clock in as a trucker first.') end
    local rig, dest = unloadCheck(src, Player, false)
    if not rig then
        if dest and dest ~= 'You have no active contract.' then VT.Flag(src, 'unload_far', dest, 1) end
        return fail(dest)
    end
    local a = VT.BeginAction(src, 'unload', Config.UnloadMs, {})
    TriggerClientEvent('vbrp-trucking:client:unloadStart', src, a.nonce, Config.UnloadMs)
end)

RegisterNetEvent('vbrp-trucking:server:finishUnload', function(nonce)
    local src = source
    local Player = VT.GetPlayer(src)
    if not Player then return end
    local act = VT.Active[src]
    if not act or act.kind ~= 'unload' then VT.Flag(src, 'finish_no_action', 'finish without action', 2) return end
    local a = VT.TakeAction(src, nonce, 'unload')
    local idle = function(msg, kind) if msg then VT.Toast(src, kind or 'error', 'Freight', msg, 5000) end TriggerClientEvent('vbrp-trucking:client:idle', src) end
    if not a then return idle() end
    if not VT.Capable(Player) or not onDuty(Player) then return idle() end
    local rig, dest = unloadCheck(src, Player, true)
    if not rig then return idle(dest) end
    local c = rig.contract
    local class = Config.Classes[c.class]
    local lv = VT.Level(src)

    -- route verification
    local elapsedSec = (GetGameTimer() - c.startMs) / 1000.0
    if c.teleports > A.maxTeleports then
        VT.Flag(src, 'route_teleport', ('teleports=%d'):format(c.teleports), 3)
        local cid = cidOf(Player)
        dropRig(cid) takeManifest(src) clearClient(src)
        return idle('The route could not be verified. Contract voided.')
    end
    if c.travelled < c.routeDist * A.minTravelFrac or elapsedSec < c.routeDist / A.topSpeedForMinTime then
        VT.Flag(src, 'route_short', ('travelled=%.0f route=%.0f t=%.0f'):format(c.travelled, c.routeDist, elapsedSec), 3)
        local cid = cidOf(Player)
        dropRig(cid) takeManifest(src) clearClient(src)
        return idle('The route could not be verified. Contract voided.')
    end

    -- pay
    local raw = (class.base + (c.routeDist / 1000.0) * class.perKm) * levelBonus(lv)
    local damage = 1.0 - math.max(0.0, math.min(1000.0, c.minBody)) / 1000.0
    local dmgPct = math.min(P.damagePenaltyMax, damage * (class.fragile and P.damageFactorFragile or P.damageFactor))
    local budget = c.routeDist / P.avgSpeed + P.slackSec
    local latePct = 0.0
    if elapsedSec > budget then latePct = math.min(P.lateMaxPct, ((elapsedSec - budget) / budget) * P.lateMaxPct) end
    local pay = raw * (1.0 - dmgPct - latePct)
    if dmgPct < 0.03 and latePct <= 0.0 then pay = pay * (1.0 + P.cleanBonusPct) end
    pay = math.max(P.minPay, math.min(P.maxPay, math.floor(pay + 0.5)))

    local paid = 0
    if VT.Eco('CheckPayoutCap', src, Config.PayoutSource, pay) == true then
        Player.Functions.AddMoney('cash', pay, 'vbrp-trucking-haul')
        paid = pay
    end

    -- the trailer is delivered; the truck stays rented for the next contract
    local cid = cidOf(Player)
    dropRig(cid, true)
    takeManifest(src)
    clearClient(src)
    -- keep the truck known to the client for the next contract
    TriggerClientEvent('vbrp-trucking:client:truckOnly', src, rig.truckNet, rig.plate)

    VT.Eco('IncStat', src, 'trucking_hauls', 1)
    VT.Eco('AwardXP', src, Config.Track, class.xp, 'trucking:haul')
    VT.Eco('AwardXP', src, 'general', math.max(1, math.floor(class.xp * 0.2)), 'trucking:haul')
    VT.Eco('AwardRep', src, Config.Track, class.rep, 'trucking:haul')
    local total = tonumber(VT.Eco('GetStat', src, 'trucking_hauls')) or 0
    local bonus = Config.Milestones[total]
    if bonus then
        VT.Eco('AddCoins', src, bonus, ('trucking:milestone:%d'):format(total))
        VT.Toast(src, 'reward', 'Trucking', ('%d hauls completed! +%d BC'):format(total, bonus), 6000)
    end
    VT.Eco('LogAggregate', 'economy', 'Trucking hauls', VT.Name(Player), { hauls = 1, cash = paid }, 15105570)
    local note = paid > 0 and ('Delivered %s. Paid $%d%s%s.'):format(class.label, paid,
        dmgPct >= 0.03 and (' (damage -' .. math.floor(dmgPct * 100) .. '%)') or '',
        latePct > 0 and (' (late -' .. math.floor(latePct * 100) .. '%)') or '')
        or 'Delivered. The depot cannot pay out any more right now.'
    idle(note, paid > 0 and 'success' or 'info')
end)

-- ---------------------------------------------------------------------------
--  Clean up
-- ---------------------------------------------------------------------------
VT.OnPlayerDropped = function(src)
    local Player = QBCore.Functions.GetPlayer(src)
    local cid = Player and Player.PlayerData and Player.PlayerData.citizenid
    if not cid then
        for k, r in pairs(Rigs) do if r.src == src then cid = k break end end
    end
    if cid then dropRig(cid) Boards[cid] = nil end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for cid in pairs(Rigs) do dropRig(cid) end
end)

QBCore.Commands.Add('vbrptruckingpos', 'Print your coordinates (admin, trucking setup)', {}, false, function(src)
    if src == 0 then return end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    TriggerClientEvent('chat:addMessage', src, { args = { 'vbrp-trucking', ('vec4(%.1f, %.1f, %.1f, %.1f)'):format(c.x, c.y, c.z, h) } })
end, 'admin')

CreateThread(function()
    Wait(2500)
    local bad = {}
    for _, i in ipairs({ 'freight_manifest' }) do if not QBCore.Shared.Items[i] then bad[#bad + 1] = i end end
    if #bad > 0 then print('^1[vbrp-trucking] unknown item ids: ' .. table.concat(bad, ', ') .. '^7') end
    if not QBCore.Shared.Jobs[J.name] then print('^3[vbrp-trucking] job "' .. J.name .. '" is missing from qb-core jobs.lua^7') end
end)
