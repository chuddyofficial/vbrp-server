Config = {}

Config.Enabled = true
Config.LockMinutes = 10           -- how long a character that fully died cannot be played
Config.TakeOffDuty = true         -- a character that was on duty is clocked out first (police gear is taken back by the duty kit)

-- Who may run /bypass [id]: anyone holding one of these ACE objects (the director groups from permissions.cfg),
-- or a QBCore 'god' permission. The console can always run it.
Config.BypassAces = {
    'vbrp_grp_director_operations',
    'vbrp_grp_director_sales',
    'vbrp_grp_director_pr',
    'vbrp_grp_director_publicsafety',
    'vbrp_grp_director_organizational',
}
Config.BypassQBPermission = 'god'

Config.FadeMs = 1200              -- screen fade before the character is logged out
