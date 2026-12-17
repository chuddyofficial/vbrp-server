local playerCount = 0

local function updateRichPresence()
    if Config.DiscordAppId == 'YOUR_DISCORD_APP_ID' then
        return
    end

    SetDiscordAppId(Config.DiscordAppId)
    SetDiscordRichPresenceAsset(Config.LargeAssetKey)
    SetDiscordRichPresenceAssetText(Config.LargeAssetText)

    if Config.SmallAssetKey and Config.SmallAssetKey ~= '' then
        SetDiscordRichPresenceAssetSmall(Config.SmallAssetKey)
        SetDiscordRichPresenceAssetSmallText(Config.SmallAssetText or '')
    end

    SetRichPresence(string.format(Config.StateFormat, playerCount))
    SetDiscordRichPresenceAction(0, 'Join Discord', Config.DiscordUrl)
    SetDiscordRichPresenceAction(1, 'Store', Config.StoreUrl)
end

RegisterNetEvent('mirp_rpc:updatePlayerCount', function(count)
    playerCount = tonumber(count) or 0
    updateRichPresence()
end)

CreateThread(function()
    while true do
        TriggerServerEvent('mirp_rpc:requestPlayerCount')
        Wait(Config.UpdateInterval)
    end
end)
