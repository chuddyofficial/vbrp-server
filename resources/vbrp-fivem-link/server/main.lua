-- vbrp-fivem-link: /link <code> connects a QBCore character to the player's Discord account through Account Manager.
local QBCore = exports['qb-core']:GetCoreObject()

local pending = {}        -- [source] = true while a request is in flight
local lastAttempt = {}    -- [source] = GetGameTimer() of the last attempt

local function notify(source, message, kind)
    TriggerClientEvent('QBCore:Notify', source, message, kind or 'primary', 8000)
end

local function secret()
    if type(Config.ApiSecret) == 'string' and Config.ApiSecret ~= '' then return Config.ApiSecret end
    return GetConvar(Config.SecretConvar, '')
end

local function apiUrl(path)
    return (Config.ApiUrl:gsub('/+$', '')) .. path
end

local function log(text)
    print(('[vbrp-fivem-link] %s'):format(text))
end

CreateThread(function()
    Wait(2000)
    if secret() == '' then
        log(('^1The API secret is empty. Put it in vbrp-fivem-link/config.lua (Config.ApiSecret).^7'):format(Config.SecretConvar, Config.SecretConvar))
    end
end)

local MESSAGES = {
    not_found = "That code doesn't exist. Get a new one with /link in Discord or at " .. Config.PortalUrl .. '.',
    expired = 'That code has expired. Get a new one.',
    already_used = 'That code has already been used. Get a new one.',
    citizen_already_linked = 'This character is already linked to a different Discord account. Ask staff for help.',
}
local UNAVAILABLE = 'Linking is unavailable right now, please try again later.'

local function performLink(source, code)
    local Player = QBCore.Functions.GetPlayer(source)
    -- the character comes from the server's own player data, never from anything the client sends
    local citizenId = Player and Player.PlayerData and Player.PlayerData.citizenid
    if not citizenId then
        return notify(source, 'Your character is not fully loaded yet. Try again in a moment.', 'error')
    end

    local key = secret()
    if key == '' then
        log('/link used but the secret convar is empty')
        return notify(source, UNAVAILABLE, 'error')
    end

    pending[source] = true
    local finished = false

    -- PerformHttpRequest has no timeout of its own: stop waiting after a while, but never decide the outcome twice
    SetTimeout(Config.RequestTimeoutMs, function()
        if finished then return end
        finished = true
        pending[source] = nil
        log(('request for %s timed out after %d ms'):format(citizenId, Config.RequestTimeoutMs))
        notify(source, 'Linking is taking longer than expected. If you get a Discord message you are linked, otherwise try again.', 'error')
    end)

    PerformHttpRequest(apiUrl('/link/confirm'), function(statusCode, responseBody)
        if finished then return end
        finished = true
        pending[source] = nil

        local ok, body = pcall(json.decode, responseBody or '')
        if not ok or type(body) ~= 'table' then body = {} end

        if statusCode == 200 and body.ok == true then
            return notify(source, 'Character linked to your Discord! Check your DMs.', 'success')
        end

        if statusCode == 409 and MESSAGES[body.reason] then
            return notify(source, MESSAGES[body.reason], 'error')
        end

        -- everything else is a server or network problem, not the player's fault: say so and log the details for staff
        log(('link failed for %s: HTTP %s, reason=%s, error=%s'):format(citizenId, tostring(statusCode), tostring(body.reason), tostring(body.error)))
        notify(source, UNAVAILABLE, 'error')
    end, 'POST', json.encode({ code = code, citizenId = citizenId }), {
        ['Content-Type'] = 'application/json',
        ['X-Account-Manager-Secret'] = key,
    })
end

QBCore.Commands.Add('link', 'Link your character to your Discord account (get a code at ' .. Config.PortalUrl .. ' or with /link in Discord)', {
    { name = 'code', help = '6-digit code from Discord /link or ' .. Config.PortalUrl .. '/account' },
}, false, function(source, args)
    local usage = 'Usage: /link <6-digit code>. Get a code with /link in Discord or at ' .. Config.PortalUrl .. '/account'
    local code = tostring(args[1] or ''):gsub('%s+', '')
    if not code:match('^%d%d%d%d%d%d$') then
        return notify(source, usage, 'error')
    end

    if pending[source] then
        return notify(source, 'A link request is already in progress.', 'error')
    end
    local now = GetGameTimer()
    if lastAttempt[source] and now - lastAttempt[source] < Config.AttemptCooldownMs then
        return notify(source, 'Please wait a few seconds before trying again.', 'error')
    end
    lastAttempt[source] = now

    performLink(source, code)
end)

-- Staff: who is this character linked to?  /linkinfo <server id>
QBCore.Commands.Add('linkinfo', 'Show which Discord account a character is linked to (staff)', {
    { name = 'id', help = 'Server ID of the player' },
}, true, function(source, args)
    local target = QBCore.Functions.GetPlayer(tonumber(args[1]) or -1)
    if not target then return notify(source, 'Player not online.', 'error') end
    local citizenId = target.PlayerData.citizenid
    if not citizenId or not citizenId:match('^[%w]+$') then return notify(source, 'That character has no valid id.', 'error') end
    local key = secret()
    if key == '' then return notify(source, 'The secret convar is not set.', 'error') end

    PerformHttpRequest(apiUrl('/link/by-citizen/' .. citizenId), function(statusCode, responseBody)
        local ok, body = pcall(json.decode, responseBody or '')
        if not ok or type(body) ~= 'table' then body = {} end
        if statusCode == 200 and body.linked then
            notify(source, ('%s is linked to Discord %s (since %s).'):format(citizenId, tostring(body.discordId), tostring(body.linkedAt or '?')), 'success')
        elseif statusCode == 404 then
            notify(source, ('%s is not linked to a Discord account.'):format(citizenId), 'primary')
        else
            log(('linkinfo failed: HTTP %s'):format(tostring(statusCode)))
            notify(source, 'The link service is unavailable right now.', 'error')
        end
    end, 'GET', '', { ['X-Account-Manager-Secret'] = key })
end, Config.StaffPermission)

AddEventHandler('playerDropped', function()
    pending[source] = nil
    lastAttempt[source] = nil
end)
