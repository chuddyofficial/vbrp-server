local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

local turfOwners = {} -- [turfName] = gangName
local captureProgress = {} -- [turfName] = { gang = x, seconds = n }
local presence = {} -- [turfName] = { [gang] = { [src] = true } }, rebuilt every tick
local sellCooldowns = {} -- [citizenid] = os.time() of last sell
local pickupCooldowns = {} -- [citizenid] = { [pickupIndex] = os.time() of last pickup }

local turfCoords = {} -- [turfName] = vector3, built from Config.Turfs for server-side position checks
for _, turf in ipairs(Config.Turfs) do
    turfCoords[turf.name] = turf.coords
end

--- Index of the closest point in `points` within `range` metres of `coords`, or nil.
local function nearestPointWithin(coords, points, range)
    local bestIndex, bestDist = nil, range
    for i, point in ipairs(points) do
        local dist = #(coords - point)
        if dist <= bestDist then
            bestIndex, bestDist = i, dist
        end
    end
    return bestIndex
end

local function isValidGang(gang)
    for _, g in ipairs(Config.Gangs) do
        if g == gang then return true end
    end
    return false
end

local function loadTurfs()
    for _, turf in ipairs(Config.Turfs) do
        local row = MySQL.query.await('SELECT owner FROM gang_turfs WHERE name = ?', { turf.name })
        if row and row[1] then
            turfOwners[turf.name] = row[1].owner
        else
            MySQL.insert.await('INSERT INTO gang_turfs (name, owner) VALUES (?, ?)', { turf.name, 'none' })
            turfOwners[turf.name] = 'none'
        end
    end
end

local function broadcastTurfs()
    TriggerClientEvent('qb-gangs:client:updateTurfs', -1, turfOwners)
end

CreateThread(function()
    loadTurfs()
    broadcastTurfs()
end)

QBCore.Functions.CreateCallback('qb-gangs:server:getTurfs', function(source, cb)
    cb(turfOwners)
end)

-- Read-only state for vbrp-gangmenu (and anything else): a snapshot copy, never the live tables.
exports('GetTurfState', function()
    local list = {}
    for _, turf in ipairs(Config.Turfs) do
        local progress = captureProgress[turf.name]
        list[#list + 1] = {
            name = turf.name,
            owner = turfOwners[turf.name] or 'none',
            capturing = progress and {
                gang = progress.gang,
                seconds = progress.seconds,
                total = Config.Turf.captureTimeSeconds,
            } or nil,
        }
    end
    return list
end)

exports('GetTurfConfig', function()
    return {
        captureTimeSeconds = Config.Turf.captureTimeSeconds,
        minPlayersToCapture = Config.Turf.minPlayersToCapture,
        incomeInterval = Config.Turf.incomeInterval,
        incomePerTurf = Config.Turf.incomePerTurf,
    }
end)

exports('GetDrugInfo', function()
    return {
        item = Config.Drugs.item,
        pickupPoints = #Config.DrugPickups,
        sellPoints = #Config.DrugSellPoints,
        pickupCooldown = Config.Drugs.pickupCooldown,
        sellCooldown = Config.Drugs.sellCooldown,
        sellPriceMin = Config.Drugs.sellPriceMin,
        sellPriceMax = Config.Drugs.sellPriceMax,
    }
end)

-- Staff hook for vbrp-gangadmin: force a turf's owner (a gang name or 'none'). Server-side export, clients cannot call it.
exports('SetTurfOwner', function(turfName, gang)
    if type(turfName) ~= 'string' or not Config.TurfNames[turfName] then return false end
    if gang ~= 'none' and not isValidGang(gang) then return false end
    turfOwners[turfName] = gang
    captureProgress[turfName] = nil
    MySQL.update.await('UPDATE gang_turfs SET owner = ? WHERE name = ?', { gang, turfName })
    broadcastTurfs()
    return true
end)

