Config = {}

--[[ README: WHAT THIS RESOURCE DOES AND WHAT IT DOES NOT

 realistic-combat = hit-location reactions for NPCs ONLY (never the player).

   * HOW MUCH a bullet hurts is NOT decided here. realistic-weapons sets the per-weapon
     damage multiplier (SetWeaponDamageModifier). This script reads the damage that already
     happened and then only (a) refunds part of it for limb hits, (b) kills on a head hit,
     (c) adds a limp / shaky aim / stagger / light bleed. It never multiplies damage again.
   * Player wounds, bleeding, stagger and limp are owned by qb-ambulancejob
     (Config.WeaponClasses, StaggerAreas, CriticalAreas). Not duplicated here.
   * Recoil is qb-weapons client/recoil.lua. Dispatch alerts are ps-dispatch.

 Detection is event driven (gameEventTriggered / CEventNetworkEntityDamage). Nothing scans peds
 and nothing runs while no NPC has been hit; the effect timer thread sleeps itself when idle.

 Weapon groups used below: pistol, smg, rifle, mg, shotgun, sniper, heavy, melee, thrown
 (taken from the Group tag in weapons.meta, so addon weapons are covered automatically).
--]]

Config.Enabled = true -- master switch

-- Which NPCs are affected.
--   'combat'  = only peds currently fighting the player (original behaviour: shopkeepers,
--               taxi drivers, prisoners and ordinary pedestrians are never touched)
--   'player'  = any ped the player damaged
--   'all'     = any ped damaged by anyone near the player
Config.Scope = 'combat'
Config.AffectAnimals = false -- true = animals also get limb / headshot handling (hunting)

Config.ScanRadius = 120.0 -- NPC hits further than this from the player are ignored (meters)
Config.ScanInterval = 500 -- LEGACY, no longer used (the periodic ped scan was removed)
Config.PollInterval = 150 -- ms between effect-timer ticks (limp / aim decay / bleed); only runs while an affected ped exists

-- Same bone -> body part mapping as qb-ambulancejob/config.lua, kept in sync so a headshot
-- means the same thing for NPCs as it does for the player.
Config.Bones = {
    [0]     = 'NONE',
    [31085] = 'HEAD',
    [31086] = 'HEAD',
    [39317] = 'NECK',
    [57597] = 'SPINE',
    [23553] = 'SPINE',
    [24816] = 'SPINE',
    [24817] = 'SPINE',
    [24818] = 'SPINE',
    [10706] = 'UPPER_BODY',
    [64729] = 'UPPER_BODY',
    [11816] = 'LOWER_BODY',
    [45509] = 'LARM',
    [61163] = 'LARM',
    [18905] = 'LHAND',
    [58271] = 'LLEG',
    [63931] = 'LLEG',
    [2108]  = 'LFOOT',
    [14201] = 'LFOOT',
    [40269] = 'RARM',
    [28252] = 'RARM',
    [57005] = 'RHAND',
    [36864] = 'RLEG',
    [51826] = 'RLEG',
    [20781] = 'RFOOT',
    [52301] = 'RFOOT',
}

-- HEAD/NECK: always a kill regardless of remaining health, once damage clears MinHeadshotDamage
-- (so a stray pellet at extreme range doesn't insta-kill, but any real hit does).
-- Only the weapon groups listed in HeadshotKillGroups can do it (a punch or a thrown bottle
-- to the head does not execute anyone). Vehicles, explosions and fire have no gun group and
-- never trigger it.
Config.HeadshotBones = { HEAD = true, NECK = true }
Config.MinHeadshotDamage = 5
Config.HeadshotKillGroups = {
    pistol = true, smg = true, rifle = true, mg = true, shotgun = true, sniper = true,
}

-- Limb damage scaling for NPCs (1.0 = full damage, torso). The missing share is given back
-- as health right after the hit, so the damage multiplier in realistic-weapons stays the
-- single source of truth. Set a part to 1.0 (or remove it) to disable that part.
Config.PartDamageScale = {
    LARM = 0.80, RARM = 0.80,
    LHAND = 0.65, RHAND = 0.65,
    LLEG = 0.80, RLEG = 0.80,
    LFOOT = 0.65, RFOOT = 0.65,
}

-- SPINE/UPPER_BODY hits have a chance to stagger (ragdoll briefly) on top of normal damage.
Config.StaggerChance = {
    SPINE = 55,
    UPPER_BODY = 45,
}
-- Multiplier on the chance above by weapon group: only big calibres really knock people
-- down. Groups not listed use DefaultStaggerScale. Set everything to 1.0 for the old
-- "any weapon" behaviour.
Config.StaggerGroupScale = {
    shotgun = 1.2, sniper = 1.2, heavy = 1.0, mg = 0.8, rifle = 0.7,
    pistol = 0.3, smg = 0.2, melee = 0.0, thrown = 0.0,
}
Config.DefaultStaggerScale = 0.5
Config.StaggerCooldown = 4000 -- ms per ped between two staggers (no chain-ragdoll)
Config.StaggerDuration = { 800, 1500 } -- SetPedToRagdoll min / max ms

-- Leg/foot hits slow the ped's movement for a while, simulating a limp. Multiplier applies to
-- MoveRateOverride (1.0 = normal speed). Stacks up to 10 hits before capping at MinMoveRate.
Config.LegBones = { LLEG = true, RLEG = true, LFOOT = true, RFOOT = true }
Config.LegHitSlowStep = 0.15
Config.MinMoveRate = 0.4
Config.LimpDuration = 8000 -- ms a leg hit's slow effect lasts before decaying back

-- Arm hits reduce accuracy for a while (shaky aim), simulating a hit firing arm.
Config.ArmBones = { LARM = true, RARM = true, LHAND = true, RHAND = true }
Config.ArmHitAccuracyPenalty = 20 -- flat percentage points removed from SetPedAccuracy
Config.ArmHitDuration = 10000 -- ms before accuracy penalty decays

-- Light bleeding for NPCs (they have no ambulance injury system). Off by default.
-- Chance is rolled per bullet hit on the listed parts. Bleeding never takes a ped below
-- MinHealth, so it weakens but does not kill.
Config.NpcBleed = {
    Enabled = false,
    Chance = 35,                 -- percent per qualifying hit
    Parts = { SPINE = true, UPPER_BODY = true, LOWER_BODY = true, LLEG = true, RLEG = true },
    Groups = { pistol = true, smg = true, rifle = true, mg = true, shotgun = true, sniper = true },
    TickMs = 2000,
    TickDamage = 3,
    MaxTicks = 8,
    MinHealth = 110,
}
