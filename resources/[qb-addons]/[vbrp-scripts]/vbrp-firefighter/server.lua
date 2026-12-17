local QBCore = exports['qb-core']:GetCoreObject()
local EV = 'vbrp-firefighter:'

local incidents, nextId = {}, 1
local lastCiv, lastStaff = 0, 0
local rate = {}            -- [src..key] = os.time
local hourPay = {}         -- [cid] = { t = windowStart, total = n }
local trucks = {}          -- [src] = netId
local gearCd = {}          -- [src] = os.time

local function now() return os.time() end

local function notify(src, msg, kind)
    TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary')
end

local function pedCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function dist(src, v)
    local c = pedCoords(src)
    if not c then return 1e9 end
    return #(c - vector3(v.x, v.y, v.z))
end

local function throttle(src, key, secs)
    local k = tostring(src) .. key
    local t = now()
    if rate[k] and t - rate[k] < secs then return true end
    rate[k] = t
    return false
end

local function isFirefighter(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false, nil end
    local j = P.PlayerData.job
    return (j.name == Config.FireJob and j.onduty) and true or false, P
end

local function isResponder(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false, nil end
    local j = P.PlayerData.job
    return (Config.ResponderJobs[j.name] and j.onduty) and true or false, P
end

local function countOnDuty()
    local n = 0
    for _, id in ipairs(GetPlayers()) do
        local ok = isFirefighter(tonumber(id))
        if ok then n = n + 1 end
    end
    return n
end

local function activeCount()
    local n = 0
    for _, inc in pairs(incidents) do
        if inc.status == 'pending' or inc.status == 'active' then n = n + 1 end
    end
    return n
end

local function inNoFire(c)
    for _, z in ipairs(Config.NoFire) do
        if #(vector3(c.x, c.y, c.z) - z[1]) <= z[2] then return true end
    end
    return false
end

local function publicList()
    local out = {}
    for id, inc in pairs(incidents) do
        out[#out + 1] = {
            id = id, x = inc.coords.x, y = inc.coords.y, z = inc.coords.z, size = inc.size,
            status = inc.status, owner = inc.owner,
            rescue = inc.rescue and { state = inc.rescue.state, netId = inc.rescue.netId } or nil,
        }
    end
    return out
end

local function broadcast()
    TriggerClientEvent(EV .. 'client:sync', -1, publicList())
end

local function streetLabel(inc)
    return inc.label or 'unknown location'
end

local function dispatch(inc)
    if GetResourceState('ps-dispatch') ~= 'started' then return end
    local sizeTxt = ({ 'Small fire', 'Structure fire', 'Major structure fire' })[inc.size] or 'Fire'
    local payload = {
        message = sizeTxt .. ' reported',
        codeName = 'structurefire',
        code = '10-70',
        icon = 'fas fa-fire',
        priority = inc.size >= 2 and 1 or 2,
        coords = vector3(inc.coords.x, inc.coords.y, inc.coords.z),
        street = inc.label,
        info = inc.rescue and 'Person reported trapped' or nil,
        alert = {
            radius = 60 + inc.size * 25, sprite = 436, color = 1, scale = 1.2,
            length = 6, sound = 'Lose_1st', sound2 = 'GTAO_FM_Events_Soundset',
            offset = false, flash = true,
        },
        jobs = Config.DispatchJobs,
    }
    pcall(function() TriggerEvent('ps-dispatch:server:notify', payload) end)
end

---@return number|nil id, string|nil err
local function StartIncident(coords, size, opts)
    opts = opts or {}
    size = math.max(1, math.min(3, math.floor(tonumber(size) or 1)))
    if type(coords) ~= 'vector3' and not (type(coords) == 'table' and coords.x) then return nil, 'bad coords' end
    coords = vector3(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0)
    if inNoFire(coords) then return nil, 'protected area' end
    if activeCount() >= Config.MaxActive then return nil, 'too many active incidents' end
    local t = now()
    if opts.kind == 'civ' then
        if t - lastCiv < Config.CivCooldown then return nil, 'cooldown' end
        lastCiv = t
        size = math.min(size, 2)
    elseif opts.kind == 'staff' then
        if t - lastStaff < Config.StaffCooldown then return nil, 'cooldown' end
        lastStaff = t
    end
    -- do not stack incidents on top of each other
    for _, inc in pairs(incidents) do
        if (inc.status == 'pending' or inc.status == 'active') and #(inc.coords - coords) < 40.0 then
            return nil, 'incident already there'
        end
    end

    local id = nextId
    nextId = nextId + 1
    local inc = {
        id = id, coords = coords, size = size, status = 'pending', created = t,
        credit = {}, creditTotal = 0, label = opts.label,
        rescue = (math.random() < (Config.RescueChance[size] or 0)) and { state = 'pending' } or nil,
    }
    incidents[id] = inc
    dispatch(inc)

    if opts.owner and GetPlayerPed(opts.owner) ~= 0 then
        inc.owner = opts.owner
        inc.status = 'active'
        inc.activeSince = t
        TriggerClientEvent(EV .. 'client:spawn', opts.owner, id, coords, size, inc.rescue ~= nil and inc.rescue.state == 'pending')
    end
    broadcast()
    return id
end
exports('StartFire', function(coords, size)
    local id, err = StartIncident(coords, size, { kind = 'civ', label = 'reported location' })
    return id, err
end)

local function cleanup(inc, reason)
    inc.status = reason or 'expired'
    TriggerClientEvent(EV .. 'client:cleanup', -1, inc.id, inc.coords, inc.size, inc.rescue and inc.rescue.netId or nil)
    incidents[inc.id] = nil
end

-- ---------------------------------------------------------------- payouts
local function payOne(src, P, amount, reason)
    local cid = P.PlayerData.citizenid
    local h = hourPay[cid]
    local t = now()
    if not h or t - h.t > 3600 then h = { t = t, total = 0 }; hourPay[cid] = h end
    amount = math.min(amount, Config.MaxPerHour - h.total)
    if amount <= 0 then notify(src, 'You have hit the hourly fire department pay limit.', 'error'); return 0 end
    h.total = h.total + amount
    P.Functions.AddMoney('bank', amount, 'vbrp-firefighter-' .. reason)
    return amount
end

local function deptDeposit(amount, reason)
    if amount <= 0 then return end
    if GetResourceState('qb-management') ~= 'started' then return end
    pcall(function()
        exports['qb-management']:ApplyLedgerTransaction('job', Config.FireJob, 'checking', amount, 'deposit', reason, nil)
    end)
end

local function finishFire(inc)
    inc.status = 'done'
    inc.doneAt = now()
    local pool = Config.Payout[inc.size] or 0
    if inc.creditTotal >= Config.MinCreditToPay then
        -- map citizenid -> online firefighter
        local online = {}
        for _, idStr in ipairs(GetPlayers()) do
            local s = tonumber(idStr)
            local ok, P = isFirefighter(s)
            if ok then online[P.PlayerData.citizenid] = { src = s, P = P } end
        end
        local total, parts = 0, {}
        for cid, score in pairs(inc.credit) do
            if online[cid] then total = total + score; parts[#parts + 1] = { cid = cid, score = score } end
        end
        if total > 0 then
            for _, p in ipairs(parts) do
                local share = math.floor(pool * p.score / total)
                share = math.max(Config.MinPay, math.min(Config.MaxPerPlayer, share))
                local o = online[p.cid]
                local paid = payOne(o.src, o.P, share, 'fire')
                if paid > 0 then notify(o.src, ('Fire out. Fire department pay: $%d'):format(paid), 'success') end
            end
            deptDeposit(Config.DeptRevenue[inc.size] or 0, ('Fire incident #%d extinguished'):format(inc.id))
        end
    end
    -- keep the record while a rescue is still open, else drop it
    local r = inc.rescue
    if not r or r.state == 'saved' or r.state == 'pending' then
        incidents[inc.id] = nil
    end
    TriggerClientEvent(EV .. 'client:fireOut', -1, inc.id)
    broadcast()
end

-- ---------------------------------------------------------------- events
RegisterNetEvent(EV .. 'server:claim', function(id)
    local src = source
    id = tonumber(id)
    local inc = id and incidents[id]
    if not inc or inc.status ~= 'pending' then return end
    if throttle(src, 'claim', 3) then return end
    if dist(src, inc.coords) > Config.ClaimRange + 40.0 then return end
    inc.owner = src
    inc.status = 'active'
    inc.activeSince = now()
    TriggerClientEvent(EV .. 'client:spawn', src, id, inc.coords, inc.size, inc.rescue ~= nil and inc.rescue.state == 'pending')
    broadcast()
end)

RegisterNetEvent(EV .. 'server:credit', function(id, delta)
    local src = source
    id = tonumber(id); delta = math.floor(tonumber(delta) or 0)
    local inc = id and incidents[id]
    if not inc or inc.status ~= 'active' or delta < 1 then return end
    if throttle(src, 'credit', 1) then return end
    if dist(src, inc.coords) > 90.0 then return end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    delta = math.min(delta, 3)
    local cid = P.PlayerData.citizenid
    inc.credit[cid] = (inc.credit[cid] or 0) + delta
    inc.creditTotal = inc.creditTotal + delta
end)

RegisterNetEvent(EV .. 'server:cleared', function(id)
    local src = source
    id = tonumber(id)
    local inc = id and incidents[id]
    if not inc or inc.status ~= 'active' then return end
    if inc.owner ~= src and dist(src, inc.coords) > 100.0 then return end
    if dist(src, inc.coords) > 120.0 then return end
    local age = now() - (inc.activeSince or now())
    if age < Config.MinDuration then return end
    if inc.creditTotal < Config.MinCreditToPay and age < 300 then return end
    finishFire(inc)
end)

RegisterNetEvent(EV .. 'server:rescueSpawned', function(id, netId)
    local src = source
    id = tonumber(id); netId = tonumber(netId)
    local inc = id and incidents[id]
    if not inc or inc.owner ~= src or not inc.rescue or not netId then return end
    inc.rescue.netId = netId
    inc.rescue.state = 'trapped'
    broadcast()
end)

RegisterNetEvent(EV .. 'server:rescuePickup', function(id)
    local src = source
    id = tonumber(id)
    local inc = id and incidents[id]
    if not inc or not inc.rescue or inc.rescue.state ~= 'trapped' then return end
    local ok = isResponder(src)
    if not ok then return notify(src, 'Only on-duty LSFD/EMS can carry victims.', 'error') end
    if dist(src, inc.coords) > 45.0 then return end
    inc.rescue.state = 'carried'
    inc.rescue.carrier = src
    TriggerClientEvent(EV .. 'client:carryGranted', src, id, inc.rescue.netId)
    broadcast()
end)

RegisterNetEvent(EV .. 'server:rescueDropped', function(id)
    local src = source
    id = tonumber(id)
    local inc = id and incidents[id]
    if not inc or not inc.rescue or inc.rescue.carrier ~= src or inc.rescue.state ~= 'carried' then return end
    inc.rescue.state = 'trapped'
    inc.rescue.carrier = nil
    broadcast()
end)

RegisterNetEvent(EV .. 'server:rescueDeliver', function(id)
    local src = source
    id = tonumber(id)
    local inc = id and incidents[id]
    if not inc or not inc.rescue or inc.rescue.carrier ~= src or inc.rescue.state ~= 'carried' then return end
    if #(pedCoords(src) or vector3(9999, 9999, 0)) - Config.DropZone > Config.DropRadius + 6.0 then return end
    local ok, P = isResponder(src)
    if not ok then return end
    inc.rescue.state = 'saved'
    inc.rescue.carrier = nil
    local netId = inc.rescue.netId
    if netId then
        local ent = NetworkGetEntityFromNetworkId(netId)
        if ent and ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
    end
    local paid = payOne(src, P, Config.RescueBonus, 'rescue')
    if paid > 0 then notify(src, ('Patient handed over. Rescue bonus: $%d'):format(paid), 'success') end
    if inc.status == 'done' then incidents[id] = nil end
    broadcast()
end)

RegisterNetEvent(EV .. 'server:requestSync', function()
    local src = source
    if throttle(src, 'sync', 5) then return end
    TriggerClientEvent(EV .. 'client:sync', src, publicList())
end)

-- ---------------------------------------------------------------- station
local function stationOk(src)
    local ok, P = isFirefighter(src)
    if not ok then notify(src, 'You must be an on-duty firefighter.', 'error'); return false end
    if dist(src, Config.Station.menu) > Config.Station.useRange + 4.0 then return false end
    return true, P
end

RegisterNetEvent(EV .. 'server:takeTruck', function()
    local src = source
    if throttle(src, 'truck', 5) then return end
    local ok = stationOk(src)
    if not ok then return end
    local old = trucks[src]
    if old then
        local e = NetworkGetEntityFromNetworkId(old)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
        trucks[src] = nil
    end
    local taken = {}
    for _, v in ipairs(GetAllVehicles()) do taken[#taken + 1] = GetEntityCoords(v) end
    local slot
    for _, s in ipairs(Config.Station.truckSlots) do
        local free = true
        for _, c in ipairs(taken) do
            if #(c - vector3(s.x, s.y, s.z)) < 4.0 then free = false break end
        end
        if free then slot = s break end
    end
    if not slot then return notify(src, 'All truck bays are occupied.', 'error') end
    local veh = CreateVehicleServerSetter(joaat(Config.Station.truckModel), 'automobile', slot.x, slot.y, slot.z, slot.w)
    if not veh or veh == 0 then return notify(src, 'Could not bring the truck out.', 'error') end
    local plate = ('LSFD%04d'):format(math.random(0, 9999))
    SetVehicleNumberPlateText(veh, plate)
    trucks[src] = NetworkGetNetworkIdFromEntity(veh)
    TriggerClientEvent(EV .. 'client:truckOut', src, trucks[src], plate)
end)

RegisterNetEvent(EV .. 'server:returnTruck', function()
    local src = source
    local nid = trucks[src]
    if not nid then return notify(src, 'You have no fire truck out.', 'error') end
    local e = NetworkGetEntityFromNetworkId(nid)
    if e and e ~= 0 and DoesEntityExist(e) then
        if #(GetEntityCoords(e) - Config.Station.menu) > 60.0 then
            return notify(src, 'Bring the truck back to the station first.', 'error')
        end
        DeleteEntity(e)
    end
    trucks[src] = nil
    notify(src, 'Truck returned.', 'success')
end)

RegisterNetEvent(EV .. 'server:getGear', function()
    local src = source
    local ok, P = stationOk(src)
    if not ok then return end
    local t = now()
    if gearCd[src] and t - gearCd[src] < Config.Station.gearCooldown then
        return notify(src, 'Gear locker is restocking, try again shortly.', 'error')
    end
    local have = P.Functions.GetItemByName('weapon_fireextinguisher')
    if have then return notify(src, 'You already carry an extinguisher.', 'error') end
    gearCd[src] = t
    if P.Functions.AddItem('weapon_fireextinguisher', 1, false, { quality = 100 }) then
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items['weapon_fireextinguisher'], 'add')
        notify(src, 'Extinguisher issued.', 'success')
    else
        notify(src, 'No room in your inventory.', 'error')
    end
end)

-- ---------------------------------------------------------------- cleanup
AddEventHandler('playerDropped', function()
    local src = source
    for _, inc in pairs(incidents) do
        if inc.owner == src and inc.status == 'active' then
            inc.owner = nil
            inc.status = 'pending'
            inc.activeSince = nil
            TriggerClientEvent(EV .. 'client:stopFiresAt', -1, inc.id, inc.coords, inc.size)
            if inc.rescue and inc.rescue.state ~= 'saved' then
                inc.rescue.state = 'pending'; inc.rescue.netId = nil; inc.rescue.carrier = nil
            end
        elseif inc.rescue and inc.rescue.carrier == src then
            inc.rescue.state = 'trapped'; inc.rescue.carrier = nil
        end
    end
    local nid = trucks[src]
    if nid then
        local e = NetworkGetEntityFromNetworkId(nid)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
        trucks[src] = nil
    end
    gearCd[src] = nil
    broadcast()
end)

CreateThread(function()
    while true do
        Wait(5000)
        local t = now()
        for _, inc in pairs(incidents) do
            if t - inc.created > Config.Expire then cleanup(inc, 'expired') end
        end
    end
end)

-- random city incidents while LSFD is on duty
CreateThread(function()
    math.randomseed(os.time())
    while true do
        Wait(math.random(Config.AutoMin, Config.AutoMax) * 1000)
        if countOnDuty() >= Config.AutoNeedOnDuty and activeCount() < Config.MaxActive then
            local r = math.random(1, 100)
            local w = Config.AutoSizeWeights
            local size = (r <= w[1]) and 1 or ((r <= w[1] + w[2]) and 2 or 3)
            local spot = Config.Spots[math.random(1, #Config.Spots)]
            StartIncident(spot[1], size, { kind = 'auto', label = spot[2] })
        end
    end
end)

-- ---------------------------------------------------------------- staff commands
QBCore.Commands.Add('startfire', 'Start a fire where you stand (admin). Size 1-3', { { name = 'size', help = '1-3' } }, false, function(src, args)
    local c = pedCoords(src)
    if not c then return end
    local id, err = StartIncident(c, tonumber(args[1]) or 1, { kind = 'staff', owner = src, label = 'staff test fire' })
    if id then notify(src, ('Fire #%d started.'):format(id), 'success') else notify(src, 'Fire not started: ' .. tostring(err), 'error') end
end, 'admin')

QBCore.Commands.Add('stopfire', 'Stop a fire incident by id, or all (admin)', { { name = 'id', help = 'incident id (optional)' } }, false, function(src, args)
    local id = tonumber(args[1])
    local n = 0
    for _, inc in pairs(incidents) do
        if not id or inc.id == id then cleanup(inc, 'staff'); n = n + 1 end
    end
    broadcast()
    notify(src, ('%d incident(s) cleared.'):format(n), 'success')
end, 'admin')
