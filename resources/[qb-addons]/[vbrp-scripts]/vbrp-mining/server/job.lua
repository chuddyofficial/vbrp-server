-- ============================================================================
--  vbrp-mining  -  server: Miner job layer (foreman sign-on / duty, shift stats, haul truck)
--  The haul truck lets a miner carry far more ore than the inventory allows: ore is loaded into a server-tracked
--  truck record, driven to the ore depot, unloaded back into the inventory, and the haul is paid (capped).
-- ============================================================================
local QBCore = VM.QBCore
local J = Config.Job
local H = Config.Haul
local Trucks = {}        -- [citizenid] = { entity, netId, plate, load = {item=n}, units, deposit, src }

local foremanPos = vec3(J.foreman.coords.x, J.foreman.coords.y, J.foreman.coords.z)

local function cidOf(Player) return Player.PlayerData.citizenid end

local function gradeForLevel(level)
    local g = 0
    for _, row in ipairs(J.grades) do
        if level >= row[1] then g = row[2] end
    end
    return g
end

local function nameOf(Player)
    local ci = Player.PlayerData.charinfo
    return ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or cidOf(Player)
end

local function nearForeman(src)
    return VM.Near(src, foremanPos, J.foreman.interactDistance + 3.0, 8.0)
end

local function truckEntityOk(t)
    return t and t.entity and DoesEntityExist(t.entity)
end

local function distTo(entity, pos)
    local c = GetEntityCoords(entity)
    local dx, dy = c.x - pos.x, c.y - pos.y
    return math.sqrt(dx * dx + dy * dy), math.abs(c.z - pos.z)
end

local function truckInLoadArea(entity)
    local d = distTo(entity, foremanPos)
    if d <= H.loadAreaRadius then return true end
    for _, site in ipairs(Config.Sites) do
        d = distTo(entity, site.center)
        if d <= H.loadAreaRadius then return true end
    end
    return false
end

local function truckAtDepot(entity)
    local d, dz = distTo(entity, H.depot.coords)
    return d <= H.depot.radius and dz <= 25.0
end

local function shiftSummaryText(sh)
    if not sh then return 'No active shift.' end
    return ('Shift %d min: %d strikes, %d ore, %d rare, %d legendary, %d hauled, %d XP'):format(
        math.floor((os.time() - sh.startedAt) / 60), sh.strikes or 0, sh.ore or 0, sh.rare or 0, sh.legendary or 0, sh.hauled or 0, sh.xp or 0)
end

local function endShift(src, Player)
    local cid = cidOf(Player)
    local sh = VM.Shift[cid]
    if sh then
        VM.Toast(src, 'info', 'Shift ended', shiftSummaryText(sh), 9000)
        VM.Eco('LogAggregate', 'mining', 'Miner shifts ended', nameOf(Player), {
            minutes = math.floor((os.time() - sh.startedAt) / 60), ore = sh.ore or 0, hauled = sh.hauled or 0 }, 10066329)
    end
    VM.Shift[cid] = nil
end

-- ---------------------------------------------------------------------------
--  Foreman state for the menu
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-mining:cb:foreman', function(src, cb)
    local Player = VM.GetPlayer(src)
    if not Player then return cb(nil) end
    if not VM.RateOK(src, 'mining_foreman_cb', 10, 6) then return cb(nil) end
    local level = VM.MiningLevel(src)
    local job = Player.PlayerData.job or {}
    local t = Trucks[cidOf(Player)]
    local hasTruck = truckEntityOk(t) and true or false
    local gradeNeeded = gradeForLevel(level)
    local gradeInfo = QBCore.Shared.Jobs[J.name] and QBCore.Shared.Jobs[J.name].grades[tostring(gradeNeeded)]
    cb({
        level = level, job = job.name, isMiner = job.name == J.name, onDuty = job.onduty == true and job.name == J.name,
        canSignOn = job.name == 'unemployed' or job.name == J.name,
        grade = gradeNeeded, gradeName = gradeInfo and gradeInfo.name or '',
        buyer = Config.BasicBuyer.Enabled == true,
        haulEnabled = H.enabled, haulMinLevel = H.minLevel, deposit = H.deposit,
        hasTruck = hasTruck, truckUnits = hasTruck and t.units or 0, truckCapacity = H.capacityUnits,
        shift = shiftSummaryText(VM.Shift[cidOf(Player)]),
    })
end)

-- ---------------------------------------------------------------------------
--  Foreman actions: duty_on, duty_off, quit, rent, return
-- ---------------------------------------------------------------------------
local FOREMAN_ACTIONS = { duty_on = true, duty_off = true, quit = true, rent = true, ['return'] = true }