-- Staff hooks for vbrp-gangadmin: gangs created in game can take part in turf wars and drug running too.
exports('RegisterGang', function(gang)
    if type(gang) ~= 'string' or gang == 'none' or not QBCore.Shared.Gangs[gang] then return false end
    if not isValidGang(gang) then Config.Gangs[#Config.Gangs + 1] = gang end
    return true
end)

exports('UnregisterGang', function(gang)
    for i, g in ipairs(Config.Gangs) do
        if g == gang then table.remove(Config.Gangs, i) break end
    end
    for turf, owner in pairs(turfOwners) do
        if owner == gang then
            turfOwners[turf] = 'none'
            captureProgress[turf] = nil
            MySQL.update('UPDATE gang_turfs SET owner = ? WHERE name = ?', { 'none', turf })
        end
    end
    broadcastTurfs()
    return true
end)

-- each client reports (every checkInterval) whether it is currently standing inside a given turf zone
RegisterNetEvent('qb-gangs:server:reportPresence', function(turfName)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    if type(turfName) ~= 'string' or not Config.TurfNames[turfName] then return end

    local playerGang = Player.PlayerData.gang and Player.PlayerData.gang.name
    if not playerGang or not isValidGang(playerGang) then return end

    -- the client only claims it is in the zone; verify with the server's own view of the ped
    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    if #(GetEntityCoords(ped) - turfCoords[turfName]) > (Config.Turf.captureRadius + Config.Turf.presenceSlack) then return end

    presence[turfName] = presence[turfName] or {}
    presence[turfName][playerGang] = presence[turfName][playerGang] or {}
    presence[turfName][playerGang][src] = true
end)

AddEventHandler('playerDropped', function()
    local src = source
    -- pickup/sell cooldowns are keyed by citizenid and intentionally survive relogging
    for _, gangs in pairs(presence) do
        for _, players in pairs(gangs) do
            players[src] = nil
        end
    end
end)

-- once per interval: tally each turf's presence snapshot, advance/reset capture progress, then clear for the next tick
CreateThread(function()
    while true do
        Wait(Config.Turf.checkInterval)

        for turfName in pairs(Config.TurfNames) do
            local gangCounts = presence[turfName]
            presence[turfName] = nil

            local topGang, topCount = nil, 0
            if gangCounts then
                for gang, players in pairs(gangCounts) do
                    local count = 0
                    for _ in pairs(players) do count = count + 1 end
                    if count > topCount then
                        topGang, topCount = gang, count
                    end
                end
            end

            local currentOwner = turfOwners[turfName] or 'none'

            if not topGang or topCount < Config.Turf.minPlayersToCapture or topGang == currentOwner then
                captureProgress[turfName] = nil
            else
                local progress = captureProgress[turfName]
                if not progress or progress.gang ~= topGang then
                    progress = { gang = topGang, seconds = 0 }
                    captureProgress[turfName] = progress
                end

                progress.seconds = progress.seconds + (Config.Turf.checkInterval / 1000)

                if progress.seconds >= Config.Turf.captureTimeSeconds then
                    turfOwners[turfName] = topGang
                    captureProgress[turfName] = nil
                    MySQL.update.await('UPDATE gang_turfs SET owner = ? WHERE name = ?', { topGang, turfName })
                    broadcastTurfs()
                    TriggerClientEvent('QBCore:Notify', -1, ('%s has captured %s!'):format(QBCore.Shared.Gangs[topGang].label, turfName), 'primary')
                    -- vbrp-gangmenu hook (server-local event: clients cannot trigger it)
                    TriggerEvent('qb-gangs:server:turfCaptured', turfName, topGang, currentOwner)
                end
            end
        end
    end
end)

-- territory income payout
CreateThread(function()
    while true do
        Wait(Config.Turf.incomeInterval * 60 * 1000)

        local counts = {}
        for _, gang in ipairs(Config.Gangs) do counts[gang] = 0 end
        for _, owner in pairs(turfOwners) do
            if counts[owner] ~= nil then
                counts[owner] = counts[owner] + 1
            end
        end

        for gang, count in pairs(counts) do
            if count > 0 then
                local amount = count * Config.Turf.incomePerTurf
                local reason = 'Territory income (' .. count .. ' turf' .. (count > 1 and 's' or '') .. ')'
                if GetResourceState('qb-management') ~= 'started' then
                    print(('[qb-gangs] qb-management is not started, skipped %s income of $%d'):format(gang, amount))
                else
                    -- pcall so one failed payout can't kill this loop thread
                    local called, ok = pcall(function()
                        return exports['qb-management']:ApplyLedgerTransaction('gang', gang, Config.Turf.incomeLedger, amount, 'deposit', reason, nil)
                    end)
                    if not called or not ok then
                        print(('[qb-gangs] failed to pay %s turf income of $%d: %s'):format(gang, amount, tostring(ok)))
                    else
                        TriggerEvent('qb-gangs:server:turfIncome', gang, count, amount)
                    end
                end
            end
        end
    end
end)

------------------------------------------------------------
-- Drug running / selling
------------------------------------------------------------

RegisterNetEvent('qb-gangs:server:givePackage', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local playerGang = Player.PlayerData.gang and Player.PlayerData.gang.name
    if not playerGang or not isValidGang(playerGang) then return end

    -- must be standing at a real pickup point (the client's progress bar is not proof of anything)
    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    local index = nearestPointWithin(GetEntityCoords(ped), Config.DrugPickups, Config.Drugs.pickupRange)
    if not index then return end

    -- server-authoritative per-point cooldown (the client one resets on reconnect/restart)
    local citizenid = Player.PlayerData.citizenid
    local now = os.time()
    local cooldowns = pickupCooldowns[citizenid]
    if not cooldowns then
        cooldowns = {}
        pickupCooldowns[citizenid] = cooldowns
    end
    if cooldowns[index] and (now - cooldowns[index]) < Config.Drugs.pickupCooldown then
        Player.Functions.Notify('This spot was already picked clean. Try another.', 'error')
        return
    end

    if not exports['qb-inventory']:AddItem(src, Config.Drugs.item, Config.Drugs.packageWeight, nil, {}, 'qb-gangs:pickup') then
        Player.Functions.Notify('You can\'t carry any more.', 'error')
        return
    end
    cooldowns[index] = now
    Player.Functions.Notify(('You picked up %d package(s).'):format(Config.Drugs.packageWeight), 'success')
end)

RegisterNetEvent('qb-gangs:server:sellDrugs', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local playerGang = Player.PlayerData.gang and Player.PlayerData.gang.name
    if not playerGang or not isValidGang(playerGang) then return end

    -- must be at a real sell point
    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    if not nearestPointWithin(GetEntityCoords(ped), Config.DrugSellPoints, Config.Drugs.sellRange) then return end

    -- the quantity per deal is fixed by config; the client no longer chooses it
    local amount = Config.Drugs.packageWeight

    local citizenid = Player.PlayerData.citizenid
    local now = os.time()
    if sellCooldowns[citizenid] and (now - sellCooldowns[citizenid]) < Config.Drugs.sellCooldown then
        Player.Functions.Notify('You need to wait before selling again.', 'error')
        return
    end

    local itemCount = exports['qb-inventory']:GetItemCount(src, Config.Drugs.item) or 0
    if itemCount < amount then
        Player.Functions.Notify('You don\'t have enough product to sell.', 'error')
        return
    end

    if not exports['qb-inventory']:RemoveItem(src, Config.Drugs.item, amount, nil, 'qb-gangs:sell') then
        return
    end

    sellCooldowns[citizenid] = now

    local total = 0
    for _ = 1, amount do
        total = total + math.random(Config.Drugs.sellPriceMin, Config.Drugs.sellPriceMax)
    end

    Player.Functions.AddMoney('cash', total, 'drug-sale')
    Player.Functions.Notify(('You sold %d package(s) for $%d.'):format(amount, total), 'success')
    TriggerEvent('qb-gangs:server:drugSold', playerGang, citizenid, amount, total)

    if math.random(1, 100) <= Config.Drugs.dispatchChance and GetResourceState('ps-dispatch') == 'started' then
        TriggerClientEvent('qb-gangs:client:triggerDispatch', src, 'DrugSale')
    end
end)
