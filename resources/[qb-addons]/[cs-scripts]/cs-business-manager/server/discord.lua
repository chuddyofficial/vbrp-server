-- ═══════════════════════════════════════════
--  DISCORD LOGGING
-- ═══════════════════════════════════════════

Discord = {}

local COLORS = {
    hire = 3066993,
    fire = 15158332,
    promote = 3447003,
    demote = 15105570,
    withdraw = 15158332,
    deposit = 3066993,
    clockIn = 3066993,
    clockOut = 10070709,
}

function Discord.Log(logType, title, fields)
    if not Config.Discord.Enabled then return end
    if Config.Discord.Logs[logType] == false then return end
    if not Config.Discord.WebhookURL or Config.Discord.WebhookURL == "" then return end

    local embedFields = {}
    for name, value in pairs(fields or {}) do
        embedFields[#embedFields + 1] = { name = name, value = tostring(value), inline = true }
    end

    PerformHttpRequest(Config.Discord.WebhookURL, function() end, 'POST', json.encode({
        username = Config.Discord.BotName,
        embeds = {
            {
                title = title,
                color = COLORS[logType] or 3447003,
                fields = embedFields,
                footer = { text = os.date("%Y-%m-%d %H:%M:%S") },
            },
        },
    }), { ['Content-Type'] = 'application/json' })
end
