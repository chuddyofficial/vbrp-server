RegisterCommand('swatcallout', function()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end

    local coords = GetEntityCoords(PlayerPedId())
    local street1, street2 = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local streetLabel = GetStreetNameFromHashKey(street1)
    if street2 and street2 ~= 0 then
        streetLabel = streetLabel .. ' / ' .. GetStreetNameFromHashKey(street2)
    end

    TriggerServerEvent('qb-policejob:server:requestSwatCallout', streetLabel, { x = coords.x, y = coords.y, z = coords.z })
end, false)

RegisterNetEvent('qb-policejob:client:swatCallout', function(requestedBy, location, coords)
    QBCore.Functions.Notify(Lang:t('info.swat_callout_received', { value = requestedBy, value2 = location }), 'error', 15000)
    PlaySoundFrontend(-1, 'Menu_Accept', 'Phone_SoundSet_Default', true)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, 161)
    SetBlipColour(blip, 1)
    SetBlipRoute(blip, true)
    SetTimeout(60000, function()
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end)
end)
