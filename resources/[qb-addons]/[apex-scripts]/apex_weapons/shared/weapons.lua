--[[
    Apex Weapon Lab: vanilla weapon catalog
    ────────────────────────────────────────────────────────────
    Every base-game weapon the lab knows how to edit, with its
    display label and class. The class drives:
      · sensible default values for meta fields (fields.lua)
      · the recoil designer's per-class profiles
      · grouping in the weapon picker

    Addon weapons still work: anything currently equipped that
    is not in this list is edited under its raw hash with class
    guessed from GetWeapontypeGroup at runtime.
]]

Weapons = Weapons or {}

-- class keys: pistol, smg, rifle, mg, sniper, shotgun, heavy,
--             thrown, melee, misc
Weapons.Classes = {
    { key = 'pistol',  label = 'Pistols'   },
    { key = 'smg',     label = 'SMGs'      },
    { key = 'rifle',   label = 'Rifles'    },
    { key = 'mg',      label = 'MGs'       },
    { key = 'sniper',  label = 'Snipers'   },
    { key = 'shotgun', label = 'Shotguns'  },
    { key = 'heavy',   label = 'Heavy'     },
    { key = 'thrown',  label = 'Thrown'    },
    { key = 'melee',   label = 'Melee'     },
    { key = 'misc',    label = 'Misc'      },
}

--- fireType is only given for the weapons whose <FireType> differs
--- from their class default (INSTANT_HIT for guns, PROJECTILE for
--- heavy/thrown, MELEE, VOLUMETRIC_PARTICLE for misc). The full-item
--- XML view/export uses it; writing the wrong one turns a minigun
--- into a launcher.
local function W(name, label, class, fireType)
    return { name = name, label = label, class = class, fireType = fireType }
end

