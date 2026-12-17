-- Bridge to luxu_admin (see config/luxu.lua for the why).
--   1. creates / tops up the luxu staff groups (permissions, ACE command access, hierarchy) from Config.Luxu.Groups
--   2. links a connecting player to the strongest matching luxu group, using the VBRP ACE groups sync.lua works out
-- Skipped entirely when Config.Luxu.Enabled is false. Nothing secret is ever printed.

local LUXU = Config.Luxu

local function log(color, msg, ...)
    print(('^%s[vbrp_discordaceperms/luxu]^7 %s'):format(color, msg:format(...)))
end

local function aceList(g)
    if type(g.ace) == 'table' then return g.ace end
    return { g.ace }
end

local function await(fn, sql, params)
    local p = promise.new()
    exports.oxmysql[fn](exports.oxmysql, sql, params or {}, function(r) p:resolve(r) end)
    return Citizen.Await(p)
end
local function query(sql, params) return await('query', sql, params) end
local function exec(sql, params) return await('update', sql, params) end
local function insert(sql, params) return await('insert', sql, params) end

-- ---------------------------------------------------------------------------------------------------------------
-- 1. groups
-- ---------------------------------------------------------------------------------------------------------------

-- which luxu chat commands a group needs ACE access to (luxu gives the group's principal command.<name>)
local COMMAND_RULES = {
    { 'staffmenu' }, { 'luxu' }, { 'staff' },
    { 'noclip', 'self.noclip' },
    { 'spectate', 'player.spectate' },
    { 'tpm', 'self.teleport' }, { 'tp', 'self.teleport' }, { 'back', 'self.teleport' },
    { 'bring', 'player.teleport' },
    { 'ban', 'player.ban' },
    { 'jail', 'player.jail' },
    { 'admincar', 'self.give_vehicle', 'vehicles.give' },
}

local function commandsFor(perms, all)
    local have = {}
    for _, id in ipairs(perms) do have[id] = true end
    local out = {}
    for _, rule in ipairs(COMMAND_RULES) do
        local ok = all or rule[2] == nil
        for i = 2, #rule do if have[rule[i]] then ok = true end end
        if ok then out[#out + 1] = rule[1] end
    end
    return out
end

local function union(a, b)
    local out, seen = {}, {}
    for _, list in ipairs({ a or {}, b or {} }) do
        for _, v in ipairs(list) do
            if not seen[v] then seen[v] = true out[#out + 1] = v end
        end
    end
    return out
end

local function decode(raw, fallback)
    if type(raw) ~= 'string' or raw == '' then return fallback end
    local ok, v = pcall(json.decode, raw)
    if ok and type(v) == 'table' then return v end
    return fallback
end

local function knownPermissions()
    local raw = LoadResourceFile('luxu_admin', 'config/permissions.json')
    local data = decode(raw, nil)
    if not data or type(data.system) ~= 'table' then return nil end
    local list, set = {}, {}
    for id in pairs(data.system) do list[#list + 1] = id set[id] = true end
    table.sort(list)
    return list, set
end

local function tableExists(name)
    local rows = query('SELECT 1 AS x FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? LIMIT 1', { name })
    return rows and rows[1] ~= nil
end

local function seedGroups()
    local all, known = knownPermissions()
    if not all then return log(1, 'could not read luxu_admin/config/permissions.json, groups not set up') end

    local overwrite = LUXU.ForceSeed or GetResourceKvpString('luxu_seed_version') ~= LUXU.Version
    local created, updated, unknown = 0, 0, {}

    for _, g in ipairs(LUXU.Groups) do
        local want = {}
        if g.perms == 'ALL' then
            want = all
        else
            for _, id in ipairs(g.perms) do
                if known[id] then want[#want + 1] = id else unknown[id] = true end
            end
        end

        local rows = query('SELECT permissions, ace_config FROM luxu_admin_groups WHERE name = ? LIMIT 1', { g.name })
        local row = rows and rows[1]

        if not row then
            if g.name ~= 'owner' then -- luxu creates "owner" itself
                local ace = { allow = {}, deny = {}, commands = commandsFor(want, g.perms == 'ALL'), all_commands = false }
                insert('INSERT INTO luxu_admin_groups (name, label, hierarchy, permissions, ace_config, clothing, gamertag_color) VALUES (?, ?, ?, ?, ?, ?, 0)',
                    { g.name, g.label, g.hierarchy, json.encode(want), json.encode(ace), '{"male":false,"female":false}' })
                created = created + 1
            end
        elseif overwrite then
            local perms, ace
            local oldAce = decode(row.ace_config, {})
            if g.keep then
                -- the group exists with its own permission list: keep it, make sure the panel opens and the commands work
                local have = union(decode(row.permissions, {}), { 'self.panel', 'self.quickmenu' })
                local filtered = {}
                for _, id in ipairs(have) do if known[id] then filtered[#filtered + 1] = id end end
                perms = filtered
                ace = {
                    allow = oldAce.allow or {}, deny = oldAce.deny or {},
                    commands = union(oldAce.commands, commandsFor(perms, false)),
                    all_commands = oldAce.all_commands == true,
                }
            else
                perms = want
                ace = { allow = {}, deny = {}, commands = commandsFor(want, g.perms == 'ALL'), all_commands = false }
            end
            if g.name == 'owner' then
                exec('UPDATE luxu_admin_groups SET hierarchy = 0 WHERE name = ?', { g.name })
            else
                exec('UPDATE luxu_admin_groups SET hierarchy = ?, permissions = ?, ace_config = ? WHERE name = ?',
                    { g.hierarchy, json.encode(perms), json.encode(ace), g.name })
            end
            if g.clearRole then exec('UPDATE luxu_admin_groups SET discord_role_id = NULL WHERE name = ?', { g.name }) end
            updated = updated + 1
        end
    end

    if next(unknown) then
        local names = {}
        for id in pairs(unknown) do names[#names + 1] = id end
        table.sort(names)
        log(3, 'these permission ids are not in this luxu version and were skipped: %s', table.concat(names, ', '))
    end

    SetResourceKvp('luxu_seed_version', LUXU.Version)
    if created + updated > 0 then
        log(2, 'luxu staff groups: %d created, %d updated', created, updated)
        -- luxu reads its groups when it starts, so restart it once to make them live
        if GetResourceState('luxu_admin') == 'started' then
            log(3, 'restarting luxu_admin to load the groups')
            ExecuteCommand('restart luxu_admin')
        end
    end
end

CreateThread(function()
    if not LUXU.Enabled then return end
    Wait(4000)
    -- luxu creates its tables the first time it starts; wait for them (up to ~2 minutes)
    for _ = 1, 24 do
        local ok, exists = pcall(tableExists, 'luxu_admin_groups')
        if ok and exists then break end
        Wait(5000)
    end
    local ok, err = pcall(function()
        exec([[
            CREATE TABLE IF NOT EXISTS `vbrp_luxu_links` (
              `discord_id` VARCHAR(32) NOT NULL,
              `member_id` INT UNSIGNED NOT NULL,
              `luxu_group` VARCHAR(255) NOT NULL,
              `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
              PRIMARY KEY (`discord_id`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
        ]])
        seedGroups()
    end)
    if not ok then log(1, 'luxu group setup failed: %s', tostring(err)) end
end)

-- ---------------------------------------------------------------------------------------------------------------
-- 2. link players
-- ---------------------------------------------------------------------------------------------------------------

local function strongestGroup(want)
    for _, g in ipairs(LUXU.Groups) do
        for _, ace in ipairs(aceList(g)) do
            if want[ace] then return g end
        end
    end
    return nil
end

local busy = {}

--- Called by sync.lua after a successful Discord sync. `want` = set of VBRP ACE groups the player holds.
--- `done` is called when the luxu row is in place (the connecting player is held until then).
function VBRP_LuxuLink(source, discordId, want, done)
    if not LUXU.Enabled or busy[discordId] then
        if done then done() end
        return
    end
    busy[discordId] = true
    CreateThread(function()
        local ok, err = pcall(function()
            local target = strongestGroup(want or {})
            local license2 = GetPlayerIdentifierByType(source, 'license2')
            local fivem = GetPlayerIdentifierByType(source, 'fivem')
            local discord = 'discord:' .. discordId

            local linkRows = query('SELECT member_id FROM vbrp_luxu_links WHERE discord_id = ? LIMIT 1', { discordId })
            local link = linkRows and linkRows[1]

            local where, params = { 'discord = ?' }, { discord }
            if license2 then where[#where + 1] = 'license2 = ?' params[#params + 1] = license2 end
            if fivem then where[#where + 1] = 'fivem = ?' params[#params + 1] = fivem end
            local rows = query('SELECT id, `group` FROM luxu_admin_group_members WHERE ' .. table.concat(where, ' OR ') .. ' LIMIT 1', params)
            local member = rows and rows[1]

            if not target then
                -- no staff group any more: only undo what this resource created
                if member and link and LUXU.RemoveOnRoleLoss and not (Config.BreakGlassDiscord and Config.BreakGlassDiscord[discordId]) then
                    exec('DELETE FROM luxu_admin_group_members WHERE id = ?', { member.id })
                    exec('DELETE FROM vbrp_luxu_links WHERE discord_id = ?', { discordId })
                    log(3, '#%s removed from luxu (Discord role gone)', tostring(source))
                end
                return
            end

            if member then
                if not link then return end -- a hand-made luxu member (or a config owner): never touched
                if member.group ~= target.name then
                    exec('UPDATE luxu_admin_group_members SET `group` = ? WHERE id = ?', { target.name, member.id })
                    exec('UPDATE vbrp_luxu_links SET luxu_group = ?, updated_at = NOW() WHERE discord_id = ?', { target.name, discordId })
                    log(2, '#%s luxu group %s -> %s', tostring(source), tostring(member.group), target.name)
                end
                return
            end

            local id = insert('INSERT INTO luxu_admin_group_members (nickname, `group`, license2, fivem, discord, gender) VALUES (?, ?, ?, ?, ?, ?)',
                { GetPlayerName(source) or 'Staff', target.name, license2, fivem, discord, 'male' })
            if id then
                exec('REPLACE INTO vbrp_luxu_links (discord_id, member_id, luxu_group) VALUES (?, ?, ?)', { discordId, id, target.name })
                log(2, '#%s added to luxu as %s', tostring(source), target.label)
            else
                log(1, 'could not add #%s to luxu (is the luxu_admin database installed?)', tostring(source))
            end
        end)
        busy[discordId] = nil
        if not ok then log(1, 'luxu link failed for #%s: %s', tostring(source), tostring(err)) end
        if done then done() end
    end)
end
