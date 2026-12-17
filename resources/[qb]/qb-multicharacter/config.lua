Config = {}

-- Keep this false: qb-spawn is a fixed-location selector that cannot show apartments, so a new character sent
-- through it got stuck. New characters use the apartment picker below instead (Config.ApartmentPicker).
Config.StartingApartment = false

-- New characters choose a qb-apartments flat after creation, then appear at its front door and open the clothing creator.
-- Types must match qb-apartments\config.lua (apartment1..apartment5); coords are the door spots from that file.
Config.ApartmentPicker = true
Config.Apartments = {
    { type = 'apartment1', label = 'South Rockford Drive', desc = 'Little Seoul, close to the beach', coords = vector4(-667.02, -1105.24, 14.63, 242.32) },
    { type = 'apartment2', label = 'Morningwood Blvd',     desc = 'West side, quiet streets',        coords = vector4(-1288.52, -430.51, 35.15, 124.81) },
    { type = 'apartment3', label = 'Integrity Way',        desc = 'Downtown, near the action',       coords = vector4(269.73, -640.75, 42.02, 249.07) },
    { type = 'apartment4', label = 'Tinsel Towers',        desc = 'Vinewood, high rise',             coords = vector4(-619.29, 37.69, 43.59, 181.03) },
    { type = 'apartment5', label = 'Fantastic Plaza',      desc = 'Strawberry, central and busy',    coords = vector4(291.517, -1078.674, 29.405, 270.75) },
}

-- Handed to every brand new character on top of qb-core's StarterItems (phone, ID, licence, tablet)
Config.StarterFood = {
    { item = 'water_bottle', amount = 1 },
    { item = 'sandwich', amount = 1 },
}

-- Screen text
Config.ServerName = 'Vice Beach Roleplay'
Config.DiscordUrl = 'discord.gg/vicebeachrp'

-- Characters
Config.Slots = 5       -- slots shown on the selection screen (database column cid, 1 to Slots)
Config.MinAge = 18     -- youngest allowed character
Config.MaxAge = 90     -- oldest allowed character
Config.BackstoryMax = 300

-- Character preview interior
Config.Interior = vector4(-912.8895, -377.8942, 137.9057, 344.0302)

-- Default spawn location (used when StartingApartment is false)
Config.DefaultSpawn = vector4(164.5145, -979.2123, 31.1123, 148.7822)

-- Character selection preview
Config.PedCoords = vector4(-3962.103, 2013.484, 500.910, 66.137)      -- Preview ped location
Config.HiddenCoords = vector4(-3968.355, 2005.308, 500.910, 67.523)   -- Hidden player location
Config.CamCoords = vector4(-3963.967, 2014.232, 500.910, 250.553)     -- Camera position
