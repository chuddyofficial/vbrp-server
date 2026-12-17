local QBCore = exports['qb-core']:GetCoreObject()

local guys = {}        -- location index -> ped entity
local myBike = nil     -- entity of the bike this player rented

local function notify(text, kind)
    QBCore.Functions.Notify(text, kind or 'primary')
end

local function loadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local tries = 0
    while not HasModelLoaded(hash) and tries < 200 do Wait(25) tries += 1 end
    return HasModelLoaded(hash) and hash or nil
end

local function groundedPosition(loc)
    local pos = Config.PedPosition(loc)
    local found, z = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 1.5, false)
    return vector3(pos.x, pos.y, found and z or pos.z - 1.0)
end

local function removeGuy(i)
    local ped = guys[i]
    if not ped then return end
    exports.ox_target:removeLocalEntity(ped)
    if DoesEntityExist(ped) then DeleteEntity(ped) end
    guys[i] = nil
end

local function hasBike()
    return myBike ~= nil and DoesEntityExist(myBike)
end

-- bike menu: the transparent card picker (vbrp-picker), with qb-menu as a fallback if it is not running
AddEventHandler('vbrp-bikerental:client:picked', function(model, args)
    if type(model) ~= 'string' or type(args) ~= 'table' then return end
    TriggerEvent('vbrp-bikerental:client:rent', { loc = args.loc, model = model })
end)

local function openBikeMenu(i)
    if GetResourceState('vbrp-picker') == 'started' then
        local options = {}
        for _, bike in ipairs(Config.Bikes) do
            options[#options + 1] = { id = bike.model, label = bike.label, desc = bike.desc, tag = 'Free', icon = 'bike' }
        end
        exports['vbrp-picker']:Open({
            title = 'Free Bike Rental',
            subtitle = Config.Locations[i].label .. '. Take one for a spin and hand it back when you are done.',
            canCancel = true,
            event = 'vbrp-bikerental:client:picked',
            args = { loc = i },
            options = options,
        })
        return
    end
    local menu = {
        { header = 'Free Bike Rental', txt = Config.Locations[i].label, isMenuHeader = true },
    }
    for _, bike in ipairs(Config.Bikes) do
        menu[#menu + 1] = {
            header = bike.label,
            txt = bike.desc .. ' - free',
            icon = 'fas fa-bicycle',
            params = { event = 'vbrp-bikerental:client:rent', args = { loc = i, model = bike.model } },
        }
    end
    menu[#menu + 1] = { header = 'Close', txt = '', params = { event = 'qb-menu:client:closeMenu' } }
    exports['qb-menu']:openMenu(menu)
end

local function spawnBike(i, model)
    local hash = loadModel(model)
    if not hash then return notify('Could not load that bike, try again.', 'error') end
    local guy = guys[i]
    local base = guy and DoesEntityExist(guy) and GetOffsetFromEntityInWorldCoords(guy, 0.0, 1.6, 0.0) or groundedPosition(Config.Locations[i])
    local heading = guy and DoesEntityExist(guy) and GetEntityHeading(guy) or Config.Locations[i].enter.w
    local bike = CreateVehicle(hash, base.x, base.y, base.z + 0.3, heading, true, false)
    SetModelAsNoLongerNeeded(hash)
    if not bike or bike == 0 then return notify('Could not hand you a bike, try again.', 'error') end
    SetVehicleOnGroundProperly(bike)
    SetEntityAsMissionEntity(bike, true, true)
    myBike = bike
    local plate = QBCore.Functions.GetPlate(bike)
    if plate then TriggerEvent('vehiclekeys:client:SetOwner', plate) end
    TriggerServerEvent('vbrp-bikerental:server:registered', NetworkGetNetworkIdFromEntity(bike))
    TaskWarpPedIntoVehicle(PlayerPedId(), bike, -1)
    notify('Enjoy the ride. Hand it back to the bike guy when you are done.', 'success')
end

RegisterNetEvent('vbrp-bikerental:client:rent', function(data)
    if type(data) ~= 'table' or not data.model then return end
    QBCore.Functions.TriggerCallback('vbrp-bikerental:server:canRent', function(ok, reason)
        if not ok then return notify(reason or 'You cannot rent a bike right now.', 'error') end
        if hasBike() then DeleteEntity(myBike) end
        myBike = nil
        spawnBike(data.loc, data.model)
    end, data.model)
end)

local function returnBike()
    if not hasBike() then return notify('You do not have a rental bike.', 'error') end
    DeleteEntity(myBike)
    myBike = nil
    TriggerServerEvent('vbrp-bikerental:server:return')
    notify('Bike returned, thanks.', 'success')
end

local function spawnGuy(i)
    local loc = Config.Locations[i]
    local hash = loadModel(Config.Ped.model)
    if not hash then return end
    local pos = groundedPosition(loc)
    local ped = CreatePed(0, hash, pos.x, pos.y, pos.z, 0.0, false, false)
    SetModelAsNoLongerNeeded(hash)
    -- face the spot where you stand to ring the door
    SetEntityHeading(ped, GetHeadingFromVector_2d(loc.enter.x - pos.x, loc.enter.y - pos.y))
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    TaskStartScenarioInPlace(ped, Config.Ped.scenario, 0, true)
    guys[i] = ped

    exports.ox_target:addLocalEntity(ped, {
        {
            name = 'vbrp_bike_rent_' .. i,
            icon = 'fas fa-bicycle',
            label = 'Rent a bike (free)',
            distance = 2.5,
            onSelect = function() openBikeMenu(i) end,
        },
        {
            name = 'vbrp_bike_return_' .. i,
            icon = 'fas fa-rotate-left',
            label = 'Return my bike',
            distance = 2.5,
            canInteract = function() return hasBike() end,
            onSelect = returnBike,
        },
    })
end

-- guys only exist while you are near them
CreateThread(function()
    while true do
        local p = GetEntityCoords(PlayerPedId())
        for i, loc in ipairs(Config.Locations) do
            local dist = #(p - vector3(loc.enter.x, loc.enter.y, loc.enter.z))
            if not guys[i] and dist < Config.Ped.streamIn then
                spawnGuy(i)
            elseif guys[i] and (dist > Config.Ped.streamOut or not DoesEntityExist(guys[i])) then
                removeGuy(i)
            end
        end
        Wait(1500)
    end
end)

AddEventHandler('QBCore:Client:OnPlayerUnload', function()
    if hasBike() then DeleteEntity(myBike) end
    myBike = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for i in pairs(guys) do removeGuy(i) end
    if hasBike() then DeleteEntity(myBike) end
end)
