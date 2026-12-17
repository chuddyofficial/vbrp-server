--[[
    Apex Weapon Lab: CWeaponInfo field catalog
    ────────────────────────────────────────────────────────────
    THE single source of truth. Everything renders from here:
    the NUI editor, the XML generator, the AI assistant's system
    prompt and the server-side validation all read this table.

    Each entry:
      xml   dotted path inside <Item type="CWeaponInfo">
            ('Damage', 'Fx.FlashFx', 'Explosion.Default', ...)
      kind  'float' | 'int' | 'text' | 'enum' | 'bool' | 'vec2'
      tab   which editor tab owns it
      sec   card/section title inside the tab
      min/max/step   slider range for numeric kinds
      live  capability key when a runtime native can apply it
            instantly ('damage', 'recoilShake', 'spread'):
            the client probes which natives this artifact build
            actually ships and the UI badges LIVE accordingly
      enum  name of a list in Fields.Enums (kind = 'enum')
      def   base default used when nothing better is known
            (runtime snapshot and class defaults win over it)
]]

Fields = Fields or {}

Fields.Tabs = {
    { key = 'damage',   label = 'Damage',            icon = 'bolt'   },
    { key = 'accuracy', label = 'Accuracy & Recoil', icon = 'target' },
    { key = 'timing',   label = 'Fire Rate & Timing',icon = 'clock'  },
    { key = 'range',    label = 'Range & Falloff',   icon = 'radar'  },
    { key = 'ammo',     label = 'Ammo & Clip',       icon = 'ammo'   },
    { key = 'camera',   label = 'Camera',            icon = 'camera' },
    { key = 'hud',      label = 'HUD & Reticule',    icon = 'hud'    },
    { key = 'fx',       label = 'Audio & FX',        icon = 'fx'     },
}

