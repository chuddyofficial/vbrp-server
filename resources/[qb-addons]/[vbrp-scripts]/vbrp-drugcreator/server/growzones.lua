while GetResourceState('qb-core') ~= 'started' do Wait(0) end
while not QBCore do Wait(0) end

local growZonesCache = {}

local function loadGrowZones()
    local zones = MySQL.query.await('SELECT * FROM drugcreator_growzones', {})
    local slots = MySQL.query.await('SELECT * FROM drugcreator_growzone_slots', {})

    growZonesCache = {}
    for _, zone in ipairs(zones) do
        growZonesCache[zone.id] = {
            id = zone.id,
            coords = vector4(zone.x, zone.y, zone.z, zone.heading),
            slots = {},
        }
    end

    for _, slot in ipairs(slots) do
        local zone = growZonesCache[slot.zone_id]
        if zone then
            zone.slots[slot.slot_index] = {
                id = slot.id,
                state = slot.state,
                plantedAt = slot.planted_at,
                readyAt = slot.ready_at,
            }
        end
    end
end

local function broadcastZones()
    local list = {}
    for _, zone in pairs(growZonesCache) do
        list[#list + 1] = { id = zone.id, coords = zone.coords }
    end
    TriggerClientEvent('vbrp-drugcreator:client:syncGrowZones', -1, list)
end

AddEventHandler('vbrp-drugcreator:server:dbReady', function()
    loadGrowZones()
    broadcastZones()
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:getGrowZones', function(_, cb)
    local list = {}
    for _, zone in pairs(growZonesCache) do
        list[#list + 1] = { id = zone.id, coords = zone.coords }
    end
    cb(list)
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:createGrowZone', function(source, cb, coords)
    local src = source
    if not CheckDrugCreatorPerm(src) then cb(false) return end
    if type(coords) ~= 'table' or type(coords.x) ~= 'number' or type(coords.y) ~= 'number' or type(coords.z) ~= 'number' then
        cb(false)
        return
    end

    local Player = QBCore.Functions.GetPlayer(src)
    local id = MySQL.insert.await('INSERT INTO drugcreator_growzones (x, y, z, heading, created_by) VALUES (?, ?, ?, ?, ?)', {
        coords.x, coords.y, coords.z, coords.heading or 0.0,
        Player and Player.PlayerData.citizenid or nil,
    })

    if not id then cb(false) return end

    growZonesCache[id] = { id = id, coords = vector4(coords.x, coords.y, coords.z, coords.heading or 0.0), slots = {} }
    broadcastZones()
    cb(true, id)
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:deleteGrowZone', function(source, cb, zoneId)
    local src = source
    if not CheckDrugCreatorPerm(src) then cb(false) return end
    if type(zoneId) ~= 'number' or not growZonesCache[zoneId] then cb(false) return end

    MySQL.query.await('DELETE FROM drugcreator_growzones WHERE id = ?', { zoneId })
    growZonesCache[zoneId] = nil
    broadcastZones()
    cb(true)
end)

---Returns a plain, JSON-safe snapshot of a zone's slots for the NUI.
local function slotsSnapshot(zone)
    local now = os.time() * 1000
    local snapshot = {}
    for i = 1, Config.GrowZone.slotsPerZone do
        local slot = zone.slots[i]
        if not slot then
            snapshot[i] = { index = i, state = 'empty' }
        else
            local state = slot.state
            if state == 'growing' and slot.readyAt and now >= slot.readyAt then
                state = 'ready'
            end
            snapshot[i] = { index = i, state = state, readyAt = slot.readyAt }
        end
    end
    return snapshot
end

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:getZoneSlots', function(source, cb, zoneId)
    local zone = growZonesCache[zoneId]
    if not zone then cb(nil) return end
    cb(slotsSnapshot(zone))
end)

-- the player must really be standing at the zone; the client cannot claim a slot from across the map
local function nearZone(src, zone)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - vector3(zone.coords.x, zone.coords.y, zone.coords.z)) <= 15.0
end

local lastPlant = {} -- [src] = GetGameTimer() of last accepted plant
AddEventHandler('playerDropped', function() lastPlant[source] = nil end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:plantSlot', function(source, cb, zoneId, slotIndex)
    local src = source
    local zone = growZonesCache[zoneId]
    if not zone or type(slotIndex) ~= 'number' or slotIndex < 1 or slotIndex > Config.GrowZone.slotsPerZone or slotIndex % 1 ~= 0 then
        cb(false, 'Invalid slot')
        return
    end
    if not nearZone(src, zone) then cb(false, 'You are too far away') return end
    -- no seed item is defined in config, so throttle planting instead (2s per player)
    local nowT = GetGameTimer()
    if lastPlant[src] and nowT - lastPlant[src] < 2000 then cb(false, 'Slow down') return end
    lastPlant[src] = nowT

    local existing = zone.slots[slotIndex]
    if existing and existing.state ~= 'empty' then
        cb(false, 'Slot already in use')
        return
    end

    local now = os.time() * 1000
    local readyAt = now + Config.GrowZone.growTimeMs

    if existing then
        MySQL.update('UPDATE drugcreator_growzone_slots SET state = ?, planted_at = ?, ready_at = ? WHERE id = ?',
            { 'growing', now, readyAt, existing.id })
        existing.state, existing.plantedAt, existing.readyAt = 'growing', now, readyAt
    else
        local slotId = MySQL.insert.await(
            'INSERT INTO drugcreator_growzone_slots (zone_id, slot_index, state, planted_at, ready_at) VALUES (?, ?, ?, ?, ?)',
            { zoneId, slotIndex, 'growing', now, readyAt })
        zone.slots[slotIndex] = { id = slotId, state = 'growing', plantedAt = now, readyAt = readyAt }
    end

    cb(true)
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:harvestSlot', function(source, cb, zoneId, slotIndex)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then cb(false, 'Not found') return end

    local zone = growZonesCache[zoneId]
    if not zone or type(slotIndex) ~= 'number' then cb(false, 'Invalid slot') return end
    if not nearZone(src, zone) then cb(false, 'You are too far away') return end

    local slot = zone.slots[slotIndex]
    if not slot or slot.state ~= 'growing' then cb(false, 'Nothing to harvest') return end

    local now = os.time() * 1000
    if not slot.readyAt or now < slot.readyAt then cb(false, 'Not ready yet') return end

    local added = exports['qb-inventory']:AddItem(src, Config.RawPlantItem, 1, false, false, 'vbrp-drugcreator:harvest')
    if not added then cb(false, 'Inventory full') return end

    MySQL.update('UPDATE drugcreator_growzone_slots SET state = ?, planted_at = NULL, ready_at = NULL WHERE id = ?',
        { 'empty', slot.id })
    slot.state, slot.plantedAt, slot.readyAt = 'empty', nil, nil

    if math.random(100) <= Config.Dispatch.harvestChance then
        TriggerClientEvent('vbrp-drugcreator:client:triggerDispatch', src, 'harvest')
    end

    cb(true)
end)
