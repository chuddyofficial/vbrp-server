-- /citation: pick a penal code and issue a real, billable, MDT-logged ticket
-- to the nearest person (as opposed to /fine's bare "type an amount" flow).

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

RegisterCommand('citation', function()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end

    local target = getClosestPlayerInFront(3.0)
    if target == -1 then
        QBCore.Functions.Notify(Lang:t('error.no_target_nearby'), 'error')
        return
    end
    local targetServerId = GetPlayerServerId(target)

    QBCore.Functions.TriggerCallback('qb-policejob:server:getPenalCodes', function(codes)
        if not codes or #codes == 0 then
            QBCore.Functions.Notify(Lang:t('error.no_penal_codes'), 'error')
            return
        end

        local menu = { { header = Lang:t('menu.citation_title'), isMenuHeader = true } }
        for _, code in ipairs(codes) do
            menu[#menu + 1] = {
                header = code.label,
                txt = ('%s | %s | $%d'):format(code.code, code.charge_class, code.fine),
                params = {
                    event = 'qb-policejob:client:confirmCitation',
                    args = { code = code.code, fine = code.fine, targetServerId = targetServerId }
                }
            }
        end
        menu[#menu + 1] = { header = Lang:t('menu.close'), params = { event = 'qb-menu:client:closeMenu' } }
        exports['qb-menu']:openMenu(menu)
    end)
end, false)

RegisterNetEvent('qb-policejob:client:confirmCitation', function(data)
    exports['qb-menu']:closeMenu()
    QBCore.Functions.TriggerCallback('qb-policejob:server:issueCitation', function(result)
        QBCore.Functions.Notify(result.message, result.success and 'success' or 'error')
    end, data)
end)