local function spawnTruck(Player, src)
    local hash = joaat(H.model)
    local sp = H.spawn
    local veh = CreateVehicleServerSetter(hash, 'automobile', sp.x, sp.y, sp.z, sp.w)
    local waited = 0
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and waited < 5000 do Wait(100); waited = waited + 100 end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    local plate = ('MINE%04d'):format(math.random(0, 9999))
    SetVehicleNumberPlateText(veh, plate)
    return veh, plate
end

RegisterNetEvent('vbrp-mining:server:foreman', function(action)
    local src = source
    local Player = VM.GetPlayer(src)
    if not Player then return end
    if type(action) ~= 'string' or not FOREMAN_ACTIONS[action] then
        VM.Flag(src, 'bad_foreman_action', tostring(action):sub(1, 24), 2)
        return
    end
    if not VM.RateOK(src, 'mining_foreman', 10, 5) then return end
    if not VM.Capable(Player, true) then return end
    if not nearForeman(src) then
        VM.Flag(src, 'far_foreman', action, 2)
        return
    end

    local cid = cidOf(Player)
    local job = Player.PlayerData.job or {}
    local level = VM.MiningLevel(src)

    if action == 'duty_on' then
        if job.name ~= J.name and job.name ~= 'unemployed' then
            return VM.Toast(src, 'error', 'Foreman', 'Leave your current job first.', 5000)
        end
        local grade = gradeForLevel(level)
        if job.name ~= J.name or (job.grade and tonumber(job.grade.level) ~= grade) then
            Player.Functions.SetJob(J.name, grade)
        end
        Player.Functions.SetJobDuty(true)
        VM.Shift[cid] = VM.Shift[cid] or { startedAt = os.time(), strikes = 0, ore = 0, rare = 0, legendary = 0, hauled = 0, xp = 0 }
        VM.Toast(src, 'success', 'Foreman', 'You are on shift. Bring a pickaxe; a jackhammer, helmet and gloves pay off.', 6000)

    elseif action == 'duty_off' then
        if job.name ~= J.name then return end
        Player.Functions.SetJobDuty(false)
        endShift(src, Player)

    elseif action == 'quit' then
        if job.name ~= J.name then return end
        if Trucks[cid] then return VM.Toast(src, 'error', 'Foreman', 'Return the haul truck first.', 5000) end
        Player.Functions.SetJob('unemployed', 0)
        endShift(src, Player)
        VM.Toast(src, 'info', 'Foreman', 'You left the mining crew.', 5000)

    elseif action == 'rent' then
        if not H.enabled then return end
        if not VM.IsOnDutyMiner(Player) then return VM.Toast(src, 'error', 'Foreman', 'Clock in as a miner first.', 5000) end
        if level < H.minLevel then return VM.Toast(src, 'error', 'Foreman', ('You need mining level %d to use the haul truck.'):format(H.minLevel), 5000) end
        if Trucks[cid] then
            if truckEntityOk(Trucks[cid]) then return VM.Toast(src, 'error', 'Foreman', 'You already have a haul truck out.', 5000) end
            Trucks[cid] = nil
        end
        if (Player.Functions.GetMoney('cash') or 0) < H.deposit then
            return VM.Toast(src, 'error', 'Foreman', ('Deposit is $%d cash.'):format(H.deposit), 5000)
        end
        if not Player.Functions.RemoveMoney('cash', H.deposit, 'vbrp-mining-truck-deposit') then
            return VM.Toast(src, 'error', 'Foreman', 'Could not take the deposit.', 5000)
        end
        local veh, plate = spawnTruck(Player, src)
        if not veh then
            Player.Functions.AddMoney('cash', H.deposit, 'vbrp-mining-truck-deposit-refund')
            return VM.Toast(src, 'error', 'Foreman', 'No truck available right now. Deposit refunded.', 5000)
        end
        Trucks[cid] = { entity = veh, netId = NetworkGetNetworkIdFromEntity(veh), plate = plate, load = {}, units = 0, deposit = H.deposit, src = src }
        TriggerClientEvent('vbrp-mining:client:truck', src, Trucks[cid].netId, plate)
        VM.Toast(src, 'success', 'Foreman', ('Haul truck %s is waiting. Deposit $%d.'):format(plate, H.deposit), 7000)

    elseif action == 'return' then
        local t = Trucks[cid]
        if not t then return end
        if not truckEntityOk(t) then
            Trucks[cid] = nil
            TriggerClientEvent('vbrp-mining:client:truck', src, nil, nil)
            return VM.Toast(src, 'error', 'Foreman', 'The truck is gone; the deposit is forfeited.', 6000)
        end
        local d = distTo(t.entity, foremanPos)
        if d > 45.0 then return VM.Toast(src, 'error', 'Foreman', 'Bring the truck back to the yard first.', 5000) end
        if t.units > 0 then return VM.Toast(src, 'error', 'Foreman', 'Unload the truck at the ore depot first.', 5000) end
        local eng = GetVehicleEngineHealth(t.entity)
        local fee = 0
        if type(eng) == 'number' and eng < 900 then fee = math.floor((1.0 - math.max(eng, 0) / 1000.0) * H.damageFeeMax) end
        fee = math.min(fee, t.deposit)
        local refund = t.deposit - fee
        DeleteEntity(t.entity)
        Trucks[cid] = nil
        if refund > 0 then Player.Functions.AddMoney('cash', refund, 'vbrp-mining-truck-deposit-refund') end
        TriggerClientEvent('vbrp-mining:client:truck', src, nil, nil)
        VM.Toast(src, 'success', 'Foreman', ('Truck returned. Refund $%d%s.'):format(refund, fee > 0 and (' (damage fee $' .. fee .. ')') or ''), 6000)
    end
end)

