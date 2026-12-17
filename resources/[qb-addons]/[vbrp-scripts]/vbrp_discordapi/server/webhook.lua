-- Minimal webhook sender for this resource's own relay channel. Mirrors the queue/retry
-- pattern already proven in discord-logs/server/discord.lua, kept independent here so
-- vbrp_discordapi has no hard dependency on discord-logs being installed.

local queue = {}
local isProcessing = false

local function process()
    if #queue == 0 then
        isProcessing = false
        return
    end
    isProcessing = true

    local item = table.remove(queue, 1)
    local payload = {
        username = 'VBRP Discord API',
        embeds = { item.embed },
    }

    PerformHttpRequest(item.webhook, function(statusCode, responseText)
        if statusCode == 429 then
            local retryAfter = 5000
            if responseText and responseText ~= '' then
                local ok, data = pcall(json.decode, responseText)
                if ok and data and data.retry_after then
                    retryAfter = math.floor((tonumber(data.retry_after) or 5) * 1000)
                end
            end
            SetTimeout(retryAfter, function()
                table.insert(queue, 1, item)
                process()
            end)
            return
        end

        SetTimeout(250, process)
    end, 'POST', json.encode(payload), { ['Content-Type'] = 'application/json' })
end

--- Sends an embed to Config.RelayWebhook. embed = { title, description, color, fields }
local function sendToRelay(embed)
    if not Config.RelayWebhook or Config.RelayWebhook == '' then return end

    embed.footer = embed.footer or { text = 'vbrp_discordapi' }
    embed.timestamp = embed.timestamp or os.date('!%Y-%m-%dT%H:%M:%SZ')

    queue[#queue + 1] = { webhook = Config.RelayWebhook, embed = embed }
    if not isProcessing then process() end
end
exports('SendToRelay', sendToRelay)
