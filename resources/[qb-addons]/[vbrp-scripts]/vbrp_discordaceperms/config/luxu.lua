-- luxu_admin staff groups, built from the VBRP Discord roles.
--
-- luxu_admin does not read ACE groups for its panel. A person is staff in luxu when a row for them exists in its
-- table luxu_admin_group_members, and what they may do comes from the group row in luxu_admin_groups. This file
-- describes those groups; server/luxu.lua creates them, and links each player to the right one from the VBRP ACE
-- groups the Discord sync already works out (so the Discord role stays the one source of truth).
--
--   Config.Luxu.Version   change it (or set ForceSeed) to push the permission lists below to the luxu groups again
--   Config.Luxu.Order     first match wins: a person who holds several VBRP groups gets the strongest luxu group
--   hierarchy             lower number = more power; staff can not act on someone with a lower number than theirs
--
-- Permission ids are luxu's own (resources/luxu_admin/config/permissions.json). Unknown ids are skipped and printed.

Config.Luxu = {
    Enabled   = true,
    Version   = '2026-10-05.1',
    ForceSeed = false,   -- true = overwrite the groups on EVERY start (hand edits made in luxu's panel are lost)
    -- true  = a person who loses their Discord role is removed from luxu (only rows this resource created)
    RemoveOnRoleLoss = true,
}

local function cat(...)
    local out, seen = {}, {}
    for _, list in ipairs({ ... }) do
        for _, id in ipairs(list) do
            if not seen[id] then seen[id] = true out[#out + 1] = id end
        end
    end
    return out
end

local base   = { 'self.panel', 'self.quickmenu', 'self.player_ids', 'self.player_names' }
local tmod   = cat(base, { 'player.warn', 'player.view_notes', 'player.create_notes', 'reports.close', 'chats.view', 'moderation.view.warnings' })
local mod    = cat(tmod, { 'player.kick', 'player.spectate', 'player.freeze', 'player.notify', 'moderation.view.bans', 'moderation.view.jail', 'reports.transcript_view', 'self.noclip', 'chats.create', 'chats.update' })
local senmod = cat(mod, { 'player.jail', 'player.jail_remove', 'player.warn_remove', 'statistics.view', 'player.view_identifiers' })
local jradm  = cat(senmod, { 'player.teleport', 'player.revive', 'player.heal', 'player.give_food_and_water', 'self.teleport', 'self.revive', 'staff.view', 'player.give_armor' })
local admin  = cat(jradm, { 'vehicles.view', 'vehicles.repair', 'vehicles.despawn', 'self.repair_vehicle', 'player.slap', 'player.ragdoll', 'player.handcuff', 'player.unarm', 'offline_player.search' })
local team   = cat(admin, { 'vehicles.spawn', 'vehicles.give_key', 'self.spawn_vehicle', 'self.delete_vehicle', 'self.delete_entities', 'props.view', 'weather.change', 'self.manage_time', 'events.view', 'vehicles.view_players_inside', 'vehicles.unlock_doors' })
local senior = cat(team, { 'player.ban', 'player.unban', 'inventory.view', 'inventory.give', 'inventory.remove', 'player.update_job', 'offline_player.change_job', 'offline_player.change_gang', 'offline_player.change_character_information', 'vehicles.set_owner', 'vehicles.give', 'vehicles_database.view', 'events.create', 'events.delete', 'logs.view', 'reports.transcript_delete' })
local exec   = cat(senior, { 'player.manage_accounts', 'offline_player.change_money', 'offline_player.update_name', 'player.view_money_accounts', 'society.view_balance', 'society.manage_balance', 'vehicles.remove', 'vehicles.set_plate', 'vehicles_database.view_owners' })
local dev    = cat(base, { 'console.read', 'resources.read', 'resources.manage', 'developer.execute', 'self.entity_inspector', 'self.show_coords', 'self.noclip', 'self.teleport', 'self.spawn_vehicle', 'self.delete_vehicle', 'self.delete_entities', 'vehicles.spawn', 'props.create', 'props.delete', 'props.view', 'blips.create', 'blips.delete', 'zones.create', 'zones.delete', 'logs.view', 'staff.view' })
local support = cat(base, { 'reports.close', 'reports.transcript_view', 'chats.view', 'chats.create', 'chats.update', 'player.view_notes', 'player.create_notes', 'moderation.view.warnings', 'moderation.view.bans', 'moderation.view.jail' })
local chatmod = cat(support, { 'player.warn', 'player.notify' })
local events  = cat(base, { 'events.view', 'events.create', 'events.delete', 'chats.view', 'player.notify' })
local gangs   = cat(support, { 'offline_player.search', 'offline_player.change_gang' })
local interviewer = cat(base, { 'player.view_notes', 'player.create_notes', 'chats.view' })

-- ALL = every permission luxu knows (read from its permissions.json when the groups are created)
local ALL = 'ALL'

-- name      = luxu group id (the ones that already exist on this server keep their name, see the luxu panel)
-- ace       = the VBRP ACE group(s) that earn it (see ranks.lua); a list is fine
-- hierarchy = LOWER = MORE POWER. luxu lets a group act on another only when its number is lower.
-- perms     = list or ALL.  keep = true: the group already exists on this server, so its permission list is NOT
--             replaced; it only gets the panel / quick menu permissions and its ACE command access topped up.
-- clearRole = remove the Discord role binding from the luxu group (luxu's own bot sync is not used, this resource
--             does the role sync, and a stale binding would let luxu's bot remove people it should not)
-- Order matters: a person who holds several groups gets the first match.
Config.Luxu.Groups = {
    { name = 'owner',    label = 'Owner',    ace = 'vbrp.owner', hierarchy = 0, perms = ALL, keep = true, clearRole = true },
    { name = 'director', label = 'Directorship Team',
      ace = { 'vbrp.director.sales', 'vbrp.director.pr', 'vbrp.director.publicsafety', 'vbrp.director.operations', 'vbrp.director.organizational' },
      hierarchy = 1, perms = ALL, clearRole = true },

    { name = 'executive_management_team',  label = 'Executive Management Team', ace = 'vbrp.management.executive', hierarchy = 2, perms = exec,   keep = true },
    { name = 'community_management_team',  label = 'Community Management Team', ace = 'vbrp.management.community', hierarchy = 3, perms = exec,   keep = true },
    { name = 'trial_management_team',      label = 'Trial Management Team',      ace = 'vbrp.management.trial',     hierarchy = 4, perms = senior, keep = true },
    { name = 'mgmt_relations',  label = 'Community Relations Manager',  ace = 'vbrp.management.communityrelations', hierarchy = 4, perms = senior },
    { name = 'mgmt_emergency',  label = 'Emergency Services Division',  ace = 'vbrp.management.emergencyservices',  hierarchy = 4, perms = senior },
    { name = 'mgmt_business',   label = 'Business Management',          ace = 'vbrp.management.business',           hierarchy = 4, perms = cat(senior, { 'society.view_balance', 'society.manage_balance' }) },
    { name = 'mgmt_assistant',  label = 'Management Assistant',         ace = 'vbrp.management.assistant',          hierarchy = 5, perms = team },

    { name = 'senior_administrator', label = 'Senior Administrator', ace = 'vbrp.admin.senior', hierarchy = 5, perms = senior, keep = true },
    { name = 'administration_team',  label = 'Administration Team',  ace = 'vbrp.admin.team',   hierarchy = 6, perms = team },
    { name = 'developer',            label = 'Development Services', ace = 'vbrp.developer',    hierarchy = 6, perms = dev },
    { name = 'administrator',        label = 'Administrator',        ace = 'vbrp.admin',        hierarchy = 7, perms = admin, keep = true },
    { name = 'junior_administrator', label = 'Junior Administrator', ace = 'vbrp.admin.junior', hierarchy = 8, perms = jradm, keep = true },

    { name = 'senior_moderator', label = 'Senior Moderator', ace = 'vbrp.mod.senior', hierarchy = 9,  perms = senmod, keep = true },
    { name = 'moderator',        label = 'Moderator',        ace = 'vbrp.mod',        hierarchy = 10, perms = mod,    keep = true },
    { name = 'trial_moderator',  label = 'Trial Moderator',  ace = 'vbrp.mod.trial',  hierarchy = 11, perms = tmod,   keep = true },

    { name = 'staff_gangs',       label = 'Gang Coordinator', ace = 'vbrp.staff.gangcoordinator', hierarchy = 12, perms = gangs },
    { name = 'staff_chatmod',     label = 'Chat Moderation',  ace = 'vbrp.staff.chatmoderation',  hierarchy = 12, perms = chatmod },
    { name = 'staff_appeals',     label = 'Appeals',          ace = 'vbrp.staff.appeals',         hierarchy = 12, perms = support },
    { name = 'staff_support',     label = 'Support',          ace = 'vbrp.staff.support',         hierarchy = 12, perms = support },
    { name = 'staff_events',      label = 'Events',           ace = 'vbrp.staff.events',          hierarchy = 12, perms = events },
    { name = 'staff_interviewer', label = 'Interviewer',      ace = 'vbrp.staff.interviewer',     hierarchy = 13, perms = interviewer },
}