local L = {}
local function F(xml, kind, tab, sec, label, desc, extra)
    local e = { xml = xml, kind = kind, tab = tab, sec = sec, label = label, desc = desc }
    if extra then for k, v in pairs(extra) do e[k] = v end end
    L[#L + 1] = e
end

-- ═══ DAMAGE ═════════════════════════════════════════════════
F('Damage', 'float', 'damage', 'Base damage', 'Damage',
  'Base damage per bullet (per pellet on shotguns), before any modifier.',
  { min = 0, max = 500, step = 0.5, live = 'damage', def = 30.0 })
F('DamageType', 'enum', 'damage', 'Base damage', 'Damage type',
  'What kind of harm a hit inflicts. BULLET is the normal one.',
  { enum = 'damageType', def = 'BULLET' })
F('DamageTime', 'float', 'damage', 'Base damage', 'Damage time',
  'Duration of over-time damage effects (fire, electric), seconds.',
  { min = 0, max = 30, step = 0.1, def = 0.0 })
F('DamageTimeInVehicle', 'float', 'damage', 'Base damage', 'Damage time in vehicle',
  'Over-time damage duration applied to occupants of a hit vehicle.',
  { min = 0, max = 30, step = 0.1, def = 0.0 })
F('DamageTimeInVehicleHeadShot', 'float', 'damage', 'Base damage', 'Damage time in vehicle (headshot)',
  'Same as above when the hit was a headshot.',
  { min = 0, max = 30, step = 0.1, def = 0.0 })

F('HeadShotDamageModifierPlayer', 'float', 'damage', 'Headshots', 'Headshot modifier (players)',
  'Multiplier applied to Damage on player headshots. 2.0 doubles it.',
  { min = 0, max = 50, step = 0.05, def = 2.0 })
F('NetworkHeadShotPlayerDamageModifier', 'float', 'damage', 'Headshots', 'Network headshot modifier',
  'Headshot multiplier used in network games. Keep in sync with the one above.',
  { min = 0, max = 50, step = 0.05, def = 2.0 })
F('HeadShotDamageModifierAI', 'float', 'damage', 'Headshots', 'Headshot modifier (AI)',
  'Headshot multiplier against AI peds. 1000 = guaranteed kill.',
  { min = 0, max = 1000, step = 1, def = 1000.0 })
F('MinHeadShotDistancePlayer', 'float', 'damage', 'Headshots', 'Min headshot distance (players)',
  'Closer than this, headshots on players do not register as headshots.',
  { min = 0, max = 100, step = 0.5, def = 0.0 })
F('MaxHeadShotDistancePlayer', 'float', 'damage', 'Headshots', 'Max headshot distance (players)',
  'Beyond this distance a hit to the head counts as a body shot.',
  { min = 0, max = 1000, step = 1, def = 100.0 })
F('MinHeadShotDistanceAI', 'float', 'damage', 'Headshots', 'Min headshot distance (AI)',
  'Closer than this, headshots on AI do not register as headshots.',
  { min = 0, max = 100, step = 0.5, def = 5.0 })
F('MaxHeadShotDistanceAI', 'float', 'damage', 'Headshots', 'Max headshot distance (AI)',
  'Beyond this distance a hit to an AI head counts as a body shot.',
  { min = 0, max = 1000, step = 1, def = 40.0 })

F('HitLimbsDamageModifier', 'float', 'damage', 'Body modifiers', 'Limb modifier',
  'Multiplier for arm/leg hits. 0.5 halves limb damage.',
  { min = 0, max = 2, step = 0.01, def = 0.5 })
F('NetworkHitLimbsDamageModifier', 'float', 'damage', 'Body modifiers', 'Network limb modifier',
  'Limb multiplier used in network games.',
  { min = 0, max = 2, step = 0.01, def = 0.8 })
F('LightlyArmouredDamageModifier', 'float', 'damage', 'Body modifiers', 'Light armour modifier',
  'Multiplier against lightly armoured targets (vests).',
  { min = 0, max = 2, step = 0.01, def = 0.75 })
F('VehicleDamageModifier', 'float', 'damage', 'Body modifiers', 'Vehicle modifier',
  'Multiplier for damage dealt to vehicles.',
  { min = 0, max = 10, step = 0.05, def = 1.0 })
F('NetworkPlayerDamageModifier', 'float', 'damage', 'Body modifiers', 'Network player modifier',
  'Global multiplier against players in network games.',
  { min = 0, max = 10, step = 0.05, def = 1.0 })
F('NetworkPedDamageModifier', 'float', 'damage', 'Body modifiers', 'Network ped modifier',
  'Global multiplier against AI peds in network games.',
  { min = 0, max = 10, step = 0.05, def = 1.0 })

F('Penetration', 'float', 'damage', 'Physics & force', 'Penetration',
  'How far a bullet keeps hurting through materials. 0-1 range in vanilla.',
  { min = 0, max = 5, step = 0.01, def = 0.01 })
F('Force', 'float', 'damage', 'Physics & force', 'Force',
  'Generic physical impulse a hit applies to props/ragdolls.',
  { min = 0, max = 1000, step = 1, def = 30.0 })
F('ForceHitPed', 'float', 'damage', 'Physics & force', 'Force vs peds',
  'Impulse applied to a hit ped. Higher = harder stagger/ragdoll shove.',
  { min = 0, max = 2000, step = 5, def = 100.0 })
F('ForceHitVehicle', 'float', 'damage', 'Physics & force', 'Force vs vehicles',
  'Impulse applied to hit vehicles: pushes cars around.',
  { min = 0, max = 20000, step = 50, def = 1000.0 })
F('ForceHitFlyingHeli', 'float', 'damage', 'Physics & force', 'Force vs helicopters',
  'Impulse applied to flying helicopters.',
  { min = 0, max = 50000, step = 100, def = 1000.0 })
F('ForceMaxStrengthMult', 'float', 'damage', 'Physics & force', 'Max strength multiplier',
  'Scales force against maximum-strength targets.',
  { min = 0, max = 10, step = 0.05, def = 1.0 })
F('ForceFalloffRangeStart', 'float', 'damage', 'Physics & force', 'Force falloff start',
  'Distance where hit force starts to fade (metres).',
  { min = 0, max = 500, step = 1, def = 0.0 })
F('ForceFalloffRangeEnd', 'float', 'damage', 'Physics & force', 'Force falloff end',
  'Distance where hit force reaches its minimum (metres).',
  { min = 0, max = 1000, step = 1, def = 50.0 })
F('ForceFalloffMin', 'float', 'damage', 'Physics & force', 'Force falloff minimum',
  'Fraction of force remaining at/after the falloff end.',
  { min = 0, max = 1, step = 0.01, def = 1.0 })
F('KillshotImpulseScale', 'float', 'damage', 'Physics & force', 'Killshot impulse scale',
  'Extra ragdoll impulse on the killing blow: cinematic deaths.',
  { min = 0, max = 20, step = 0.1, def = 1.0 })
F('KnockdownCount', 'int', 'damage', 'Physics & force', 'Knockdown count',
  'Hits before a ped is knocked down. -1 = engine default.',
  { min = -1, max = 20, step = 1, def = -1 })

F('Explosion.Default', 'enum', 'damage', 'Explosion tags', 'Explosion (default)',
  'Explosion spawned on impact. DONTCARE = none.',
  { enum = 'expTag', def = 'DONTCARE' })
F('Explosion.HitCar', 'enum', 'damage', 'Explosion tags', 'Explosion vs cars',
  'Explosion used when the projectile hits a car.',
  { enum = 'expTag', def = 'DONTCARE' })
F('Explosion.HitTruck', 'enum', 'damage', 'Explosion tags', 'Explosion vs trucks',
  'Explosion used when the projectile hits a truck.',
  { enum = 'expTag', def = 'DONTCARE' })
F('Explosion.HitBike', 'enum', 'damage', 'Explosion tags', 'Explosion vs bikes',
  'Explosion used when the projectile hits a bike.',
  { enum = 'expTag', def = 'DONTCARE' })
F('Explosion.HitBoat', 'enum', 'damage', 'Explosion tags', 'Explosion vs boats',
  'Explosion used when the projectile hits a boat.',
  { enum = 'expTag', def = 'DONTCARE' })
F('Explosion.HitPlane', 'enum', 'damage', 'Explosion tags', 'Explosion vs planes',
  'Explosion used when the projectile hits a plane.',
  { enum = 'expTag', def = 'DONTCARE' })

-- ═══ ACCURACY & RECOIL ══════════════════════════════════════
F('AccuracySpread', 'float', 'accuracy', 'Spread', 'Accuracy spread',
  'Bullet cone in degrees. Lower = laser. Vanilla rifles sit around 2-3.',
  { min = 0, max = 20, step = 0.05, live = 'spread', def = 2.0 })
F('AccurateModeAccuracyModifier', 'float', 'accuracy', 'Spread', 'ADS spread modifier',
  'Spread multiplier while aiming down sights. 0.5 halves the cone.',
  { min = 0, max = 2, step = 0.01, def = 0.5 })
F('RunAndGunAccuracyModifier', 'float', 'accuracy', 'Spread', 'Run & gun modifier',
  'Spread multiplier while hip-firing on the move.',
  { min = 0, max = 5, step = 0.05, def = 2.0 })
F('RunAndGunAccuracyMinOverride', 'float', 'accuracy', 'Spread', 'Run & gun min override',
  'Hard floor for run-and-gun spread. -1 = no override.',
  { min = -1, max = 10, step = 0.05, def = -1.0 })
F('BulletBendingNearRadius', 'float', 'accuracy', 'Aim assist', 'Bullet bending (near)',
  'Auto-aim "magnetism" radius at close range (gamepad).',
  { min = 0, max = 5, step = 0.05, def = 0.0 })
F('BulletBendingFarRadius', 'float', 'accuracy', 'Aim assist', 'Bullet bending (far)',
  'Auto-aim magnetism radius at distance (gamepad).',
  { min = 0, max = 5, step = 0.05, def = 0.0 })
F('BulletBendingZoomedRadius', 'float', 'accuracy', 'Aim assist', 'Bullet bending (zoomed)',
  'Auto-aim magnetism radius while zoomed.',
  { min = 0, max = 5, step = 0.05, def = 0.0 })

F('RecoilShakeAmplitude', 'float', 'accuracy', 'Recoil', 'Recoil shake amplitude',
  'Strength of the camera shake per shot. THE recoil feel dial.',
  { min = 0, max = 10, step = 0.05, live = 'recoilShake', def = 1.0 })
F('MinTimeBetweenRecoilShakes', 'int', 'accuracy', 'Recoil', 'Min time between shakes',
  'Milliseconds between camera shakes: throttles shake on fast fire.',
  { min = 0, max = 2000, step = 10, def = 150 })
F('RecoilAccuracyMax', 'float', 'accuracy', 'Recoil', 'Recoil accuracy max',
  'How much sustained fire degrades accuracy (bloom ceiling).',
  { min = 0, max = 10, step = 0.05, def = 1.0 })
F('RecoilErrorTime', 'float', 'accuracy', 'Recoil', 'Recoil error time',
  'Seconds of sustained fire before max bloom is reached.',
  { min = 0, max = 10, step = 0.05, def = 0.0 })
F('RecoilRecoveryRate', 'float', 'accuracy', 'Recoil', 'Recoil recovery rate',
  'How fast accuracy recovers after you stop firing.',
  { min = 0, max = 10, step = 0.05, def = 1.0 })
F('RecoilAccuracyToAllowHeadShotAI', 'float', 'accuracy', 'Recoil', 'HS accuracy gate (AI)',
  'Accuracy an AI needs before it may land headshots with this weapon.',
  { min = 0, max = 1000, step = 0.5, def = 1000.0 })
F('RecoilAccuracyToAllowHeadShotPlayer', 'float', 'accuracy', 'Recoil', 'HS accuracy gate (player)',
  'Accuracy threshold before player fire may register headshots.',
  { min = 0, max = 10, step = 0.005, def = 0.175 })
F('ExplosionShakeAmplitude', 'float', 'accuracy', 'Recoil', 'Explosion shake amplitude',
  'Camera shake when this weapon causes an explosion. -1 = default.',
  { min = -1, max = 10, step = 0.05, def = -1.0 })
F('IkRecoilDisplacement', 'float', 'accuracy', 'Recoil', 'IK recoil displacement',
  'How far the arms/weapon model kick back per shot.',
  { min = 0, max = 1, step = 0.005, def = 0.02 })
F('IkRecoilDisplacementScope', 'float', 'accuracy', 'Recoil', 'IK displacement (scoped)',
  'Arm kickback while using a scope.',
  { min = 0, max = 1, step = 0.005, def = 0.02 })
F('IkRecoilDisplacementScopeSecondary', 'float', 'accuracy', 'Recoil', 'IK displacement (2nd scope)',
  'Arm kickback with the secondary scope mode.',
  { min = 0, max = 1, step = 0.005, def = 0.02 })

F('AimingBreathingAdditiveWeight', 'float', 'accuracy', 'Sway & breathing', 'Aim breathing weight',
  'Idle breathing sway while aiming. 0 = statue-still.',
  { min = 0, max = 2, step = 0.05, def = 1.0 })
F('FiringBreathingAdditiveWeight', 'float', 'accuracy', 'Sway & breathing', 'Fire breathing weight',
  'Breathing sway while firing.',
  { min = 0, max = 2, step = 0.05, def = 1.0 })
F('StealthAimingBreathingAdditiveWeight', 'float', 'accuracy', 'Sway & breathing', 'Stealth aim breathing',
  'Breathing sway aiming from stealth stance.',
  { min = 0, max = 2, step = 0.05, def = 1.0 })
F('StealthFiringBreathingAdditiveWeight', 'float', 'accuracy', 'Sway & breathing', 'Stealth fire breathing',
  'Breathing sway firing from stealth stance.',
  { min = 0, max = 2, step = 0.05, def = 1.0 })
F('AimingLeanAdditiveWeight', 'float', 'accuracy', 'Sway & breathing', 'Aim lean weight',
  'Body lean sway while aiming.',
  { min = 0, max = 2, step = 0.05, def = 1.0 })
F('FiringLeanAdditiveWeight', 'float', 'accuracy', 'Sway & breathing', 'Fire lean weight',
  'Body lean sway while firing.',
  { min = 0, max = 2, step = 0.05, def = 1.0 })
F('StealthAimingLeanAdditiveWeight', 'float', 'accuracy', 'Sway & breathing', 'Stealth aim lean',
  'Lean sway aiming from stealth.',
  { min = 0, max = 2, step = 0.05, def = 1.0 })
F('StealthFiringLeanAdditiveWeight', 'float', 'accuracy', 'Sway & breathing', 'Stealth fire lean',
  'Lean sway firing from stealth.',
  { min = 0, max = 2, step = 0.05, def = 1.0 })

-- ═══ FIRE RATE & TIMING ═════════════════════════════════════
F('TimeBetweenShots', 'float', 'timing', 'Fire rate', 'Time between shots',
  'Seconds between rounds. 0.1 = 600 RPM, 0.06 = 1000 RPM.',
  { min = 0.01, max = 5, step = 0.005, def = 0.13 })
F('TimeLeftBetweenShotsWhereShouldFireIsCached', 'float', 'timing', 'Fire rate', 'Fire-input cache window',
  'Remaining cooldown during which a trigger pull is remembered. -1 = default.',
  { min = -1, max = 2, step = 0.01, def = -1.0 })
F('AlternateWaitTime', 'float', 'timing', 'Fire rate', 'Alternate wait time',
  'Delay for alternate fire behaviours. -1 = unused.',
  { min = -1, max = 5, step = 0.01, def = -1.0 })
F('SpinUpTime', 'float', 'timing', 'Spin (miniguns)', 'Spin-up time',
  'Barrel spin-up before the first round (minigun family).',
  { min = 0, max = 5, step = 0.01, def = 0.0 })
F('SpinTime', 'float', 'timing', 'Spin (miniguns)', 'Spin time',
  'How long barrels keep spinning while firing is held.',
  { min = 0, max = 10, step = 0.01, def = 0.0 })
F('SpinDownTime', 'float', 'timing', 'Spin (miniguns)', 'Spin-down time',
  'Barrel wind-down after releasing the trigger.',
  { min = 0, max = 10, step = 0.01, def = 0.0 })

F('BulletsInBatch', 'int', 'timing', 'Batch (shotguns)', 'Bullets in batch',
  'Projectiles per trigger pull: shotgun pellet count.',
  { min = 1, max = 24, step = 1, def = 1 })
F('BatchSpread', 'float', 'timing', 'Batch (shotguns)', 'Batch spread',
  'Extra cone applied across a batch of pellets.',
  { min = 0, max = 20, step = 0.05, def = 0.0 })

F('ReloadTimeMP', 'float', 'timing', 'Reload', 'Reload time (MP)',
  'Multiplayer reload time in seconds. -1 = drive from animation.',
  { min = -1, max = 15, step = 0.05, def = -1.0 })
F('ReloadTimeSP', 'float', 'timing', 'Reload', 'Reload time (SP)',
  'Singleplayer reload time in seconds. -1 = drive from animation.',
  { min = -1, max = 15, step = 0.05, def = -1.0 })
F('VehicleReloadTime', 'float', 'timing', 'Reload', 'Vehicle reload time',
  'Reload time while seated in a vehicle.',
  { min = 0, max = 15, step = 0.05, def = 1.0 })
F('AnimReloadRate', 'float', 'timing', 'Reload', 'Reload animation rate',
  'Playback speed of the reload animation. 2.0 = twice as fast.',
  { min = 0.1, max = 5, step = 0.05, def = 1.0 })
F('BulletsPerAnimLoop', 'int', 'timing', 'Reload', 'Bullets per anim loop',
  'Rounds inserted per reload-animation loop (shell loaders).',
  { min = 1, max = 12, step = 1, def = 1 })

F('InitialRumbleDuration', 'int', 'timing', 'Controller rumble', 'Initial rumble duration',
  'First-shot controller rumble, milliseconds.',
  { min = 0, max = 1000, step = 5, def = 90 })
F('InitialRumbleIntensity', 'float', 'timing', 'Controller rumble', 'Initial rumble intensity',
  'First-shot rumble strength (0-1).',
  { min = 0, max = 1, step = 0.01, def = 0.5 })
F('InitialRumbleIntensityTrigger', 'float', 'timing', 'Controller rumble', 'Initial trigger rumble',
  'First-shot impulse-trigger strength (0-1).',
  { min = 0, max = 1, step = 0.01, def = 0.0 })
F('RumbleDuration', 'int', 'timing', 'Controller rumble', 'Rumble duration',
  'Sustained-fire rumble, milliseconds per shot.',
  { min = 0, max = 1000, step = 5, def = 90 })
F('RumbleIntensity', 'float', 'timing', 'Controller rumble', 'Rumble intensity',
  'Sustained-fire rumble strength (0-1).',
  { min = 0, max = 1, step = 0.01, def = 0.3 })
F('RumbleIntensityTrigger', 'float', 'timing', 'Controller rumble', 'Trigger rumble intensity',
  'Sustained impulse-trigger strength (0-1).',
  { min = 0, max = 1, step = 0.01, def = 0.0 })

-- ═══ RANGE & FALLOFF ════════════════════════════════════════
F('WeaponRange', 'float', 'range', 'Range', 'Weapon range',
  'Hard maximum distance a bullet exists, metres.',
  { min = 1, max = 3000, step = 1, def = 120.0 })
F('LockOnRange', 'float', 'range', 'Range', 'Lock-on range',
  'Auto-aim / homing lock acquisition distance.',
  { min = 0, max = 500, step = 1, def = 60.0 })
F('Speed', 'float', 'range', 'Range', 'Projectile speed',
  'Muzzle velocity for projectile weapons, m/s. 2000 = hitscan feel.',
  { min = 1, max = 5000, step = 10, def = 2000.0 })
F('DamageFallOffRangeMin', 'float', 'range', 'Damage falloff', 'Falloff start',
  'Distance where damage starts to decay, metres.',
  { min = 0, max = 1000, step = 1, def = 40.0 })
F('DamageFallOffRangeMax', 'float', 'range', 'Damage falloff', 'Falloff end',
  'Distance where damage reaches the falloff modifier, metres.',
  { min = 0, max = 2000, step = 1, def = 120.0 })
F('DamageFallOffModifier', 'float', 'range', 'Damage falloff', 'Falloff modifier',
  'Fraction of damage left at/after the falloff end. 1.0 = no falloff.',
  { min = 0, max = 1, step = 0.01, def = 0.5 })
F('AiSoundRange', 'float', 'range', 'AI perception', 'AI sound range',
  'How far AI hears this weapon fire. -1 = engine default.',
  { min = -1, max = 1000, step = 1, def = -1.0 })
F('AiPotentialBlastEventRange', 'float', 'range', 'AI perception', 'AI blast event range',
  'How far AI reacts to this weapon\'s potential explosions. -1 = default.',
  { min = -1, max = 1000, step = 1, def = -1.0 })

-- ═══ AMMO & CLIP ════════════════════════════════════════════
F('ClipSize', 'int', 'ammo', 'Magazine', 'Clip size',
  'Rounds per magazine.',
  { min = 1, max = 500, step = 1, def = 30 })
F('AmmoInfo', 'enum', 'ammo', 'Magazine', 'Ammo type',
  'Which AMMO_* pool this weapon draws from.',
  { enum = 'ammo', def = 'AMMO_RIFLE', ref = true })
F('AmmoDiminishingRate', 'int', 'ammo', 'Magazine', 'Ammo diminishing rate',
  'Passive ammo drain rate for special weapons. 0 = none.',
  { min = 0, max = 100, step = 1, def = 0 })

-- ═══ CAMERA ═════════════════════════════════════════════════
F('DefaultCameraHash', 'enum', 'camera', 'Aim cameras', 'Default camera',
  'Third-person aim camera used with this weapon.',
  { enum = 'camera', def = 'DEFAULT_THIRD_PERSON_PED_AIM_CAMERA' })
F('CoverCameraHash', 'enum', 'camera', 'Aim cameras', 'Cover camera',
  'Camera while blind-firing / aiming from cover.',
  { enum = 'camera', def = 'DEFAULT_THIRD_PERSON_PED_AIM_IN_COVER_CAMERA' })
F('CoverReadyToFireCameraHash', 'enum', 'camera', 'Aim cameras', 'Cover ready camera',
  'Camera when ready to fire from cover.',
  { enum = 'camera', def = '' })
F('RunAndGunCameraHash', 'enum', 'camera', 'Aim cameras', 'Run & gun camera',
  'Camera while hip-firing on the move.',
  { enum = 'camera', def = 'DEFAULT_THIRD_PERSON_PED_RUN_AND_GUN_CAMERA' })
F('CinematicShootingCameraHash', 'enum', 'camera', 'Aim cameras', 'Cinematic camera',
  'Camera used in cinematic shooting mode.',
  { enum = 'camera', def = 'DEFAULT_THIRD_PERSON_PED_CINEMATIC_SHOOTING_CAMERA' })
F('AlternativeOrScopedCameraHash', 'enum', 'camera', 'Aim cameras', 'Scoped camera',
  'Camera when a scope component is fitted.',
  { enum = 'camera', def = '' })
F('RunAndGunAlternativeOrScopedCameraHash', 'enum', 'camera', 'Aim cameras', 'Scoped run & gun camera',
  'Run-and-gun camera with a scope fitted.',
  { enum = 'camera', def = '' })
F('CinematicShootingAlternativeOrScopedCameraHash', 'enum', 'camera', 'Aim cameras', 'Scoped cinematic camera',
  'Cinematic camera with a scope fitted.',
  { enum = 'camera', def = '' })
F('CameraFov', 'float', 'camera', 'Field of view', 'Camera FOV',
  'Third-person aim field of view, degrees.',
  { min = 10, max = 90, step = 0.5, def = 45.0 })
F('FirstPersonScopeFov', 'float', 'camera', 'Field of view', 'First-person scope FOV',
  'FOV through the first-person scope: lower = more zoom.',
  { min = 1, max = 70, step = 0.5, def = 30.0 })
F('ZoomFactorForAccurateMode', 'float', 'camera', 'Field of view', 'Accurate mode zoom',
  'Zoom multiplier for precision aiming mode.',
  { min = 0, max = 10, step = 0.05, def = 1.0 })
F('RecoilShakeHash', 'text', 'camera', 'Shake assets', 'Recoil shake asset',
  'Named camera shake played per shot (e.g. ASSAULT_RIFLE_RECOIL_SHAKE).',
  { def = '' })
F('RecoilShakeHashFirstPerson', 'text', 'camera', 'Shake assets', 'First-person shake asset',
  'Camera shake used in first person.',
  { def = '' })
F('AccuracyOffsetShakeHash', 'text', 'camera', 'Shake assets', 'Accuracy offset shake',
  'Shake blended in as accuracy degrades.',
  { def = '' })

-- ═══ HUD & RETICULE ═════════════════════════════════════════
F('HumanNameHash', 'text', 'hud', 'Identity', 'Display name key',
  'GXT label the HUD shows (WT_PIST etc.). AddTextEntry to relabel.',
  { def = 'WT_INVALID' })
F('HudDamage', 'int', 'hud', 'Wheel stat bars', 'HUD damage',
  'Damage bar (0-100) in the weapon wheel. Cosmetic only.',
  { min = 0, max = 100, step = 1, def = 40 })
F('HudSpeed', 'int', 'hud', 'Wheel stat bars', 'HUD fire rate',
  'Fire-rate bar (0-100) in the weapon wheel. Cosmetic only.',
  { min = 0, max = 100, step = 1, def = 50 })
F('HudCapacity', 'int', 'hud', 'Wheel stat bars', 'HUD capacity',
  'Capacity bar (0-100) in the weapon wheel. Cosmetic only.',
  { min = 0, max = 100, step = 1, def = 40 })
F('HudAccuracy', 'int', 'hud', 'Wheel stat bars', 'HUD accuracy',
  'Accuracy bar (0-100) in the weapon wheel. Cosmetic only.',
  { min = 0, max = 100, step = 1, def = 45 })
F('HudRange', 'int', 'hud', 'Wheel stat bars', 'HUD range',
  'Range bar (0-100) in the weapon wheel. Cosmetic only.',
  { min = 0, max = 100, step = 1, def = 40 })
F('ReticuleHudPosition', 'vec2', 'hud', 'Reticule', 'Reticule position',
  'On-screen reticule offset (x, y).',
  { min = -1, max = 1, step = 0.005, def = { x = 0.0, y = 0.0 } })
F('ReticuleMinSizeStanding', 'float', 'hud', 'Reticule', 'Reticule min size (standing)',
  'Smallest reticule bloom while standing.',
  { min = 0, max = 2, step = 0.01, def = 0.6 })
F('ReticuleMinSizeCrouched', 'float', 'hud', 'Reticule', 'Reticule min size (crouched)',
  'Smallest reticule bloom while crouched.',
  { min = 0, max = 2, step = 0.01, def = 0.55 })
F('ReticuleScale', 'float', 'hud', 'Reticule', 'Reticule scale',
  'Overall reticule size multiplier.',
  { min = 0.1, max = 3, step = 0.01, def = 0.7 })
F('ReticuleStyleHash', 'text', 'hud', 'Reticule', 'Reticule style',
  'Named reticule style (WEAPON_ASSAULT_RIFLE etc.).',
  { def = '' })
F('FirstPersonReticuleStyleHash', 'text', 'hud', 'Reticule', 'First-person reticule style',
  'Reticule style override in first person.',
  { def = '' })

-- ═══ AUDIO & FX ═════════════════════════════════════════════
F('Audio', 'text', 'fx', 'Audio', 'Audio item',
  'Weapon audio set (AUDIO_ITEM_ASSAULT_RIFLE etc.). Swapping this reskins the gunshot sound.',
  { def = '' })
F('AudioCollisionHash', 'text', 'fx', 'Audio', 'Collision audio',
  'Audio played on melee/prop collision.',
  { def = '' })
F('Fx.EffectGroup', 'enum', 'fx', 'Muzzle & impact', 'Effect group',
  'Impact/particle family (sparks, dust size, hit VFX).',
  { enum = 'effectGroup', def = 'WEAPON_EFFECT_GROUP_RIFLE_ASSAULT' })
F('Fx.FlashFx', 'text', 'fx', 'Muzzle & impact', 'Muzzle flash FX',
  'Particle name for the muzzle flash (muz_assault_rifle etc.).',
  { def = 'muz_assault_rifle' })
F('Fx.FlashFxAlt', 'text', 'fx', 'Muzzle & impact', 'Alt muzzle flash FX',
  'Alternative muzzle flash, chosen by chance below.',
  { def = '' })
F('Fx.FlashFxFP', 'text', 'fx', 'Muzzle & impact', 'First-person flash FX',
  'Muzzle flash used in first person.',
  { def = '' })
F('Fx.FlashFxChanceSP', 'float', 'fx', 'Muzzle & impact', 'Flash chance (SP)',
  'Probability (0-1) a shot shows the muzzle flash in singleplayer.',
  { min = 0, max = 1, step = 0.01, def = 1.0 })
F('Fx.FlashFxChanceMP', 'float', 'fx', 'Muzzle & impact', 'Flash chance (MP)',
  'Probability (0-1) a shot shows the muzzle flash online.',
  { min = 0, max = 1, step = 0.01, def = 1.0 })
F('Fx.FlashFxAltChance', 'float', 'fx', 'Muzzle & impact', 'Alt flash chance',
  'Probability the ALT flash is used instead.',
  { min = 0, max = 1, step = 0.01, def = 0.0 })
F('Fx.FlashFxScale', 'float', 'fx', 'Muzzle & impact', 'Flash scale',
  'Muzzle flash size multiplier.',
  { min = 0, max = 5, step = 0.05, def = 1.0 })
F('Fx.FlashFxLightEnabled', 'bool', 'fx', 'Muzzle & impact', 'Flash light',
  'Muzzle flash casts a real light into the world.',
  { def = true })
F('Fx.FlashFxLightCastsShadows', 'bool', 'fx', 'Muzzle & impact', 'Flash light shadows',
  'That light also casts shadows (costs performance).',
  { def = false })
F('Fx.MuzzleSmokeFx', 'text', 'fx', 'Smoke & shells', 'Muzzle smoke FX',
  'Lingering smoke particle after sustained fire.',
  { def = 'muz_smoking_barrel' })
F('Fx.MuzzleSmokeFxMinLevel', 'float', 'fx', 'Smoke & shells', 'Smoke min level',
  'Heat level (0-1) where barrel smoke starts.',
  { min = 0, max = 1, step = 0.01, def = 0.3 })
F('Fx.MuzzleSmokeFxIncPerShot', 'float', 'fx', 'Smoke & shells', 'Smoke per shot',
  'Heat added per shot.',
  { min = 0, max = 1, step = 0.01, def = 0.1 })
F('Fx.MuzzleSmokeFxDecPerSec', 'float', 'fx', 'Smoke & shells', 'Smoke decay per second',
  'Heat lost per second not firing.',
  { min = 0, max = 2, step = 0.01, def = 0.4 })
F('Fx.ShellFx', 'text', 'fx', 'Smoke & shells', 'Shell eject FX',
  'Particle for ejected casings.',
  { def = 'eject_auto' })
F('Fx.ShellFxFP', 'text', 'fx', 'Smoke & shells', 'Shell eject FX (FP)',
  'Casing particle in first person.',
  { def = '' })
F('Fx.TracerFx', 'text', 'fx', 'Tracers', 'Tracer FX',
  'Tracer particle (bullet_tracer).',
  { def = 'bullet_tracer' })
F('Fx.TracerFxChanceSP', 'float', 'fx', 'Tracers', 'Tracer chance (SP)',
  'Probability (0-1) a round draws a tracer in singleplayer.',
  { min = 0, max = 1, step = 0.01, def = 0.15 })
F('Fx.TracerFxChanceMP', 'float', 'fx', 'Tracers', 'Tracer chance (MP)',
  'Probability (0-1) a round draws a tracer online.',
  { min = 0, max = 1, step = 0.01, def = 0.5 })
F('Fx.PedDamageHash', 'text', 'fx', 'Wounds', 'Ped damage pack',
  'Wound decal pack applied to hit peds (BulletSmall, BulletLarge, ShotgunLarge...).',
  { def = 'BulletSmall' })

Fields.List = L
Fields.ByXml = {}
for _, e in ipairs(L) do Fields.ByXml[e.xml] = e end

-- ─── Enum lists ─────────────────────────────────────────────
Fields.Enums = {
    damageType = {
        'BULLET', 'BULLET_RUBBER', 'EXPLOSIVE', 'FIRE', 'ELECTRIC', 'MELEE',
        'COLLISION', 'SMOKE', 'TRANQUILIZER', 'WATER_CANNON', 'FIRE_EXTINGUISHER',
        'BARBED_WIRE', 'NONE',
    },
    fireType = {
        'INSTANT_HIT', 'DELAYED_HIT', 'PROJECTILE', 'AREA_EFFECT', 'MELEE', 'NONE',
    },
    group = {
        'GROUP_PISTOL', 'GROUP_SMG', 'GROUP_RIFLE', 'GROUP_MG', 'GROUP_SNIPER',
        'GROUP_SHOTGUN', 'GROUP_HEAVY', 'GROUP_THROWN', 'GROUP_MELEE',
        'GROUP_STUNGUN', 'GROUP_FIREEXTINGUISHER', 'GROUP_PETROLCAN',
    },
    expTag = {
        'DONTCARE', 'GRENADE', 'GRENADELAUNCHER', 'STICKYBOMB', 'MOLOTOV',
        'ROCKET', 'TANKSHELL', 'HI_OCTANE', 'CAR', 'PLANE', 'PETROL_PUMP',
        'BIKE', 'DIR_STEAM', 'DIR_FLAME', 'DIR_WATER_HYDRANT', 'DIR_GAS_CANISTER',
        'BOAT', 'SHIP_DESTROY', 'TRUCK', 'BULLET', 'SMOKEGRENADELAUNCHER',
        'SMOKEGRENADE', 'BZGAS', 'FLARE', 'GAS_CANISTER', 'EXTINGUISHER',
        'PROGRAMMABLEAR', 'TRAIN', 'BARREL', 'PROPANE', 'BLIMP', 'DIR_FLAME_EXPLODE',
        'TANKER', 'PLANE_ROCKET', 'VEHICLE_BULLET', 'GAS_TANK', 'BIRD_CRAP',
        'RAILGUN', 'BLIMP2', 'FIREWORK', 'SNOWBALL', 'PROXMINE', 'VALKYRIE_CANNON',
        'AIR_DEFENCE', 'PIPEBOMB', 'VEHICLEMINE', 'EXPLOSIVEAMMO', 'APCSHELL',
        'BOMB_CLUSTER', 'BOMB_GAS', 'BOMB_INCENDIARY', 'BOMB_STANDARD', 'TORPEDO',
        'TORPEDO_UNDERWATER', 'BOMBUSHKA_CANNON', 'BOMB_CLUSTER_SECONDARY',
        'HUNTER_BARRAGE', 'HUNTER_CANNON', 'ROGUE_CANNON', 'MINE_UNDERWATER',
        'ORBITAL_CANNON', 'BOMB_STANDARD_WIDE', 'EXPLOSIVEAMMO_SHOTGUN',
        'OPPRESSOR2_CANNON', 'MORTAR_KINETIC', 'VEHICLEMINE_KINETIC',
        'VEHICLEMINE_EMP', 'VEHICLEMINE_SPIKE', 'VEHICLEMINE_SLICK',
        'VEHICLEMINE_TAR', 'SCRIPT_DRONE', 'RAYGUN', 'BURIEDMINE', 'SCRIPT_MISSILE',
    },
    ammo = {
        'AMMO_PISTOL', 'AMMO_SMG', 'AMMO_RIFLE', 'AMMO_MG', 'AMMO_SHOTGUN',
        'AMMO_SNIPER', 'AMMO_SNIPER_REMOTE', 'AMMO_MINIGUN', 'AMMO_GRENADELAUNCHER',
        'AMMO_GRENADELAUNCHER_SMOKE', 'AMMO_RPG', 'AMMO_STINGER', 'AMMO_TANK',
        'AMMO_SPACE_ROCKET', 'AMMO_PLAYER_LASER', 'AMMO_FIREWORK', 'AMMO_MOLOTOV',
        'AMMO_GRENADE', 'AMMO_SMOKEGRENADE', 'AMMO_BZGAS', 'AMMO_STICKYBOMB',
        'AMMO_PROXMINE', 'AMMO_PIPEBOMB', 'AMMO_FLARE', 'AMMO_FLAREGUN',
        'AMMO_BALL', 'AMMO_SNOWBALL', 'AMMO_PETROLCAN', 'AMMO_HAZARDCAN',
        'AMMO_FERTILIZERCAN', 'AMMO_STUNGUN', 'AMMO_RAILGUN', 'AMMO_RAILGUNXM3',
        'AMMO_EMPLAUNCHER', 'AMMO_HOMINGLAUNCHER',
    },
    effectGroup = {
        'WEAPON_EFFECT_GROUP_PUNCH_KICK', 'WEAPON_EFFECT_GROUP_MELEE_WOOD',
        'WEAPON_EFFECT_GROUP_MELEE_METAL', 'WEAPON_EFFECT_GROUP_MELEE_SHARP',
        'WEAPON_EFFECT_GROUP_MELEE_GENERIC', 'WEAPON_EFFECT_GROUP_PISTOL_SMALL',
        'WEAPON_EFFECT_GROUP_PISTOL_LARGE', 'WEAPON_EFFECT_GROUP_PISTOL_SILENCED',
        'WEAPON_EFFECT_GROUP_RUBBER', 'WEAPON_EFFECT_GROUP_SMG',
        'WEAPON_EEFFECT_GROUP_MUSKET', 'WEAPON_EFFECT_GROUP_RIFLE_ASSAULT',
        'WEAPON_EFFECT_GROUP_RIFLE_SNIPER', 'WEAPON_EFFECT_GROUP_ROCKET',
        'WEAPON_EFFECT_GROUP_GRENADE', 'WEAPON_EFFECT_GROUP_MOLOTOV',
        'WEAPON_EFFECT_GROUP_SHOTGUN', 'WEAPON_EFFECT_GROUP_STUNGUN',
        'WEAPON_EFFECT_GROUP_HEAVY_MG', 'WEAPON_EFFECT_GROUP_VEHICLE_MG',
        'WEAPON_EFFECT_GROUP_FIRE_EXTINGUISHER', 'WEAPON_EFFECT_GROUP_PETROL_CAN',
        'WEAPON_EFFECT_GROUP_LASER',
    },
    camera = {
        '', 'DEFAULT_THIRD_PERSON_PED_AIM_CAMERA',
        'DEFAULT_THIRD_PERSON_PED_AIM_IN_COVER_CAMERA',
        'DEFAULT_THIRD_PERSON_PED_AIM_IN_COVER_READY_TO_FIRE_CAMERA',
        'DEFAULT_THIRD_PERSON_PED_RUN_AND_GUN_CAMERA',
        'DEFAULT_THIRD_PERSON_PED_CINEMATIC_SHOOTING_CAMERA',
        'DEFAULT_THIRD_PERSON_PED_MELEE_AIM_CAMERA',
        'SNIPER_LOW_ZOOM_AIM_CAMERA', 'SNIPER_AIM_CAMERA',
        'SNIPER_FIXED_ZOOM_AIM_CAMERA', 'SNIPER_FIXED_ZOOM_LARGE_AIM_CAMERA',
        'DEFAULT_FIRST_PERSON_PED_AIM_CAMERA',
        'PISTOL_AIM_CAMERA', 'RIFLE_AIM_CAMERA', 'SHOTGUN_AIM_CAMERA',
        'ROCKET_LAUNCHER_AIM_CAMERA', 'MINIGUN_AIM_CAMERA',
    },
}

-- ─── Class defaults ─────────────────────────────────────────
-- Sensible starting numbers per weapon class. Runtime snapshot
-- values (real damage / clip / fire rate read from the running
-- game) always override these; these fill the rest of the XML.
Fields.ClassDefaults = {
    pistol = {
        ['Damage'] = 26.0, ['ClipSize'] = 12, ['TimeBetweenShots'] = 0.25,
        ['AccuracySpread'] = 1.5, ['WeaponRange'] = 50.0, ['LockOnRange'] = 30.0,
        ['DamageFallOffRangeMin'] = 20.0, ['DamageFallOffRangeMax'] = 50.0,
        ['DamageFallOffModifier'] = 0.5, ['RecoilShakeAmplitude'] = 1.0,
        ['AmmoInfo'] = 'AMMO_PISTOL', ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_PISTOL_SMALL',
        ['Fx.FlashFx'] = 'muz_pistol', ['Fx.ShellFx'] = 'eject_pistol',
        ['Fx.PedDamageHash'] = 'BulletSmall',
        ['HudDamage'] = 30, ['HudSpeed'] = 55, ['HudCapacity'] = 25, ['HudAccuracy'] = 45, ['HudRange'] = 25,
    },
    smg = {
        ['Damage'] = 22.0, ['ClipSize'] = 30, ['TimeBetweenShots'] = 0.075,
        ['AccuracySpread'] = 2.4, ['WeaponRange'] = 80.0, ['LockOnRange'] = 40.0,
        ['DamageFallOffRangeMin'] = 25.0, ['DamageFallOffRangeMax'] = 60.0,
        ['DamageFallOffModifier'] = 0.5, ['RecoilShakeAmplitude'] = 1.0,
        ['AmmoInfo'] = 'AMMO_SMG', ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_SMG',
        ['Fx.FlashFx'] = 'muz_smg', ['Fx.ShellFx'] = 'eject_auto',
        ['Fx.PedDamageHash'] = 'BulletSmall',
        ['HudDamage'] = 25, ['HudSpeed'] = 70, ['HudCapacity'] = 45, ['HudAccuracy'] = 40, ['HudRange'] = 35,
    },
    rifle = {
        ['Damage'] = 30.0, ['ClipSize'] = 30, ['TimeBetweenShots'] = 0.1,
        ['AccuracySpread'] = 2.5, ['WeaponRange'] = 120.0, ['LockOnRange'] = 60.0,
        ['DamageFallOffRangeMin'] = 40.0, ['DamageFallOffRangeMax'] = 120.0,
        ['DamageFallOffModifier'] = 0.5, ['RecoilShakeAmplitude'] = 1.0,
        ['AmmoInfo'] = 'AMMO_RIFLE', ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_RIFLE_ASSAULT',
        ['Fx.FlashFx'] = 'muz_assault_rifle', ['Fx.ShellFx'] = 'eject_auto',
        ['Fx.PedDamageHash'] = 'BulletLarge',
        ['HudDamage'] = 45, ['HudSpeed'] = 65, ['HudCapacity'] = 45, ['HudAccuracy'] = 50, ['HudRange'] = 55,
    },
    mg = {
        ['Damage'] = 35.0, ['ClipSize'] = 54, ['TimeBetweenShots'] = 0.09,
        ['AccuracySpread'] = 3.5, ['WeaponRange'] = 150.0, ['LockOnRange'] = 70.0,
        ['DamageFallOffRangeMin'] = 50.0, ['DamageFallOffRangeMax'] = 150.0,
        ['DamageFallOffModifier'] = 0.6, ['RecoilShakeAmplitude'] = 1.4,
        ['AmmoInfo'] = 'AMMO_MG', ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_HEAVY_MG',
        ['Fx.FlashFx'] = 'muz_assault_rifle', ['Fx.ShellFx'] = 'eject_auto',
        ['Fx.PedDamageHash'] = 'BulletLarge',
        ['HudDamage'] = 60, ['HudSpeed'] = 60, ['HudCapacity'] = 70, ['HudAccuracy'] = 40, ['HudRange'] = 60,
    },
    sniper = {
        ['Damage'] = 101.0, ['ClipSize'] = 10, ['TimeBetweenShots'] = 1.0,
        ['AccuracySpread'] = 0.2, ['WeaponRange'] = 1500.0, ['LockOnRange'] = 100.0,
        ['DamageFallOffRangeMin'] = 200.0, ['DamageFallOffRangeMax'] = 800.0,
        ['DamageFallOffModifier'] = 0.8, ['RecoilShakeAmplitude'] = 2.0,
        ['AmmoInfo'] = 'AMMO_SNIPER', ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_RIFLE_SNIPER',
        ['Fx.FlashFx'] = 'muz_assault_rifle', ['Fx.ShellFx'] = 'eject_auto',
        ['Fx.PedDamageHash'] = 'BulletLarge',
        ['DefaultCameraHash'] = 'SNIPER_AIM_CAMERA', ['FirstPersonScopeFov'] = 25.0,
        ['HudDamage'] = 90, ['HudSpeed'] = 20, ['HudCapacity'] = 20, ['HudAccuracy'] = 90, ['HudRange'] = 100,
    },
    shotgun = {
        ['Damage'] = 15.0, ['ClipSize'] = 8, ['TimeBetweenShots'] = 0.55,
        ['AccuracySpread'] = 4.5, ['WeaponRange'] = 40.0, ['LockOnRange'] = 25.0,
        ['BulletsInBatch'] = 8, ['BatchSpread'] = 4.0,
        ['DamageFallOffRangeMin'] = 10.0, ['DamageFallOffRangeMax'] = 35.0,
        ['DamageFallOffModifier'] = 0.3, ['RecoilShakeAmplitude'] = 2.2,
        ['AmmoInfo'] = 'AMMO_SHOTGUN', ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_SHOTGUN',
        ['Fx.FlashFx'] = 'muz_alternate_star', ['Fx.ShellFx'] = 'eject_pump',
        ['Fx.PedDamageHash'] = 'ShotgunLarge',
        ['HudDamage'] = 70, ['HudSpeed'] = 25, ['HudCapacity'] = 20, ['HudAccuracy'] = 35, ['HudRange'] = 15,
    },
    heavy = {
        ['Damage'] = 200.0, ['ClipSize'] = 1, ['TimeBetweenShots'] = 1.5,
        ['AccuracySpread'] = 1.0, ['WeaponRange'] = 750.0, ['LockOnRange'] = 250.0,
        ['DamageFallOffRangeMin'] = 100.0, ['DamageFallOffRangeMax'] = 400.0,
        ['DamageFallOffModifier'] = 1.0, ['RecoilShakeAmplitude'] = 3.0,
        ['AmmoInfo'] = 'AMMO_RPG', ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_ROCKET',
        ['Fx.FlashFx'] = 'muz_rpg', ['Fx.PedDamageHash'] = 'BulletLarge',
        ['Explosion.Default'] = 'ROCKET',
        ['HudDamage'] = 100, ['HudSpeed'] = 10, ['HudCapacity'] = 10, ['HudAccuracy'] = 60, ['HudRange'] = 70,
    },
    thrown = {
        ['Damage'] = 150.0, ['ClipSize'] = 1, ['TimeBetweenShots'] = 1.0,
        ['AccuracySpread'] = 0.0, ['WeaponRange'] = 50.0, ['LockOnRange'] = 0.0,
        ['DamageFallOffModifier'] = 1.0, ['AmmoInfo'] = 'AMMO_GRENADE',
        ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_GRENADE',
        ['Explosion.Default'] = 'GRENADE',
        ['HudDamage'] = 60, ['HudSpeed'] = 20, ['HudCapacity'] = 10, ['HudAccuracy'] = 30, ['HudRange'] = 15,
    },
    melee = {
        ['Damage'] = 30.0, ['ClipSize'] = 1, ['TimeBetweenShots'] = 0.5,
        ['AccuracySpread'] = 0.0, ['WeaponRange'] = 2.0, ['LockOnRange'] = 2.0,
        ['DamageType'] = 'MELEE', ['DamageFallOffModifier'] = 1.0,
        ['Fx.EffectGroup'] = 'WEAPON_EFFECT_GROUP_MELEE_GENERIC',
        ['HudDamage'] = 25, ['HudSpeed'] = 40, ['HudCapacity'] = 0, ['HudAccuracy'] = 0, ['HudRange'] = 5,
    },
    misc = {
        ['Damage'] = 0.0, ['ClipSize'] = 100, ['TimeBetweenShots'] = 0.1,
        ['AccuracySpread'] = 1.0, ['WeaponRange'] = 10.0,
        ['DamageFallOffModifier'] = 1.0,
        ['HudDamage'] = 5, ['HudSpeed'] = 20, ['HudCapacity'] = 60, ['HudAccuracy'] = 20, ['HudRange'] = 10,
    },
}

--- Resolved default for a field on a weapon of a given class.
function Fields.DefaultFor(xml, class)
    local cls = Fields.ClassDefaults[class or '']
    if cls and cls[xml] ~= nil then return cls[xml] end
    local e = Fields.ByXml[xml]
    return e and e.def or nil
end
