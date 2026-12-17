-- Canned radio chatter: quick 10-code broadcast to all on-duty LEO, without
-- needing to type/voice it out - purely additive on top of pma-voice/qb-radio.

local CHATTER_CODES = {
    { code = '10-4',  label = '10-4 (Acknowledged)' },
    { code = '10-8',  label = '10-8 (In Service)' },
    { code = '10-7',  label = '10-7 (Out of Service)' },
    { code = '10-23', label = '10-23 (Arrived at Scene)' },
    { code = '10-97', label = '10-97 (Arrived at Location)' },
    { code = 'Code 4', label = 'Code 4 (Scene Secure)' },
    { code = 'Code 3', label = 'Code 3 (Lights & Sirens En Route)' },
    { code = '10-76', label = '10-76 (En Route)' },
    { code = '10-99', label = '10-99 (Officer Needs Assistance)' },
}

RegisterCommand('radiochatter', function()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end

    local menu = { { header = Lang:t('menu.radio_chatter_title'), isMenuHeader = true } }
    for _, entry in ipairs(CHATTER_CODES) do
        menu[#menu + 1] = {
            header = entry.label,
            params = { event = 'qb-policejob:client:sendChatter', args = { code = entry.code } }
        }
    end
    menu[#menu + 1] = { header = Lang:t('menu.close'), params = { event = 'qb-menu:client:closeMenu' } }
    exports['qb-menu']:openMenu(menu)
end, false)

RegisterNetEvent('qb-policejob:client:sendChatter', function(data)
    exports['qb-menu']:closeMenu()
    TriggerServerEvent('qb-policejob:server:broadcastChatter', data.code)
end)

RegisterNetEvent('qb-policejob:client:receiveChatter', function(callsign, code)
    QBCore.Functions.Notify(('%s: %s'):format(callsign, code), 'primary', 4000)
end)
