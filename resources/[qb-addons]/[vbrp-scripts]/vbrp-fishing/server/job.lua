-- ============================================================================
--  vbrp-fishing  -  server: Fisher job layer (Harbourmaster: sign-on / duty / quit, gear shop, boat rental)
-- ============================================================================
local QBCore = VF.QBCore
local J = Config.Job
local masterPos = vec3(J.master.coords.x, J.master.coords.y, J.master.coords.z)
local Boats = VF.Boats
local Renting = {}

local function cidOf(Player) return Player.PlayerData.citizenid end

local function gradeForLevel(lv)
    local g = 0
    for _, row in ipairs(J.grades) do if lv >= row[1] then g = row[2] end end
    return g
end

local function nearMaster(src)
    return VF.Near(src, masterPos, J.master.interactDistance + 3.0, 8.0)
end

local function boatOk(t) return t and t.entity and DoesEntityExist(t.entity) end

local function distTo(entity, pos)
    local c = GetEntityCoords(entity)
    local dx, dy = c.x - pos.x, c.y - pos.y
    return math.sqrt(dx * dx + dy * dy)
end

-- ---------------------------------------------------------------------------
--  Harbourmaster state (menu)
-- ---------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-fishing:cb:master', function(src, cb)
    local Player = VF.GetPlayer(src)
    if not Player then return cb(nil) end
    if not VF.RateOK(src, 'fishing_master_cb', 10, 6) then return cb(nil) end
    local lv = VF.Level(src)
    local job = Player.PlayerData.job or {}
    local grade = gradeForLevel(lv)
    local gj = QBCore.Shared.Jobs[J.name] and QBCore.Shared.Jobs[J.name].grades[tostring(grade)]
    local shop = {}
    for _, g in ipairs(Config.Shop) do
        shop[#shop + 1] = { item = g.item, price = g.price, minLevel = g.minLevel, amounts = g.amounts, desc = g.desc, locked = lv < (g.minLevel or 0) }
    end
    local boats = {}
    for _, b in ipairs(Config.Boats) do
        boats[#boats + 1] = { model = b.model, label = b.label, minLevel = b.minLevel, deposit = b.deposit, locked = lv < b.minLevel }
    end
    cb({
        level = lv, isFisher = job.name == J.name, onDuty = VF.IsOnDutyFisher(Player),
        canSignOn = job.name == 'unemployed' or job.name == J.name,
        gradeName = gj and gj.name or '', shop = shop, boats = boats, hasBoat = boatOk(Boats[cidOf(Player)]) and true or false,
    })
end)

-- ---------------------------------------------------------------------------
--  Duty / quit / boats
-- ---------------------------------------------------------------------------
local ACTIONS = { duty_on = true, duty_off = true, quit = true, rent = true, ['return'] = true }
local BoatByModel = {}
for _, b in ipairs(Config.Boats) do BoatByModel[b.model] = b end

local function spawnBoat(model)
    local sp = Config.BoatSpawn
    local veh = CreateVehicleServerSetter(joaat(model), 'boat', sp.x, sp.y, sp.z, sp.w)
    local waited = 0
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and waited < 5000 do Wait(100) waited = waited + 100 end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    local plate = ('FISH%04d'):format(math.random(0, 9999))
    SetVehicleNumberPlateText(veh, plate)
    return veh, plate
end

local function dropBoat(cid)
    local t = Boats[cid]
    if t and t.entity and DoesEntityExist(t.entity) then DeleteEntity(t.entity) end
    Boats[cid] = nil
end

RegisterNetEvent('vbrp-fishing:server:master', function(action, arg)
    local src = source
    local Player = VF.GetPlayer(src)
    if not Player then return end
    if type(action) ~= 'string' or not ACTIONS[action] then
        VF.Flag(src, 'bad_master_action', tostring(action):sub(1, 24), 2)
        return
    end
    if not VF.RateOK(src, 'fishing_master', 10, 5) then return end
    if not VF.Capable(Player, true) then return end
    if not nearMaster(src) then VF.Flag(src, 'far_master', action, 2) return end
    local cid = cidOf(Player)
    local job = Player.PlayerData.job or {}
    local lv = VF.Level(src)

    if action == 'duty_on' then
        if job.name ~= J.name and job.name ~= 'unemployed' then
            return VF.Toast(src, 'error', 'Harbourmaster', 'Leave your current job first.', 5000)
        end
        if not QBCore.Shared.Jobs[J.name] then
            return VF.Toast(src, 'error', 'Harbourmaster', 'The fisher job is not set up yet.', 5000)
        end
        local grade = gradeForLevel(lv)
        if job.name ~= J.name or (job.grade and tonumber(job.grade.level) ~= grade) then
            Player.Functions.SetJob(J.name, grade)
        end
        Player.Functions.SetJobDuty(true)
        VF.Toast(src, 'success', 'Harbourmaster', 'You are on shift. Buy a rod and bait, fish off the piers, or rent a boat for net fishing.', 7000)

    elseif action == 'duty_off' then
        if job.name == J.name then
            Player.Functions.SetJobDuty(false)
            VF.Toast(src, 'info', 'Harbourmaster', 'Shift ended.', 4000)
        end

    elseif action == 'quit' then
        if job.name ~= J.name then return end
        if boatOk(Boats[cid]) then return VF.Toast(src, 'error', 'Harbourmaster', 'Return your boat first.', 5000) end
        Player.Functions.SetJob('unemployed', 0)
        VF.Toast(src, 'info', 'Harbourmaster', 'You left the fishing crew.', 4000)

    elseif action == 'rent' then
        local b = type(arg) == 'string' and BoatByModel[arg] or nil
        if not b then VF.Flag(src, 'bad_boat', tostring(arg):sub(1, 24), 2) return end
        if lv < b.minLevel then return VF.Toast(src, 'error', 'Harbourmaster', Config.Text.needLevel:format(b.minLevel), 4000) end
        if boatOk(Boats[cid]) then return VF.Toast(src, 'error', 'Harbourmaster', 'You already have a boat out.', 5000) end
        Boats[cid] = nil
        if Renting[cid] then return end
        if (Player.Functions.GetMoney('cash') or 0) < b.deposit then
            return VF.Toast(src, 'error', 'Harbourmaster', ('Deposit is $%d cash.'):format(b.deposit), 5000)
        end
        if not Player.Functions.RemoveMoney('cash', b.deposit, 'vbrp-fishing-boat-deposit') then
            return VF.Toast(src, 'error', 'Harbourmaster', 'Could not take the deposit.', 5000)
        end
        Renting[cid] = true
        local veh, plate = spawnBoat(b.model)
        Renting[cid] = nil
        if not veh then
            Player.Functions.AddMoney('cash', b.deposit, 'vbrp-fishing-boat-deposit-refund')
            return VF.Toast(src, 'error', 'Harbourmaster', 'No boat available right now. Deposit refunded.', 5000)
        end
        Boats[cid] = { entity = veh, netId = NetworkGetNetworkIdFromEntity(veh), plate = plate, deposit = b.deposit, src = src }
        if GetResourceState('qb-vehiclekeys') == 'started' then
            pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, plate) end)
        end
        TriggerClientEvent('vbrp-fishing:client:boat', src, Boats[cid].netId, plate)
        VF.Toast(src, 'success', 'Harbourmaster', ('%s %s is at the dock. Deposit $%d.'):format(b.label, plate, b.deposit), 7000)

    elseif action == 'return' then
        local t = Boats[cid]
        if not t then return end
        if not boatOk(t) then
            Boats[cid] = nil
            TriggerClientEvent('vbrp-fishing:client:boat', src, nil, nil)
            return VF.Toast(src, 'error', 'Harbourmaster', 'The boat is gone; the deposit is forfeited.', 6000)
        end
        if distTo(t.entity, masterPos) > Config.BoatReturnRadius then
            return VF.Toast(src, 'error', 'Harbourmaster', 'Bring the boat back to the harbour first.', 5000)
        end
        local eng = GetVehicleEngineHealth(t.entity)
        local fee = 0
        if type(eng) == 'number' and eng < 900 then fee = math.floor((1.0 - math.max(eng, 0) / 1000.0) * Config.BoatDamageFeeMax) end
        fee = math.min(fee, t.deposit)
        local refund = t.deposit - fee
        DeleteEntity(t.entity)
        Boats[cid] = nil
        if t.plate and GetResourceState('qb-vehiclekeys') == 'started' then
            pcall(function() exports['qb-vehiclekeys']:RemoveKeys(src, t.plate) end)
        end
        if refund > 0 then Player.Functions.AddMoney('cash', refund, 'vbrp-fishing-boat-deposit-refund') end
        TriggerClientEvent('vbrp-fishing:client:boat', src, nil, nil)
        VF.Toast(src, 'success', 'Harbourmaster', ('Boat returned. Refund $%d%s.'):format(refund, fee > 0 and (' (damage fee $' .. fee .. ')') or ''), 6000)
    end
