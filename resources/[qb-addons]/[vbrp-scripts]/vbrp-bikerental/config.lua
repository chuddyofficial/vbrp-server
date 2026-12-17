Config = {}

-- A free bike guy stands next to the front door of every starting apartment (the qb-apartments entrances).
-- Keep these in step with qb-apartments\config.lua. If a guy ends up inside a wall or a hedge, tweak that
-- location's `right` / `back` (metres from the door, to the side / away from the door) and restart the resource.

Config.Ped = {
    model = 'a_m_y_cyclist_01',
    scenario = 'WORLD_HUMAN_STAND_IMPATIENT',
    streamIn = 60.0,   -- guys spawn when you are this close...
    streamOut = 90.0,  -- ...and are removed again past this
}

Config.Bikes = {
    { model = 'bmx',      label = 'BMX',      desc = 'Small, quick and good for jumps' },
    { model = 'cruiser',  label = 'Cruiser',  desc = 'Relaxed ride around town' },
    { model = 'scorcher', label = 'Scorcher', desc = 'Mountain bike, fastest of the three' },
}

Config.Cooldown = 20        -- seconds between rentals per player
Config.RentRadius = 25.0    -- server checks the player is this close to a guy before renting

Config.Locations = {
    { name = 'apartment1', label = 'South Rockford Drive', enter = vector4(-667.02, -1105.24, 14.63, 242.32), right = 3.0, back = 1.0 },
    { name = 'apartment2', label = 'Morningwood Blvd',     enter = vector4(-1288.52, -430.51, 35.15, 124.81), right = 3.0, back = 1.0 },
    { name = 'apartment3', label = 'Integrity Way',        enter = vector4(269.73, -640.75, 42.02, 249.07),  right = 3.0, back = 1.0 },
    { name = 'apartment4', label = 'Tinsel Towers',        enter = vector4(-619.29, 37.69, 43.59, 181.03),   right = 3.0, back = 1.0 },
    { name = 'apartment5', label = 'Fantastic Plaza',      enter = vector4(291.517, -1078.674, 29.405, 270.75), right = 3.0, back = 1.0 },
}

-- Where a guy stands for a location (before the client snaps him to the ground). Shared so the server can range-check.
function Config.PedPosition(loc)
    local h = math.rad(loc.enter.w)
    local fx, fy = -math.sin(h), math.cos(h) -- the way you face walking up to the door
    local rx, ry = math.cos(h), math.sin(h)  -- your right hand
    return vector3(loc.enter.x + rx * loc.right - fx * loc.back, loc.enter.y + ry * loc.right - fy * loc.back, loc.enter.z)
end
