-- Workshop: repair, livery and extras for the vehicle the officer is driving, in the same NUI panel as the fleet
-- (mode 'workshop'). Everything here is cosmetic or a repair of the officer's own vehicle, as before.

local WorkshopVec = vector3(Config.WorkshopLocation.x, Config.WorkshopLocation.y, Config.WorkshopLocation.z)
local MAX_EXTRA = 14

local function drivenVehicle()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return nil, 'error.no_vehicle' end
    local veh = GetVehiclePedIsIn(ped, false)
    if GetPedInVehicleSeat(veh, -1) ~= ped then return nil, 'error.workshop_driver' end
    return veh
end

local function isExtraOn(veh, id)
    local on = IsVehicleExtraTurnedOn(veh, id)
    return on == true or on == 1
end

local function readExtras(veh)
    local list = {}
    for id = 0, MAX_EXTRA do
        if DoesExtraExist(veh, id) then
            list[#list + 1] = { id = id, on = isExtraOn(veh, id) }
        end
    end
    return list
end

--- Liveries are either the old-style livery or mod slot 48 depending on the model.
local function countLiveries(veh)
    SetVehicleModKit(veh, 0)
    return math.max(GetVehicleLiveryCount(veh), GetNumVehicleMods(veh, 48), 0)
end

local function currentLivery(veh)
    SetVehicleModKit(veh, 0)
    if GetVehicleLiveryCount(veh) > 0 then return math.max(GetVehicleLivery(veh), 0) end
    return math.max(GetVehicleMod(veh, 48), 0)
end

local function applyLivery(veh, index)
    SetVehicleModKit(veh, 0)
    if GetVehicleLiveryCount(veh) > 0 then SetVehicleLivery(veh, index) end
    if GetNumVehicleMods(veh, 48) > 0 then SetVehicleMod(veh, 48, index, false) end
end

--- Display names of the liveries where the model has them ('' where it does not, the UI then numbers them).
local function liveryNames(veh, count)
    local names = {}
    local legacy = GetVehicleLiveryCount(veh) > 0
    for index = 0, math.min(count, 64) - 1 do
        local name = ''
        pcall(function()
            local key = legacy and GetLiveryName(veh, index) or GetModTextLabel(veh, 48, index)
            if type(key) == 'string' and key ~= '' then
                local text = GetLabelText(key)
                if text and text ~= 'NULL' and text ~= '' then name = text end
            end
        end)
        names[#names + 1] = name
    end
    return names
end

--- Engine, body and fuel in percent, for the workshop's condition bars.
local function vehicleCondition(veh)
    local fuel = GetVehicleFuelLevel(veh)
    if GetResourceState(Config.FuelResource) == 'started' then
        local ok, value = pcall(function() return exports[Config.FuelResource]:GetFuel(veh) end)
        if ok and tonumber(value) then fuel = tonumber(value) end
    end
    local function pct(value, max) return math.max(0, math.min(100, math.floor((tonumber(value) or 0) / max * 100 + 0.5))) end
    return { engine = pct(GetVehicleEngineHealth(veh), 1000), body = pct(GetVehicleBodyHealth(veh), 1000), fuel = pct(fuel, 100) }
end

local function vehicleLabel(veh)
    local model = GetEntityModel(veh)
    for _, entry in ipairs(Config.Vehicles) do
        if joaat(entry.model) == model then return entry.label end
    end
    local label = GetLabelText(GetDisplayNameFromVehicleModel(model))
    if label and label ~= 'NULL' then return label end
    return 'Vehicle'
end

local function openWorkshop()
    if GarageUI.open then return end
    if not GarageUI.isOnDutyLeo() then return GarageUI.notify(Lang:t('error.not_on_duty')) end

    local veh, errKey = drivenVehicle()
    if not veh then return GarageUI.notify(Lang:t(errKey)) end

    local liveries = countLiveries(veh)
    GarageUI.show('workshop', WorkshopVec, math.max(Config.CloseDistance, Config.WorkshopRadius + 2.0), {
        workshop = {
            label = vehicleLabel(veh),
            plate = QBCore.Functions.GetPlate(veh),
            liveries = liveries,
            livery = currentLivery(veh),
            liveryNames = liveryNames(veh, liveries),
            extras = readExtras(veh),
            condition = vehicleCondition(veh),
        },
    })
end

local zone = GarageUI.makeZone({
    name = 'policeworkshop_zone',
    coords = WorkshopVec,
    heading = Config.WorkshopLocation.w,
    length = Config.WorkshopRadius,
    width = Config.WorkshopRadius,
    minZ = Config.WorkshopLocation.z - 2,
    maxZ = Config.WorkshopLocation.z + 2,
    prompt = function()
        if IsPedInAnyVehicle(PlayerPedId(), false) then return Lang:t('info.workshop_prompt') end
        return nil
    end,
})

RegisterCommand('qb-policegarage:workshop', function()
    if not zone.inside or GarageUI.open or GarageUI.isDown() or not GarageUI.isOnDutyLeo() then return end
    openWorkshop()
end, false)
RegisterKeyMapping('qb-policegarage:workshop', Lang:t('info.workshop_key_label'), 'keyboard', 'E')

-- kept so other resources or a ox_target option can still open the workshop by event
RegisterNetEvent('qb-policegarage:client:openWorkshopMenu', function()
    openWorkshop()
end)

------------------------------------------------------------
-- NUI callbacks (names must match html/script.js: workshopRepair, workshopLivery, workshopExtra)
------------------------------------------------------------

local function workshopVehicle()
    if not GarageUI.open or GarageUI.mode ~= 'workshop' then return nil end
    local veh = drivenVehicle()
    return veh
end

RegisterNUICallback('workshopLivery', function(data, cb)
    local veh = workshopVehicle()
    if not veh or type(data) ~= 'table' then return cb({ ok = false, message = Lang:t('error.workshop_failed') }) end

    local index = tonumber(data.index)
    if not index or index % 1 ~= 0 or index < 0 or index >= countLiveries(veh) then
        return cb({ ok = false, message = Lang:t('error.workshop_failed') })
    end

    applyLivery(veh, math.floor(index))
    cb({ ok = true, message = Lang:t('success.livery_set') })
end)

RegisterNUICallback('workshopExtra', function(data, cb)
    local veh = workshopVehicle()
    if not veh or type(data) ~= 'table' or type(data.enabled) ~= 'boolean' then
        return cb({ ok = false, message = Lang:t('error.workshop_failed') })
    end

    local id = tonumber(data.index)
    if not id or id % 1 ~= 0 or id < 0 or id > MAX_EXTRA or not DoesExtraExist(veh, id) then
        return cb({ ok = false, message = Lang:t('error.workshop_failed') })
    end

    -- toggling an extra can reset the damage model, so health is put back afterwards
    local engine = GetVehicleEngineHealth(veh)
    local body = GetVehicleBodyHealth(veh)
    SetVehicleExtra(veh, math.floor(id), data.enabled and 0 or 1)
    SetVehicleEngineHealth(veh, engine)
    SetVehicleBodyHealth(veh, body)
    cb({ ok = true })
end)

RegisterNUICallback('workshopRepair', function(_, cb)
    local veh = workshopVehicle()
    if not veh then return cb({ ok = false }) end
    cb({ ok = true })
    GarageUI.close()

    QBCore.Functions.Progressbar('workshop_repair', Lang:t('info.repairing'), 5000, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true,
    }, {}, {}, {}, function()
        if not DoesEntityExist(veh) then return end
        SetVehicleFixed(veh)
        SetVehicleDeformationFixed(veh)
        SetVehicleUndriveable(veh, false)
        SetVehicleEngineHealth(veh, 1000.0)
        SetVehicleBodyHealth(veh, 1000.0)
        if GetResourceState(Config.FuelResource) == 'started' then
            pcall(function() exports[Config.FuelResource]:SetFuel(veh, 100.0) end)
        else
            SetVehicleFuelLevel(veh, 100.0)
        end
        QBCore.Functions.Notify(Lang:t('success.repaired'), 'success')
    end, function()
        QBCore.Functions.Notify(Lang:t('error.canceled'), 'error')
    end)
end)