Weapons.List = {
    -- ── Pistols ────────────────────────────────────────────
    W('WEAPON_PISTOL',           'Pistol',              'pistol'),
    W('WEAPON_PISTOL_MK2',       'Pistol Mk II',        'pistol'),
    W('WEAPON_COMBATPISTOL',     'Combat Pistol',       'pistol'),
    W('WEAPON_APPISTOL',         'AP Pistol',           'pistol'),
    W('WEAPON_PISTOL50',         'Pistol .50',          'pistol'),
    W('WEAPON_SNSPISTOL',        'SNS Pistol',          'pistol'),
    W('WEAPON_SNSPISTOL_MK2',    'SNS Pistol Mk II',    'pistol'),
    W('WEAPON_HEAVYPISTOL',      'Heavy Pistol',        'pistol'),
    W('WEAPON_VINTAGEPISTOL',    'Vintage Pistol',      'pistol'),
    W('WEAPON_MARKSMANPISTOL',   'Marksman Pistol',     'pistol'),
    W('WEAPON_REVOLVER',         'Heavy Revolver',      'pistol'),
    W('WEAPON_REVOLVER_MK2',     'Heavy Revolver Mk II','pistol'),
    W('WEAPON_DOUBLEACTION',     'Double Action Revolver', 'pistol'),
    W('WEAPON_NAVYREVOLVER',     'Navy Revolver',       'pistol'),
    W('WEAPON_CERAMICPISTOL',    'Ceramic Pistol',      'pistol'),
    W('WEAPON_GADGETPISTOL',     'Perico Pistol',       'pistol'),
    W('WEAPON_PISTOLXM3',        'WM 29 Pistol',        'pistol'),
    W('WEAPON_TECPISTOL',        'Tactical SMG',        'pistol'),
    W('WEAPON_STUNGUN',          'Stun Gun',            'pistol'),
    W('WEAPON_FLAREGUN',         'Flare Gun',           'pistol', 'PROJECTILE'),
    W('WEAPON_RAYPISTOL',        'Up-n-Atomizer',       'pistol'),

    -- ── SMGs ───────────────────────────────────────────────
    W('WEAPON_MICROSMG',         'Micro SMG',           'smg'),
    W('WEAPON_SMG',              'SMG',                 'smg'),
    W('WEAPON_SMG_MK2',          'SMG Mk II',           'smg'),
    W('WEAPON_ASSAULTSMG',       'Assault SMG',         'smg'),
    W('WEAPON_COMBATPDW',        'Combat PDW',          'smg'),
    W('WEAPON_MACHINEPISTOL',    'Machine Pistol',      'smg'),
    W('WEAPON_MINISMG',          'Mini SMG',            'smg'),

    -- ── Rifles ─────────────────────────────────────────────
    W('WEAPON_ASSAULTRIFLE',     'Assault Rifle',       'rifle'),
    W('WEAPON_ASSAULTRIFLE_MK2', 'Assault Rifle Mk II', 'rifle'),
    W('WEAPON_CARBINERIFLE',     'Carbine Rifle',       'rifle'),
    W('WEAPON_CARBINERIFLE_MK2', 'Carbine Rifle Mk II', 'rifle'),
    W('WEAPON_ADVANCEDRIFLE',    'Advanced Rifle',      'rifle'),
    W('WEAPON_SPECIALCARBINE',   'Special Carbine',     'rifle'),
    W('WEAPON_SPECIALCARBINE_MK2','Special Carbine Mk II','rifle'),
    W('WEAPON_BULLPUPRIFLE',     'Bullpup Rifle',       'rifle'),
    W('WEAPON_BULLPUPRIFLE_MK2', 'Bullpup Rifle Mk II', 'rifle'),
    W('WEAPON_COMPACTRIFLE',     'Compact Rifle',       'rifle'),
    W('WEAPON_MILITARYRIFLE',    'Military Rifle',      'rifle'),
    W('WEAPON_HEAVYRIFLE',       'Heavy Rifle',         'rifle'),
    W('WEAPON_TACTICALRIFLE',    'Service Carbine',     'rifle'),
    W('WEAPON_BATTLERIFLE',      'Battle Rifle',        'rifle'),

    -- ── MGs ────────────────────────────────────────────────
    W('WEAPON_MG',               'MG',                  'mg'),
    W('WEAPON_COMBATMG',         'Combat MG',           'mg'),
    W('WEAPON_COMBATMG_MK2',     'Combat MG Mk II',     'mg'),
    W('WEAPON_GUSENBERG',        'Gusenberg Sweeper',   'mg'),

    -- ── Snipers ────────────────────────────────────────────
    W('WEAPON_SNIPERRIFLE',      'Sniper Rifle',        'sniper'),
    W('WEAPON_HEAVYSNIPER',      'Heavy Sniper',        'sniper'),
    W('WEAPON_HEAVYSNIPER_MK2',  'Heavy Sniper Mk II',  'sniper'),
    W('WEAPON_MARKSMANRIFLE',    'Marksman Rifle',      'sniper'),
    W('WEAPON_MARKSMANRIFLE_MK2','Marksman Rifle Mk II','sniper'),
    W('WEAPON_PRECISIONRIFLE',   'Precision Rifle',     'sniper'),

    -- ── Shotguns ───────────────────────────────────────────
    W('WEAPON_PUMPSHOTGUN',      'Pump Shotgun',        'shotgun'),
    W('WEAPON_PUMPSHOTGUN_MK2',  'Pump Shotgun Mk II',  'shotgun'),
    W('WEAPON_SAWNOFFSHOTGUN',   'Sawed-Off Shotgun',   'shotgun'),
    W('WEAPON_ASSAULTSHOTGUN',   'Assault Shotgun',     'shotgun'),
    W('WEAPON_BULLPUPSHOTGUN',   'Bullpup Shotgun',     'shotgun'),
    W('WEAPON_HEAVYSHOTGUN',     'Heavy Shotgun',       'shotgun'),
    W('WEAPON_DBSHOTGUN',        'Double Barrel Shotgun','shotgun'),
    W('WEAPON_AUTOSHOTGUN',      'Sweeper Shotgun',     'shotgun'),
    W('WEAPON_COMBATSHOTGUN',    'Combat Shotgun',      'shotgun'),
    W('WEAPON_MUSKET',           'Musket',              'shotgun'),

    -- ── Heavy ──────────────────────────────────────────────
    W('WEAPON_RPG',              'RPG',                 'heavy'),
    W('WEAPON_GRENADELAUNCHER',  'Grenade Launcher',    'heavy'),
    W('WEAPON_GRENADELAUNCHER_SMOKE', 'Grenade Launcher (Smoke)', 'heavy'),
    W('WEAPON_MINIGUN',          'Minigun',             'heavy', 'INSTANT_HIT'),
    W('WEAPON_FIREWORK',         'Firework Launcher',   'heavy'),
    W('WEAPON_RAILGUN',          'Railgun',             'heavy', 'INSTANT_HIT'),
    W('WEAPON_RAILGUNXM3',       'Coil Railgun',        'heavy', 'INSTANT_HIT'),
    W('WEAPON_HOMINGLAUNCHER',   'Homing Launcher',     'heavy'),
    W('WEAPON_COMPACTLAUNCHER',  'Compact Grenade Launcher', 'heavy'),
    W('WEAPON_RAYCARBINE',       'Unholy Hellbringer',  'heavy', 'INSTANT_HIT'),
    W('WEAPON_RAYMINIGUN',       'Widowmaker',          'heavy', 'INSTANT_HIT'),
    W('WEAPON_EMPLAUNCHER',      'Compact EMP Launcher','heavy'),

    -- ── Thrown ─────────────────────────────────────────────
    W('WEAPON_GRENADE',          'Grenade',             'thrown'),
    W('WEAPON_STICKYBOMB',       'Sticky Bomb',         'thrown'),
    W('WEAPON_PROXMINE',         'Proximity Mine',      'thrown'),
    W('WEAPON_PIPEBOMB',         'Pipe Bomb',           'thrown'),
    W('WEAPON_MOLOTOV',          'Molotov Cocktail',    'thrown'),
    W('WEAPON_BZGAS',            'BZ Gas',              'thrown'),
    W('WEAPON_SMOKEGRENADE',     'Tear Gas',            'thrown'),
    W('WEAPON_FLARE',            'Flare',               'thrown'),
    W('WEAPON_SNOWBALL',         'Snowball',            'thrown'),
    W('WEAPON_BALL',             'Baseball',            'thrown'),

    -- ── Melee ──────────────────────────────────────────────
    W('WEAPON_KNIFE',            'Knife',               'melee'),
    W('WEAPON_SWITCHBLADE',      'Switchblade',         'melee'),
    W('WEAPON_DAGGER',           'Antique Cavalry Dagger', 'melee'),
    W('WEAPON_MACHETE',          'Machete',             'melee'),
    W('WEAPON_HATCHET',          'Hatchet',             'melee'),
    W('WEAPON_STONE_HATCHET',    'Stone Hatchet',       'melee'),
    W('WEAPON_BATTLEAXE',        'Battle Axe',          'melee'),
    W('WEAPON_NIGHTSTICK',       'Nightstick',          'melee'),
    W('WEAPON_HAMMER',           'Hammer',              'melee'),
    W('WEAPON_BAT',              'Baseball Bat',        'melee'),
    W('WEAPON_GOLFCLUB',         'Golf Club',           'melee'),
    W('WEAPON_CROWBAR',          'Crowbar',             'melee'),
    W('WEAPON_WRENCH',           'Pipe Wrench',         'melee'),
    W('WEAPON_POOLCUE',          'Pool Cue',            'melee'),
    W('WEAPON_BOTTLE',           'Broken Bottle',       'melee'),
    W('WEAPON_KNUCKLE',          'Brass Knuckles',      'melee'),
    W('WEAPON_FLASHLIGHT',       'Flashlight',          'melee'),
    W('WEAPON_CANDYCANE',        'Candy Cane',          'melee'),

    -- ── Misc ───────────────────────────────────────────────
    W('WEAPON_PETROLCAN',        'Jerry Can',           'misc'),
    W('WEAPON_HAZARDCAN',        'Hazardous Jerry Can', 'misc'),
    W('WEAPON_FERTILIZERCAN',    'Fertilizer Can',      'misc'),
    W('WEAPON_FIREEXTINGUISHER', 'Fire Extinguisher',   'misc'),
    W('WEAPON_METALDETECTOR',    'Metal Detector',      'misc', 'NONE'),
}

