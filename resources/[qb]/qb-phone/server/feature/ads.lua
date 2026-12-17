local lastAd = {}
AddEventHandler('playerDropped', function() lastAd[source] = nil end)

lib.callback.register('z-phone:server:GetAds', function(source)
    local Player = xCore.GetPlayerBySource(source)
    if Player == nil then return end

    local citizenid = Player.citizenid
    local playerName = Player.name

    local query = [[
        select 
            zpa.content,
            zpa.media,
            zpa.citizenid,
            DATE_FORMAT(zpa.created_at, '%d/%m/%Y %H:%i') as time,
            zpu.avatar,
            zpu.phone_number,
            zpu.name as name
        from zp_ads zpa
        JOIN zp_users zpu ON zpu.citizenid = zpa.citizenid
        ORDER BY zpa.id DESC
        LIMIT 100
    ]]

    local result = MySQL.query.await(query)
    if not result then
        return {}
    end
    
    return result
end)

lib.callback.register('z-phone:server:SendAds', function(source, body)
    local Player = xCore.GetPlayerBySource(source)

    if Player == nil then return end
    -- SECURITY: validate payload + 30s cooldown (this call broadcasts a notification to every player)
    if type(body) ~= 'table' or type(body.content) ~= 'string' or #body.content > 500 then return false end
    if body.media ~= nil and (type(body.media) ~= 'string' or #body.media > 2000) then return false end
    local now = GetGameTimer()
    if lastAd[source] and now - lastAd[source] < 30000 then return false end
    lastAd[source] = now
    local citizenid = Player.citizenid
    local query = "INSERT INTO zp_ads (citizenid, media, content) VALUES (?, ?, ?)"

    local id = MySQL.insert.await(query, {
        citizenid,
        body.media,
        body.content,
    })

    if not  id then
        return false
    end
     
    TriggerClientEvent("z-phone:client:sendNotifInternal", -1, {
        type = "Notification",
        from = "Ads",
        message = "New ads posted!"
    })
    return true
end)