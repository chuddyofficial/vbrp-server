-- SWAT callout: supervisors (Lieutenant+, grade 11, matching the SWAT vehicle
-- gate in qb-policegarage/qb-policevehicleshop) can page every on-duty
-- officer at or above that same rank for a major incident.

local SWAT_MIN_GRADE = 11
local SWAT_CALLOUT_COOLDOWN_MS = 60000
local lastCalloutAt = 0

RegisterNetEvent('qb-policejob:server:requestSwatCallout', function(location, coords)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return end
    if Player.PlayerData.job.grade.level < SWAT_MIN_GRADE then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.swat_rank'), 'error')
        return
    end

    local now = GetGameTimer()
    if now - lastCalloutAt < SWAT_CALLOUT_COOLDOWN_MS then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.swat_cooldown'), 'error')
        return
    end
    lastCalloutAt = now

    local officerName = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname
    local paged = 0
    for _, Other in pairs(QBCore.Functions.GetQBPlayers()) do
        if Other.PlayerData.job.type == 'leo' and Other.PlayerData.job.onduty and Other.PlayerData.job.grade.level >= SWAT_MIN_GRADE then
            TriggerClientEvent('qb-policejob:client:swatCallout', Other.PlayerData.source, officerName, location, coords)
            paged += 1
        end
    end

    TriggerClientEvent('QBCore:Notify', src, Lang:t('info.swat_callout_sent', { value = paged }), 'success')
end)