--- <FireType> per class when a weapon does not name its own above.
Weapons.ClassFireType = {
    pistol = 'INSTANT_HIT', smg = 'INSTANT_HIT', rifle = 'INSTANT_HIT',
    mg = 'INSTANT_HIT', sniper = 'INSTANT_HIT', shotgun = 'INSTANT_HIT',
    heavy = 'PROJECTILE', thrown = 'PROJECTILE', melee = 'MELEE',
    misc = 'VOLUMETRIC_PARTICLE',
}

function Weapons.FireTypeOf(name, class)
    local entry = Weapons.ByName and Weapons.ByName[name]
    if entry and entry.fireType then return entry.fireType end
    return Weapons.ClassFireType[class or (entry and entry.class) or ''] or 'INSTANT_HIT'
end

Weapons.ByName = {}
for _, w in ipairs(Weapons.List) do
    Weapons.ByName[w.name] = w
end

--- GetWeapontypeGroup hash → class key, for addon weapons the
--- catalog has never heard of. Built with joaat at load time
--- (equivalent to backtick hash literals, but portable to every
--- Lua parser and both runtimes).
Weapons.GroupToClass = {}
for group, class in pairs({
    GROUP_PISTOL  = 'pistol',  GROUP_SMG     = 'smg',
    GROUP_RIFLE   = 'rifle',   GROUP_MG      = 'mg',
    GROUP_SNIPER  = 'sniper',  GROUP_SHOTGUN = 'shotgun',
    GROUP_HEAVY   = 'heavy',   GROUP_THROWN  = 'thrown',
    GROUP_MELEE   = 'melee',   GROUP_STUNGUN = 'pistol',
    GROUP_FIREEXTINGUISHER = 'misc', GROUP_PETROLCAN = 'misc',
}) do
    Weapons.GroupToClass[joaat(group)] = class
