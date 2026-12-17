-- Armory, Locker Room, Forensics Lab (relocated), and Shooting Range

local inArmoryZone = false
local inLockerZone = false

-- Armory: opens a qb-inventory shop, gated to on-duty leo server-side
RegisterNetEvent('qb-policejob:client:openArmory', function()
    if PlayerJob.type == 'leo' and PlayerJob.onduty then
        TriggerServerEvent('qb-policejob:server:openArmory')
    else
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
    end
end)

-- Locker Room: opens the outfit picker (qb-clothing "My Outfits")
RegisterNetEvent('qb-policejob:client:openLocker', function()
    if PlayerJob.type == 'leo' then
        TriggerEvent('qb-clothing:client:openOutfitMenu')
    else
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
    end
end)

if Config.UseTarget then
    CreateThread(function()
        for i = 1, #Config.Locations['armory'] do
            local v = Config.Locations['armory'][i]
            -- ox_target's qtarget compat treats the centre z as the bottom of the box, so pass minZ (v.z - 1)
            exports['ox_target']:AddBoxZone('PoliceArmory_' .. i, vector3(v.x, v.y, v.z - 1), 1.5, 1.5, {
                name = 'PoliceArmory_' .. i,
                heading = v.w,
                debugPoly = false,
                minZ = v.z - 1,
                maxZ = v.z + 1.5,
            }, {
                options = {
                    {
                        type = 'client',
                        event = 'qb-policejob:client:openArmory',
                        icon = 'fas fa-gun',
                        label = Lang:t('target.open_armory'),
                        jobType = 'leo',
                    },
                },
                distance = 2.0
            })
        end

        for i = 1, #Config.Locations['locker'] do
            local v = Config.Locations['locker'][i]
            exports['ox_target']:AddBoxZone('PoliceLocker_' .. i, vector3(v.x, v.y, v.z - 1), 1.5, 1.5, {
                name = 'PoliceLocker_' .. i,
                heading = v.w,
                debugPoly = false,
                minZ = v.z - 1,
                maxZ = v.z + 1.5,
            }, {
                options = {
                    {
                        type = 'client',
                        event = 'qb-policejob:client:openLocker',
                        icon = 'fas fa-shirt',
                        label = Lang:t('target.open_locker'),
                        jobType = 'leo',
                    },
                },
                distance = 2.0
            })
        end
    end)
else
    local armoryZones = {}
    for i = 1, #Config.Locations['armory'] do
        local v = Config.Locations['armory'][i]
        armoryZones[#armoryZones + 1] = BoxZone:Create(
            vector3(v.x, v.y, v.z), 1.5, 1.5, {
                name = 'box_zone',
                heading = v.w,
                debugPoly = false,
                minZ = v.z - 1,
                maxZ = v.z + 1.5,
            })
    end

    local armoryCombo = ComboZone:Create(armoryZones, { name = 'armoryCombo', debugPoly = false })
    armoryCombo:onPlayerInOut(function(isPointInside)
        inArmoryZone = isPointInside
        if isPointInside then
            if PlayerJob.type == 'leo' and PlayerJob.onduty then
                exports['qb-core']:DrawText(Lang:t('info.enter_armory'), 'left')
                CreateThread(function()
                    while inArmoryZone do
                        Wait(0)
                        if IsControlJustReleased(0, 38) then
                            TriggerEvent('qb-policejob:client:openArmory')
                            break
                        end
                    end
                end)
            end
        else
            exports['qb-core']:HideText()
        end
    end)

    local lockerZones = {}
    for i = 1, #Config.Locations['locker'] do
        local v = Config.Locations['locker'][i]
        lockerZones[#lockerZones + 1] = BoxZone:Create(
            vector3(v.x, v.y, v.z), 1.5, 1.5, {
                name = 'box_zone',
                heading = v.w,
                debugPoly = false,
                minZ = v.z - 1,
                maxZ = v.z + 1.5,
            })
    end

    local lockerCombo = ComboZone:Create(lockerZones, { name = 'lockerCombo', debugPoly = false })
    lockerCombo:onPlayerInOut(function(isPointInside)
        inLockerZone = isPointInside
        if isPointInside then
            if PlayerJob.type == 'leo' then
                exports['qb-core']:DrawText(Lang:t('info.stash_enter'), 'left')
                CreateThread(function()
                    while inLockerZone do
                        Wait(0)
                        if IsControlJustReleased(0, 38) then
                            TriggerEvent('qb-policejob:client:openLocker')
                            break
                        end
                    end
                end)
            end
        else
            exports['qb-core']:HideText()
        end
    end)
