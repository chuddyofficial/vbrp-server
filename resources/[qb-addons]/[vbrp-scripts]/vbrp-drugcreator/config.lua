Config = {}

-- ACE objects allowed to use every staff action in this resource (placement,
-- recipe setup, deleting zones/labs). 'admin' and 'god' cover the existing
-- VBRP staff hierarchy (see server.cfg PERMISSIONS block); 'drugcreator' is a
-- dedicated object for staff who should only get this tool. Grant it with:
--   add_ace group.<rank> drugcreator allow
Config.PermissionObjects = { 'god', 'admin', 'drugcreator' }

-- Item every grow zone slot yields on harvest, before it's processed at a
-- lab into whatever finished item that recipe specifies. Only drug types
-- with growRequired = true consume this; lab-only types (pill, powder, ...)
-- consume Config.DrugTypes[type].rawItem instead.
Config.RawPlantItem = 'raw_drug_plant'

Config.GrowZone = {
    slotsPerZone = 4,
    growTimeMs = 20 * 60 * 1000, -- real-time ms for a planted slot to become ready
    interactionDistance = 1.5,
}

Config.Lab = {
    interactionDistance = 1.5,
}

Config.Dispatch = {
    harvestChance = 35, -- 0-100, rolled on every grow-zone harvest
    processChance = 60, -- 0-100, rolled on every lab process/craft
}

-- Placement-mode prop shown while staff are lining up a new grow zone / lab.
Config.PlacementProp = 'prop_bunker_target'

Config.Blips = {
    growZone = { sprite = 140, color = 2, scale = 0.7, label = 'Grow Zone (Staff)' },
    lab = { sprite = 140, color = 1, scale = 0.7, label = 'Drug Lab (Staff)' },
}

--[[
============================================================
DRUG TYPES
============================================================
Each drug type is a self-contained lab "station": its own prop/model, its
own process timing and ingredient cost, and a default effect preset for
anything crafted at it. A lab is placed as one specific type (e.g. a pill
press), and only recipes of that type can be assigned to it.

To add a new drug type, copy one of these entries and change the values --
no other file needs to change for a purely config-driven type.

Fields:
  label          Display name shown in the lab-placement/recipe UI.
  labProp        Prop model spawned at the lab location as its station.
  growRequired   true  = must come from a grow zone harvest (consumes
                         Config.RawPlantItem).
                 false = lab-only; consumes `rawItem` x `rawItemAmount`
                         directly from the player's inventory instead.
  rawItem        Only used when growRequired = false. Existing QBCore item
                 consumed as the lab-only "ingredient" (e.g. chemicals).
  rawItemAmount  Quantity of the raw item consumed per craft.
  processTimeMs  How long the ox_lib progress bar takes.
  defaultEffectPreset  Key into Config.EffectPresets used when a recipe at
                       this lab type doesn't override its own preset.
]]
Config.DrugTypes = {
    joint = {
        label = 'Joint / Smokable',
        labProp = 'v_ilev_gc_ashtray',
        growRequired = true,
        processTimeMs = 25 * 1000,
        defaultEffectPreset = 'high',
    },
    pill = {
        label = 'Pill',
        labProp = 'prop_pill_press',
        growRequired = false,
        rawItem = 'chemicals',
        rawItemAmount = 3,
        processTimeMs = 35 * 1000,
        defaultEffectPreset = 'euphoric',
    },
    powder = {
        label = 'Powder',
        labProp = 'prop_meth_table',
        growRequired = true,
        processTimeMs = 40 * 1000,
        defaultEffectPreset = 'stimulant',
    },
    liquid = {
        label = 'Liquid / Syrup',
        labProp = 'prop_beaker',
        growRequired = false,
        rawItem = 'chemicals',
        rawItemAmount = 2,
        processTimeMs = 30 * 1000,
        defaultEffectPreset = 'sedative',
    },
    syringe = {
        label = 'Syringe / Injectable',
        labProp = 'prop_syringe_01',
        growRequired = false,
        rawItem = 'chemicals',
        rawItemAmount = 4,
        processTimeMs = 30 * 1000,
        defaultEffectPreset = 'stimulant_strong',
    },
}

