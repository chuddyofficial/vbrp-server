Config = {}

-- Civilian-facing application ped. Placed at a "City Hall"-styled government
-- building (Mission Row / City Hall area), NOT inside the actual PD building,
-- so it's reachable by any civilian without needing police access.
Config.Ped = {
    model = 'a_m_m_business_01', -- suit-wearing civilian/clerk ped (verified valid GTA5 ped model)
    coords = vector4(-544.85, -204.14, 38.21, 205.0), -- x, y, z, heading
}

-- ox_target interaction shown when a player looks at the ped
Config.Target = {
    icon = 'fas fa-file-signature',
    label = 'Apply for LSPD',
    distance = 2.5,
}

-- The job/grade granted on approval (also used here to detect "already LSPD").
Config.Job = {
    name = 'lspd',
    grade = 1, -- 'Police Recruit' (grade 0 is 'Police Cadet' - not used for new hires)
}

-- How many days a citizen must wait after a denial before they can re-apply.
Config.ReapplyCooldownDays = 3

-- Server-side cap on each free-text answer's length (characters).
Config.MaxAnswerLength = 3000

-- Minimum length for the two required long answers, so one-word applications are bounced before staff see them.
Config.MinAnswerLength = 40

-- Minimum character age (taken from the character's birthdate, not from the form).
Config.MinAge = 18

-- Seconds a player must wait between submission attempts.
Config.SubmitCooldownSeconds = 15

-- LSPD grade and above that get an in-game heads-up when a new application arrives (matches the MDT review grade).
Config.NotifyMinGrade = 11
