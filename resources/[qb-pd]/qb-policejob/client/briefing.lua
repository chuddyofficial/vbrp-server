RegisterCommand('briefing', function()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end

    QBCore.Functions.TriggerCallback('qb-policejob:server:getBriefing', function(briefing)
        if not briefing then
            QBCore.Functions.Notify(Lang:t('info.no_briefing'), 'primary')
            return
        end
        TriggerEvent('qb-policejob:client:briefingUpdated', briefing, true)
    end)
end, false)

RegisterCommand('postbriefing', function(_, args)
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end
    local text = table.concat(args, ' ')
    TriggerServerEvent('qb-policejob:server:postBriefing', text)
end, false)

RegisterNetEvent('qb-policejob:client:briefingUpdated', function(briefing, silent)
    if not briefing or not briefing.text then return end
    TriggerEvent('chat:addMessage', {
        color = { 60, 90, 220 },
        args = { Lang:t('info.briefing_header', { value = briefing.author, value2 = briefing.postedAt }), briefing.text }
    })
    if not silent then
        QBCore.Functions.Notify(Lang:t('info.new_briefing_posted'), 'primary', 6000)
    end
end)
