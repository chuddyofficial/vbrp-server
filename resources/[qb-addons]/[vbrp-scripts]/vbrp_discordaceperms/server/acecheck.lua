-- /acecheck [server id]: shows the effective VBRP permission groups of a player.
-- Usable by anyone holding the node vbrp.staff.debug (or the server console). It prints no tokens, ids of other
-- accounts, or credentials: only group names, the QBCore level, and which permission nodes are active.

local function reply(src, lines)
    if src == 0 then
        for _, l in ipairs(lines) do print(('^5[acecheck]^7 %s'):format(l)) end
        return
    end
    for _, l in ipairs(lines) do
        TriggerClientEvent('chat:addMessage', src, { color = { 255, 79, 158 }, multiline = true, args = { 'VBRP', l } })
    end
end

-- flat marker ACE for a group: vbrp.admin.senior -> vbrp_grp_admin_senior (see permissions.cfg)
local function markerOf(group)
    return 'vbrp_grp_' .. group:gsub('^vbrp%.', ''):gsub('%.', '_')
end

local function qbLevel(target)
    local ok, QBCore = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if not ok or not QBCore then return 'unknown (qb-core not available)' end
    local perms = QBCore.Functions.GetPermission(target) or {}
    local order = { 'god', 'admin', 'mod' }
    local found = {}
    for _, p in ipairs(order) do if perms[p] then found[#found + 1] = p end end
    return #found > 0 and table.concat(found, ', ') or 'user'
end

RegisterCommand('acecheck', function(source, args)
    local src = source
    if src ~= 0 and not IsPlayerAceAllowed(tostring(src), 'vbrp.staff.debug') then
        return reply(src, { 'You do not have access to /acecheck.' })
    end

    local target = tonumber(args[1]) or src
    if target == 0 or not GetPlayerName(target) then
        return reply(src, { 'Usage: acecheck <server id>' })
    end

    local seen, groups = {}, {}
    for _, rank in ipairs(Config.Ranks) do
        if not seen[rank.group] then
            seen[rank.group] = true
            if IsPlayerAceAllowed(tostring(target), markerOf(rank.group)) then groups[#groups + 1] = rank.group end
        end
    end
    table.sort(groups)

    local nodes = {}
    for _, node in ipairs(Config.CheckNodes or {}) do
        if IsPlayerAceAllowed(tostring(target), node) then nodes[#nodes + 1] = node:gsub('^vbrp%.', '') end
    end

    local discordId = nil
    for _, identifier in ipairs(GetPlayerIdentifiers(target) or {}) do
        local id = identifier:match('^discord:(%d+)$')
        if id then discordId = id break end
    end

    local function show(discordStatus, matched)
        local lines = {
            ('VBRP Permission Check - #%s %s'):format(tostring(target), GetPlayerName(target)),
            ('Discord: %s'):format(discordStatus),
        }
        if matched and #matched > 0 then lines[#lines + 1] = ('Discord roles matched: %s'):format(table.concat(matched, ', ')) end
        lines[#lines + 1] = ('ACE groups: %s'):format(#groups > 0 and table.concat(groups, ', ') or 'none')
        lines[#lines + 1] = ('QBCore permission: %s'):format(qbLevel(target))
        lines[#lines + 1] = ('Active nodes: %s'):format(#nodes > 0 and table.concat(nodes, ', ') or 'none')
        reply(src, lines)
    end

    if not discordId then return show('NO Discord identifier (open the Discord desktop app, then restart FiveM). Permissions come only from fixed identifiers') end
    if not exports.vbrp_discordapi:IsBotReady() then return show('bot NOT ready (token or guild id missing)') end

    -- is this Discord id linked to THIS player's Cfx.re account? (staff roles are only applied when it is)
    local function linkState(cb)
        if not Config.RequireVerifiedLink then return cb('not required') end
        local license = GetPlayerIdentifierByType(target, 'license2') or GetPlayerIdentifierByType(target, 'license')
        local fivem = GetPlayerIdentifierByType(target, 'fivem')
        local okCall = pcall(function()
            exports.oxmysql:single('SELECT license, fivem FROM vbrp_staff_links WHERE discord_id = ?', { discordId }, function(row)
                if not row then return cb('not linked yet (links on the next sync)') end
                local same = (row.license and license and row.license == license) or (row.fivem and fivem and row.fivem == fivem)
                cb(same and 'linked to this account' or 'LINKED TO A DIFFERENT ACCOUNT (staff roles refused)')
            end)
        end)
        if not okCall then cb('could not read the link table') end
    end

    exports.vbrp_discordapi:GetGuildMember(discordId, function(member)
        if not member then return show('lookup FAILED (not in the Discord server, or the bot cannot read it: see the [vbrp_discordapi] console line)') end
        linkState(function(state)
            local matched, seenRole = {}, {}
            for _, roleId in ipairs(member.roles or {}) do
                for _, rank in ipairs(Config.Ranks) do
                    if rank.roleId == tostring(roleId) and not seenRole[rank.label] then
                        seenRole[rank.label] = true
                        matched[#matched + 1] = rank.label
                    end
                end
            end
            show(('verified with Discord. Account link: %s. Roles seen on Discord: %d'):format(state, #(member.roles or {})), matched)
        end)
    end, true)
end, false)
