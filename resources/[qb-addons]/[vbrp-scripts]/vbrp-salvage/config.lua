-- ============================================================================
--  vbrp-salvage  -  configuration (shared: client + server; the SERVER is the only authority)
--  Open activity (no job): dive at wreck sites with a Diving Salvage Kit (consumed per dive), sell the finds
--  at the dockside salvage buyer or break plating down at the bench.
--  Underwater site coordinates are the well-known GTA V wrecks; the dock is a best estimate. VERIFY marks the
--  unconfirmed ones. Use /vbrpsalvagepos (admins) to read positions.
-- ============================================================================
Config = {}

Config.Debug = false
Config.Economy = 'vbrp-economy'
Config.Track = 'salvage'
Config.Title = 'Salvage'
Config.FlagPrefix = 'salvage_'
Config.PayoutSource = 'salvage_pay'
Config.Stat = 'salvage_dives'
Config.Job = nil

Config.Hub = {
    label = 'Salvage Buyer', menuText = 'Bring me what the sea gave up. Dive kits sold here.',
    model = 's_m_y_dockwork_01',
    coords = vec4(-298.0, 6628.0, 7.5, 135.0),                        -- VERIFY (Paleto Bay dock)
    interactDistance = 2.5, benchReach = 25.0, scenario = 'WORLD_HUMAN_CLIPBOARD', icon = 'fas fa-anchor',
    blip = { sprite = 427, color = 29, scale = 0.85, name = 'Salvage Dock' },
}
Config.BenchLabel = 'Breaking bench'
Config.SellHint = 'Fixed dock prices.'

Config.Anti = {
    minElapsedFactor = 0.85, nonceTtlExtraSec = 20, startGapMs = 1500, rateWindowSec = 30, rateMax = 10,
    reach = 6.0, zTolerance = 40.0,
}
Config.Rewards = { generalXpShare = 0.2 }

Config.Shop = {
    { item = 'diving_salvage_kit', price = 45, minLevel = 0, amounts = { 1, 3 }, desc = 'Tank, mask and regulator. One kit is used per dive.' },
}

Config.Recipes = {
    { id = 'break_plating', label = 'Break down wreck plating', minLevel = 2, ms = 7000, xp = 6,
      inputs = { wreck_plating = 1 }, outputs = { steel = 1, metalscrap = 3 } },
    { id = 'open_crate', label = 'Open a salvage crate', minLevel = 4, ms = 9000, xp = 10,
      inputs = { salvage_crate = 1 }, outputs = { aluminum = 3, copper = 2, steel = 2 } },
}

Config.Buyer = {
    prices = { wreck_plating = 24, salvage_crate = 80, metalscrap = 5, steel = 14, aluminum = 9, copper = 12 },
    maxItemsPerSale = 60, source = 'salvage_sell', xpPerUnits = 8,
}

Config.Anim = { process = { dict = 'mini@repair', clip = 'fixing_a_player', flags = 49 } }       -- VERIFY clip

-- ---------------------------------------------------------------------------
--  Dive sites (z = seabed depth). ztol keeps the diver within ~8 m of the wreck depth (the server checks it).
-- ---------------------------------------------------------------------------
local dive = { dict = 'mini@repair', clip = 'fixing_a_player', flags = 49 }                       -- VERIFY a nicer underwater clip

local function site(label, coords, minLevel, cd)
    return {
        label = label, icon = 'fas fa-water', coords = coords, radius = 12.0, ztol = 12.0, minLevel = minLevel,
        ms = 12000, cooldownSec = cd, perPlayerCdSec = 30, xp = 16, anim = dive, inputs = { diving_salvage_kit = 1 },
        weighted = {
            { item = 'wreck_plating', w = 55, min = 1, max = 2 },
            { item = 'salvage_crate', w = 18, min = 1, max = 1 },
            { item = 'metalscrap',    w = 27, min = 2, max = 5 },
        },
        rolls = { 1, 2 }, repChance = 0.35, progressLabel = 'Salvaging the wreck...', doneText = 'Salvage recovered.',
        blip = { sprite = 427, color = 29, scale = 0.7, name = 'Dive Site' },
    }
end

Config.Nodes = {
    plane_paleto = site('Search the sunken plane', vec3(-942.4, 6608.8, -20.5), 0, 420),             -- sunken plane off Paleto (known GTA V wreck) VERIFY depth
    wreck_chumash = site('Search the wreck', vec3(-3330.0, 1020.0, -15.0), 5, 480),                   -- VERIFY (estimate)
    cargo_ship = site('Search the sunken cargo ship', vec3(3199.8, -379.0, -22.5), 12, 600),          -- known sunken cargo ship, far east coast
}
Config.Nodes.cargo_ship.xp = 24
Config.Nodes.cargo_ship.rolls = { 2, 3 }
Config.Nodes.cargo_ship.radius = 25.0

Config.WearWarnPercent = 20

Config.Text = {
    notOnDuty = 'You cannot do that right now.',
    needLevel = 'You need salvage level %d for that.',
    tooFar = 'You are too far away. Dive down to the wreck.',
    cooling = 'This wreck was just picked over. Try another or come back later.',
    busy = 'Another diver is working this wreck.',
    needTool = 'You need a %s.',
    needItem = 'You need a %s to dive.',
    invFull = 'You cannot carry that.',
    failed = 'That did not work.',
    broke = 'Your %s broke!', wearWarn = 'Your %s is at %d%%.',
    capped = 'The dock cannot pay out any more right now. Come back later.',
    working = 'Salvaging...',
    signedOn = '', signOnHint = '',
}
