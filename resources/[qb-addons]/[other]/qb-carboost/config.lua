Config = {}

Config.MaxDistance = 5.0 -- how far the targeted vehicle can be from the player when finishing the boost
Config.Cooldown = 600 -- seconds before the same player can boost again
-- server-side boost session: the kit starts one, completeBoost is only accepted inside this window.
-- MinBoostSeconds must stay below the fastest honest run of Config.HackStages (flash times + waits is roughly 10s).
Config.MinBoostSeconds = 10
Config.MaxBoostSeconds = 300
Config.PayoutMin = 600
Config.PayoutMax = 1800
Config.DispatchChance = 60 -- % chance a completed boost alerts police via ps-dispatch
Config.RequirePoliceNotNear = false -- if true, aborts the boost if leo are within Config.PoliceAbortDistance
Config.PoliceAbortDistance = 20.0

-- custom hacking terminal stages, run in sequence; failing any stage fails the whole boost.
-- nodeCount = grid size, memorizeTime/flashTime = how the sequence is shown, inputTime = time limit to repeat it
Config.HackStages = {
    { nodeCount = 4, flashTime = 500, inputTime = 6000 },
    { nodeCount = 6, flashTime = 420, inputTime = 6500 },
    { nodeCount = 8, flashTime = 350, inputTime = 7000 },
}

-- vehicle classes excluded from boosting (emergency, military, etc - matches GetVehicleClass native)
Config.ExcludedVehicleClasses = {
    [18] = true, -- Emergency
    [19] = true, -- Military
    [13] = true, -- Cycles
}
