Config = {}

Config.Unit = 'mph'              -- 'mph' or 'kph' (limits, tolerance and tiers use this unit)
Config.Tolerance = 5             -- units over the limit that are still ignored
Config.TriggerRadius = 35.0      -- client: distance (2D) to a camera at which a sample is sent
Config.ServerMaxDist = 85.0      -- server: max distance between vehicle and camera to accept a sample
Config.SampleCooldownMs = 2000   -- server: min time between samples per player
Config.PlateCooldown = 180       -- seconds: same plate cannot be fined twice by the same camera

-- Fines by how far over (limit + tolerance is already removed? no: "over" = speed - limit).
-- First tier whose maxOver >= over is used. Bounded to $100-$800 for the economy.
Config.Tiers = {
    { maxOver = 15, fine = 100 },
    { maxOver = 30, fine = 200 },
    { maxOver = 50, fine = 400 },
    { maxOver = 9999, fine = 800 },
}

Config.FineOwnerIfOnline = true  -- registered owner (player_vehicles) gets the bill if online, otherwise the driver
Config.PoliceSociety = 'police'  -- ledger that receives paid fines (qb-management)
Config.IssueMdtReport = true     -- also write an MDT traffic report + charge (ps-mdt tables)

-- Exempt: on-duty emergency job driving an emergency-class vehicle (class 18) or one with siren on
Config.ExemptJobTypes = { leo = true, ems = true }
Config.ExemptRequireSirenOrClass18 = true

-- Police review tool
Config.PoliceJobType = 'leo'
Config.ReviewRadius = 1500.0     -- metres around the officer
Config.ReviewLimit = 25
Config.WaiveMinGrade = 3         -- grade level (or boss) required to waive a fine

Config.AdminPermission = 'admin'

-- Seed cameras (inserted only when the DB table is empty). Coordinates are APPROXIMATE
-- GTA highway spots: stand on the road and use /speedcam add <limit> to place accurately.
Config.SeedCameras = {
    { label = 'Great Ocean Highway', limit = 70, x = -3032.0, y = 540.0,  z = 7.4 },
    { label = 'Route 68 Harmony',    limit = 70, x = 1180.0,  y = 2640.0, z = 37.5 },
    { label = 'Senora Freeway',      limit = 80, x = 2390.0,  y = 3050.0, z = 48.0 },
    { label = 'Los Santos Freeway',  limit = 80, x = -1140.0, y = -1020.0, z = 2.0 },
    { label = 'Olympic Freeway',     limit = 80, x = 740.0,   y = -1220.0, z = 26.0 },
}
