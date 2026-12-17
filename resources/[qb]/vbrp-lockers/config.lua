Config = {}

Config.OpenDistance = 3.0      -- the server rejects opens from further than this (metres) from the locker
Config.ZoneSize = { length = 1.6, width = 1.6, height = 2.0 }
Config.DefaultSlots = 40
Config.DefaultWeight = 200000  -- qb-inventory weight units (grams)
Config.MaxSlots = 100          -- limits for lockers created in game with /addlocker
Config.MaxWeight = 1000000

------------------------------------------------------------
-- Lockers defined here. Staff can also add and remove lockers in game (/addlocker, /removelocker), those are
-- stored in the database and appear on every client without a restart.
--
-- id        unique name, letters/digits/underscore, used in the stash name (do not change it later or the contents are lost)
-- storage   'personal': every member gets their own stash in this locker room
--           'shared':   one stash for everyone who has access
-- access    who may open it. Each entry maps a name to the MINIMUM grade level.
--             jobs      = { lspd = 0 }       a specific job
--             jobTypes  = { leo = 0 }        every job of that type (leo, ems, fire, mechanic, ...)
--             gangs     = { ballas = 2 }     a specific gang
-- onDutyOnly  job-based access also requires being on duty
-- outfits     adds a "Change outfit" option that opens the saved-outfit menu
------------------------------------------------------------

Config.Lockers = {
    {
        id = 'lspd_hq_personal',
        label = 'LSPD Locker',
        coords = VBRP.Get('pj_locker'), -- same spot as qb-policejob's locker room, saved in the database (move it with /placer)
        storage = 'personal',
        slots = 50,
        weight = 250000,
        access = { jobTypes = { leo = 0 } },
        onDutyOnly = false,
        outfits = false, -- qb-policejob already offers the outfit menu at this location
    },
    {
        id = 'ems_hospital_personal',
        label = 'EMS Locker',
        coords = vector4(298.99, -597.13, 43.28, 290.25),
        storage = 'personal',
        slots = 40,
        weight = 200000,
        access = { jobTypes = { ems = 0 } },
        onDutyOnly = false,
        outfits = true,
    },
}