-- ---------------------------------------------------------------------------
--  Haul: load / unload (nonce actions)
-- ---------------------------------------------------------------------------
local function haulPrecheck(src, Player)
    if not H.enabled then return nil end
    if not VM.IsOnDutyMiner(Player) or not VM.Capable(Player, false) then return nil, 'Clock in as a miner first.' end
    local t = Trucks[cidOf(Player)]
    if not t then return nil, 'You do not have a haul truck.' end
    if not truckEntityOk(t) then
        Trucks[cidOf(Player)] = nil
        return nil, 'Your truck is gone.'
    end
    local d = distTo(t.entity, GetEntityCoords(GetPlayerPed(src)))
    if d > H.maxDistFromTruck then return nil, 'Stand next to the truck.' end
    return t
end

RegisterNetEvent('vbrp-mining:server:haul', function(kind)
    local src = source
    local Player = VM.GetPlayer(src)
    if not Player then return end
    if kind ~= 'load' and kind ~= 'unload' then
        VM.Flag(src, 'bad_haul_kind', tostring(kind):sub(1, 16), 2)
        return
    end
    local ok = VM.CanStart(src)
    if not ok then return TriggerClientEvent('vbrp-mining:client:idle', src) end
    local t, msg = haulPrecheck(src, Player)
    if not t then
        if msg then VM.Toast(src, 'error', 'Haul', msg, 4000) end
        return TriggerClientEvent('vbrp-mining:client:idle', src)
    end
    if kind == 'load' then
        if not truckInLoadArea(t.entity) then
            VM.Toast(src, 'error', 'Haul', 'Load the truck at the mine, not here.', 4000)
            return TriggerClientEvent('vbrp-mining:client:idle', src)
        end
        if t.units >= H.capacityUnits then
            VM.Toast(src, 'error', 'Haul', 'The truck is full.', 4000)
            return TriggerClientEvent('vbrp-mining:client:idle', src)
        end
        local have = 0
        for _, item in ipairs(H.items) do have = have + VM.Count(src, item) end
        if have <= 0 then
            VM.Toast(src, 'error', 'Haul', 'You are not carrying any ore to load.', 4000)
            return TriggerClientEvent('vbrp-mining:client:idle', src)
        end
    else
        if not truckAtDepot(t.entity) or not VM.Near(src, H.depot.coords, H.depot.radius + 5.0, 25.0) then
            VM.Toast(src, 'error', 'Haul', 'Bring the truck to the ore depot.', 4000)
            return TriggerClientEvent('vbrp-mining:client:idle', src)
        end
        if t.units <= 0 then
            VM.Toast(src, 'error', 'Haul', 'The truck is empty.', 4000)
            return TriggerClientEvent('vbrp-mining:client:idle', src)
        end
    end
    local a = VM.BeginAction(src, kind, H.loadMs, { truckCid = cidOf(Player) })
    TriggerClientEvent('vbrp-mining:client:haulStart', src, a.nonce, H.loadMs, kind)
end)

