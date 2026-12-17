Config = {}

-- ---------------------------------------------------------------------------------------------
-- API
-- ---------------------------------------------------------------------------------------------
-- The key is NEVER stored in this resource. Put it in a server convar, server-side only ("set", not "setr"):
--     set vbrp_ai_key "your-key-here"
-- Best kept in its own file that is not shared or uploaded anywhere, then loaded from server.cfg with:
--     exec secrets.cfg
Config.ApiKeyConvar = 'vbrp_ai_key'

-- Optional Discord alerts for staff, also convars so no URL lives in this file:
--     set vbrp_ai_mod_webhook "https://discord.com/api/webhooks/..."
Config.ModWebhookConvar = 'vbrp_ai_mod_webhook'

Config.Model = 'claude-opus-5-5'
-- Thinking depth for this model. 'low' keeps answers quick and cheap. Set to nil if you switch Config.Model
-- to a model that does not accept it (for example claude-haiku-4-5), which is the cheapest option.
Config.Effort = 'low'
-- Asks the API to fall back automatically if the model declines a request. Turned off by the script by itself if the API rejects it.
Config.UseFallbacks = true

Config.HelpMaxTokens = 1500       -- includes the model's thinking, so keep this generous
Config.ModerationMaxTokens = 1200

-- ---------------------------------------------------------------------------------------------
-- Cost and abuse limits (a free-text chat bot must have these)
-- ---------------------------------------------------------------------------------------------
Config.PlayerCooldownSeconds = 20   -- per player, between help requests
Config.MaxCallsPerMinute = 20       -- whole server, all features
Config.MaxCallsPerHour = 300        -- whole server; the assistant pauses itself when this is reached
Config.MaxInFlight = 4              -- requests waiting on the API at once
Config.MaxQuestionLength = 250      -- longer messages are cut
Config.DedupeSeconds = 120          -- the same question from the same player is answered once per window

-- ---------------------------------------------------------------------------------------------
-- Help assistant
-- ---------------------------------------------------------------------------------------------
Config.Assistant = {
    enabled = true,
    name = 'VBRP Assistant',
    command = 'ask',                 -- /ask <question>, always works
    autoAnswer = true,               -- also answer plain chat messages that look like "how do I ...?" questions
    replyMethod = 'chat',            -- 'chat' | 'notify' | 'both'
    color = { 110, 168, 254 },
}

-- ---------------------------------------------------------------------------------------------
-- Moderation helper. It only warns the player privately and alerts staff. It never kicks, mutes or bans.
-- ---------------------------------------------------------------------------------------------
Config.Moderation = {
    enabled = true,
    useAI = true,                    -- ask the AI to confirm a message the local checks flagged (cuts false alarms)
    aiReviewEverything = false,      -- true sends EVERY chat message to the API. Expensive, and sends all chat to a third party.
    warnPlayer = true,
    alertStaff = true,
    keepFlagDays = 30,

    -- Local checks (no API call). Whole words, lower case. Owners fill this in; nothing is pre-loaded.
    watchWords = {},

    spamMessages = 6,                -- this many messages ...
    spamWindowSeconds = 10,          -- ... inside this window counts as spam
    repeatMessages = 3,              -- the same message this many times in 30 seconds
    capsMinLetters = 15,
    capsRatio = 0.75,
    flagLinks = true,

    -- Who counts as staff for alerts and for /aiflags, /aistatus, /aitoggle (qb-core permission names)
    staffPermissions = { 'admin', 'god', 'mod' },
}

-- Text shown to a player when they are warned. Fixed text, never model-written, so a crafted message cannot steer it.
Config.WarningText = {
    spam = 'Please slow down. Repeated or flooded messages are not allowed in chat.',
    caps = 'Please avoid typing in all capitals.',
    advertising = 'Please do not post links or advertise in chat.',
    harassment_hate = 'That message broke the chat rules. Harassment and hate speech are not allowed.',
    threats = 'That message broke the chat rules. Real threats are not allowed.',
    sexual = 'That message broke the chat rules. Keep chat appropriate.',
    doxxing = 'That message broke the chat rules. Do not share personal information.',
    watchword = 'That message broke the chat rules. Please keep chat respectful.',
    other = 'That message broke the chat rules. Please keep chat respectful.',
}
