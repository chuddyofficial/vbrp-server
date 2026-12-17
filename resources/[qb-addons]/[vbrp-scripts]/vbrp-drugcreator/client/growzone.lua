while GetResourceState('qb-core') ~= 'started' do Wait(0) end
local QBCore = exports['qb-core']:GetCoreObject()
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject() end
while GetResourceState('ox_target') ~= 'started' do Wait(0) end

local growZones = {} -- [id] = { coords = vector4, blip = handle }
local zoneTargetsByCoordKey = {}

local function coordKey(coords)
    return ('%.2f_%.2f_%.2f'):format(coords.x, coords.y, coords.z)
end

local function removeGrowZoneEntity(id)
    local zone = growZones[id]
    if not zone then return end
    if zone.blip then RemoveBlip(zone.blip) end

    local key = coordKey(zone.coords)
    if zoneTargetsByCoordKey[key] then
        exports['ox_target']:RemoveZone(zoneTargetsByCoordKey[key])
        zoneTargetsByCoordKey[key] = nil
    end
    growZones[id] = nil
end

local function addGrowZoneEntity(id, coords)
    if growZones[id] then removeGrowZoneEntity(id) end

    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, Config.Blips.growZone.sprite)
    SetBlipColour(blip, Config.Blips.growZone.color)
    SetBlipScale(blip, Config.Blips.growZone.scale)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Config.Blips.growZone.label)
    EndTextCommandSetBlipName(blip)

    growZones[id] = { coords = coords, blip = blip }

    local zoneName = ('vbrp_drugcreator_grow_%d'):format(id)
    exports['ox_target']:AddBoxZone(zoneName, vector3(coords.x, coords.y, coords.z), 2.0, 2.0, {
        name = zoneName,
        heading = coords.w or 0.0,
        debugPoly = false,
        minZ = coords.z - 1.5,
        maxZ = coords.z + 1.5,
    }, {
        options = {
            {
                type = 'client',
                event = 'vbrp-drugcreator:client:openGrowZone',
                icon = 'fas fa-seedling',
                label = 'Manage Grow Zone',
                args = { zoneId = id },
            },
            {
                type = 'client',
                event = 'vbrp-drugcreator:client:deleteGrowZonePrompt',
                icon = 'fas fa-trash',
                label = 'Delete Grow Zone (Staff)',
                canInteract = function() return IsDrugCreatorStaff() end,
                args = { zoneId = id },
            },
        },
        distance = Config.GrowZone.interactionDistance + 1.0,
    })
    zoneTargetsByCoordKey[coordKey(coords)] = zoneName
end

RegisterNetEvent('vbrp-drugcreator:client:syncGrowZones', function(zones)
    local seen = {}
    for _, zone in ipairs(zones) do
        seen[zone.id] = true
        addGrowZoneEntity(zone.id, zone.coords)
    end
    for id in pairs(growZones) do
        if not seen[id] then removeGrowZoneEntity(id) end
    end
end)

RegisterCommand('creategrowzone', function()
    StartPlacementMode(Config.PlacementProp, function(coords)
        QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:createGrowZone', function(success)
            if success then
                QBCore.Functions.Notify('Grow zone created.', 'success')
            else
                QBCore.Functions.Notify('Failed to create grow zone (missing permission?).', 'error')
            end
        end, { x = coords.x, y = coords.y, z = coords.z, heading = coords.w })
    end)
end, false)

RegisterNetEvent('vbrp-drugcreator:client:deleteGrowZonePrompt', function(data)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:deleteGrowZone', function(success)
        if success then
            QBCore.Functions.Notify('Grow zone deleted.', 'success')
        else
            QBCore.Functions.Notify('Failed to delete grow zone.', 'error')
        end
    end, data.zoneId)
end)

local nuiOpen = false

RegisterNetEvent('vbrp-drugcreator:client:openGrowZone', function(data)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:getZoneSlots', function(slots)
        if not slots then
            QBCore.Functions.Notify('This grow zone no longer exists.', 'error')
            return
        end

        nuiOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'openGrowZone', zoneId = data.zoneId, slots = slots })
    end, data.zoneId)
end)

RegisterNUICallback('growzone:plant', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:plantSlot', function(success, err)
        cb({ success = success, error = err })
    end, data.zoneId, data.slotIndex)
end)

RegisterNUICallback('growzone:harvest', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:harvestSlot', function(success, err)
        cb({ success = success, error = err })
    end, data.zoneId, data.slotIndex)
end)

RegisterNUICallback('growzone:refresh', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:getZoneSlots', function(slots)
        cb({ slots = slots })
    end, data.zoneId)
end)

RegisterNUICallback('growzone:close', function(_, cb)
    nuiOpen = false
    SetNuiFocus(false, false)
    cb({})
end)

CreateThread(function()
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:getGrowZones', function(zones)
        for _, zone in ipairs(zones) do
            addGrowZoneEntity(zone.id, zone.coords)
        end
    end)
end)