end)

-- ---------------------------------------------------------------------------
--  Gear shop (cash)
-- ---------------------------------------------------------------------------
local ShopByItem = {}
for _, g in ipairs(Config.Shop) do ShopByItem[g.item] = g end

RegisterNetEvent('vbrp-fishing:server:buy', function(item, amount)
    local src = source
    local Player = VF.GetPlayer(src)
    if not Player then return end
    if type(item) ~= 'string' or #item > 32 or not VF.Int(amount) then VF.Flag(src, 'bad_buy_args', 'type', 2) return end
    local g = ShopByItem[item]
    if not g then VF.Flag(src, 'bad_buy_item', item:sub(1, 32), 2) return end
    local allowed = false
    for _, a in ipairs(g.amounts) do if a == amount then allowed = true end end
    if not allowed then VF.Flag(src, 'bad_buy_amount', ('%s x%s'):format(item, tostring(amount)), 2) return end
    if not VF.RateOK(src, 'fishing_shop', Config.ShopRate.window, Config.ShopRate.max) then return end
    if not VF.Capable(Player, true) then return end
    if not nearMaster(src) then VF.Flag(src, 'far_shop', item, 2) return end
    if VF.Level(src) < (g.minLevel or 0) then return VF.Toast(src, 'error', 'Harbourmaster', Config.Text.needLevel:format(g.minLevel), 4000) end
    local total = g.price * amount
    if not VF.CanAdd(src, item, amount) then return VF.Toast(src, 'error', 'Harbourmaster', Config.Text.invFull, 4000) end
    if (Player.Functions.GetMoney('cash') or 0) < total then return VF.Toast(src, 'error', 'Harbourmaster', ('That costs $%d cash.'):format(total), 4000) end
    if not Player.Functions.RemoveMoney('cash', total, 'vbrp-fishing-gear') then
        return VF.Toast(src, 'error', 'Harbourmaster', 'Payment failed.', 4000)
    end
    local info = (item == 'fishing_rod') and { durability = Config.Rod.maxDurability } or nil
    local ok = true
    if item == 'fishing_rod' then
        -- unique item: one stack per rod
        local given = 0
        for _ = 1, amount do
            if VF.AddItem(src, item, 1, info, 'vbrp-fishing: gear shop') then given = given + 1 else break end
        end
        if given < amount then
            Player.Functions.AddMoney('cash', g.price * (amount - given), 'vbrp-fishing-gear-refund')
            ok = given > 0
            total = g.price * given
        end
    else
        if not VF.AddItem(src, item, amount, nil, 'vbrp-fishing: gear shop') then
            Player.Functions.AddMoney('cash', total, 'vbrp-fishing-gear-refund')
            return VF.Toast(src, 'error', 'Harbourmaster', Config.Text.invFull, 4000)
        end
    end
    if not ok then return VF.Toast(src, 'error', 'Harbourmaster', Config.Text.invFull, 4000) end
    local def = QBCore.Shared.Items[item]
    VF.Toast(src, 'success', 'Harbourmaster', ('Bought %dx %s for $%d.'):format(amount, def and def.label or item, total), 4000)
end)

