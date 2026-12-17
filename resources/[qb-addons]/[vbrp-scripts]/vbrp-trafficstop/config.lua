Config = {}

Config.PullOverKey = 'G'            -- default key (rebindable) to pull over the vehicle in front of you
Config.MaxOfficerDistance = 35.0    -- officer must be within this of the stopped vehicle (server checked)
Config.FleeDistance = 60.0          -- metres; farther than this with the stop still open = fleeing
Config.FleeDispatch = true          -- also send a ps-dispatch alert when fleeing
Config.SupervisorMinGrade = 3       -- grade level (or boss) that can see every officer's stops
Config.LogLimit = 60

-- Citation offences come from the MDT penal code table (mdt_penal_codes), so the
-- existing qb-policejob citation path does the billing and the MDT record.
-- Only codes that match these rules are offered, and the fine must be inside the bounds.
Config.CitationClasses = { 'infraction' }   -- charge_class values offered
Config.FineMin = 50
Config.FineMax = 2500
Config.MaxCitationsPerStop = 4

Config.ImpoundPrice = 500           -- price passed to police:client:ImpoundVehicle (depot fee)

Config.Questions = {
    { id = 'name',    q = 'State your full name.' },
    { id = 'dob',     q = 'What is your date of birth?' },
    { id = 'phone',   q = 'What is your phone number?' },
    { id = 'nat',     q = 'What is your nationality?' },
    { id = 'owner',   q = 'Is this your vehicle?' },
    { id = 'where',   q = 'Where are you headed?', scripted = 'Driver gives a verbal answer (roleplay it).' },
    { id = 'drink',   q = 'Have you been drinking tonight?', scripted = 'Driver gives a verbal answer (roleplay it).' },
}
