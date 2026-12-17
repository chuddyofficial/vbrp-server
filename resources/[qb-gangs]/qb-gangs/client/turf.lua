local QBCore = exports['qb-core']:GetCoreObject()

local turfOwners = {}
local turfBlips = {}
local turfZones = {}

local gangColors = {
    lostmc = 1,
    ballas = 27,
    vagos = 5,
    cartel = 2,
    families = 4,
    triads = 47,
    none = 3,
}

local function ownerLabel(gang)
    if gang == 'none' or not gang then return 'Unclaimed' end
    return (QBCore.Shared.Gangs[gang] and QBCore.Shared.Gangs[gang].label) or gang
end

local function refreshBlip(turf)
    local owner = turfOwners[turf.name] or 'none'
    local blip = turfBlips[turf.name]
    if not blip then
        blip = AddBlipForCoord(turf.coords.x, turf.coords.y, turf.coords.z)
        SetBlipSprite(blip, 84)
        SetBlipScale(blip, 0.85)
        SetBlipAsShortRange(blip, true)
        turfBlips[turf.name] = blip
    end
    SetBlipColour(blip, gangColors[owner] or 3)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(turf.name .. ' - ' .. ownerLabel(owner))
    EndTextCommandSetBlipName(blip)
end

RegisterNetEvent('qb-gangs:client:updateTurfs', function(data)
    turfOwners = data
    for _, turf in ipairs(Config.Turfs) do
        refreshBlip(turf)
    end
end)

CreateThread(function()
    QBCore.Functions.TriggerCallback('qb-gangs:server:getTurfs', function(result)
        turfOwners = result or {}
        for _, turf in ipairs(Config.Turfs) do
            refreshBlip(turf)
        end
    end)

    for _, turf in ipairs(Config.Turfs) do
        turfZones[turf.name] = CircleZone:Create(turf.coords, Config.Turf.captureRadius, {
            name = 'turf_' .. turf.name,
            debugPoly = false,
            useZ = true,
        })
    end
end)

-- every checkInterval: if standing in a turf zone as a gang member, tell the server we're present
CreateThread(function()
    while true do
        Wait(Config.Turf.checkInterval)

        local PlayerData = QBCore.Functions.GetPlayerData()
        local myGang = PlayerData.gang and PlayerData.gang.name
        if myGang and myGang ~= 'none' then
            local coords = GetEntityCoords(PlayerPedId())
            for _, turf in ipairs(Config.Turfs) do
                local zone = turfZones[turf.name]
                if zone and zone:isPointInside(coords) then
                    TriggerServerEvent('qb-gangs:server:reportPresence', turf.name)
                end
            end
        end
    end
end)

RegisterNetEvent('qb-gangs:client:triggerDispatch', function(alertName)
    if GetResourceState('ps-dispatch') ~= 'started' then return end
    if alertName == 'DrugSale' then
        exports['ps-dispatch']:DrugSale()
    elseif alertName == 'SuspiciousActivity' then
        exports['ps-dispatch']:SuspiciousActivity()
    end
end)
