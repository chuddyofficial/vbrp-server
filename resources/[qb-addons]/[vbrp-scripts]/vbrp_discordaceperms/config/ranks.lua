-- VBRP Discord role -> ACE group map. The ONE place Discord role IDs live.
--
--   group  = the ACE principal name used in permissions.cfg (all VBRP groups are called vbrp.<something>)
--   roleId = the Discord ROLE id (not a user id)
--   label  = shown in /acecheck and in the console
--
-- A player receives EVERY group whose role they hold, not only the highest one. What each group may do (and
-- which group inherits from which) is defined in permissions.cfg, so adding a rank here never grants a
-- permission by itself.

Config = {}

Config.Ranks = {
    -- ---------------------------------------------------------------- Ownership / directorate
    { group = 'vbrp.owner',                      roleId = '1525002631846826036', label = 'Director of Development Services' },
    -- Legacy god-tier roles from the old setup. They are not in the new role list, so they are kept at the same
    -- level they had before (nobody loses access). Remove a line once that role no longer exists.
    { group = 'vbrp.owner',                      roleId = '1525002631821394001', label = 'Director (legacy)' },
    { group = 'vbrp.owner',                      roleId = '1525002631821394002', label = 'Deputy Director (legacy)' },
    { group = 'vbrp.owner',                      roleId = '1525002631846826035', label = 'Executive Director (legacy)' },
    { group = 'vbrp.director.sales',             roleId = '1556425583137914970', label = 'Director of Sales' },
    -- NOTE: Public Relations and Community Management were given the SAME Discord role id
    -- (1525002631821394009). Both groups are applied to that role. Public Relations is the smaller set, so
    -- nothing extra is granted, but one of the two ids is probably a copy-paste mistake. Check it in Discord.
    { group = 'vbrp.director.pr',                roleId = '1525002631821394009', label = 'Public Relations' },
    { group = 'vbrp.director.publicsafety',      roleId = '1525002632043823197', label = 'Public Safety' },
    { group = 'vbrp.director.operations',        roleId = '1556418433891962960', label = 'Enterprise Operations' },
    { group = 'vbrp.director.organizational',    roleId = '1556417492212252742', label = 'Organizational Affairs' },

    -- ---------------------------------------------------------------- Management
    { group = 'vbrp.management.executive',       roleId = '1525484057432031232', label = 'Executive Management' },
    { group = 'vbrp.management.community',       roleId = '1525002631821394009', label = 'Community Management' },
    { group = 'vbrp.management.trial',           roleId = '1525002631829917818', label = 'Trial Management' },
    { group = 'vbrp.management.communityrelations', roleId = '1525002631846826040', label = 'Community Relations Manager' },
    { group = 'vbrp.management.emergencyservices',  roleId = '1525002631846826041', label = 'Emergency Services Division' },
    { group = 'vbrp.management.business',        roleId = '1525002631846826043', label = 'Business Management' },
    { group = 'vbrp.management.assistant',       roleId = '1525002631867531294', label = 'Management Assistant' },

    -- ---------------------------------------------------------------- Administration
    { group = 'vbrp.admin.senior',               roleId = '1525002631875924041', label = 'Senior Administrator' },
    { group = 'vbrp.admin.team',                 roleId = '1525002631875924042', label = 'Administration Team' },
    { group = 'vbrp.admin',                      roleId = '1525002631875924043', label = 'Administrator' },
    { group = 'vbrp.admin.junior',               roleId = '1525002631875924044', label = 'Junior Administrator' },

    -- ---------------------------------------------------------------- Moderation
    { group = 'vbrp.mod.senior',                 roleId = '1531047749330665533', label = 'Senior Moderator' },
    { group = 'vbrp.mod',                        roleId = '1525002631875924047', label = 'Moderator' },
    { group = 'vbrp.mod.trial',                  roleId = '1525002631875924048', label = 'Trial Moderator' },

    -- ---------------------------------------------------------------- Staff teams
    { group = 'vbrp.staff.events',               roleId = '1525002631909740569', label = 'Events' },
    { group = 'vbrp.staff.support',              roleId = '1525002631909740571', label = 'Support' },
    { group = 'vbrp.staff.appeals',              roleId = '1525002631909740572', label = 'Appeals' },
    { group = 'vbrp.staff.chatmoderation',       roleId = '1525002631909740573', label = 'Chat Moderation' },
    -- 'Staff Team' (group vbrp.staff): its Discord role id was not recorded anywhere in the project.
    -- Add it here once known:  { group = 'vbrp.staff', roleId = '<ROLE ID>', label = 'Staff Team' },

    -- ---------------------------------------------------------------- Development
    { group = 'vbrp.developer',                  roleId = '1525002631922319503', label = 'Development Services' },

    -- ---------------------------------------------------------------- Department leadership
    { group = 'vbrp.department.command',         roleId = '1525002631922319505', label = 'Department Command' },
    { group = 'vbrp.department.supervisor',      roleId = '1525002631922319506', label = 'Supervisor' },
    { group = 'vbrp.staff.interviewer',          roleId = '1525002631922319507', label = 'Interviewer' },
    { group = 'vbrp.department.publicofficer',   roleId = '1525002631964000293', label = 'Public Officer' },

    -- ---------------------------------------------------------------- Departments
    { group = 'vbrp.department.fbi',             roleId = '1525002631955742733', label = 'FBI' },
    { group = 'vbrp.department.lspd',            roleId = '1525002631938969649', label = 'LSPD' },
    { group = 'vbrp.department.lsfd',            roleId = '1525002631955742737', label = 'LSFD' },
    { group = 'vbrp.department.faa',             roleId = '1525002631964000288', label = 'FAA' },
    { group = 'vbrp.department.media',           roleId = '1525002631997554834', label = 'Media Team' },
}

