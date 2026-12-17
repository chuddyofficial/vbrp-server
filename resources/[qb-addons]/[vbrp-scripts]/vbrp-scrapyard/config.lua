-- ============================================================================
--  vbrp-scrapyard  -  configuration (shared: client + server; the SERVER is the only authority)
--  Open activity (no job): strip wrecks at the yard, sell the parts to the yard boss, dismantle at the bench.
--  Coordinates are best estimates for the Sandy Shores scrapyard; stand on the spot and use /vbrpscrapyardpos
--  (admins) to read the real position. Everything marked VERIFY is unconfirmed.
-- ============================================================================
Config = {}

Config.Debug = false
Config.Economy = 'vbrp-economy'
Config.Track = 'scrapyard'
Config.Title = 'Scrapyard'
Config.FlagPrefix = 'scrapyard_'
Config.PayoutSource = 'scrapyard_pay'
Config.Stat = 'scrap_stripped'
Config.Job = nil

Config.Hub = {
    label = 'Yard Boss', menuText = 'Strip the wrecks, bring me the good stuff.',
    model = 's_m_y_construct_02',
    coords = vec4(2340.4, 3126.2, 48.2, 350.0),                       -- VERIFY
    interactDistance = 2.5, benchReach = 25.0, scenario = 'WORLD_HUMAN_SMOKING', icon = 'fas fa-car-burst',
    blip = { sprite = 380, color = 31, scale = 0.85, name = 'Scrapyard' },
}
Config.BenchLabel = 'Dismantling bench'
Config.SellHint = 'Fixed yard prices.'

Config.Anti = {
    minElapsedFactor = 0.85, nonceTtlExtraSec = 20, startGapMs = 1200, rateWindowSec = 30, rateMax = 12,
    reach = 3.0, zTolerance = 12.0,
}
Config.Rewards = { generalXpShare = 0.2 }

Config.Shop = {}

Config.Recipes = {
    { id = 'dismantle_engine', label = 'Dismantle an engine', minLevel = 3, ms = 9000, xp = 8,
      inputs = { scrap_engine = 1 }, outputs = { steel = 1, aluminum = 2, metalscrap = 4 } },
    { id = 'dismantle_battery', label = 'Break down a battery', minLevel = 1, ms = 6000, xp = 4,
      inputs = { scrap_battery = 1 }, outputs = { copper = 1, metalscrap = 2 } },
}

Config.Buyer = {
    prices = { scrap_engine = 40, scrap_battery = 20, car_part_scrap = 10, metalscrap = 5, steel = 14, aluminum = 9, copper = 12 },
    maxItemsPerSale = 80, source = 'scrapyard_sell', xpPerUnits = 10,
}

Config.Anim = { process = { dict = 'mini@repair', clip = 'fixing_a_player', flags = 49 } }       -- VERIFY clip

-- ---------------------------------------------------------------------------
--  Wrecks. Each wreck spot offers four strip jobs (several targets on the same spot are shown together).
--  VERIFY: place the spots on top of real wreck props in the yard.
-- ---------------------------------------------------------------------------
local wrecks = {
    { id = 'w1', coords = vec3(2352.0, 3138.0, 48.2) },      -- VERIFY
    { id = 'w2', coords = vec3(2362.5, 3120.0, 48.2) },      -- VERIFY
    { id = 'w3', coords = vec3(2329.0, 3142.5, 48.2) },      -- VERIFY
    { id = 'w4', coords = vec3(2371.0, 3141.0, 48.2) },      -- VERIFY
}
local wrench = { dict = 'mini@repair', clip = 'fixing_a_player', flags = 49 }
local lift = { dict = 'anim@heists@box_carry@', clip = 'idle', flags = 49 }

local parts = {
    engine  = { label = 'Pull the engine', icon = 'fas fa-gears', ms = 13000, cd = 480, minLevel = 3, xp = 14, anim = wrench, text = 'Engine out.',
                outputs = { { item = 'scrap_engine', min = 1, max = 1 } }, progress = 'Hauling the engine...' },
    battery = { label = 'Pull the battery', icon = 'fas fa-car-battery', ms = 6000, cd = 240, minLevel = 0, xp = 6, anim = wrench, text = 'Battery out.',
                outputs = { { item = 'scrap_battery', min = 1, max = 1 } }, progress = 'Disconnecting the battery...' },
    parts   = { label = 'Strip car parts', icon = 'fas fa-screwdriver-wrench', ms = 8000, cd = 180, minLevel = 0, xp = 7, anim = wrench, text = 'Parts stripped.',
                outputs = { { item = 'car_part_scrap', min = 1, max = 3 } }, progress = 'Stripping parts...' },
    metal   = { label = 'Cut scrap metal', icon = 'fas fa-scissors', ms = 7000, cd = 150, minLevel = 0, xp = 5, anim = lift, text = 'Metal cut.',
                outputs = { { item = 'metalscrap', min = 3, max = 6 } }, progress = 'Cutting scrap metal...' },
}

Config.Nodes = {}
for _, w in ipairs(wrecks) do
    for key, p in pairs(parts) do
        Config.Nodes[w.id .. '_' .. key] = {
            label = p.label, icon = p.icon, coords = w.coords, radius = 2.5, minLevel = p.minLevel,
            ms = p.ms, cooldownSec = p.cd, perPlayerCdSec = 20, xp = p.xp, anim = p.anim,
            outputs = p.outputs, repChance = key == 'engine' and 0.5 or 0.15, progressLabel = p.progress, doneText = p.text,
            statPerOutput = false,
        }
    end
end

Config.WearWarnPercent = 20

Config.Text = {
    notOnDuty = 'You cannot do that right now.',
    needLevel = 'You need scrapyard level %d for that.',
    tooFar = 'You are too far away.',
    cooling = 'This wreck has been stripped bare. Try another or come back later.',
    busy = 'Someone else is working on this one.',
    needTool = 'You need a %s.',
    needItem = 'You need more %s.',
    invFull = 'You cannot carry that.',
    failed = 'That did not work.',
    broke = 'Your %s broke!', wearWarn = 'Your %s is at %d%%.',
    capped = 'The yard cannot pay out any more right now. Come back later.',
    working = 'Working...',
    signedOn = '', signOnHint = '',
}
