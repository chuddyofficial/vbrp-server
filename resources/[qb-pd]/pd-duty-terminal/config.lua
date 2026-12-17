Config = {}

Config.Job = 'lspd' -- QBCore.Shared.Jobs key required to use the terminal (any job with type 'leo' is also accepted)

Config.Version = '2.0.0'
Config.TerminalId = 'MRPD-DT-01'
Config.StationName = 'Mission Row / Central Division'

-- The computer's position is saved in the database: move it in game with /placer (resource vbrp-placer).
-- coords = the spot the officer sits at (z is a standing position), heading = which way they face the screen.
local terminal = VBRP.Get('pdt_terminal')
Config.Terminal = {
    coords = vector3(terminal.x, terminal.y, terminal.z),
    heading = terminal.w,
}

-- seated "typing at a computer" scenario (PROP_HUMAN_SEAT_COMPUTER is a real GTA V scenario,
-- forced at a position so it works with the computer prop already at these coords)
Config.Scenario = 'PROP_HUMAN_SEAT_COMPUTER'

-- Bulletin board shown in the Bulletin app. Staff: edit these lines and restart the resource.
-- level: 'info' | 'warning' | 'urgent'
Config.Bulletins = {
    { level = 'urgent',  title = 'Body cameras',   text = 'Body cameras must be on for every traffic stop and arrest.', date = 'Standing order' },
    { level = 'warning', title = 'Evidence',       text = 'Book all seized evidence before ending your shift.',           date = 'Standing order' },
    { level = 'info',    title = 'Reports',        text = 'File your arrest and incident reports from the Reports app before you go off duty.', date = 'Standing order' },
    { level = 'info',    title = 'Welcome',        text = 'Welcome to the Mission Row workstation. Keep your callsign up to date in the MDT.', date = 'Station notice' },
}

-- Reports app
Config.Reports = {
    SupervisorGrade = 4,      -- grade level (or boss) that may VIEW every officer's reports (read only)
    MaxPerOfficer = 300,      -- max stored reports per officer
    ListLimit = 100,          -- reports sent to the list at once
}