-- Discord USER ids (not role ids) whose permissions the sync must never remove, even if the Discord lookup says
-- they hold no role. This is the "locked out" safety net for the owner account.
Config.BreakGlassDiscord = {
    ['999432150908682330'] = true,
}

-- The Discord identifier comes from the player's own client and can be faked. With this on, staff roles are only
-- applied when the Discord id is tied to the player's Cfx.re license/fivem account (stored in the table
-- vbrp_staff_links, created automatically). The first time a Discord id is seen it links itself
-- (AutoLinkFirstSeen); a different account presenting the same Discord id is refused and logged.
-- Console commands: unlinkstaff <discord id> (staff changed PC/account), stafflink <discord id> <server id>.
Config.RequireVerifiedLink = true
Config.AutoLinkFirstSeen   = true

-- true  = a player who loses a Discord role loses the matching group (on their next sync)
-- false = groups are only ever added, never removed automatically
Config.RevokeOnMismatch = true

-- How often (minutes) every online player is re-checked, so a role added or removed in Discord takes effect
-- without the player reconnecting. 0 = only on connect.
Config.RefreshMinutes = 5

-- Seconds the connect sync may take before the player is let in anyway (their groups are then applied late).
Config.ConnectTimeoutSeconds = 6

-- Nodes shown by /acecheck as a quick permission summary (a node is an ACE object defined in permissions.cfg).
Config.CheckNodes = {
    'vbrp.staff.access', 'vbrp.staff.warn', 'vbrp.staff.kick', 'vbrp.staff.ban', 'vbrp.staff.spectate',
    'vbrp.staff.teleport', 'vbrp.staff.revive', 'vbrp.staff.vehicle.spawn', 'vbrp.staff.entity.delete',
    'vbrp.staff.item.give', 'vbrp.staff.money.manage', 'vbrp.staff.job.manage', 'vbrp.staff.gang.manage',
    'vbrp.staff.resource.restart', 'vbrp.staff.debug', 'vbrp.staff.server.manage', 'vbrp.econadmin',
}
