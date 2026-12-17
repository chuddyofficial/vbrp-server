Config = {}

Config.Command = 'events'

-- QBCore permissions that count as event staff (QBCore.Functions.HasPermission).
Config.Permissions = { 'admin', 'god', 'mod' }
-- ACE objects (permissions.cfg director groups) that also count as staff.
Config.AceObjects = {
    'vbrp_grp_director_sales', 'vbrp_grp_director_pr', 'vbrp_grp_director_publicsafety',
    'vbrp_grp_director_operations', 'vbrp_grp_director_organizational',
}

-- Key to set the waypoint while an announcement banner is showing (rebindable in GTA key settings).
Config.WaypointKey = 'PAGEDOWN'

-- Announcements: seconds before start.
Config.Reminders = { 900, 60, 0 }
Config.BannerSeconds = 15

-- Attendance: radius around the event location, and an automatic snapshot N minutes after start (0 = off).
Config.AttendRadius = 75.0
Config.AutoSnapshotAfterMin = 10

Config.MaxTitle = 60
Config.MaxDescription = 600
Config.MaxDurationMin = 720

-- Reward helper hard limits per action (per player).
Config.MaxCash = 10000
Config.MaxCoins = 250
Config.MaxItemAmount = 5
Config.MaxWinners = 10
-- Items starting with these prefixes can never be given by the helper.
Config.BlockedItemPrefixes = { 'weapon_', 'ammo' }

Config.EventTypes = {
    { id = 'carmeet',  label = 'Car Meet' },
    { id = 'race',     label = 'Race' },
    { id = 'roleplay', label = 'Roleplay' },
    { id = 'giveaway', label = 'Giveaway' },
    { id = 'heist',    label = 'Heist' },
    { id = 'custom',   label = 'Custom' },
}
