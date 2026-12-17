Config = {}

-- Job a player falls back to when they have no job (must exist in qb-core shared/jobs.lua).
Config.DefaultJobName = 'unemployed'

-- Job slots. A player has MaxJobs slots, plus any personal extra slots an admin gave them (/setjobslots), plus the best
-- ACE bonus below (for supporters or staff: grant the ACE object in permissions.cfg to the group).
Config.MaxJobs = 3
Config.AceSlots = {
    { ace = 'vbrp.multijob.slots2', slots = 2 },
    { ace = 'vbrp.multijob.slots1', slots = 1 },
}
Config.MaxSlotsTotal = 8

-- true hides the duty switch and blocks duty toggling from this menu.
Config.DisableDutyToggle = false

-- Chat commands and the default key ('' = no default key; players can bind one in Settings > Key Bindings > FiveM).
Config.Command = 'jobs'        -- opens the menu
Config.Key = 'F5'
Config.QuickCommand = 'switchjob'   -- /switchjob <name> switches to a job in your list (/job is qb-core's own); alone it opens the menu
Config.DutyCommand = 'duty'    -- toggles duty (set to '' to turn it off)

-- Minimum time between job switches / duty toggles per player (milliseconds).
Config.SwitchCooldownMs = 2000
Config.DutyCooldownMs = 750

-- Jobs of these types cannot be switched into straight after switching away from any job (seconds). Stops hopping into
-- the police or hospital to reach an armoury and hopping back out.
Config.TypeCooldownSeconds = { leo = 300, ems = 300, fire = 300 }

-- A player may hold only ONE job from each group at a time (the others are refused with a clear message).
Config.ExclusiveGroups = {
    { 'leo', 'ems', 'fire' },
}

-- Job names that can never be added to a list (they stay a one-off assignment by a boss or an admin).
Config.NeverList = {}

-- Cannot switch jobs while any of these is true (QBCore metadata).
Config.BlockedMetadata = { 'ishandcuffed', 'isdead', 'inlaststand' }
Config.BlockInJail = true

-- Count time on duty per job (seconds, saved every minute) and show it in the menu.
Config.TrackDutyTime = true

-- What each job type looks like in the menu: icon (Font Awesome), accent colour, one-line description.
Config.TypeInfo = {
    leo      = { icon = 'fa-shield-halved',   color = '#3fa6ff', blurb = 'Law enforcement. Patrol, respond and keep the city safe.' },
    ems      = { icon = 'fa-truck-medical',   color = '#ff5d73', blurb = 'Emergency medical services. Save lives.' },
    fire     = { icon = 'fa-fire-flame-curved', color = '#ff8a3d', blurb = 'Fire and rescue.' },
    mechanic = { icon = 'fa-screwdriver-wrench', color = '#ffb020', blurb = 'Repair, tune and customise vehicles for customers.' },
    doj      = { icon = 'fa-scale-balanced',  color = '#b48cff', blurb = 'Courts and legal services.' },
    default  = { icon = 'fa-briefcase',       color = '#7a8aa0', blurb = 'A job in the city.' },
}

-- qb-core permission needed for the admin commands (/addmultijob, /removemultijob, /viewjobs, /setjobslots).
Config.AdminPermission = 'admin'

-- Public Safety Director (grade 20, flag psd = true in qb-core shared/jobs.lua): a character holding it in any emergency job is given
-- every job below at the same rank, ignores the slot limit, the leo/ems/fire exclusive group and the switching cooldown.
Config.DirectorJobs = { 'lspd', 'lsfd', 'ems', 'fbi' }
