-- Roll call / briefing board: command staff post a department-wide briefing
-- message that every officer sees the moment they go on-duty, plus a command
-- to re-check it any time. Persisted so it survives a restart.

local CurrentBriefing = { text = nil, author = nil, postedAt = nil }

CreateThread(function()
    -- Auto-create the table so this doesn't depend on anyone remembering to
    -- run migrations/kvp_store.sql by hand.
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `kvp_store` (
          `key` varchar(100) NOT NULL,
          `value` longtext NOT NULL,
          PRIMARY KEY (`key`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]], {})

    local row = MySQL.single.await('SELECT value FROM kvp_store WHERE `key` = ? LIMIT 1', { 'qb-policejob:briefing' })
    if row and row.value then
        local ok, decoded = pcall(json.decode, row.value)
        if ok and type(decoded) == 'table' then
            CurrentBriefing = decoded
        end
    end
end)

local function saveBriefing()
    MySQL.insert('INSERT INTO kvp_store (`key`, value) VALUES (?, ?) ON DUPLICATE KEY UPDATE value = VALUES(value)',
        { 'qb-policejob:briefing', json.encode(CurrentBriefing) })
end

QBCore.Functions.CreateCallback('qb-policejob:server:getBriefing', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or Player.PlayerData.job.type ~= 'leo' then return cb(nil) end
    cb(CurrentBriefing.text and CurrentBriefing or nil)
end)

RegisterNetEvent('qb-policejob:server:postBriefing', function(text)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.isboss then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.rank_too_low'), 'error')
        return
    end
    if not text or text == '' then return end

    CurrentBriefing = {
        text = text,
        author = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname,
        postedAt = os.date('%m/%d %H:%M'),
    }
    saveBriefing()

    for _, Other in pairs(QBCore.Functions.GetQBPlayers()) do
        if Other.PlayerData.job.type == 'leo' and Other.PlayerData.job.onduty then
            TriggerClientEvent('qb-policejob:client:briefingUpdated', Other.PlayerData.source, CurrentBriefing)
        end
    end
end)

AddEventHandler('QBCore:Server:OnJobUpdate', function(source, job)
    if job.type ~= 'leo' or not job.onduty then return end
    if CurrentBriefing.text then
        TriggerClientEvent('qb-policejob:client:briefingUpdated', source, CurrentBriefing)
    end
end)