RegisterNetEvent('vbrp-mining:server:haulDone', function(nonce)
    local src = source
    local Player = VM.GetPlayer(src)
    if not Player then return end
    local act = VM.Active[src]
    local kind = act and act.kind
    if kind ~= 'load' and kind ~= 'unload' then
        VM.Flag(src, 'haul_no_action', 'finish without action', 2)
        return
    end
    local a = VM.TakeAction(src, nonce, kind)
    if not a then return TriggerClientEvent('vbrp-mining:client:idle', src) end
    local done = function(msg, k)
        if msg then VM.Toast(src, k or 'error', 'Haul', msg, 5000) end
        TriggerClientEvent('vbrp-mining:client:idle', src)
    end
    local t, msg = haulPrecheck(src, Player)
    if not t then return done(msg) end

    local cid = cidOf(Player)
    if kind == 'load' then
        if not truckInLoadArea(t.entity) then return done('Load the truck at the mine.') end
        local room, budget, moved = H.capacityUnits - t.units, H.loadPerAction, 0
        for _, item in ipairs(H.items) do
            if room <= 0 or budget <= 0 then break end
            local n = math.min(VM.Count(src, item), room, budget)
            if n > 0 then
                local removed = false
                local okR = pcall(function() removed = VM.Inv():RemoveItem(src, item, n, false, 'vbrp-mining: truck load') end)
                if okR and removed then
                    t.load[item] = (t.load[item] or 0) + n
                    t.units = t.units + n
                    room, budget, moved = room - n, budget - n, moved + n
                end
            end
        end
        if moved <= 0 then return done('Nothing could be loaded.') end
        return done(('Loaded %d ore (%d/%d).'):format(moved, t.units, H.capacityUnits), 'success')
    end

    -- unload at the depot
    if not truckAtDepot(t.entity) or not VM.Near(src, H.depot.coords, H.depot.radius + 5.0, 25.0) then
        return done('Bring the truck to the ore depot.')
    end
    local budget, moved = H.loadPerAction, 0
    for _, item in ipairs(H.items) do
        if budget <= 0 then break end
        local have = t.load[item] or 0
        if have > 0 then
            local n = VM.MaxAddable(src, item, math.min(have, budget))
            if n > 0 and VM.AddItem(src, item, n, 'vbrp-mining: truck unload') then
                t.load[item] = have - n
                if t.load[item] <= 0 then t.load[item] = nil end
                t.units = t.units - n
                budget, moved = budget - n, moved + n
            end
        end
    end
    if moved <= 0 then return done(Config.Text.invFull) end

    local grade = Player.PlayerData.job and Player.PlayerData.job.grade and tonumber(Player.PlayerData.job.grade.level) or 0
    local pay = math.floor(moved * H.payPerUnit * (1.0 + H.gradeBonus * grade))
    pay = math.min(pay, H.maxPayPerUnload)
    local paid = 0
    if pay > 0 then
        local okCap = VM.Eco('CheckPayoutCap', src, 'mining_haul', pay)
        if okCap == true then
            Player.Functions.AddMoney('cash', pay, 'vbrp-mining-haul')
            paid = pay
        end
    end
    VM.Eco('IncStat', src, 'mining_hauled', moved)
    local xp = math.floor(moved / H.xpPerUnits)
    if xp > 0 then VM.Eco('AwardXP', src, Config.Track, xp, 'mining:haul') end
    local sh = VM.Shift[cid]
    if sh then sh.hauled = (sh.hauled or 0) + moved end
    VM.Eco('LogAggregate', 'mining', 'Mining hauls', nameOf(Player), { units = moved, cash = paid }, 10066329)
    done(('Delivered %d ore%s. %d left on the truck.'):format(moved, paid > 0 and (' - paid $' .. paid) or '', t.units), 'success')
end)

-- ---------------------------------------------------------------------------
--  Clean up
-- ---------------------------------------------------------------------------
local function removeTruck(cid)
    local t = Trucks[cid]
    if t and t.entity and DoesEntityExist(t.entity) then DeleteEntity(t.entity) end
    Trucks[cid] = nil
end

VM.OnPlayerDropped = function(src)
    local Player = QBCore.Functions.GetPlayer(src)
    local cid = Player and Player.PlayerData and Player.PlayerData.citizenid
    if not cid then
        for k, t in pairs(Trucks) do if t.src == src then cid = k break end end
    end
    if cid then
        removeTruck(cid)
        VM.Shift[cid] = nil
    end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for cid in pairs(Trucks) do removeTruck(cid) end
end)

CreateThread(function()
    while true do
        Wait(30000)
        for cid, t in pairs(Trucks) do
            if not truckEntityOk(t) then
                Trucks[cid] = nil
                if t.src and GetPlayerName(t.src) then
                    VM.Toast(t.src, 'error', 'Haul truck', 'Your haul truck is gone. Any load and the deposit are lost.', 8000)
                    TriggerClientEvent('vbrp-mining:client:truck', t.src, nil, nil)
                end
                VM.Eco('Log', 'mining', 'Haul truck lost', { { name = 'Citizen', value = tostring(cid), inline = true }, { name = 'Units lost', value = tostring(t.units), inline = true } }, 15158332)
            end
        end
    end
end)