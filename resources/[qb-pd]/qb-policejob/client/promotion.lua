local function getClosestPlayerInFront(maxDistance)
    local closestPlayer, closestDistance = -1, -1
    local myCoords = GetEntityCoords(PlayerPedId())
    for _, playerId in ipairs(GetActivePlayers()) do
        if playerId ~= PlayerId() then
            local pos = GetEntityCoords(GetPlayerPed(playerId))
            local distance = #(pos - myCoords)
            if distance < maxDistance and (closestDistance == -1 or distance < closestDistance) then
                closestPlayer, closestDistance = playerId, distance
            end
        end
    end
    return closestPlayer
end

local function requestRank(direction)
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end
    local target = getClosestPlayerInFront(3.0)
    if target == -1 then
        QBCore.Functions.Notify(Lang:t('error.no_target_nearby'), 'error')
        return
    end

    local input = exports['qb-input']:ShowInput({
        header = Lang:t('menu.rank_request_reason'),
        submitText = Lang:t('menu.submit'),
        inputs = { { type = 'text', isRequired = true, name = 'reason', text = Lang:t('info.reason') } }
    })
    if not input or not input.reason then return end

    TriggerServerEvent('qb-policejob:server:requestRankChange', GetPlayerServerId(target), direction, input.reason)
end

RegisterCommand('promote', function() requestRank('promote') end, false)
RegisterCommand('demote', function() requestRank('demote') end, false)

RegisterCommand('rankrequests', function()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end

    QBCore.Functions.TriggerCallback('qb-policejob:server:getPendingRankRequests', function(requests)
        if not requests or #requests == 0 then
            QBCore.Functions.Notify(Lang:t('info.no_rank_requests'), 'primary')
            return
        end

        local menu = { { header = Lang:t('menu.rank_requests_title'), isMenuHeader = true } }
        for _, req in ipairs(requests) do
            menu[#menu + 1] = {
                header = ('%s: %s'):format(req.direction:upper(), req.targetName),
                txt = Lang:t('info.requested_by', { value = req.requesterName }) .. ' - ' .. req.reason,
                params = {
                    event = 'qb-policejob:client:rankRequestActions',
                    args = { id = req.id, targetName = req.targetName }
                }
            }
        end
        menu[#menu + 1] = { header = Lang:t('menu.close'), params = { event = 'qb-menu:client:closeMenu' } }
        exports['qb-menu']:openMenu(menu)
    end)
end, false)

RegisterNetEvent('qb-policejob:client:rankRequestActions', function(data)
    exports['qb-menu']:openMenu({
        { header = data.targetName, isMenuHeader = true },
        { header = Lang:t('menu.approve'), params = { event = 'qb-policejob:client:resolveRank', args = { id = data.id, approved = true } } },
        { header = Lang:t('menu.deny'), params = { event = 'qb-policejob:client:resolveRank', args = { id = data.id, approved = false } } },
        { header = Lang:t('menu.close'), params = { event = 'qb-menu:client:closeMenu' } },
    })
end)

RegisterNetEvent('qb-policejob:client:resolveRank', function(data)
    exports['qb-menu']:closeMenu()
    TriggerServerEvent('qb-policejob:server:resolveRankRequest', data.id, data.approved)
end)
