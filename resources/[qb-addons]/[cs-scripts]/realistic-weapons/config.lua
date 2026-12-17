Config = Config or {}

--[[ README: THE DAMAGE MODEL (read this before changing numbers anywhere)

 Who decides what a bullet does (single source of truth per layer):

   1. WEAPON DAMAGE (how hard a gun hits) ........ THIS resource ONLY (realistic-weapons).
        Final = weapons.meta base damage x multiplier below, via SetWeaponDamageModifier.
        Multiplier lookup order for a weapon hash:
          a) Config.DamageModifiers[hash]            (per-weapon override, always wins)
          b) Config.GroupDamage[group of the weapon] (fallback so ANY addon weapon is covered)
          c) 1.0 (no change)
        SetWeaponDamageModifier is an absolute SET (not a stack), so applying it twice is
        harmless. It is client-local and applies to every shooter that client simulates
        (the player AND NPCs using that weapon), which is intended.
        Nothing else on the server calls SetWeaponDamageModifier / SetPlayerWeaponDamageModifier.
        Do NOT add multipliers in another script or you will double up.

   2. HIT LOCATION on NPCs (head kill, limb scaling, limp, stagger, bleed) ... realistic-combat.
        It reads the already-multiplied damage and only refunds/adds on top, never re-multiplies.

   3. HIT LOCATION on the PLAYER (injuries, bleeding, stagger, limp, sprint lock) ... qb-ambulancejob
        (Config.WeaponClasses / StaggerAreas / CriticalAreas). realistic-combat deliberately does
        NOT touch the player, so nothing is applied twice. NOTE: ambulancejob compares the damage
        dealt against Config.DamageMinorToMajor (35); because the multipliers here raise damage,
        most rifle/pistol hits now count as "major". Raise that value in qb-ambulancejob if you
        want more minor wounds.

   4. RECOIL ....................................... qb-weapons client/recoil.lua (camera pitch kick).
      AUTO-FIRE SWAY ............................... this resource (heading/pitch jitter, symmetric).
      Both stack on purpose (kick climbs, sway jitters sideways).

   5. DISPATCH ALERT ............................... ps-dispatch (already skips silenced weapons).
      This resource only skips the muzzle smoke puff for silenced weapons.

   6. ARMOUR ....................................... GTA native armour absorption, untouched.

 Groups: pistol, smg, rifle, mg, shotgun, sniper, heavy (launchers: never scaled), melee, thrown.
 Group comes from GetWeapontypeGroup (the Group tag in weapons.meta) unless you force it in
 Config.WeaponGroupOverride.
--]]

-- Master switch. false = this resource does nothing (all modifiers reset to 1.0).
Config.Enabled = true

-- Fallback multipliers for any weapon NOT listed in Config.DamageModifiers (addon weapons,
-- future DLC). Per-weapon values below always win. 'heavy' is launchers/explosives: keep 1.0.
Config.GroupDamage = {
    pistol  = 1.8,
    smg     = 1.5,
    rifle   = 2.1,
    mg      = 2.0,
    shotgun = 2.5,
    sniper  = 3.5,
    heavy   = 1.0,
    melee   = 1.0,
    thrown  = 1.0,
}

-- Force a weapon into a group (affects fallback damage, sway and heavy-weapon rules).
-- Example: [`weapon_myrifle`] = 'sniper'
Config.WeaponGroupOverride = {}

-- Player melee: applied with SetPlayerMeleeWeaponDamageModifier (fists AND melee weapons).
-- 1.0 = untouched (the native is not even called).
Config.Melee = {
    PlayerMultiplier = 1.0,
}

-- Heavy weapon fatigue: while one of these is in hand the player may sprint for SprintSeconds,
-- after which sprint is blocked (input only, no persistent state) for RecoverSeconds.
-- Standing/walking recovers the sprint budget.
Config.HeavyWeapons = {
    Enabled = true,
    Groups = { mg = true, heavy = true },
    Weapons = {              -- extra hashes: [`weapon_x`] = true
        [`weapon_heavysniper`] = true,
        [`weapon_heavysniper_mk2`] = true,
    },
    Exclude = {},            -- hashes never counted as heavy: [`weapon_x`] = true
    SprintSeconds = 6,
    RecoverSeconds = 4,
}

