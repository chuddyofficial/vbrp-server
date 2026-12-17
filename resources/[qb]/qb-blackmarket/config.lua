Config = Config or {}

Config.Debug = false

-- ============================================================
--  HACKING / ACCESS
-- ============================================================
-- Where you need to be to use the darklaptop + vpn combo
Config.HackZone = {
    points = {
        vector2(1271.5856, -1706.2527),
        vector2(1279.5856, -1706.2527),
        vector2(1279.5856, -1714.2527),
        vector2(1271.5856, -1714.2527),
    },
    minZ = 50.7715,
    maxZ = 58.7715,
}

Config.Hacking = {
    minDifficulty = 6,          -- passed to mhacking:start
    maxDifficulty = 7,
    minRounds = 20,
    maxRounds = 20,
    cooldown = 900,             -- seconds a player must wait between hack attempts (server enforced)
    vpnBurnChance = 8,          -- percent chance (0-100) the VPN gets consumed even on success
    vpnBurnChanceOnFail = 35,   -- percent chance the VPN gets consumed on a failed hack
}

-- ============================================================
--  CRAZY JACK PED
-- ============================================================
Config.model = `csb_jackhowitzer`

Config.Coords = {
    vector4(1984.88, 3026.41, 47.06, 38.29),
    vector4(1558.0, 3600.92, 38.78, 163.46),
    vector4(86.78, 6545.33, 31.68, 10.43),
    vector4(2181.78, 5559.42, 53.78, 287.67),
    vector4(-1811.93, -126.24, 78.79, 246.24),
    vector4(514.84, 167.71, 99.37, 296.81),
    vector4(-1601.36, -997.65, 7.5, 134.52)
}

Config.JackDespawnTime = 20 * 60 -- seconds Jack stays in the world before he vanishes again (0 = never auto-despawn)
Config.JackMinHealth = 190       -- if Jack drops below this HP, players can no longer trade with him

-- ============================================================
--  SHOP CATALOG
-- ============================================================
-- price   -> cash cost per unit
-- stock   -> units available before Jack restocks (nil / -1 = unlimited)
-- license -> optional QBCore.Functions.HasItem license required to buy (e.g. 'weaponlicense'), nil = none
-- minWanted / requireJack -> optional gating, left here for future use
Config.RestockTime = 60 * 60 -- seconds until Config.Items stock resets, 0 = never auto restock

-- category is used purely by the custom NUI shop to group/filter items into tabs
-- Jack only sells custom pistols, drugs, special tech, and meds - no other weapon types.
Config.Items = {
    -- Custom Pistols (927 Pistol Pack)
    ['weapon_927g3_1']           = { price = 5200, stock = 3, category = 'Custom Pistols' },
    ['weapon_927_g201omm_1']     = { price = 5500, stock = 3, category = 'Custom Pistols' },
    ['weapon_927_gripglock19_1'] = { price = 4800, stock = 3, category = 'Custom Pistols' },
    ['weapon_927_fake23_1']      = { price = 3500, stock = 4, category = 'Custom Pistols' },
    ['weapon_927_fake45_1']      = { price = 3600, stock = 4, category = 'Custom Pistols' },
    ['weapon_927_jeff23_1']      = { price = 3900, stock = 4, category = 'Custom Pistols' },

    -- Custom Pistols (NoobySloth Custom-Weapons pack)
    ['weapon_de']                = { price = 6000, stock = 2, category = 'Custom Pistols' },
    ['weapon_fnx45']             = { price = 4200, stock = 3, category = 'Custom Pistols' },
    ['weapon_m9']                = { price = 3800, stock = 3, category = 'Custom Pistols' },
    ['weapon_m1911']             = { price = 4000, stock = 3, category = 'Custom Pistols' },
    ['weapon_glock18c']          = { price = 3600, stock = 4, category = 'Custom Pistols' },

    -- Ammo
    ['ammo_9mm']                 = { price = 250,  stock = 30, category = 'Ammo' },
    ['ammo_45acp']                = { price = 300,  stock = 30, category = 'Ammo' },
    ['ammo_50ae']                 = { price = 400,  stock = 20, category = 'Ammo' },
    ['ammo_38']                   = { price = 250,  stock = 20, category = 'Ammo' },
    ['ammo_44']                   = { price = 300,  stock = 20, category = 'Ammo' },
    ['ammo_smg9mm']               = { price = 300,  stock = 20, category = 'Ammo' },
    ['ammo_556']                  = { price = 550,  stock = 20, category = 'Ammo' },
    ['ammo_762']                  = { price = 550,  stock = 20, category = 'Ammo' },
    ['ammo_12gauge']               = { price = 450,  stock = 20, category = 'Ammo' },
    ['ammo_308']                   = { price = 700,  stock = 15, category = 'Ammo' },
    ['ammo_50bmg']                 = { price = 900,  stock = 10, category = 'Ammo' },
    ['ammo_musket']                = { price = 300,  stock = 10, category = 'Ammo' },

    -- Drugs
    ['meth']                 = { price = 400,  stock = 20, category = 'Drugs' },
    ['cokebaggy']             = { price = 350,  stock = 20, category = 'Drugs' },
    ['crack_baggy']           = { price = 300,  stock = 20, category = 'Drugs' },
    ['xtcbaggy']              = { price = 250,  stock = 20, category = 'Drugs' },
    ['oxy']                   = { price = 150,  stock = 20, category = 'Drugs' },
    ['coke_brick']            = { price = 5500, stock = 3, category = 'Drugs' },
    ['weed_brick']            = { price = 4500, stock = 3, category = 'Drugs' },

    -- Special Tech
    ['lockpick']              = { price = 600,  stock = 10, category = 'Special Tech' },
    ['advancedlockpick']      = { price = 1500, stock = 6, category = 'Special Tech' },
    ['thermite']              = { price = 3000, stock = 3, category = 'Special Tech' },
    ['trojan_usb']            = { price = 2500, stock = 5, category = 'Special Tech' },
    ['gatecrack']              = { price = 2500, stock = 5, category = 'Special Tech' },
    ['fingerprint_scanner']    = { price = 8000, stock = 1, category = 'Special Tech' },

    -- Meds
    ['firstaid']              = { price = 1200, stock = 10, category = 'Meds' },
    ['bandage']               = { price = 150,  stock = 20, category = 'Meds' },
    ['ifaks']                 = { price = 800,  stock = 15, category = 'Meds' },
    ['painkillers']           = { price = 250,  stock = 20, category = 'Meds' },
    ['walkstick']             = { price = 400,  stock = 10, category = 'Meds' },
}

-- ============================================================
--  UI
-- ============================================================
Config.MenuHeader = 'Black Market'
-- Item images are pulled live from qb-inventory's image folder via nui://, no images duplicated into this resource.
Config.ImageResource = 'qb-inventory'
Config.ImagePath = 'html/images/'
