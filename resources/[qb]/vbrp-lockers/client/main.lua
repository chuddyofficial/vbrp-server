local QBCore = exports['qb-core']:GetCoreObject()

local zones = {} -- [lockerId] = target zone name

local function removeZones()
    for _, name in pairs(zones) do
        pcall(function() exports['ox_target']:RemoveZone(name) end)
    end
    zones = {}
end

local function createZone(locker)
    local name = 'vbrp_locker_' .. locker.id
    local c = locker.coords
    local size = Config.ZoneSize

    local function canUse()
        return Lockers.HasAccess(locker, QBCore.Functions.GetPlayerData())
    end

    local options = {
        {
            icon = 'fas fa-lock-open',
            label = 'Open ' .. locker.label,
            canInteract = canUse,
            action = function()
                TriggerServerEvent('vbrp-lockers:server:open', locker.id)
            end,
        },
    }

    if locker.outfits then
        options[#options + 1] = {
            icon = 'fas fa-shirt',
            label = 'Change outfit',
            canInteract = canUse,
            action = function()
                TriggerEvent('qb-clothing:client:openOutfitMenu')
            end,
        }
    end

    -- ox_target's qtarget compat treats the centre z as the bottom of the box, so pass minZ (c.z - 1.0)
    exports['ox_target']:AddBoxZone(name, vector3(c.x, c.y, c.z - 1.0), size.length, size.width, {
        name = name,
        heading = c.w,
        debugPoly = false,
        minZ = c.z - 1.0,
        maxZ = c.z + size.height,
    }, {
        options = options,
        distance = 2.0,
    })

    zones[locker.id] = name
end

local function applyLockers(list)
    removeZones()
    for _, locker in ipairs(list or {}) do
        createZone(locker)
    end
end

RegisterNetEvent('vbrp-lockers:client:sync', applyLockers)

local function requestLockers()
    QBCore.Functions.TriggerCallback('vbrp-lockers:server:getLockers', applyLockers)
end

AddEventHandler('QBCore:Client:OnPlayerLoaded', requestLockers)

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    -- restarted while already in game: there is no OnPlayerLoaded to wait for
    local playerData = QBCore.Functions.GetPlayerData()
    if playerData and playerData.citizenid then requestLockers() end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    removeZones()
end)
