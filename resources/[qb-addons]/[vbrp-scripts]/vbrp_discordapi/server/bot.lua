-- Thin wrapper around Discord's REST API for bot-authenticated requests.
-- No external HTTP library needed -- FXServer's PerformHttpRequest handles this natively.

local DISCORD_API = 'https://discord.com/api/v10'

local function botReady()
    return Config.BotToken ~= '' and Config.GuildId ~= ''
end

if not botReady() then
    print('^3[vbrp_discordapi]^7 Bot token or guild ID not set -- Discord API calls will no-op. '
        .. 'Set `vbrp_discord_bot_token` and `vbrp_discord_guild_id` convars in server.cfg.')
end

-- Generic authenticated request wrapper. Returns (ok, statusCode, decodedBodyOrNil).
local function discordRequest(method, path, body, cb)
    if not botReady() then return cb(false, 0, nil) end

    local headers = {
        ['Authorization'] = 'Bot ' .. Config.BotToken,
        ['Content-Type'] = 'application/json',
    }

    PerformHttpRequest(DISCORD_API .. path, function(statusCode, responseText, _)
        if statusCode == 200 or statusCode == 204 then
            local decoded = nil
            if responseText and responseText ~= '' then
                local ok, result = pcall(json.decode, responseText)
                if ok then decoded = result end
            end
            return cb(true, statusCode, decoded)
        end

        if statusCode == 429 then
            print(('^3[vbrp_discordapi]^7 Discord rate limit hit on %s'):format(path))
        end

        cb(false, statusCode, nil)
    end, method, body and json.encode(body) or '', headers)
end

-- ---------- Identifier helpers ----------

-- Pulls the discord:XXXXXXXXXXXXXXXXXX identifier off a connected player, if present.
local function getDiscordId(source)
    for _, identifier in ipairs(GetPlayerIdentifiers(source) or {}) do
        local discordId = identifier:match('^discord:(%d+)$')
        if discordId then return discordId end
    end
    return nil
end
exports('GetDiscordId', getDiscordId)

-- ---------- Guild member / role lookups (cached) ----------

-- discordId -> { roles = {...}, nick = string, fetchedAt = ms }
local memberCache = {}

--- Fetches guild-member data for a Discord user ID, using the cache when fresh.
--- cb(member) is called with nil if the lookup failed or the user isn't in the guild.
local function getGuildMember(discordId, cb, forceRefresh)
    if not discordId then return cb(nil) end

    local cached = memberCache[discordId]
    if not forceRefresh and cached and (GetGameTimer() - cached.fetchedAt) < Config.RoleCacheMs then
        return cb(cached)
    end

    discordRequest('GET', ('/guilds/%s/members/%s'):format(Config.GuildId, discordId), nil, function(ok, status, body)
        if not ok or not body then
            -- say WHY (never prints the token): 401 bad token, 403 bot lacks access, 404 user not in the guild, 429 rate limited
            local hint = ({
                [401] = 'bot token is wrong or was reset',
                [403] = 'the bot has no access to this server/member (check the bot role and the Server Members intent)',
                [404] = 'that Discord account is not a member of the guild (or the guild id is wrong)',
                [429] = 'rate limited by Discord',
                [0]   = 'bot token or guild id not set',
            })[status] or 'unexpected response'
            print(('^3[vbrp_discordapi]^7 member lookup for Discord %s failed: HTTP %s (%s)'):format(tostring(discordId), tostring(status), hint))
            return cb(nil)
        end

        local member = {
            roles = body.roles or {},
            nick = body.nick or (body.user and body.user.username) or nil,
            fetchedAt = GetGameTimer(),
        }
        memberCache[discordId] = member
        cb(member)
    end)
end
exports('GetGuildMember', getGuildMember)

--- Convenience: cb(roleIdArray) for a connected player's source.
local function getPlayerRoles(source, cb, forceRefresh)
    local discordId = getDiscordId(source)
    if not discordId then return cb({}) end

    getGuildMember(discordId, function(member)
        cb(member and member.roles or {})
    end, forceRefresh)
end
exports('GetPlayerDiscordRoles', getPlayerRoles)

--- Convenience: cb(bool) whether a connected player currently holds the given role ID.
local function playerHasRole(source, roleId, cb, forceRefresh)
    getPlayerRoles(source, function(roles)
        for _, r in ipairs(roles) do
            if r == roleId then return cb(true) end
        end
        cb(false)
    end, forceRefresh)
end
exports('PlayerHasDiscordRole', playerHasRole)

--- Clears a specific player's cached membership (call after you know their roles changed,
--- e.g. right after assignRole/removeRole below, so the next check sees fresh data).
local function invalidateCache(discordId)
    memberCache[discordId] = nil
end
exports('InvalidateDiscordCache', invalidateCache)

-- ---------- Role mutation (bot must have Manage Roles + a higher position than the target role) ----------

--- cb(success: bool)
local function assignRole(discordId, roleId, cb)
    cb = cb or function() end
    if not discordId or not roleId then return cb(false) end

    discordRequest('PUT', ('/guilds/%s/members/%s/roles/%s'):format(Config.GuildId, discordId, roleId), nil, function(ok)
        if ok then invalidateCache(discordId) end
        cb(ok)
    end)
end
exports('AssignDiscordRole', assignRole)

--- cb(success: bool)
local function removeRole(discordId, roleId, cb)
    cb = cb or function() end
    if not discordId or not roleId then return cb(false) end

    discordRequest('DELETE', ('/guilds/%s/members/%s/roles/%s'):format(Config.GuildId, discordId, roleId), nil, function(ok)
        if ok then invalidateCache(discordId) end
        cb(ok)
    end)
end
exports('RemoveDiscordRole', removeRole)

exports('IsBotReady', botReady)
