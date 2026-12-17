local lastNews = {}
AddEventHandler('playerDropped', function() lastNews[source] = nil end)

lib.callback.register('z-phone:server:GetNews', function(source, body)
    local Player = xCore.GetPlayerBySource(source)
    if Player ~= nil then
        local query = [[
            SELECT 
                id,
                reporter,
                company,
                image,
                title,
                body,
                stream,
                is_stream,
                DATE_FORMAT(created_at, '%d %b %Y %H:%i') as created_at
            FROM zp_news WHERE is_stream = ? ORDER BY id DESC
        ]]
        local resultNews = MySQL.query.await(query, {false})
        local resultNewsStream = MySQL.query.await(query, {true})

        return {
            news = resultNews,
            streams = resultNewsStream,
        }
    end

    return {}
end)

lib.callback.register('z-phone:server:CreateNews', function(source, body)
    local Player = xCore.GetPlayerBySource(source)

    if Player ~= nil then
        -- SECURITY: validate payload + 30s cooldown (this call broadcasts a notification to every player)
        -- same job list as web config.json NEWS.ALLOWED_JOBS
        local newsJobs = { reporter = true, government = true, ems = true, lsfd = true }
        if not Player.job or not newsJobs[Player.job.name] then return false end
        if type(body) ~= 'table' or type(body.title) ~= 'string' or type(body.content) ~= 'string' then return false end
        if #body.title > 200 or #body.content > 5000 then return false end
        if (body.cover_url ~= nil and (type(body.cover_url) ~= 'string' or #body.cover_url > 2000))
            or (body.stream_url ~= nil and (type(body.stream_url) ~= 'string' or #body.stream_url > 2000)) then return false end
        local now = GetGameTimer()
        if lastNews[source] and now - lastNews[source] < 30000 then return false end
        lastNews[source] = now
        local citizenid = Player.citizenid
        local query = "INSERT INTO zp_news (citizenid, reporter, company, image, title, body, stream, is_stream) VALUES (?, ?, ?, ?, ?, ?, ?, ?)"

        local id = MySQL.insert.await(query, {
            citizenid,
            Player.name,
            Player.job.name,
            body.cover_url,
            body.title,
            body.content,
            body.stream_url,
            body.stream_url == "" and 0 or 1
        })

        if id then
            TriggerClientEvent("z-phone:client:sendNotifInternal", -1, {
                type = "Notification",
                from = "News",
                message = "News from ".. Player.name
            })
            return true
        else
            return false
        end
    end

    return false
end)