-- Per-weapon damage overrides (kept key-compatible with the old config).
-- Base GTA damage values sit around 20-40 for most firearms, letting peds soak 4-6 body
-- shots. These modifiers scale SetWeaponDamageModifier so effective damage lands closer to
-- real-world lethality: pistols ~2-4 hits, rifles ~2-3 hits, shotguns/snipers ~1 hit up close.
-- Hunting rifle (meta 101 dmg) and the snipers are one-shot on torso/head by design.
Config.DamageModifiers = {
    -- Handguns
    [`weapon_pistol`] = 1.8,
    [`weapon_pistol_mk2`] = 1.9,
    [`weapon_combatpistol`] = 1.8,
    [`weapon_appistol`] = 1.7,
    [`weapon_pistol50`] = 2.6,
    [`weapon_snspistol`] = 1.7,
    [`weapon_heavypistol`] = 2.0,
    [`weapon_vintagepistol`] = 1.7,
    [`weapon_marksmanpistol`] = 2.8,
    [`weapon_revolver`] = 2.4,
    [`weapon_revolver_mk2`] = 2.4,
    [`weapon_doubleaction`] = 2.2,
    [`weapon_snspistol_mk2`] = 1.7,
    [`weapon_raypistol`] = 1.8,
    [`weapon_ceramicpistol`] = 1.8,
    [`weapon_navyrevolver`] = 2.3,
    [`weapon_gadgetpistol`] = 1.6,
    [`weapon_pistolxm3`] = 1.9,

    -- Submachine Guns
    [`weapon_microsmg`] = 1.5,
    [`weapon_smg`] = 1.6,
    [`weapon_smg_mk2`] = 1.6,
    [`weapon_assaultsmg`] = 1.6,
    [`weapon_combatpdw`] = 1.7,
    [`weapon_machinepistol`] = 1.5,
    [`weapon_minismg`] = 1.4,
    [`weapon_raycarbine`] = 1.6,
    [`weapon_tecpistol`] = 1.5,

    -- Shotguns (devastating at close range, GTA already falls off hard at range)
    [`weapon_pumpshotgun`] = 2.6,
    [`weapon_sawnoffshotgun`] = 2.8,
    [`weapon_assaultshotgun`] = 2.2,
    [`weapon_bullpupshotgun`] = 2.3,
    [`weapon_musket`] = 3.0,
    [`weapon_heavyshotgun`] = 2.4,
    [`weapon_dbshotgun`] = 2.9,
    [`weapon_autoshotgun`] = 2.1,
    [`weapon_pumpshotgun_mk2`] = 2.6,
    [`weapon_combatshotgun`] = 2.3,

    -- Assault Rifles (2-3 hit kill unarmored)
    [`weapon_assaultrifle`] = 2.0,
    [`weapon_assaultrifle_mk2`] = 2.1,
    [`weapon_carbinerifle`] = 2.2,
    [`weapon_carbinerifle_mk2`] = 2.3,
    [`weapon_advancedrifle`] = 1.9,
    [`weapon_specialcarbine`] = 2.1,
    [`weapon_bullpuprifle`] = 2.0,
    [`weapon_compactrifle`] = 1.9,
    [`weapon_specialcarbine_mk2`] = 2.2,
    [`weapon_bullpuprifle_mk2`] = 2.1,
    [`weapon_militaryrifle`] = 2.2,
    [`weapon_heavyrifle`] = 2.3,
    [`weapon_tacticalrifle`] = 2.1,

    -- Light Machine Guns
    [`weapon_mg`] = 2.0,
    [`weapon_combatmg`] = 2.1,
    [`weapon_gusenberg`] = 1.9,
    [`weapon_combatmg_mk2`] = 2.1,

    -- Sniper Rifles (near-instant kill on torso/head)
    [`weapon_sniperrifle`] = 4.5,
    [`weapon_heavysniper`] = 5.5,
    [`weapon_marksmanrifle`] = 3.2,
    [`weapon_remotesniper`] = 4.5,
    [`weapon_heavysniper_mk2`] = 5.5,
    [`weapon_marksmanrifle_mk2`] = 3.2,
    [`weapon_precisionrifle`] = 3.6,

    -- Heavy Weapons
    [`weapon_minigun`] = 1.8,
    [`weapon_railgun`] = 6.0,
    [`weapon_rayminigun`] = 1.8,

    -- Custom Weapons (NoobySloth Custom-Weapons pack)
    [`weapon_ak47`] = 2.2,
    [`weapon_de`] = 2.3,
    [`weapon_fnx45`] = 1.8,
    [`weapon_m4`] = 2.1,
    [`weapon_hk416`] = 2.1,
    [`weapon_mk14`] = 2.6,
    [`weapon_m110`] = 2.8,
    [`weapon_huntingrifle`] = 3.0,
    [`weapon_ar15`] = 2.1,
    [`weapon_m9`] = 1.8,
    [`weapon_m70`] = 2.5,
    [`weapon_m1911`] = 1.9,
    [`weapon_mac10`] = 1.5,
    [`weapon_uzi`] = 1.5,
    [`weapon_mp9`] = 1.5,
    [`weapon_mossberg`] = 2.6,
    [`weapon_remington`] = 2.6,
    [`weapon_scarh`] = 2.2,
    [`weapon_mp5`] = 1.6,
    [`weapon_ak74`] = 2.1,
    [`weapon_aks74`] = 1.9,
    [`weapon_glock18c`] = 1.7,
    [`weapon_glock22`] = 1.8,
    [`weapon_perforator`] = 2.0,
}