end

--- Generic attachment components the lab probes against the
--- current weapon with DoesWeaponTakeWeaponComponent, plus the
--- name-derived clip candidates built at runtime
--- (COMPONENT_<SHORTNAME>_CLIP_01/02/03).
Weapons.GenericComponents = {
    -- flashlights
    'COMPONENT_AT_PI_FLSH', 'COMPONENT_AT_PI_FLSH_02', 'COMPONENT_AT_PI_FLSH_03',
    'COMPONENT_AT_AR_FLSH', 'COMPONENT_AT_AR_FLSH_REH',
    -- suppressors
    'COMPONENT_AT_PI_SUPP', 'COMPONENT_AT_PI_SUPP_02',
    'COMPONENT_AT_AR_SUPP', 'COMPONENT_AT_AR_SUPP_02', 'COMPONENT_AT_SR_SUPP',
    'COMPONENT_AT_SR_SUPP_03',
    -- grips
    'COMPONENT_AT_AR_AFGRIP', 'COMPONENT_AT_AR_AFGRIP_02',
    -- scopes
    'COMPONENT_AT_SCOPE_MACRO', 'COMPONENT_AT_SCOPE_MACRO_02',
    'COMPONENT_AT_SCOPE_MACRO_MK2', 'COMPONENT_AT_SCOPE_MACRO_02_SMG_MK2',
    'COMPONENT_AT_SCOPE_SMALL', 'COMPONENT_AT_SCOPE_SMALL_02',
    'COMPONENT_AT_SCOPE_SMALL_MK2', 'COMPONENT_AT_SCOPE_SMALL_SMG_MK2',
    'COMPONENT_AT_SCOPE_MEDIUM', 'COMPONENT_AT_SCOPE_MEDIUM_MK2',
    'COMPONENT_AT_SCOPE_LARGE', 'COMPONENT_AT_SCOPE_LARGE_MK2',
    'COMPONENT_AT_SCOPE_LARGE_FIXED_ZOOM', 'COMPONENT_AT_SCOPE_LARGE_FIXED_ZOOM_MK2',
    'COMPONENT_AT_SCOPE_MAX', 'COMPONENT_AT_SCOPE_NV', 'COMPONENT_AT_SCOPE_THERMAL',
    'COMPONENT_AT_SIGHTS', 'COMPONENT_AT_SIGHTS_SMG',
    -- muzzle brakes (Mk II)
    'COMPONENT_AT_MUZZLE_01', 'COMPONENT_AT_MUZZLE_02', 'COMPONENT_AT_MUZZLE_03',
    'COMPONENT_AT_MUZZLE_04', 'COMPONENT_AT_MUZZLE_05', 'COMPONENT_AT_MUZZLE_06',
    'COMPONENT_AT_MUZZLE_07', 'COMPONENT_AT_MUZZLE_08', 'COMPONENT_AT_MUZZLE_09',
    -- barrels (Mk II)
    'COMPONENT_AT_AR_BARREL_01', 'COMPONENT_AT_AR_BARREL_02',
    'COMPONENT_AT_SR_BARREL_01', 'COMPONENT_AT_SR_BARREL_02',
    'COMPONENT_AT_MG_BARREL_01', 'COMPONENT_AT_MG_BARREL_02',
    'COMPONENT_AT_SB_BARREL_01', 'COMPONENT_AT_SB_BARREL_02',
    'COMPONENT_AT_BP_BARREL_01', 'COMPONENT_AT_BP_BARREL_02',
    'COMPONENT_AT_PI_BARREL_01', 'COMPONENT_AT_PI_BARREL_02',
    -- misc
    'COMPONENT_AT_PI_COMP', 'COMPONENT_AT_PI_COMP_02', 'COMPONENT_AT_PI_COMP_03',
    'COMPONENT_AT_PI_RAIL', 'COMPONENT_AT_PI_RAIL_02',
    'COMPONENT_AT_SCOPE_MACRO_02_MK2',
}
