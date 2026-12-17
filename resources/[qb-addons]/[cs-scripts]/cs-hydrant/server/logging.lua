-- ═══════════════════════════════════════════
--  DISCORD LOGGING
-- ═══════════════════════════════════════════
function Log_Send(logType, title, fields)
    if not Config.Discord.Enabled or not Config.Discord.Logs[logType] then return end
    if Config.Discord.WebhookURL == "" then return end

    local embed = {
        {
            title = title,
            color = 1127128,
            fields = fields,
            footer = { text = "cs-hydrant" },
            timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
        },
    }

    PerformHttpRequest(Config.Discord.WebhookURL, function() end, 'POST', json.encode({
        username = Config.Discord.BotName,
        embeds = embed,
    }), { ['Content-Type'] = 'application/json' })
end

function Log_PlayerAction(logType, title, src, coords, extraFields)
    -- cheap exit first: with Discord off (the default) this runs on every action for nothing
    if not Config.Discord.Enabled or not Config.Discord.Logs[logType] then return end

    local QBCore = exports['qb-core']:GetCoreObject()
    local Player = src and QBCore.Functions.GetPlayer(src)
    local info = Player and Player.PlayerData.charinfo or {}
    local name = Player and ((info.firstname or "?") .. " " .. (info.lastname or "?")) or "Unknown"
    local citizenid = Player and Player.PlayerData.citizenid or "Unknown"
    coords = coords or vector3(0.0, 0.0, 0.0)

    local fields = {
        { name = "Player", value = ("%s (%s)"):format(name, citizenid), inline = true },
        { name = "Coords", value = ("%.1f, %.1f, %.1f"):format(coords.x, coords.y, coords.z), inline = true },
    }

    if extraFields then
        for _, f in ipairs(extraFields) do
            fields[#fields + 1] = f
        end
    end

    Log_Send(logType, title, fields)
end