-- Lingering muzzle smoke puff on every shot, on top of the game's default muzzle flash.
-- Uses the base-game 'core' ptfx dictionary so no custom stream assets are needed.
-- Attaches to the weapon object's own 'gun_muzzle' bone (not a ped bone), which is the
-- barrel tip and already correctly positioned/rotated for every weapon model.
Config.MuzzleSmoke = {
    enabled = true,
    skipWhenSilenced = true, -- no weapon-barrel puff when a suppressor is fitted
    assetDict = 'core',
    assetName = 'muz_smoke',
    boneName = 'gun_muzzle',
    offset = vector3(0.0, 0.0, 0.0),
    rotation = vector3(0.0, 0.0, 0.0),
    scale = 1.0,
}

-- Extra smoke puff on the ped's own firing-hand bone, on top of Config.MuzzleSmoke.
-- This one attaches to the PED (SKEL_R_HAND), not the weapon object, so it fires for
-- every weapon regardless of that weapon's own bone layout.
Config.HandSmoke = {
    enabled = true,
    assetDict = 'core',
    assetName = 'muz_smoke',
    boneName = 'SKEL_R_HAND',
    offset = vector3(0.0, 0.1, 0.0),
    rotation = vector3(0.0, 0.0, 0.0),
    scale = 0.6,
}

-- Reload realism: getting shot or starting to sprint cancels an in-progress reload animation
-- (ClearPedTasks). Note qb-weapons already owns ammo/reload logic (progress bar + AutoLoad
-- from inventory), so this is animation-level only and only runs while a firearm is in hand.
Config.InterruptReloadOnDamage = true
Config.InterruptReloadOnSprint = true
-- Force the reload animation when the clip is empty but ammo remains in reserve. GTA already
-- auto-reloads and qb-weapons AutoLoad feeds the weapon, so this is OFF by default.
Config.EnableEmptyMagLockout = false
Config.ReloadCheckInterval = 100 -- ms between checks while a firearm is in hand (unarmed: 500)

-- Fallback sway (degrees per shot) by group for full-auto classes when a weapon is not in
-- Config.AutoFireSway. Set a weapon to 0 in Config.AutoFireSway to make it sway-free.
-- Semi-auto classes (pistol, shotgun, sniper) intentionally have none.
Config.GroupAutoSway = {
    smg = 0.5,
    rifle = 0.6,
    mg = 0.8,
}

-- Full-auto weapons only: every shot fired gets a small random heading/pitch jitter on top
-- of qb-weapons' directional recoil climb, so sustained fire isn't laser-accurate. Semi-auto
-- pistols, shotguns, and sniper/marksman rifles are intentionally excluded and stay precise.
-- Value is the max random offset in degrees applied per shot (moderate = usable but
-- noticeably less accurate under sustained fire).
Config.AutoFireSway = {
    [`weapon_microsmg`] = 0.6,
    [`weapon_smg`] = 0.5,
    [`weapon_smg_mk2`] = 0.5,
    [`weapon_assaultsmg`] = 0.5,
    [`weapon_combatpdw`] = 0.5,
    [`weapon_machinepistol`] = 0.6,
    [`weapon_minismg`] = 0.5,
    [`weapon_raycarbine`] = 0.5,

    [`weapon_assaultrifle`] = 0.6,
    [`weapon_assaultrifle_mk2`] = 0.6,
    [`weapon_carbinerifle`] = 0.6,
    [`weapon_carbinerifle_mk2`] = 0.6,
    [`weapon_advancedrifle`] = 0.6,
    [`weapon_specialcarbine`] = 0.6,
    [`weapon_bullpuprifle`] = 0.6,
    [`weapon_compactrifle`] = 0.6,
    [`weapon_specialcarbine_mk2`] = 0.6,
    [`weapon_bullpuprifle_mk2`] = 0.6,
    [`weapon_militaryrifle`] = 0.6,
    [`weapon_heavyrifle`] = 0.6,
    [`weapon_tacticalrifle`] = 0.6,

    [`weapon_mg`] = 0.8,
    [`weapon_combatmg`] = 0.8,
    [`weapon_gusenberg`] = 0.7,
    [`weapon_combatmg_mk2`] = 0.8,

    [`weapon_minigun`] = 0.9,
    [`weapon_rayminigun`] = 0.9,

    -- Custom Weapons (NoobySloth Custom-Weapons pack, full-auto only)
    [`weapon_ak47`] = 0.6,
    [`weapon_m4`] = 0.6,
    [`weapon_hk416`] = 0.6,
    [`weapon_ar15`] = 0.6,
    [`weapon_mac10`] = 0.6,
    [`weapon_uzi`] = 0.6,
    [`weapon_mp9`] = 0.6,
    [`weapon_mp5`] = 0.5,
    [`weapon_ak74`] = 0.6,
    [`weapon_aks74`] = 0.6,
    [`weapon_scarh`] = 0.6,
}
