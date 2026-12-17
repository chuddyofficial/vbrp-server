-- Syncs a player's Discord roles to VBRP ACE groups (see config/ranks.lua; what each group may do is in permissions.cfg).
--
-- How it works: FXServer has no "set principal" export, so groups are applied with the same console commands
-- permissions.cfg uses: add_principal / remove_principal. The principal for a player is  identifier.discord:<id>
-- (NOT just  discord:<id>, which is only the identifier string and names no principal at all).
--
-- A player gets EVERY group whose role they hold. The sync never demotes anyone because of a failed Discord lookup:
-- it only removes a group when Discord answered and the role is really gone.

local MANAGED = {}      -- set of every group this resource manages
local BY_ROLE = {}      -- roleId -> { rank, rank, ... }
local LABEL = {}        -- group -> label of the first rank that defines it
local applied = {}      -- source -> { [group] = true } groups currently granted by this resource

for _, rank in ipairs(Config.Ranks) do
    MANAGED[rank.group] = true
    LABEL[rank.group] = LABEL[rank.group] or rank.label
    BY_ROLE[rank.roleId] = BY_ROLE[rank.roleId] or {}
    BY_ROLE[rank.roleId][#BY_ROLE[rank.roleId] + 1] = rank
end

local function log(color, msg, ...)
    print(('^%s[vbrp_discordaceperms]^7 %s'):format(color, msg:format(...)))
end

CreateThread(function()
    Wait(2000)
    local dup = {}
    for roleId, ranks in pairs(BY_ROLE) do
        if #ranks > 1 then
            local names = {}
            for _, r in ipairs(ranks) do names[#names + 1] = r.label end
            dup[#dup + 1] = ('%s -> %s'):format(roleId, table.concat(names, ' + '))
        end
    end
    if #dup > 0 then log(3, 'role id used by more than one rank (applies all of them): %s', table.concat(dup, '; ')) end
end)

local function discordParts(source)
    for _, identifier in ipairs(GetPlayerIdentifiers(source) or {}) do
        local id = identifier:match('^discord:(%d+)$')
        if id then return id, 'identifier.discord:' .. id end
    end
    return nil, nil
end

local function groupsForRoles(roles)
    local want = {}
    for _, roleId in ipairs(roles or {}) do
        local ranks = BY_ROLE[tostring(roleId)]
        if ranks then
            for _, rank in ipairs(ranks) do want[rank.group] = true end
        end
    end
    return want
end

local function apply(source, discordId, principal, roles)
    local want = groupsForRoles(roles)
    local keep = Config.BreakGlassDiscord and Config.BreakGlassDiscord[discordId]
    local mine = applied[source] or {}
    applied[source] = mine

    local added, removed = {}, {}
    for group in pairs(want) do
        if not mine[group] then
            ExecuteCommand(('add_principal %s %s'):format(principal, group))
            mine[group] = true
            added[#added + 1] = group
        end
    end

    if Config.RevokeOnMismatch and not keep then
        for group in pairs(MANAGED) do
            if not want[group] then
                -- remove_principal is idempotent; this also clears anything left from an older run of this resource
                ExecuteCommand(('remove_principal %s %s'):format(principal, group))
                if mine[group] then removed[#removed + 1] = group end
                mine[group] = nil
            end
        end
    end

    if #added > 0 then log(2, '#%s %s: + %s', tostring(source), principal, table.concat(added, ', ')) end
    if #removed > 0 then log(3, '#%s %s: - %s', tostring(source), principal, table.concat(removed, ', ')) end
    return want
end

-- ---------------------------------------------------------------------------------------------------------------
-- Verified Discord link. The `discord:` identifier is reported by the player's own client, so on its own it can
-- be faked: anyone who knows a staff member's Discord id could present it. Staff roles are therefore only applied
-- when the Discord id is tied to the player's Cfx.re identity (license / fivem), which the client can not fake.
-- First sight of a Discord id links it (Config.AutoLinkFirstSeen); after that a different license is refused.
-- ---------------------------------------------------------------------------------------------------------------
local function cfxIdentity(source)
    local license = GetPlayerIdentifierByType(source, 'license2') or GetPlayerIdentifierByType(source, 'license')
    local fivem = GetPlayerIdentifierByType(source, 'fivem')
    return license, fivem
end

CreateThread(function()
    if not Config.RequireVerifiedLink then return end
    Wait(1500)
    pcall(function()
        exports.oxmysql:execute([[
            CREATE TABLE IF NOT EXISTS `vbrp_staff_links` (
              `discord_id` VARCHAR(32) NOT NULL,
              `license` VARCHAR(80) NULL,
              `fivem` VARCHAR(40) NULL,
              `linked_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
              `last_seen` DATETIME NULL,
              PRIMARY KEY (`discord_id`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
        ]], {})
    end)
end)

--- cb(state) with state = 'ok' | 'denied' | 'error'
local function verifyLink(source, discordId, cb)
    if not Config.RequireVerifiedLink or (Config.BreakGlassDiscord and Config.BreakGlassDiscord[discordId]) then
        return cb('ok')
    end
    local license, fivem = cfxIdentity(source)
    if not license and not fivem then
        log(3, '#%s has no license/fivem identifier, staff roles not applied', tostring(source))
        return cb('denied')
    end

    local okCall = pcall(function()
        exports.oxmysql:single('SELECT license, fivem FROM vbrp_staff_links WHERE discord_id = ?', { discordId }, function(row)
            if not row then
                if not Config.AutoLinkFirstSeen then
                    log(3, 'Discord %s is not linked to a Cfx.re account yet (run: stafflink %s <server id>); staff roles not applied', discordId, discordId)
                    return cb('denied')
                end
                exports.oxmysql:insert('INSERT INTO vbrp_staff_links (discord_id, license, fivem, last_seen) VALUES (?, ?, ?, NOW())',
                    { discordId, license, fivem }, function(id)
                        if id == nil then return cb('error') end
                        log(2, 'linked Discord %s to this player (license/fivem recorded)', discordId)
                        cb('ok')
                    end)
                return
            end
            local same = (row.license and license and row.license == license) or (row.fivem and fivem and row.fivem == fivem)
            if same then
                exports.oxmysql:update('UPDATE vbrp_staff_links SET last_seen = NOW() WHERE discord_id = ?', { discordId })
                return cb('ok')
            end
            log(1, 'WARNING: Discord %s is linked to a DIFFERENT Cfx.re account than player #%s. Possible spoofed Discord identifier. Staff roles NOT applied. (Staff who changed PC/account: run unlinkstaff %s)', discordId, tostring(source), discordId)
            cb('denied')
        end)
    end)
    if not okCall then cb('error') end
end

--- Looks up the player's roles and applies them. cb(ok, groupsSet, reason). ok=false when Discord (or the link
--- check) could not answer; the player's current groups are then left exactly as they are.
local function sync(source, cb)
    local discordId, principal = discordParts(source)
    if not discordId then return cb and cb(false, nil, 'no_discord') end
    if not exports.vbrp_discordapi:IsBotReady() then return cb and cb(false, nil, 'bot_not_ready') end

    exports.vbrp_discordapi:GetGuildMember(discordId, function(member)
        if not member then return cb and cb(false, nil, 'lookup_failed') end
        verifyLink(source, discordId, function(state)
            if state == 'error' then return cb and cb(false, nil, 'link_check_failed') end
            local roles = member.roles
            if state == 'denied' then roles = {} end -- unverified link: no staff groups at all
            local want = apply(source, discordId, principal, roles)
            local function finish() if cb then cb(true, want, state == 'denied' and 'link_denied' or nil) end end
            if VBRP_LuxuLink then VBRP_LuxuLink(source, discordId, want, finish) else finish() end
        end)
    end, true)
end

-- console / owner commands to manage links
RegisterCommand('unlinkstaff', function(source, args)
    if source ~= 0 then return end -- console only
    local discordId = tostring(args[1] or ''):match('^%d+$')
    if not discordId then return log(1, 'Usage: unlinkstaff <discord user id>') end
    exports.oxmysql:update('DELETE FROM vbrp_staff_links WHERE discord_id = ?', { discordId }, function(n)
        log(2, 'unlinked Discord %s (%s row). The next time that account connects it links again.', discordId, tostring(n or 0))
    end)
end, true)

RegisterCommand('stafflink', function(source, args)
    if source ~= 0 then return end -- console only
    local discordId = tostring(args[1] or ''):match('^%d+$')
    local target = tonumber(args[2])
    if not discordId or not target or not GetPlayerName(target) then return log(1, 'Usage: stafflink <discord user id> <server id>') end
    local license, fivem = cfxIdentity(target)
    exports.oxmysql:execute('REPLACE INTO vbrp_staff_links (discord_id, license, fivem, last_seen) VALUES (?, ?, ?, NOW())',
        { discordId, license, fivem }, function() log(2, 'linked Discord %s to player #%s', discordId, tostring(target)) end)
end, true)

AddEventHandler('playerConnecting', function(_, _, deferrals)
    local source = source
    deferrals.defer()

    local finished = false
    local function done()
        if finished then return end
        finished = true
        deferrals.done()
    end

    -- identifiers are not always populated on the very first tick
    local found
    for _ = 1, 10 do
        Wait(50)
        if discordParts(source) then found = true break end
    end
    if not found then
        log(3, 'player #%s has no Discord identifier (the Discord desktop app must be open when FiveM starts); no staff roles applied', tostring(source))
        return done()
    end

    SetTimeout((Config.ConnectTimeoutSeconds or 6) * 1000, done)
    sync(source, function(ok, _, reason)
        if not ok then
            if reason == 'lookup_failed' then
                log(3, 'Discord lookup failed for connecting player #%s (not in the Discord server, or the bot could not read it: see the [vbrp_discordapi] line above); permissions left unchanged', tostring(source))
            elseif reason == 'bot_not_ready' then
                log(1, 'Discord bot is NOT ready, staff roles not applied for #%s. Check vbrp_discord_bot_token / vbrp_discord_guild_id', tostring(source))
            elseif reason == 'link_check_failed' then
                log(1, 'staff link check failed for #%s (is oxmysql running? is the table vbrp_staff_links creatable?)', tostring(source))
            end
        end
        done()
    end)
end)

AddEventHandler('playerDropped', function()
    local source = source
    local discordId, principal = discordParts(source)
    applied[source] = nil
    if not discordId or not Config.RevokeOnMismatch then return end
    if Config.BreakGlassDiscord and Config.BreakGlassDiscord[discordId] then return end
    -- do not leave staff principals attached to an identifier while the player is offline
    for group in pairs(MANAGED) do
        ExecuteCommand(('remove_principal %s %s'):format(principal, group))
    end
end)

-- periodic re-check so adding/removing a Discord role takes effect without reconnecting
CreateThread(function()
    local minutes = tonumber(Config.RefreshMinutes) or 0
    if minutes <= 0 then return end
    Wait(60000)
    while true do
        for _, id in ipairs(GetPlayers()) do
            local source = tonumber(id)
            if source and discordParts(source) then sync(source) end
            Wait(1500) -- stay well inside Discord's rate limits
        end
        Wait(minutes * 60000)
    end
end)

--- manual re-sync (exported for other resources). cb(ok, groupsSet, reason)
local function refreshPlayerAce(source, cb)
    local discordId = discordParts(source)
    if not discordId then if cb then cb(false, nil, 'no_discord') end return false end
    sync(source, cb)
    return true
end
exports('RefreshPlayerAce', refreshPlayerAce)

--- group set a player is currently holding from Discord (used by /acecheck)
exports('GetManagedGroups', function(source)
    local out = {}
    for group in pairs(applied[source] or {}) do out[#out + 1] = group end
    table.sort(out)
    return out
end)

--- label for a group, for display
exports('GetGroupLabel', function(group) return LABEL[group] end)

RegisterCommand('refreshace', function(source, args)
    if source ~= 0 and not IsPlayerAceAllowed(tostring(source), 'vbrp.staff.player.manage') then return end
    local target = tonumber(args[1])
    if not target then
        log(1, 'Usage: refreshace <server id>')
        return
    end
    if not refreshPlayerAce(target, function(ok, _, reason)
        if ok then log(2, 're-synced #%s', tostring(target)) else log(3, 'could not re-sync #%s (%s)', tostring(target), tostring(reason)) end
    end) then
        log(3, 'player #%s has no Discord identifier', tostring(target))
    end
end, true)
