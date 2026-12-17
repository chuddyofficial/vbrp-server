-- Field tools: K9 search, pat-down search, breathalyzer, radar gun, Miranda
-- rights, and vehicle inspection. All items are used via qb-core's useable
-- item system, then target the nearest player/vehicle in front of the officer.

local function getClosestPlayerInFront(maxDistance)
    local closestPlayer, closestDistance = -1, -1
    local myCoords = GetEntityCoords(PlayerPedId())
    for _, playerId in ipairs(GetActivePlayers()) do
        if playerId ~= PlayerId() then
            local targetPed = GetPlayerPed(playerId)
            local pos = GetEntityCoords(targetPed)
            local distance = #(pos - myCoords)
            if distance < maxDistance and (closestDistance == -1 or distance < closestDistance) then
                closestPlayer, closestDistance = playerId, distance
            end
        end
    end
    return closestPlayer
end

local function getClosestVehicleInFront(maxDistance)
    local myCoords = GetEntityCoords(PlayerPedId())
    local closestVeh, closestDistance = nil, maxDistance
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        local pos = GetEntityCoords(veh)
        local distance = #(pos - myCoords)
        if distance < closestDistance then
            closestVeh, closestDistance = veh, distance
        end
    end
    return closestVeh
end

local function requireOnDuty()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return false
    end
    return true
end

-- K9 Search --------------------------------------------------------------