end

-- Shooting Range: prop targets that fall on hit, auto-reset after Config.ShootingRange.resetTime
local rangeTargets = {}

local function spawnRangeTarget(lane, laneIndex)
    local model = Config.ShootingRange.targetModel
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(10) end

    local obj = CreateObject(model, lane.target.x, lane.target.y, lane.target.z, false, true, false)
    PlaceObjectOnGroundProperly(obj)
    FreezeEntityPosition(obj, true)
    SetEntityInvincible(obj, false)
    rangeTargets[laneIndex] = obj
end

local function resetRangeTarget(laneIndex)
    local lane = Config.ShootingRange.lanes[laneIndex]
    if rangeTargets[laneIndex] and DoesEntityExist(rangeTargets[laneIndex]) then
        DeleteObject(rangeTargets[laneIndex])
    end
    spawnRangeTarget(lane, laneIndex)
end

CreateThread(function()
    for i, lane in ipairs(Config.ShootingRange.lanes) do
        spawnRangeTarget(lane, i)
    end

    while true do
        Wait(500)
        for i, obj in pairs(rangeTargets) do
            if DoesEntityExist(obj) and (GetEntityHealth(obj) <= 0 or IsEntityDead(obj)) then
                SetTimeout(Config.ShootingRange.resetTime, function()
                    resetRangeTarget(i)
                end)
                rangeTargets[i] = false
            end
        end
    end
end)

RegisterCommand('rangeammo', function()
    if PlayerJob.type == 'leo' then
        local ped = PlayerPedId()
        local coords = GetEntityCoords(ped)
        for _, lane in ipairs(Config.ShootingRange.lanes) do
            if #(coords - vector3(lane.player.x, lane.player.y, lane.player.z)) < 3.0 then
                TriggerServerEvent('qb-policejob:server:rangeAmmo')
                return
            end
        end
    end
end, false)

-- Badge / Unit tag ------------------------------------------------------

local currentUnitTag = nil

RegisterNetEvent('qb-policejob:client:unitTagUpdated', function(tag, kind)
    currentUnitTag = tag
    if tag then
        local label = kind == 'training' and Lang:t('info.training_unit_assigned', { value = tag })
            or Lang:t('info.partner_unit_assigned', { value = tag })
        QBCore.Functions.Notify(label, 'primary')
    end
end)

-- Partner Ride ------------------------------------------------------------
-- Two on-duty officers (both Police Officer I / grade 2+) can pair up as a
-- unit via /partner. Ending it is done the same way, or automatically when
-- either goes off-duty/disconnects (handled server-side).

RegisterCommand('partner', function()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end

    if currentUnitTag then
        TriggerServerEvent('qb-policejob:server:endPartnerRide')
        return
    end

    QBCore.Functions.TriggerCallback('qb-policejob:server:getOnDutyLeoForPartner', function(list)
        if not list or #list == 0 then
            QBCore.Functions.Notify(Lang:t('error.no_partner_available'), 'error')
            return
        end

        local menu = { { header = Lang:t('menu.partner_title'), isMenuHeader = true } }
        for _, officer in ipairs(list) do
            menu[#menu + 1] = {
                header = officer.name,
                txt = officer.callsign,
                params = {
                    event = 'qb-policejob:client:confirmPartner',
                    args = { targetSource = officer.source }
                }
            }
        end
        menu[#menu + 1] = { header = Lang:t('menu.close'), params = { event = 'qb-menu:client:closeMenu' } }
        exports['qb-menu']:openMenu(menu)
    end)
end, false)

RegisterNetEvent('qb-policejob:client:confirmPartner', function(data)
    TriggerServerEvent('qb-policejob:server:startPartnerRide', data.targetSource)
end)
