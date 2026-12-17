--[[
    Apex Weapon Lab: WeaponFlags catalog
    ────────────────────────────────────────────────────────────
    The <WeaponFlags> element is one space-separated string of
    flag names. The editor shows the known ones below as named
    checkboxes, grouped; anything it does not recognise in the
    current value is PRESERVED verbatim and listed under
    "custom", so an exotic addon weapon never loses flags by
    being opened in the lab.
]]

WeaponFlags = WeaponFlags or {}

local G = {}
local function group(label, flags)
    G[#G + 1] = { label = label, flags = flags }
end

group('Core behaviour', {
    { 'Gun',              'This is a firearm: enables gun aiming, reticule and gun tasks.' },
    { 'CarriedInHand',    'Weapon model is held in the hand while equipped.' },
    { 'UsableOnFoot',     'Can be used while on foot.' },
    { 'UsableInCover',    'Can be aimed and fired from cover.' },
    { 'UsableClimbing',   'Stays usable while climbing.' },
    { 'UsableUnderwater', 'Can be fired underwater.' },
    { 'TwoHanded',        'Held with both hands: drives holstering, drive-by limits and anims.' },
    { 'NotAWeapon',       'Tool, not a weapon (phone, flashlight-style items).' },
    { 'OnlyAllowFiring',  'Restricts the item to firing interactions only.' },
})

group('Aiming & lock-on', {
    { 'CanFreeAim',          'Free aim allowed (almost every gun has this).' },
    { 'CanLockonOnFoot',     'Gamepad soft-lock may target with this weapon on foot.' },
    { 'CanLockonInVehicle',  'Soft-lock allowed during drive-bys.' },
    { 'CanBeAimedLikeGunWithoutFiring', 'Aimable like a gun even if it never fires.' },
    { 'Homing',              'Projectiles home onto the locked target (homing launcher).' },
    { 'IgnoreStrafing',      'Aiming does not force strafe movement.' },
    { 'DisableCombatRoll',   'Blocks the combat roll while this weapon is out.' },
    { 'NoAutoRunWhenFiring', 'Suppresses auto-run while the trigger is held.' },
})

group('Animation & handling', {
    { 'AnimReload',       'Reload comes from an animation (nearly all firearms).' },
    { 'AnimCrouchFire',   'Has dedicated crouch-fire animations.' },
    { 'UseLoopedReloadAnim', 'Reload loops per round (pump shotguns): pairs with BulletsPerAnimLoop.' },
    { 'AllowEarlyExitFromFireAnimAfterBulletFired', 'Fire anim can be cut as soon as the round leaves: snappier follow-ups.' },
    { 'DontBlendFireOutro', 'Skips blending out of the fire animation.' },
    { 'HasLowCoverReloads', 'Ships special reload anims for low cover.' },
    { 'HasLowCoverSwaps',  'Ships special weapon-swap anims for low cover.' },
    { 'NoLeftHandIK',     'Left hand is NOT attached to the weapon (pistols).' },
    { 'NoLeftHandIKWhenBlocked', 'Drops left-hand IK when the weapon is pressed against a wall.' },
    { 'DisableLeftHandIkInCover', 'Drops left-hand IK while in cover.' },
    { 'TreatAsOneHandedInCover', 'Cover system handles it as one-handed.' },
    { 'LongWeapon',       'Treated as a long gun for holstering/vehicle checks.' },
    { 'ProcessGripAnim',  'Runs the grip-attachment animation logic.' },
    { 'AllowMeleeIntroAnim', 'Plays a melee intro before striking.' },
    { 'DisableIdleVariations', 'No idle fidget animations with this weapon.' },
})

group('Ballistics & damage', {
    { 'Silenced',            'Engine treats every shot as suppressed (AI hearing, stealth).' },
    { 'ArmourPenetrating',   'Rounds ignore armour (Mk II AP ammo behaviour).' },
    { 'SuppressGunshotEvent','Shots do not raise AI gunshot events: quiet on the radar.' },
    { 'ApplyBulletForceOffsetInLocalSpace', 'Bullet impulse offset computed in local space.' },
    { 'IgnoreHelmets',       'Headshots ignore helmet protection.' },
    { 'UsePlaneExplosionDamageCapInMP', 'Caps explosion damage against planes online.' },
    { 'ForceEjectShellAfterFiring', 'Always ejects a casing after each shot.' },
    { 'CreateVisibleOrdnance', 'Projectile model is visible in the weapon before launch (RPG rocket).' },
})

group('Thrown & detonation', {
    { 'Thrown',            'Thrown weapon (grenades, molotovs).' },
    { 'CookWhileAiming',   'Fuse cooks while the throw is held.' },
    { 'DropWhenCooked',    'Cooked too long: the ped drops it.' },
    { 'ManualDetonation',  'Detonated by the player (sticky bombs).' },
    { 'NotAllowedForDriveby', 'Cannot be used for drive-bys.' },
})

group('Melee', {
    { 'MeleeBlade', 'Bladed melee weapon: knife wounds, stab reactions.' },
    { 'MeleeClub',  'Blunt melee weapon: club impacts.' },
    { 'MeleeFist',  'Fist-type melee (knuckle dusters).' },
    { 'AllowCloseQuarterKills', 'Enables stealth/CQC takedowns.' },
})

group('First person', {
    { 'UseFPSAimIK',            'First-person aim IK enabled.' },
    { 'UseFPSSecondaryMotion',  'Secondary motion (sway/settle) in first person.' },
    { 'HasFPSProjectileWeaponAnims', 'Has first-person projectile animations.' },
    { 'AttachFPSLeftHandIKToRight', 'Left hand IK rides the right hand in FP.' },
    { 'FPSOnlyExitFireAnimAfterRecoilEnds', 'FP fire anim holds until recoil settles.' },
    { 'BlockFirstPersonStateTransitionWhileFiring', 'No FP camera state changes mid-burst.' },
    { 'DisableFPSScope',        'Never use the first-person scope view.' },
    { 'DisableFPSAimForScope',  'Scoped aiming leaves first person.' },
    { 'EnableFPSRNGOnly',       'First person only for run-and-gun.' },
    { 'EnableFPSIdleOnly',      'First person only while idle.' },
    { 'UseAlternateFPDrivebyClipset', 'Alternate first-person drive-by clipset.' },
})

group('Misc', {
    { 'DontSwapWeaponIfNoAmmo', 'Auto-swap on empty is disabled.' },
    { 'DelayedFiringAfterAutoSwap', 'Short delay before firing after an auto swap.' },
    { 'QuitTransitionToIdleIntroOnWeaponChange', 'Skips idle intro when switching away.' },
    { 'UseLeftHandIkWhenAiming', 'Forces left-hand IK during aim.' },
})

WeaponFlags.Groups = G

WeaponFlags.Known = {}
for _, g in ipairs(G) do
    for _, f in ipairs(g.flags) do
        WeaponFlags.Known[f[1]] = true
    end
end

--- Split a <WeaponFlags> string into { known = {name=true}, custom = {..} }
function WeaponFlags.Parse(s)
    local known, custom = {}, {}
    for token in tostring(s or ''):gmatch('%S+') do
        if WeaponFlags.Known[token] then
            known[token] = true
        else
            custom[#custom + 1] = token
        end
    end
    return known, custom
end

--- Default flags string per class, used when nothing better is known.
WeaponFlags.ClassDefaults = {
    pistol  = 'CarriedInHand Gun CanLockonOnFoot CanLockonInVehicle CanFreeAim AnimReload AnimCrouchFire UsableOnFoot UsableInCover NoLeftHandIK UseFPSAimIK UseFPSSecondaryMotion',
    smg     = 'CarriedInHand Gun CanLockonOnFoot CanLockonInVehicle CanFreeAim TwoHanded AnimReload AnimCrouchFire UsableOnFoot UsableInCover UseFPSAimIK UseFPSSecondaryMotion',
    rifle   = 'CarriedInHand Gun CanLockonOnFoot CanFreeAim TwoHanded AnimReload AnimCrouchFire UsableOnFoot UsableInCover LongWeapon UseFPSAimIK UseFPSSecondaryMotion',
    mg      = 'CarriedInHand Gun CanFreeAim TwoHanded AnimReload UsableOnFoot UsableInCover LongWeapon UseFPSAimIK',
    sniper  = 'CarriedInHand Gun CanFreeAim TwoHanded AnimReload UsableOnFoot UsableInCover LongWeapon DisableCombatRoll UseFPSAimIK',
    shotgun = 'CarriedInHand Gun CanLockonOnFoot CanFreeAim TwoHanded AnimReload AnimCrouchFire UsableOnFoot UsableInCover LongWeapon UseLoopedReloadAnim UseFPSAimIK',
    heavy   = 'CarriedInHand Gun CanFreeAim TwoHanded AnimReload UsableOnFoot LongWeapon CreateVisibleOrdnance UseFPSAimIK',
    thrown  = 'CarriedInHand Thrown CookWhileAiming DropWhenCooked UsableOnFoot CanFreeAim',
    melee   = 'CarriedInHand MeleeBlade UsableOnFoot AllowCloseQuarterKills',
    misc    = 'CarriedInHand UsableOnFoot',
}
