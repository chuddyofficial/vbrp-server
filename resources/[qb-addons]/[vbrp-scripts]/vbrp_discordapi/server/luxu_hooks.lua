-- Forwards luxu_admin's documented server events (see
-- resources/luxu_admin/config/hooks/server.lua) to Discord via the relay webhook.
-- These are read-only listeners -- nothing here modifies luxu_admin's own behavior,
-- it only observes the events it already fires.

if not Config.ForwardLuxuEvents then return end

AddEventHandler('luxu_admin:server:report_created', function(data)
    local chatId = data.reportId
    local authorName = data.author_name or 'Unknown'

    exports.vbrp_discordapi:SendToRelay({
        title = 'New Admin Report',
        description = ('Report #%s filed by **%s**'):format(tostring(chatId), authorName),
        color = 3447003, -- blue
        fields = {
            { name = 'Report ID', value = tostring(chatId), inline = true },
            { name = 'Author', value = authorName, inline = true },
        },
    })
end)

AddEventHandler('luxu_admin:server:player_banned', function(data)
    local playerName = data.playerName or 'Unknown'
    local reason = data.reason or 'No reason provided'
    local staffName = data.staffName or 'Console/System'

    exports.vbrp_discordapi:SendToRelay({
        title = 'Player Banned',
        color = 15158332, -- red
        fields = {
            { name = 'Player', value = playerName, inline = true },
            { name = 'Banned By', value = staffName, inline = true },
            { name = 'Reason', value = reason, inline = false },
        },
    })
end)