--[[
============================================================
EFFECT PRESETS
============================================================
Named, reusable effect definitions applied client-side when a player
consumes a finished drug item. A recipe stores which preset it uses (set at
recipe-creation time, defaulting to its drug type's defaultEffectPreset),
so two "pill" recipes can still feel completely different.

Fields (all optional -- omit anything you don't want this preset to touch):
  duration        Total effect duration in ms.
  screenEffect    A GTA StartScreenEffect() name (drunk/high visuals).
  screenEffectLooped  true = looped effect (needs manual stop), false = one-shot.
  walkClipSet     A movement clipset (drunk stagger, sped-up walk, etc).
  camShake        { name, intensity } passed to ShakeGameplayCam.
  statusDelta     { hunger=, thirst=, stress= } added to QBCore metadata
                  (negative = drains it, positive = restores it).
  health          Flat health delta applied once (can be negative).
  armor           Flat armor delta applied once (can be negative).
  overdoseChance  0-100 chance this consumption instead triggers
                  Config.Overdose (see below) rather than the normal effect.
  customHandler   Optional: name of a function registered in
                  Config.CustomEffectHandlers for fully scripted behavior
                  beyond what the declarative fields above can express.
                  Runs client-side after the declarative fields (if any).
]]
Config.EffectPresets = {
    high = {
        duration = 90000,
        screenEffect = 'DrugsMichaelAliensFight',
        screenEffectLooped = true,
        walkClipSet = 'move_m@drunk@slightlydrunk',
        camShake = { name = 'DRUNK_SHAKE', intensity = 0.4 },
        statusDelta = { hunger = 15, stress = -10 },
        overdoseChance = 5,
    },
    euphoric = {
        duration = 60000,
        screenEffect = 'DrugsTrevorClownsFight',
        screenEffectLooped = true,
        camShake = { name = 'DRUNK_SHAKE', intensity = 0.25 },
        statusDelta = { stress = -25 },
        health = 10,
        overdoseChance = 8,
    },
    stimulant = {
        duration = 45000,
        screenEffect = 'DrugsMichaelAliensFightIn',
        screenEffectLooped = false,
        walkClipSet = 'move_m@fasterwalk',
        statusDelta = { hunger = -10, thirst = -10 },
        armor = 15,
        overdoseChance = 10,
    },
    stimulant_strong = {
        duration = 70000,
        screenEffect = 'DrugsMichaelAliensFightIn',
        screenEffectLooped = true,
        walkClipSet = 'move_m@fasterwalk',
        camShake = { name = 'DRUNK_SHAKE', intensity = 0.3 },
        statusDelta = { hunger = -20, thirst = -20 },
        armor = 25,
        overdoseChance = 20,
    },
    sedative = {
        duration = 80000,
        screenEffect = 'DrugsDrivingIn',
        screenEffectLooped = true,
        walkClipSet = 'move_m@drunk@moderatedrunk',
        camShake = { name = 'DRUNK_SHAKE', intensity = 0.5 },
        statusDelta = { stress = -15, thirst = 10 },
        health = -5,
        overdoseChance = 12,
    },
}

-- Bad-outcome mechanic. When a preset's overdoseChance hits, this fires
-- instead of the preset's normal effect.
Config.Overdose = {
    ragdollTimeMs = 8000,
    health = -40, -- flat health delta (can drop the player low, not below 1 -- see client/effects.lua)
    armor = -50,
    notifyMessage = 'Something feels very wrong...',
    dispatchAlert = true, -- fires an EMS-flavored ps-dispatch alert
}

--[[
Optional escape hatch for effects that need real scripted logic instead of
(or in addition to) the declarative fields above. Register a function here
and reference its key from an EffectPreset's `customHandler` field.
Runs client-side; receives the resolved preset table.
Example:
  Config.CustomEffectHandlers.high = function(preset)
      -- e.g. temporarily invert controls, spawn a hallucination ped, etc.
  end
]]
Config.CustomEffectHandlers = {}
