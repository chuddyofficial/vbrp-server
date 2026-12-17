Config = {}

-- Who may create / delete tracks
Config.CreatorPermissions = { 'admin', 'god', 'mod' }   -- QBCore permission groups
Config.CreatorItem = 'race_creator'                      -- optional item; having it allows creating tracks (item is NOT auto-added)
Config.TrustedCitizenIds = {}                            -- e.g. { 'ABC12345' }

-- Hosting
Config.MinFee = 0
Config.MaxFee = 5000
Config.MinLaps = 1
Config.MaxLaps = 10
Config.MinRacers = 2
Config.MaxRacers = 12
Config.JoinRadius = 60.0           -- must be this close to the host's lobby spot to join
Config.LobbyTime = 180             -- seconds before an unstarted lobby is cancelled (fees refunded)
Config.Countdown = 5               -- seconds
Config.HostCooldown = 20           -- seconds between hosting attempts per player
Config.FinishTimeout = 90          -- seconds others have to finish after the first finisher
Config.HouseCut = 0.05             -- fraction of pot kept (money sink)
Config.RequireVehicle = true

-- Tracks
Config.MinCheckpoints = 3
Config.MaxCheckpoints = 60
Config.MinCheckpointSpacing = 25.0 -- metres between consecutive checkpoints
Config.CheckpointRadius = 12.0
Config.MaxTracksPerCreator = 25

-- Anti cheat
Config.MaxSpeed = 110.0            -- m/s; a checkpoint cannot be reached faster than distance / this
Config.ServerRadiusMult = 2.5      -- server accepts a pass within radius * this (latency tolerance)
Config.MaxStrikes = 6              -- rejected checkpoint reports before disqualification

-- Police interaction for 'street' (illegal) races
Config.StreetDispatchChance = 40   -- percent chance of a ps-dispatch alert at the start
Config.DispatchJobs = { 'leo' }

-- Class limits: value is a list of GTA vehicle classes (nil = any)
Config.Classes = {
    { label = 'Open (any vehicle)', value = 'any',   classes = nil },
    { label = 'Compacts / Sedans / Coupes', value = 'civ', classes = { 0, 1, 3 } },
    { label = 'Muscle', value = 'muscle', classes = { 4 } },
    { label = 'Sports / Classics', value = 'sports', classes = { 5, 6 } },
    { label = 'Super', value = 'super', classes = { 7 } },
    { label = 'Motorcycles', value = 'bike', classes = { 8 } },
    { label = 'Off-road / SUV', value = 'offroad', classes = { 2, 9 } },
}