RegisterNetEvent('qb-policejob:client:useK9Search', function()
    if not requireOnDuty() then return end
    local target = getClosestPlayerInFront(3.0)
    if target == -1 then
        QBCore.Functions.Notify(Lang:t('error.no_target_nearby'), 'error')
        return
    end

    QBCore.Functions.Progressbar('k9_search', Lang:t('progressbar.k9_search'), 6000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, {}, {}, {}, function()
        QBCore.Functions.TriggerCallback('qb-policejob:server:k9Search', function(found)
            if not found then return end
            if #found == 0 then
                QBCore.Functions.Notify(Lang:t('info.k9_search_clean'), 'success')
            else
                local list = {}
                for _, item in ipairs(found) do list[#list + 1] = item.label .. ' x' .. item.amount end
                QBCore.Functions.Notify(Lang:t('info.k9_search_hit', { value = table.concat(list, ', ') }), 'error', 8000)
            end
        end, GetPlayerServerId(target))
    end, function()
        QBCore.Functions.Notify(Lang:t('error.canceled'), 'error')
    end)
end)

-- Pat-Down Search ----------------------------------------------------------

RegisterCommand('patdown', function()
    TriggerEvent('qb-policejob:client:usePatDownSearch')
end, false)

RegisterNetEvent('qb-policejob:client:usePatDownSearch', function()
    if not requireOnDuty() then return end
    local target = getClosestPlayerInFront(2.0)
    if target == -1 then
        QBCore.Functions.Notify(Lang:t('error.no_target_nearby'), 'error')
        return
    end

    local targetPed = GetPlayerPed(target)
    local myPed = PlayerPedId()
    TaskTurnPedToFaceEntity(myPed, targetPed, 2000)
    Wait(300)
    RequestAnimDict('mp_arrest_paired')
    while not HasAnimDictLoaded('mp_arrest_paired') do Wait(10) end
    TaskPlayAnim(myPed, 'mp_arrest_paired', 'cop_search_a', 3.0, -1, -1, 49, 0, false, false, false)

    QBCore.Functions.Progressbar('pat_down_search', Lang:t('progressbar.pat_down'), 4000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, {}, {}, {}, function()
        ClearPedTasks(myPed)
        QBCore.Functions.TriggerCallback('qb-policejob:server:patDownSearch', function(result)
            if not result then return end
            if #result.items == 0 then
                QBCore.Functions.Notify(Lang:t('info.pat_down_clean', { value = result.name }), 'success')
            else
                local list = {}
                for _, item in ipairs(result.items) do list[#list + 1] = item.label .. ' x' .. item.amount end
                QBCore.Functions.Notify(Lang:t('info.pat_down_hit', { value = result.name, value2 = table.concat(list, ', ') }), 'error', 8000)
                if result.hasWeapon then
                    local permitLabel = result.weaponLicensed and Lang:t('info.weapon_permit_valid') or Lang:t('info.weapon_permit_missing')
                    QBCore.Functions.Notify(permitLabel, result.weaponLicensed and 'success' or 'error', 8000)
                end
            end
        end, GetPlayerServerId(target))
    end, function()
        ClearPedTasks(myPed)
        QBCore.Functions.Notify(Lang:t('error.canceled'), 'error')
    end)
end)

-- Weapon carry permit check (no search, just verifies the license) --------

RegisterCommand('checkpermit', function()
    if not requireOnDuty() then return end
    local target = getClosestPlayerInFront(3.0)
    if target == -1 then
        QBCore.Functions.Notify(Lang:t('error.no_target_nearby'), 'error')
        return
    end

    QBCore.Functions.TriggerCallback('qb-policejob:server:checkWeaponPermit', function(result)
        if not result then return end
        local label = result.licensed and Lang:t('info.permit_check_valid', { value = result.name }) or Lang:t('info.permit_check_missing', { value = result.name })
        QBCore.Functions.Notify(label, result.licensed and 'success' or 'error', 8000)
    end, GetPlayerServerId(target))
end, false)

-- Breathalyzer -------------------------------------------------------------

RegisterNetEvent('qb-policejob:client:useBreathalyzer', function()
    if not requireOnDuty() then return end
    local target = getClosestPlayerInFront(2.0)
    if target == -1 then
        QBCore.Functions.Notify(Lang:t('error.no_target_nearby'), 'error')
        return
    end

    QBCore.Functions.Progressbar('breathalyzer', Lang:t('progressbar.breathalyzer'), 3000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, {}, {}, {}, function()
        QBCore.Functions.TriggerCallback('qb-policejob:server:breathalyzerTest', function(result)
            if not result then return end
            QBCore.Functions.Notify(Lang:t('info.breathalyzer_result', { value = result.name, value2 = result.bac }), result.bac > 0 and 'error' or 'success', 8000)
        end, GetPlayerServerId(target))
    end, function()
        QBCore.Functions.Notify(Lang:t('error.canceled'), 'error')
    end)
end)

-- Radar Gun ------------------------------------------------------------

RegisterNetEvent('qb-policejob:client:useRadarGun', function()
    if not requireOnDuty() then return end
    QBCore.Functions.TriggerCallback('qb-policejob:server:canUseRadarGun', function(allowed)
        if not allowed then return end
        local veh = getClosestVehicleInFront(60.0)
        if not veh then
            QBCore.Functions.Notify(Lang:t('error.no_vehicle_in_range'), 'error')
            return
        end
        local speedMs = GetEntitySpeed(veh)
        local speedMph = math.floor((speedMs * 2.23694) + 0.5)
        local plate = GetVehicleNumberPlateText(veh)
        QBCore.Functions.Notify(Lang:t('info.radar_reading', { value = speedMph, value2 = plate }), speedMph > 45 and 'error' or 'success', 6000)
    end)
end)

-- Miranda Rights -----------------------------------------------------------

local MIRANDA_LINES = {
    'You have the right to remain silent.',
    'Anything you say can and will be used against you in a court of law.',
    'You have the right to an attorney.',
    'If you cannot afford an attorney, one will be appointed for you.',
    'Do you understand these rights as I have read them to you?',
}

RegisterNetEvent('qb-policejob:client:readMirandaRights', function()
    if not requireOnDuty() then return end
    local target = getClosestPlayerInFront(3.0)
    if target == -1 then
        QBCore.Functions.Notify(Lang:t('error.no_target_nearby'), 'error')
        return
    end

    local targetServerId = GetPlayerServerId(target)
    TriggerServerEvent('qb-policejob:server:mirandaReadTo', targetServerId)

    CreateThread(function()
        for _, line in ipairs(MIRANDA_LINES) do
            TriggerEvent('chat:addMessage', { color = { 30, 60, 200 }, args = { 'Miranda Rights', line } })
            Wait(1800)
        end
    end)
end)

RegisterNetEvent('qb-policejob:client:mirandaRightsRead', function()
    QBCore.Functions.Notify(Lang:t('info.miranda_read_to_you'), 'primary', 6000)
end)

-- Vehicle Inspection ---------------------------------------------------------

RegisterNetEvent('qb-policejob:client:useVehicleInspector', function()
    if not requireOnDuty() then return end
    local veh = getClosestVehicleInFront(5.0)
    if not veh then
        QBCore.Functions.Notify(Lang:t('error.no_vehicle_in_range'), 'error')
        return
    end

    local plate = QBCore.Functions.GetPlate(veh)
    QBCore.Functions.Progressbar('vehicle_inspection', Lang:t('progressbar.vehicle_inspection'), 3500, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, {}, {}, {}, function()
        QBCore.Functions.TriggerCallback('qb-policejob:server:inspectVehicle', function(result)
            if not result then
                QBCore.Functions.Notify(Lang:t('error.no_vehicle_record'), 'error')
                return
            end
            local flagLine = result.flagged and Lang:t('info.vehicle_flagged_line', { value = result.flagReason or '' }) or Lang:t('info.vehicle_not_flagged_line')
            QBCore.Functions.Notify(Lang:t('info.vehicle_inspection_result', { value = plate, value2 = result.owner or Lang:t('info.unknown_owner') }) .. ' | ' .. flagLine, result.flagged and 'error' or 'success', 9000)
        end, plate)
    end, function()
        QBCore.Functions.Notify(Lang:t('error.canceled'), 'error')
    end)
end)
