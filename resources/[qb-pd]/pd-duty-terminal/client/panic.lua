local QBCore = exports['qb-core']:GetCoreObject()

local panicOnCooldown = false

local function isOnDutyLeo()
    local PlayerData = QBCore.Functions.GetPlayerData()
    return PlayerData.job and PlayerData.job.type == 'leo' and PlayerData.job.onduty
end

RegisterCommand('panic', function()
    if not isOnDutyLeo() then return end
    if panicOnCooldown then
        QBCore.Functions.Notify('Panic alert already sent recently.', 'error')
        return
    end

    if GetResourceState('ps-dispatch') ~= 'started' then return end

    exports['ps-dispatch']:OfficerInDistress()
    QBCore.Functions.Notify('Panic alert sent to dispatch.', 'error')

    panicOnCooldown = true
    SetTimeout(30000, function() panicOnCooldown = false end)
end, false)

RegisterKeyMapping('panic', 'LEO Panic Button (alert dispatch)', 'keyboard', 'B')