-- ---------------------------------------------------------------------------
--  Clean up
-- ---------------------------------------------------------------------------
VF.OnPlayerDropped = function(src)
    local Player = QBCore.Functions.GetPlayer(src)
    local cid = Player and Player.PlayerData and Player.PlayerData.citizenid
    if not cid then
        for k, t in pairs(Boats) do if t.src == src then cid = k break end end
    end
    if cid then dropBoat(cid) end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for cid in pairs(Boats) do dropBoat(cid) end
end)

CreateThread(function()
    while true do
        Wait(30000)
        for cid, t in pairs(Boats) do
            if not boatOk(t) then
                Boats[cid] = nil
                if t.src and GetPlayerName(t.src) then
                    VF.Toast(t.src, 'error', 'Rental boat', 'Your boat is gone. The deposit is lost.', 8000)
                    TriggerClientEvent('vbrp-fishing:client:boat', t.src, nil, nil)
                end
            end
        end
    end
end)

CreateThread(function()
    Wait(2000)
    if not QBCore.Shared.Jobs[J.name] then print('^3[vbrp-fishing] job "' .. J.name .. '" is missing from qb-core jobs.lua^7') end
    local bad = {}
    for _, g in ipairs(Config.Shop) do if not QBCore.Shared.Items[g.item] then bad[#bad + 1] = g.item end end
    if #bad > 0 then print('^1[vbrp-fishing] unknown shop items: ' .. table.concat(bad, ', ') .. '^7') end
end)
