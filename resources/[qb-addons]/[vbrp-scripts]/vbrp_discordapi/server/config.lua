Config = {}

-- Bot token: set in server.cfg as `set vbrp_discord_bot_token "your-bot-token-here"`.
-- Never hardcode the token in this file -- it would ship with the resource if shared/backed up.
Config.BotToken = GetConvar('vbrp_discord_bot_token', '')

-- Your Discord server's guild ID: set in server.cfg as `set vbrp_discord_guild_id "123456789012345678"`.
Config.GuildId = GetConvar('vbrp_discord_guild_id', '')

-- Optional webhook for general bot-relayed messages (separate from discord-logs' own webhooks).
-- Set in server.cfg as `set vbrp_discord_relay_webhook "https://discord.com/api/webhooks/..."`.
Config.RelayWebhook = GetConvar('vbrp_discord_relay_webhook', '')

-- How long (ms) a player's looked-up roles are cached before a repeat lookup hits the API again.
-- Discord's REST API is rate-limited; role membership rarely changes second-to-second.
Config.RoleCacheMs = 5 * 60 * 1000

-- Forward Luxu Admin's documented hook events (config/hooks/server.lua in luxu_admin) to Discord.
-- Requires Config.RelayWebhook to be set. See server/luxu_hooks.lua.
Config.ForwardLuxuEvents = true
