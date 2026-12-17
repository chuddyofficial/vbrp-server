--[[
    APEX HEIST CREATOR, shared/catalog.lua
    Everything the creator offers in its pickers and everything the AI is
    allowed to name: guard peds, weapons, vehicles, contact peds, scenarios,
    loot props, door models, blip sprites and colours, a gazetteer of known
    robbery spots on the default map, and the template library.

    Open in every build. Add rows freely; the editor and the AI read them.
    Model names are validated in game with IsModelValid/IsModelInCdimage
    before anything spawns, so a typo here fails cleanly instead of crashing.
]]

HCCatalog = HCCatalog or {}
local C = HCCatalog

C.GuardPeds = {
    { model = 's_m_m_security_01', label = 'Security guard' },
    { model = 'mp_m_securoguard_01', label = 'Securoserv guard' },
    { model = 's_m_m_highsec_01', label = 'High security A' },
    { model = 's_m_m_highsec_02', label = 'High security B' },
    { model = 's_m_m_armoured_01', label = 'Armoured guard A' },
    { model = 's_m_m_armoured_02', label = 'Armoured guard B' },
    { model = 's_m_y_swat_01', label = 'SWAT' },
    { model = 's_m_y_blackops_01', label = 'Black ops' },
    { model = 's_m_m_prisguard_01', label = 'Prison guard' },
    { model = 's_m_m_bouncer_01', label = 'Bouncer' },
    { model = 's_m_y_doorman_01', label = 'Doorman' },
    { model = 'g_m_m_chigoon_01', label = 'Triad goon' },
    { model = 'g_m_y_ballaeast_01', label = 'Ballas' },
    { model = 'g_m_y_mexgoon_01', label = 'Vagos goon' },
    { model = 'g_m_m_armboss_01', label = 'Armenian boss' },
    { model = 'csb_agent', label = 'Agent' },
}

C.Weapons = {
    { id = 'WEAPON_UNARMED', label = 'Unarmed' },
    { id = 'WEAPON_NIGHTSTICK', label = 'Nightstick' },
    { id = 'WEAPON_STUNGUN', label = 'Stun gun' },
    { id = 'WEAPON_PISTOL', label = 'Pistol' },
    { id = 'WEAPON_COMBATPISTOL', label = 'Combat pistol' },
    { id = 'WEAPON_HEAVYPISTOL', label = 'Heavy pistol' },
    { id = 'WEAPON_MICROSMG', label = 'Micro SMG' },
    { id = 'WEAPON_SMG', label = 'SMG' },
    { id = 'WEAPON_PUMPSHOTGUN', label = 'Pump shotgun' },
    { id = 'WEAPON_CARBINERIFLE', label = 'Carbine rifle' },
    { id = 'WEAPON_ASSAULTRIFLE', label = 'Assault rifle' },
    { id = 'WEAPON_SPECIALCARBINE', label = 'Special carbine' },
}

C.Vehicles = {
    { model = 'kuruma', label = 'Kuruma' },
    { model = 'kuruma2', label = 'Kuruma (armoured)' },
    { model = 'sultan', label = 'Sultan' },
    { model = 'baller', label = 'Baller' },
    { model = 'granger', label = 'Granger' },
    { model = 'oracle', label = 'Oracle' },
    { model = 'schafter2', label = 'Schafter' },
    { model = 'buffalo', label = 'Buffalo' },
    { model = 'elegy2', label = 'Elegy RH8' },
    { model = 'issi2', label = 'Issi' },
    { model = 'burrito3', label = 'Burrito van' },
    { model = 'speedo', label = 'Speedo van' },
    { model = 'rumpo', label = 'Rumpo van' },
    { model = 'mule', label = 'Mule truck' },
    { model = 'stockade', label = 'Stockade (armoured truck)' },
    { model = 'bison', label = 'Bison pickup' },
    { model = 'kamacho', label = 'Kamacho' },
    { model = 'sanchez', label = 'Sanchez' },
    { model = 'bati', label = 'Bati 801' },
    { model = 'akuma', label = 'Akuma' },
    { model = 'dinghy', label = 'Dinghy' },
    { model = 'seashark', label = 'Seashark' },
}

C.NpcPeds = {
    { model = 'mp_m_shopkeep_01', label = 'Shopkeeper (24/7)' },
    { model = 's_f_y_shop_low', label = 'Shop assistant' },
    { model = 's_m_y_shop_mask', label = 'Mask shop clerk' },
    { model = 's_m_m_linecook', label = 'Line cook' },
    { model = 'a_m_m_business_01', label = 'Businessman' },
    { model = 'a_m_y_business_02', label = 'Young suit' },
    { model = 'g_m_m_chicold_01', label = 'Old gangster' },
    { model = 'ig_lestercrest', label = 'Lester' },
    { model = 'ig_lamardavis', label = 'Lamar' },
    { model = 'g_m_y_mexgoon_01', label = 'Vagos' },
    { model = 'a_m_m_eastsa_02', label = 'East LS local' },
    { model = 's_m_m_movprem_01', label = 'Mob boss' },
    { model = 'a_f_y_business_01', label = 'Businesswoman' },
    { model = 'u_m_y_gunvend_01', label = 'Gun dealer' },
    { model = 'ig_ortega', label = 'Ortega' },
    { model = 's_m_y_dealer_01', label = 'Dealer' },
}

C.Scenarios = {
    { id = 'WORLD_HUMAN_SMOKING', label = 'Smoking' },
    { id = 'WORLD_HUMAN_STAND_MOBILE', label = 'On the phone' },
    { id = 'WORLD_HUMAN_LEANING', label = 'Leaning' },
    { id = 'WORLD_HUMAN_CLIPBOARD', label = 'Clipboard' },
    { id = 'WORLD_HUMAN_DRINKING', label = 'Drinking' },
    { id = 'WORLD_HUMAN_GUARD_STAND', label = 'Guard stand' },
    { id = 'WORLD_HUMAN_AA_SMOKE', label = 'Nervous smoking' },
    { id = 'WORLD_HUMAN_HANG_OUT_STREET', label = 'Hanging out' },
    { id = 'WORLD_HUMAN_STAND_IMPATIENT', label = 'Impatient' },
    { id = 'WORLD_HUMAN_SEAT_WALL', label = 'Sitting on a wall' },
}

-- Loot props the GRAB / CARRY stages may spawn. kind = what it reads as.
C.LootProps = {
    { model = 'hei_prop_heist_cash_pile', label = 'Cash pile (heist)', kind = 'cash' },
    { model = 'prop_cash_pile_01', label = 'Cash pile A', kind = 'cash' },
    { model = 'prop_cash_pile_02', label = 'Cash pile B', kind = 'cash' },
    { model = 'prop_money_bag_01', label = 'Money bag', kind = 'cash' },
    { model = 'prop_cash_case_01', label = 'Cash case', kind = 'cash' },
    { model = 'prop_cash_case_02', label = 'Cash case (open)', kind = 'cash' },
    { model = 'hei_prop_hei_cash_trolly_01', label = 'Cash trolley A', kind = 'cash' },
    { model = 'hei_prop_hei_cash_trolly_02', label = 'Cash trolley B', kind = 'cash' },
    { model = 'hei_prop_hei_cash_trolly_03', label = 'Cash trolley C', kind = 'cash' },
    { model = 'prop_gold_trolly_full', label = 'Gold trolley', kind = 'gold' },
    { model = 'prop_gold_trolly_full', label = 'Gold trolley (casino)', kind = 'gold' },
    { model = 'hei_prop_heist_gold_bar', label = 'Gold stack', kind = 'gold' },
    { model = 'prop_jewel_02b', label = 'Jewel tray A', kind = 'jewel' },
    { model = 'prop_jewel_03a', label = 'Jewel tray B', kind = 'jewel' },
    { model = 'prop_jewel_04b', label = 'Jewel tray C', kind = 'jewel' },
    { model = 'prop_ld_case_01', label = 'Briefcase', kind = 'case' },
    { model = 'prop_security_case_01', label = 'Security case', kind = 'case' },
    { model = 'prop_cs_heist_bag_02', label = 'Duffel bag', kind = 'bag' },
    { model = 'prop_cs_heist_bag_01', label = 'Duffel bag (open)', kind = 'bag' },
    { model = 'prop_cs_cardbox_01', label = 'Cardboard box', kind = 'box' },
    { model = 'prop_drug_package', label = 'Drug package', kind = 'drugs' },
    { model = 'prop_meth_bag_01', label = 'Meth bag', kind = 'drugs' },
    { model = 'prop_weed_block_01', label = 'Weed block', kind = 'drugs' },
    { model = 'prop_weed_bottle', label = 'Weed jar', kind = 'drugs' },
    { model = 'prop_box_ammo01a', label = 'Ammo box', kind = 'weapons' },
    { model = 'prop_ld_int_safe_01', label = 'Small safe', kind = 'safe' },
    { model = 'p_v_43_safe_s', label = 'Wall safe', kind = 'safe' },
    { model = 'hei_prop_hst_laptop', label = 'Laptop', kind = 'tech' },
    { model = 'prop_ld_keypad_01', label = 'Keypad', kind = 'tech' },
    { model = 'prop_cctv_cam_01a', label = 'CCTV camera', kind = 'camera' },
    { model = 'prop_cctv_cam_04a', label = 'CCTV dome', kind = 'camera' },
}

-- Real map doors the creator recognises by name when you press PICK DOOR.
-- Anything else that IsDoorRegisteredWithSystem also counts.
C.DoorModels = {
    'v_ilev_gb_vauldr', 'v_ilev_gb_teldr', 'hei_v_ilev_bk_gate_pris', 'hei_v_ilev_bk_gate2_pris',
    'hei_v_ilev_bk_safegate_pris', 'hei_v_ilev_bk_vaultdoor', 'v_ilev_bk_vaultdoor', 'v_ilev_bk_door',
    'v_ilev_bk_gate', 'v_ilev_bk_safegate', 'v_ilev_bk_door2', 'v_ilev_gb_vaubar',
    'v_ilev_j2_door', 'v_ilev_jewel_door', 'v_ilev_247doorback', 'v_ilev_gasdoor', 'v_ilev_gasdoor_r',
    'v_ilev_gasdoor_l', 'v_ilev_ss_door01', 'v_ilev_ss_door02', 'v_ilev_ss_door03', 'v_ilev_ss_door04',
    'v_ilev_ss_door5_l', 'v_ilev_ss_door5_r', 'v_ilev_ss_door6', 'v_ilev_ss_door7', 'v_ilev_ss_door8',
    'v_ilev_ss_door9', 'v_ilev_bl_doorl_l', 'v_ilev_bl_doorl_r', 'v_ilev_bl_doorr_l', 'v_ilev_bl_doorr_r',
    'v_ilev_bl_shutter1', 'v_ilev_bl_shutter2', 'v_ilev_ph_door01', 'v_ilev_ph_door002', 'v_ilev_ph_gendoor002',
    'v_ilev_ph_gendoor004', 'v_ilev_cd_door', 'v_ilev_cd_door2', 'v_ilev_fib_door1', 'v_ilev_fib_door2',
    'v_ilev_lostdoor', 'v_ilev_bank4door01', 'v_ilev_bank4door02', 'v_ilev_bank4vaultdoor',
    'v_ilev_ra_door1', 'v_ilev_ra_door2', 'v_ilev_ra_door3', 'v_ilev_cf_officedoor', 'v_ilev_cf_doorbank',
    'hei_v_ilev_fh_heistdoor2', 'prop_ld_garaged_01', 'prop_com_gar_door_01', 'prop_sec_gate_01d',
    'ch_prop_ch_sec_vault_door_01a', 'h4_prop_h4_sec_vault_door_01a', 'xm_prop_x17_sec_vaultdoor_01a',
    'sm_prop_smug_vaultdoor', 'ba_prop_door_club_vault_01a',
}

C.BlipColors = {
    { id = 0, label = 'White' }, { id = 1, label = 'Red' }, { id = 2, label = 'Green' }, { id = 3, label = 'Blue' },
    { id = 5, label = 'Yellow' }, { id = 7, label = 'Violet' }, { id = 8, label = 'Pink' }, { id = 17, label = 'Orange' },
    { id = 25, label = 'Dark green' }, { id = 26, label = 'Light blue' }, { id = 27, label = 'Purple' },
    { id = 29, label = 'Dark blue' }, { id = 38, label = 'Apex blue' }, { id = 40, label = 'Grey' },
    { id = 46, label = 'Gold' }, { id = 47, label = 'Orange (light)' }, { id = 49, label = 'Red (dark)' },
    { id = 59, label = 'Crimson' }, { id = 69, label = 'Mint' }, { id = 84, label = 'Cyan' },
}

C.BlipSprites = {
    { id = 500, label = 'Bank' }, { id = 52, label = 'Store' }, { id = 108, label = 'ATM' },
    { id = 617, label = 'Jewellery' }, { id = 40, label = 'House' }, { id = 67, label = 'Armoured truck' },
    { id = 473, label = 'Warehouse' }, { id = 679, label = 'Casino' }, { id = 499, label = 'Lab' },
    { id = 59, label = 'Pawn shop' }, { id = 455, label = 'Yacht' }, { id = 795, label = 'Train' },
    { id = 161, label = 'Heist' }, { id = 156, label = 'Skull' }, { id = 496, label = 'Vault' },
    { id = 434, label = 'Crate' }, { id = 478, label = 'Cash' }, { id = 351, label = 'Target' },
    { id = 280, label = 'Star' }, { id = 306, label = 'Padlock' }, { id = 596, label = 'Detonator' },
}

-- Model-name heuristics the surroundings scan uses to name what it sees.
-- The first matching pattern wins; kind ids are what the AI is told.
C.ScanKinds = {
    { kind = 'atm',       label = 'ATM',          patterns = { 'prop_atm_', 'prop_fleeca_atm' } },
    { kind = 'till',      label = 'Cash register', patterns = { 'prop_till_' } },
    { kind = 'vault',     label = 'Vault door',   patterns = { 'vaul', 'vault', 'vaubar' } },
    { kind = 'safe',      label = 'Safe',         patterns = { 'safe' } },
    { kind = 'cash',      label = 'Cash',         patterns = { 'cash', 'money', 'gold_troll', 'gold_stack' } },
    { kind = 'jewel',     label = 'Jewel display', patterns = { 'jewel', 'j2_disp', 'diamond' } },
    { kind = 'display',   label = 'Display case', patterns = { '_disp', 'display', 'cabinet' } },
    { kind = 'server',    label = 'Server rack',  patterns = { 'server', 'rack', 'computer', 'monitor' } },
    { kind = 'laptop',    label = 'Laptop',       patterns = { 'laptop' } },
    { kind = 'keypad',    label = 'Keypad',       patterns = { 'keypad', 'key_pad', 'card_reader', 'cardreader' } },
    { kind = 'camera',    label = 'CCTV camera',  patterns = { 'cctv', 'cam_0', 'secur_cam' } },
    { kind = 'fusebox',   label = 'Fuse box',     patterns = { 'fuse', 'elecbox', 'elec_box', 'switchbox' } },
    { kind = 'door',      label = 'Door / gate',  patterns = { 'door', 'gate', 'shutter' } },
    { kind = 'locker',    label = 'Locker',       patterns = { 'locker' } },
    { kind = 'crate',     label = 'Crate / case', patterns = { 'crate', 'case', 'cardbox', 'box_' } },
    { kind = 'drugs',     label = 'Drugs',        patterns = { 'drug', 'weed', 'coke', 'meth' } },
    { kind = 'weapon',    label = 'Weapons',      patterns = { 'gun', 'ammo', 'weapon' } },
    { kind = 'desk',      label = 'Desk',         patterns = { 'desk', 'table', 'counter' } },
    { kind = 'vending',   label = 'Vending',      patterns = { 'vend', 'snack' } },
}

-- Known robbery spots on the default map. Approximate; the creator's cursor
-- and PICK DOOR place the real points. `cat` = category id. The AI receives
-- the nearest few so it can say "the Fleeca in Legion Square".
C.Gazetteer = {
    { id = 'fleeca_legion',    name = 'Fleeca Bank, Legion Square',      cat = 'bank',    pos = { 147.0, -1045.7, 29.4 } },
    { id = 'fleeca_hawick',    name = 'Fleeca Bank, Hawick Ave',         cat = 'bank',    pos = { 313.8, -283.7, 54.2 } },
    { id = 'fleeca_burton',    name = 'Fleeca Bank, Burton',             cat = 'bank',    pos = { -353.8, -55.5, 49.0 } },
    { id = 'fleeca_rockford',  name = 'Fleeca Bank, Rockford Hills',     cat = 'bank',    pos = { -1213.0, -336.4, 37.8 } },
    { id = 'fleeca_gohwy',     name = 'Fleeca Bank, Great Ocean Hwy',    cat = 'bank',    pos = { -2957.6, 481.2, 15.7 } },
    { id = 'fleeca_route68',   name = 'Fleeca Bank, Route 68',           cat = 'bank',    pos = { 1176.3, 2711.6, 38.1 } },
    { id = 'pacific',          name = 'Pacific Standard Bank',           cat = 'vault',   pos = { 235.2, 216.6, 106.3 } },
    { id = 'paleto_bank',      name = 'Blaine County Savings, Paleto',   cat = 'bank',    pos = { -104.5, 6469.9, 31.6 } },
    { id = 'vangelico',        name = 'Vangelico Jewellery',             cat = 'jewelry', pos = { -630.8, -236.9, 38.1 } },
    { id = 'casino',           name = 'Diamond Casino',                  cat = 'casino',  pos = { 925.3, 46.1, 80.9 } },
    { id = 'humane',           name = 'Humane Labs',                     cat = 'lab',     pos = { 3538.0, 3684.5, 28.1 } },
    { id = 'lifeinvader',      name = 'Lifeinvader offices',             cat = 'warehouse', pos = { -1047.9, -233.0, 39.0 } },
    { id = 'pawn_strawberry',  name = 'Pawn shop, Strawberry',           cat = 'pawn',    pos = { 412.3, -1490.9, 29.3 } },
    { id = 'ammunation_pillbox', name = 'Ammu-Nation, Pillbox Hill',     cat = 'store',   pos = { 22.1, -1107.0, 29.8 } },
    { id = 's247_strawberry',  name = '24/7 Strawberry',                 cat = 'store',   pos = { 25.0, -1346.9, 29.5 } },
    { id = 'ltd_grove',        name = 'LTD Gasoline, Grove Street',      cat = 'store',   pos = { -47.5, -1758.5, 29.4 } },
    { id = 's247_mirrorpark',  name = '24/7 Mirror Park',                cat = 'store',   pos = { 1163.4, -323.9, 69.2 } },
    { id = 's247_seoul',       name = '24/7 Little Seoul',               cat = 'store',   pos = { -707.5, -913.9, 19.2 } },
    { id = 'ltd_vespucci',     name = 'LTD Gasoline, Vespucci',          cat = 'store',   pos = { -1222.9, -907.1, 12.3 } },
    { id = 's247_clinton',     name = '24/7 Clinton Ave',                cat = 'store',   pos = { 373.9, 325.9, 103.6 } },
    { id = 's247_route68',     name = '24/7 Route 68',                   cat = 'store',   pos = { 2557.0, 381.0, 108.6 } },
    { id = 's247_chumash',     name = '24/7 Chumash',                    cat = 'store',   pos = { -3039.0, 585.2, 7.9 } },
    { id = 's247_gohwy',       name = '24/7 Great Ocean Hwy',            cat = 'store',   pos = { -3242.0, 1001.0, 12.8 } },
    { id = 's247_paleto',      name = '24/7 Paleto Bay',                 cat = 'store',   pos = { 1729.4, 6414.5, 35.0 } },
    { id = 's247_grapeseed',   name = '24/7 Grapeseed',                  cat = 'store',   pos = { 1697.4, 4924.4, 42.1 } },
    { id = 'ltd_morningwood',  name = 'LTD Gasoline, Morningwood',       cat = 'store',   pos = { -1487.5, -379.0, 40.2 } },
    { id = 'ltd_mirrorpark',   name = 'LTD Gasoline, Mirror Park',       cat = 'store',   pos = { 1135.8, -982.3, 46.4 } },
    { id = 's247_banham',      name = '24/7 Banham Canyon',              cat = 'store',   pos = { -2967.0, 390.9, 15.0 } },
    { id = 's247_richman',     name = '24/7 Richman Glen',               cat = 'store',   pos = { -1820.0, 792.9, 138.1 } },
    { id = 's247_harmony',     name = '24/7 Harmony',                    cat = 'store',   pos = { 549.1, 2671.4, 42.2 } },
    { id = 's247_senora',      name = '24/7 Senora Freeway',             cat = 'store',   pos = { 2677.4, 3280.8, 55.2 } },
    { id = 's247_sandy',       name = '24/7 Sandy Shores',               cat = 'store',   pos = { 1961.5, 3740.5, 32.3 } },
    { id = 'liquor_sandy',     name = 'Liquor store, Sandy Shores',      cat = 'store',   pos = { 1393.0, 3605.8, 35.0 } },
    { id = 'liquor_robs',      name = "Rob's Liquor, Morningwood",       cat = 'store',   pos = { -1394.4, -606.6, 30.3 } },
    { id = 'liquor_pbay',      name = "Rob's Liquor, Paleto Bay",        cat = 'store',   pos = { -162.3, 6321.3, 31.6 } },
    { id = 'liquor_route68',   name = 'Liquor store, Route 68',          cat = 'store',   pos = { 1166.0, 2709.0, 38.2 } },
    { id = 'yacht_pacific',    name = 'Yacht, Pacific Bluffs',           cat = 'yacht',   pos = { -2027.6, -1035.1, 5.9 } },
    { id = 'train_yard',       name = 'Freight yard, La Mesa',           cat = 'train',   pos = { 800.0, -2420.0, 20.0 } },
    { id = 'warehouse_elysian', name = 'Warehouse, Elysian Island',      cat = 'warehouse', pos = { 15.3, -2647.4, 6.0 } },
    { id = 'house_vinewood',   name = 'Vinewood Hills mansion',          cat = 'house',   pos = { -174.0, 502.0, 137.4 } },
}

-- ─── Templates ───────────────────────────────────────────────
-- Ready heists. `anchor` is the reference point of the template: when the
-- user places a template "at my position" every point is re-based so that
-- the anchor lands on the player, with the player's heading applied. With
-- "real coordinates" the points are used as they are (default map only).
-- Coordinates are approximate on purpose: the builder drags every marker.

local function P(x, y, z) return { x = x, y = y, z = z } end

-- The tills a shop stage snaps to: the prompt sits on the real till, and the
-- smash takes that very prop off the counter.
local TILLS = { 'prop_till_01', 'prop_till_02', 'prop_till_03' }

C.Templates = {
    {
        -- THE Fleeca: the reference pack's fleeca_bank_robbery, on its exact
        -- coordinates (standard map). Two doors by model, opened the way the
        -- pack opens them; one customer safe; four trolleys, one of them gold;
        -- the loose cash on the table; out through the front.
        id = 'fleeca_classic', name = 'Fleeca Bank', category = 'bank', difficulty = 3,
        description = 'The Fleeca on the Great Ocean Highway. Code the counter door open, drill the customer safe, break the code on the vault gate and clear the four trolleys behind it.',
        anchor = P(-2957.67, 481.33, 15.71), heading = 90.0,
        blueprint = {
            name = 'Fleeca Bank', category = 'bank', difficulty = 3,
            start = { mode = 'target', pos = P(-2957.67, 481.33, 15.71), heading = 90.0, radius = 1.5, label = 'Rob the bank' },
            -- The pack: one cop online, nothing in the pockets (the drill is
            -- conjured at the safe), a crew of up to four.
            requirements = { police = 1, items = {}, crew = { min = 1, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            -- The pack: 30 minutes on the bank, 10 on the player, no clock on the job.
            cooldown = { global = 3600, player = 1200 }, timeLimit = 0,
            -- The pack calls the police the moment the crew walks in; nothing
            -- inside rings a second time.
            police = { alertOnStart = true, code = '10-90', message = 'Fleeca bank robbery in progress', blipTime = 180, heat = 2 },
            -- Everything is paid at the trolley, the safe and the table; the
            -- pack pays nothing for walking out.
            rewards = { cash = { min = 0, max = 0, account = 'black_money' }, items = {}, split = 'even', bonus = { noAlarm = 0, fast = 0, fastSeconds = 0 } },
            -- Done the moment the leader is 250 m from the bank, whenever that is.
            escape = { enabled = true, mode = 'leave', radius = 250.0, seconds = 0 },
            alarm = { radius = 70.0, sound = true },
            blip = { enabled = true, sprite = 500, color = 3, scale = 0.85, label = 'Fleeca Bank', show = 'always' },
            -- Open order, the pack's way: the two pads are the only things
            -- that gate anything; the safe, the trolleys and the table are
            -- taken in any order, by anyone, and the crew leaves when it likes.
            -- The pad code is made up on the spot and shown at the pad.
            stages = {
                -- The security door into the back: a code at the pad, and the
                -- door swings from 357.5 to 280 and stays there.
                { type = 'keypad', label = 'Open the counter door', pos = P(-2956.52, 482.07, 15.82), heading = 84.0, minigame = { id = 'keypad', difficulty = 3 }, keypad = { reveal = 'stage' },
                  door = { model = 'hei_prop_heist_sec_door', pos = P(-2958.54, 482.27, 15.84), action = 'open', yaw = 357.5, openYaw = 280.0 } },
                { type = 'drill', label = 'Drill the customer safe', pos = P(-2958.83, 484.10, 15.76), heading = 60.0, minigame = { id = 'drill', difficulty = 3 }, duration = 10, optional = true,
                  loot = { { name = 'money', min = 400, max = 600, chance = 1.0 } } },
                -- The bars across the vault: a code at the pad, then they are
                -- free to push.
                { type = 'keypad', label = 'Open the vault gate', pos = P(-2956.58, 483.38, 15.76), heading = 347.0, minigame = { id = 'keypad', difficulty = 4 }, keypad = { reveal = 'stage' },
                  door = { model = 'v_ilev_gb_vaubar', pos = P(-2956.12, 485.42, 16.00), action = 'unlock', yaw = 267.5 } },
                -- Four trolleys, five seconds each at the cart (the pack's grab).
                { type = 'grab', label = 'Empty the first trolley', pos = P(-2957.40, 485.78, 15.15), heading = 180.0, anim = 'grab', duration = 5, optional = true,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(-2957.40, 485.78, 15.15), heading = 180.0 },
                  loot = { { name = 'money', min = 1000, max = 1250, chance = 1.0 } } },
                { type = 'grab', label = 'Empty the second trolley', pos = P(-2954.97, 486.31, 15.15), heading = 180.0, anim = 'grab', duration = 5, optional = true,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(-2954.97, 486.31, 15.15), heading = 180.0 },
                  loot = { { name = 'money', min = 1000, max = 1250, chance = 1.0 } } },
                { type = 'grab', label = 'Empty the gold trolley', pos = P(-2952.80, 485.99, 15.15), heading = 130.0, anim = 'grab', duration = 5, optional = true,
                  prop = { model = 'imp_prop_impexp_coke_trolly', pos = P(-2952.80, 485.99, 15.15), heading = 130.0 },
                  loot = { { name = 'money', min = 1000, max = 1250, chance = 1.0 } } },
                { type = 'grab', label = 'Empty the fourth trolley', pos = P(-2953.34, 482.45, 15.15), heading = 0.0, anim = 'grab', duration = 5, optional = true,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(-2953.34, 482.45, 15.15), heading = 0.0 },
                  loot = { { name = 'money', min = 1000, max = 1250, chance = 1.0 } } },
                { type = 'grab', label = 'Sweep the loose cash', pos = P(-2954.15, 484.37, 15.53), heading = 180.0, anim = 'grab_low', duration = 6, optional = true,
                  prop = { model = 'bkr_prop_bkr_cashpile_01', pos = P(-2954.15, 484.37, 15.53), heading = 0.0 },
                  loot = { { name = 'money', min = 750, max = 1000, chance = 1.0 } } },
                { type = 'escape', label = 'Get away from the bank', target = { pos = P(-2972.08, 482.55, 15.42), radius = 10.0 } },
            },
        },
    },
    {
        id = 'store_quick', name = '24/7 Store (quick rob)', category = 'store', difficulty = 1,
        description = 'Gun on the cashier until the bag comes over the counter, then the tills, the shelves and the back-room safe if you have the nerve to stay.',
        anchor = P(2555.30, 382.50, 107.62), heading = 180.0,
        blueprint = {
            name = '24/7 Store', category = 'store', difficulty = 1,
            -- The customer side of the counter. The cashier stands on his real
            -- spot behind it (the reference pack's coordinates), facing you.
            start = { mode = 'target', pos = P(2555.30, 382.50, 107.62), heading = 180.0, radius = 1.3, label = 'Rob the store' },
            requirements = { police = 1, items = {}, crew = { min = 1, max = 2 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 1800, player = 3600 }, timeLimit = 300,
            police = { alertOnStart = false, code = '10-68', message = 'Store robbery in progress', blipTime = 90, heat = 1 },
            rewards = { cash = { min = 400, max = 1100, account = 'black_money' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 80.0, seconds = 60 },
            alarm = { radius = 50.0, sound = true },
            blip = { enabled = true, sprite = 52, color = 2, scale = 0.8, label = '24/7', show = 'always' },
            stages = {
                { type = 'holdup', label = 'Gun on the cashier', pos = P(2555.30, 382.50, 107.62), heading = 180.0, duration = 10,
                  npc = { model = 'mp_m_shopkeep_01', pos = P(2555.22, 380.88, 107.62), heading = 0.0, drop = 'prop_poly_bag_money' },
                  alarm = { chance = 0.3 }, alert = { enabled = true, code = '10-68', message = 'Store robbery reported' },
                  loot = { { name = 'money', min = 300, max = 600, chance = 1.0 } } },
                { type = 'register', label = 'Smash the first till', pos = P(2554.88, 382.20, 107.62), heading = 180.0, optional = true,
                  snap = { models = TILLS, radius = 2.0 },
                  loot = { { name = 'money', min = 100, max = 400, chance = 1.0 } } },
                { type = 'register', label = 'Smash the second till', pos = P(2557.21, 382.10, 107.62), heading = 180.0, optional = true,
                  snap = { models = TILLS, radius = 2.0 },
                  loot = { { name = 'money', min = 100, max = 400, chance = 1.0 } } },
                { type = 'search', label = 'Clear the liquor shelf', pos = P(2553.58, 380.47, 107.62), heading = 270.0, anim = 'search', duration = 6, optional = true,
                  loot = { { name = 'money', min = 75, max = 225, chance = 1.0 } } },
                { type = 'search', label = 'Clear the drinks fridge', pos = P(2552.49, 385.42, 107.62), heading = 270.0, anim = 'search', duration = 6, optional = true,
                  loot = { { name = 'money', min = 50, max = 175, chance = 1.0 } } },
                { type = 'safe', label = 'Crack the back-room safe', pos = P(2551.60, 387.96, 107.62), heading = 270.0, anim = 'minisafe', minigame = { id = 'safe', difficulty = 2 }, optional = true,
                  prop = { model = 'prop_ld_int_safe_01', pos = P(2551.35, 387.74, 107.62), heading = 270.0, remove = false },
                  loot = { { name = 'money', min = 250, max = 750, chance = 1.0 } } },
                { type = 'escape', label = 'Get off the forecourt', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'atm_thermite', name = 'ATM (thermite)', category = 'atm', difficulty = 2,
        description = 'Burn an ATM open where it stands and take the cassette before the alarm brings a patrol.',
        anchor = P(-386.72, 6046.13, 31.50), heading = 315.0,
        blueprint = {
            name = 'ATM Thermite', category = 'atm', difficulty = 2,
            start = { mode = 'target', pos = P(-386.72, 6046.13, 31.50), heading = 315.0, radius = 1.4, label = 'Break into the ATM' },
            requirements = { police = 1, items = { { name = 'thermite', count = 1, consume = true } }, crew = { min = 1, max = 2 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 2400, player = 4800 }, timeLimit = 180,
            police = { alertOnStart = false, code = '10-64', message = 'ATM tampering reported', blipTime = 90, heat = 1 },
            rewards = { cash = { min = 750, max = 2000, account = 'black_money' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 60.0, seconds = 45 },
            alarm = { radius = 45.0, sound = true },
            blip = { enabled = true, sprite = 108, color = 5, scale = 0.8, label = 'ATM', show = 'always' },
            stages = {
                { type = 'thermite', label = 'Burn the ATM open', pos = P(-386.72, 6046.13, 31.50), heading = 315.0,
                  item = 'thermite', consume = true, minigame = { id = 'thermite', difficulty = 2 }, duration = 10,
                  snap = { models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' }, radius = 6.0 },
                  alarm = { chance = 0.5 }, alert = { enabled = true, code = '10-64', message = 'ATM alarm triggered' } },
                { type = 'grab', label = 'Take the cassette', pos = P(-386.72, 6046.13, 31.50), heading = 315.0, anim = 'grab_low', duration = 6,
                  snap = { models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' }, radius = 6.0 },
                  loot = { { name = 'money', min = 400, max = 1000, chance = 1.0 } } },
                { type = 'escape', label = 'Leave the area', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'vangelico', name = 'Vangelico Jewellery', category = 'jewelry', difficulty = 3,
        description = 'Smash the cases one after another, take the register, then the keypad room at the back where the safe is.',
        anchor = P(-622.30, -231.00, 38.00), heading = 36.0,
        blueprint = {
            name = 'Vangelico', category = 'jewelry', difficulty = 3,
            start = { mode = 'target', pos = P(-630.43, -238.44, 38.21), heading = 36.0, radius = 1.5, label = 'Rob Vangelico' },
            requirements = { police = 3, items = { { name = 'electronickit', count = 1 }, { name = 'drill', count = 1 } }, crew = { min = 2, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 10800, player = 21600 }, timeLimit = 600,
            police = { alertOnStart = false, code = '10-99', message = 'Jewellery store robbery in progress', blipTime = 180, heat = 3 },
            rewards = { cash = { min = 4000, max = 7500, account = 'black_money' }, items = { { name = 'jewels', min = 8, max = 18, chance = 1.0 }, { name = 'rolex', min = 1, max = 3, chance = 0.6 } }, split = 'even' },
            escape = { enabled = true, mode = 'zone', radius = 14.0, seconds = 150, pos = P(-598.59, -265.39, 56.42) },
            alarm = { radius = 70.0, sound = true },
            blip = { enabled = true, sprite = 617, color = 27, scale = 0.85, label = 'Vangelico', show = 'always' },
            outfit = { enabled = true, set = 'mask_only', restore = true },
            stages = {
                { type = 'disable_alarm', label = 'Cut the shop alarm', pos = P(-631.96, -236.33, 38.21), heading = 120.0, item = 'electronickit', anim = 'work', minigame = { id = 'wires', difficulty = 3 } },
                { type = 'grab', label = 'Smash the first case', pos = P(-626.89, -238.20, 37.09), heading = 36.0, anim = 'smash', duration = 6, alarm = { chance = 0.4 }, alert = { enabled = true, code = '10-99', message = 'Jewellery alarm triggered' },
                  loot = { { name = 'jewels', min = 2, max = 4, chance = 1.0 } } },
                { type = 'grab', label = 'Smash the second case', pos = P(-625.87, -237.46, 37.09), heading = 36.0, anim = 'smash', duration = 6,
                  loot = { { name = 'jewels', min = 2, max = 4, chance = 1.0 } } },
                { type = 'grab', label = 'Smash the third case', pos = P(-620.44, -234.08, 37.09), heading = 126.0, anim = 'smash', duration = 6, optional = true,
                  loot = { { name = 'jewels', min = 2, max = 4, chance = 1.0 }, { name = 'rolex', min = 1, max = 1, chance = 0.5 } } },
                { type = 'grab', label = 'Smash the fourth case', pos = P(-619.39, -233.32, 37.09), heading = 126.0, anim = 'smash', duration = 6, optional = true,
                  loot = { { name = 'jewels', min = 2, max = 4, chance = 1.0 } } },
                { type = 'grab', label = 'Smash the fifth case', pos = P(-617.94, -230.73, 37.09), heading = 216.0, anim = 'smash', duration = 6, optional = true,
                  loot = { { name = 'jewels', min = 2, max = 4, chance = 1.0 }, { name = 'goldchain', min = 1, max = 2, chance = 0.5 } } },
                { type = 'grab', label = 'Take the register', pos = P(-622.69, -230.21, 37.06), heading = 306.0, anim = 'grab_low', duration = 6, optional = true,
                  loot = { { name = 'money', min = 400, max = 1000, chance = 1.0 } } },
                { type = 'keypad', label = 'Open the back room', pos = P(-629.38, -230.84, 37.08), heading = 28.0, minigame = { id = 'keypad', difficulty = 4 }, keypad = { reveal = 'stage' },
                  door = { model = 'v_ilev_j2_door', pos = P(-629.13, -230.15, 38.21), action = 'unlock' } },
                { type = 'drill', label = 'Drill the back-room safe', pos = P(-630.60, -229.05, 37.06), heading = 48.0, item = 'drill', minigame = { id = 'drill', difficulty = 4 }, duration = 14,
                  loot = { { name = 'jewels', min = 4, max = 8, chance = 1.0 }, { name = 'diamond', min = 1, max = 1, chance = 0.3 } } },
                { type = 'escape', label = 'Reach the getaway point', target = { pos = P(-598.59, -265.39, 56.42), radius = 14.0 } },
            },
        },
    },
    {
        id = 'house_burglary', name = 'House burglary', category = 'house', difficulty = 1,
        description = 'Pick the door of a house in Vespucci and work the rooms inside: the drawers, the wardrobe and whatever is left on the shelves.',
        anchor = P(-947.54, -928.01, 2.15), heading = 303.0,
        blueprint = {
            name = 'House Burglary', category = 'house', difficulty = 1,
            start = { mode = 'target', pos = P(-947.54, -928.01, 2.15), heading = 303.0, radius = 1.4, label = 'Break into the house' },
            requirements = { police = 1, items = { { name = 'lockpick', count = 1 } }, crew = { min = 1, max = 2 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 3600, player = 7200 }, timeLimit = 420,
            police = { alertOnStart = false, code = '10-31', message = 'Burglary in progress', blipTime = 120, heat = 1 },
            rewards = { cash = { min = 1000, max = 2500, account = 'black_money' }, items = { { name = 'rolex', min = 1, max = 1, chance = 0.3 }, { name = 'goldchain', min = 1, max = 2, chance = 0.4 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 90.0, seconds = 90 },
            alarm = { radius = 50.0, sound = true },
            blip = { enabled = true, sprite = 40, color = 5, scale = 0.8, label = 'House', show = 'always' },
            stages = {
                -- The rooms are the low-end apartment interior under the
                -- city, so the picked door is the way in: the crew lands
                -- inside its front door (qb-core's house_low_1_int) and
                -- leaves through it again.
                { type = 'lockpick', label = 'Pick the front door', pos = P(-947.44, -927.94, 2.15), heading = 304.0, item = 'lockpick', anim = 'lockpick', minigame = { id = 'lockpick', difficulty = 2 }, alarm = { chance = 0.35 },
                  door = { pos = P(-947.54, -928.01, 2.15), action = 'unlock' },
                  warp = { pos = P(266.02, -1007.00, -100.90), heading = 358.0 } },
                { type = 'search', label = 'Search the living room', pos = P(265.95, -999.41, -99.00), heading = 90.0, anim = 'search', duration = 8,
                  loot = { { name = 'money', min = 150, max = 450, chance = 1.0 }, { name = 'goldchain', min = 1, max = 1, chance = 0.4 } } },
                { type = 'search', label = 'Search the bedroom', pos = P(264.34, -995.41, -99.25), heading = 0.0, anim = 'search', duration = 8, optional = true,
                  loot = { { name = 'rolex', min = 1, max = 1, chance = 0.35 }, { name = 'money', min = 100, max = 350, chance = 1.0 } } },
                { type = 'search', label = 'Search the wardrobe', pos = P(265.83, -996.76, -99.25), heading = 180.0, anim = 'search', duration = 8, optional = true,
                  loot = { { name = 'goldchain', min = 1, max = 2, chance = 0.5 } } },
                { type = 'grab', label = 'Take what is on the shelf', pos = P(259.72, -1004.04, -99.00), heading = 270.0, anim = 'grab_low', duration = 6, optional = true,
                  loot = { { name = 'money', min = 100, max = 300, chance = 1.0 } } },
                { type = 'escape', label = 'Get out of the street', target = { pos = P(-1036.79, -1228.71, 5.80), radius = 12.0 } },
            },
        },
    },
    {
        id = 'armoured_truck', name = 'Armoured truck', category = 'truck', difficulty = 3,
        description = 'A parked Stockade with two guards. Deal with them, thermite the rear doors and carry the cases to your van.',
        anchor = P(-1084.0, -1240.0, 5.1), heading = 210.0,
        blueprint = {
            name = 'Armoured Truck', category = 'truck', difficulty = 3,
            start = { mode = 'target', pos = P(-1084.0, -1240.0, 5.1), heading = 210.0, radius = 2.0, label = 'Hit the truck' },
            requirements = { police = 2, items = { { name = 'thermite', count = 1, consume = true } }, crew = { min = 2, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 7200, player = 14400 }, timeLimit = 420,
            police = { alertOnStart = true, code = '10-80', message = 'Armoured truck under attack', blipTime = 180, heat = 3 },
            rewards = { cash = { min = 6000, max = 11000, account = 'black_money' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 200.0, seconds = 120 },
            stages = {
                { type = 'vehicle', label = 'The truck arrives', vehicle = { model = 'stockade', pos = P(-1084.0, -1240.0, 5.1), heading = 210.0, plate = 'GRUPPE6' }, optional = true },
                { type = 'guards', label = 'Take out the escort', guards = { { model = 's_m_m_armoured_01', weapon = 'WEAPON_PUMPSHOTGUN', pos = P(-1081.0, -1236.0, 5.1), heading = 30.0, accuracy = 45, armour = 50 }, { model = 's_m_m_armoured_02', weapon = 'WEAPON_PISTOL', pos = P(-1087.0, -1244.0, 5.1), heading = 210.0, accuracy = 40, armour = 50 } } },
                { type = 'thermite', label = 'Burn the rear doors', pos = P(-1086.5, -1243.5, 5.1), heading = 210.0, item = 'thermite', consume = true, minigame = { id = 'thermite', difficulty = 3 }, duration = 12 },
                { type = 'carry', label = 'Carry the cases to the van', pos = P(-1086.5, -1243.5, 5.1), heading = 210.0, prop = { model = 'prop_security_case_01', pos = P(-1086.5, -1243.5, 5.1), heading = 0.0, remove = true }, target = { pos = P(-1105.0, -1252.0, 5.0), radius = 4.0 }, loot = { { name = 'money', min = 1500, max = 3000, chance = 1.0 } } },
                { type = 'escape', label = 'Lose the police', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'pacific_standard', name = 'Pacific Standard (big score)', category = 'vault', difficulty = 5,
        description = 'The one everybody talks about. Hack the floor, drop the guards, burn the vault gate and clear four trolleys before the response arrives.',
        anchor = P(257.06, 221.76, 107.28), heading = 250.0,
        blueprint = {
            name = 'Pacific Standard', category = 'vault', difficulty = 5,
            start = { mode = 'target', pos = P(257.06, 221.76, 107.28), heading = 250.0, radius = 1.6, label = 'Rob the Pacific Standard' },
            requirements = { police = 4, items = { { name = 'laptop', count = 1 }, { name = 'thermite', count = 2, consume = true }, { name = 'drill', count = 1 } }, crew = { min = 3, max = 6 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 21600, player = 43200 }, timeLimit = 1200,
            police = { alertOnStart = true, code = '10-90', message = 'Pacific Standard robbery in progress', blipTime = 300, heat = 5 },
            rewards = { cash = { min = 30000, max = 55000, account = 'black_money' }, items = { { name = 'goldbar', min = 3, max = 8, chance = 0.9 }, { name = 'diamond', min = 1, max = 2, chance = 0.4 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 240.0, seconds = 210 },
            alarm = { radius = 120.0, sound = true },
            blip = { enabled = true, sprite = 500, color = 1, scale = 0.9, label = 'Pacific Standard', show = 'always' },
            outfit = { enabled = true, set = 'robber', restore = true },
            stages = {
                -- The pack's doors by model: the front door the hack opens,
                -- the stairwell gate on the keypad, the vault door thermite takes.
                { type = 'hack', label = 'Take the front security', pos = P(232.60, 214.16, 106.41), heading = 160.0, item = 'laptop', minigame = { id = 'hack', difficulty = 5 }, duration = 14, alarm = { chance = 0.4 },
                  door = { model = 'hei_prop_hei_bankdoor_new', pos = P(232.61, 214.16, 106.41), action = 'unlock' } },
                { type = 'cameras', label = 'The lobby cameras', cameras = {
                    { pos = P(237.35, 217.85, 108.29), heading = 200.0 },
                    { pos = P(265.10, 212.10, 108.28), heading = 20.0 },
                } },
                { type = 'guards', label = 'The floor security', guards = {
                    { model = 's_m_m_armoured_01', pos = P(252.13, 218.38, 101.68), heading = 136.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_armoured_01', pos = P(259.42, 215.84, 101.68), heading = 65.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_armoured_01', pos = P(260.51, 225.43, 101.68), heading = 253.0, weapon = 'WEAPON_CARBINERIFLE' },
                    { model = 's_m_m_security_01', pos = P(263.14, 221.83, 106.28), heading = 95.0, weapon = 'WEAPON_PISTOL' },
                } },
                { type = 'keypad', label = 'Open the stairwell', pos = P(252.91, 228.51, 101.94), heading = 340.0, minigame = { id = 'keypad', difficulty = 5 }, keypad = { reveal = 'leader' },
                  door = { model = 'hei_v_ilev_bk_gate_pris', pos = P(256.31, 220.66, 106.43), action = 'unlock' } },
                { type = 'thermite', label = 'Burn the vault door', pos = P(255.23, 223.98, 101.20), heading = 170.0, item = 'thermite', consume = true, minigame = { id = 'thermite', difficulty = 5 }, duration = 14, alarm = { chance = 0.9 }, alert = { enabled = true, code = '10-90', message = 'Pacific Standard vault breached' },
                  snap = { models = { 'v_ilev_bk_vaultdoor' }, radius = 4.0 },
                  -- The vault door is a plain object, not a door the game
                  -- swings: it is turned from 160 to 70 (qb-bankrobbery's
                  -- own angles for this door).
                  door = { model = 'v_ilev_bk_vaultdoor', pos = P(255.23, 223.98, 102.39), action = 'open', yaw = 160.0, openYaw = 70.0 } },
                { type = 'grab', label = 'Clear trolley one', pos = P(261.84, 213.09, 101.16), heading = 0.0, anim = 'grab', duration = 9,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(261.84, 213.09, 101.16), heading = 0.0 },
                  loot = { { name = 'money', min = 4000, max = 7000, chance = 1.0 } } },
                { type = 'grab', label = 'Clear trolley two', pos = P(266.21, 215.29, 101.16), heading = 180.0, anim = 'grab', duration = 9,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(266.21, 215.29, 101.16), heading = 180.0 },
                  loot = { { name = 'money', min = 4000, max = 7000, chance = 1.0 } } },
                { type = 'grab', label = 'Clear trolley three', pos = P(262.81, 216.52, 101.16), heading = 170.0, anim = 'grab_low', duration = 9, optional = true,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(262.81, 216.52, 101.16), heading = 170.0 },
                  loot = { { name = 'goldbar', min = 1, max = 3, chance = 0.9 } } },
                { type = 'grab', label = 'Clear trolley four', pos = P(265.01, 212.07, 101.16), heading = 335.0, anim = 'grab_low', duration = 9, optional = true,
                  prop = { model = 'imp_prop_impexp_coke_trolly', pos = P(265.01, 212.07, 101.16), heading = 335.0 },
                  loot = { { name = 'goldbar', min = 1, max = 3, chance = 0.9 }, { name = 'diamond', min = 1, max = 1, chance = 0.4 } } },
                { type = 'carry', label = 'Carry the last box out', pos = P(262.81, 216.52, 101.16), heading = 170.0,
                  prop = { model = 'hei_prop_heist_box', pos = P(262.81, 216.52, 101.16) } },
                { type = 'escape', label = 'Get clear of the block', target = { pos = P(228.18, 213.86, 105.53), radius = 12.0 } },
            },
        },
    },
    {
        id = 'warehouse_raid', name = 'Warehouse raid', category = 'warehouse', difficulty = 2,
        description = 'Cut the fence, disable the alarm box, crack the office safe and carry the crates to the truck.',
        anchor = P(15.3, -2647.4, 6.0), heading = 90.0,
        blueprint = {
            name = 'Warehouse Raid', category = 'warehouse', difficulty = 2,
            start = { mode = 'target', pos = P(15.3, -2647.4, 6.0), heading = 90.0, radius = 1.5, label = 'Break into the warehouse' },
            requirements = { police = 1, items = { { name = 'boltcutter', count = 1 } }, crew = { min = 1, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 4800, player = 9600 }, timeLimit = 600,
            police = { alertOnStart = false, code = '10-31', message = 'Break-in at the docks', blipTime = 120, heat = 2 },
            rewards = { cash = { min = 2000, max = 4500, account = 'black_money' }, items = { { name = 'electronickit', min = 1, max = 2, chance = 0.5 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 120.0, seconds = 90 },
            stages = {
                { type = 'cut', label = 'Cut the fence', pos = P(15.3, -2647.4, 6.0), heading = 90.0, item = 'boltcutter', minigame = { id = 'wires', difficulty = 2 }, duration = 8 },
                { type = 'disable_alarm', label = 'Kill the alarm box', pos = P(22.0, -2640.0, 6.0), heading = 180.0, item = 'electronickit', minigame = { id = 'wires', difficulty = 2 }, optional = true },
                { type = 'safe', label = 'Crack the office safe', pos = P(30.0, -2632.0, 6.0), heading = 270.0, minigame = { id = 'safe', difficulty = 2 }, loot = { { name = 'money', min = 750, max = 1750, chance = 1.0 } } },
                { type = 'carry', label = 'Carry the crates to the truck', pos = P(26.0, -2652.0, 6.0), heading = 0.0, prop = { model = 'prop_cs_cardbox_01', pos = P(26.0, -2652.0, 6.0), heading = 0.0, remove = true }, target = { pos = P(0.0, -2668.0, 6.0), radius = 4.0 } },
                { type = 'escape', label = 'Drive away', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'lab_humane', name = 'Humane Labs (data theft)', category = 'lab', difficulty = 4,
        description = 'Slip past the guards, hack the servers, keypad the cold storage and deliver the samples to a fence.',
        anchor = P(3538.0, 3684.5, 28.1), heading = 170.0,
        blueprint = {
            name = 'Humane Labs', category = 'lab', difficulty = 4,
            start = { mode = 'target', pos = P(3538.0, 3684.5, 28.1), heading = 170.0, radius = 1.5, label = 'Infiltrate the lab' },
            requirements = { police = 3, items = { { name = 'trojan_usb', count = 1, consume = true }, { name = 'security_card_01', count = 1 } }, crew = { min = 2, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 14400, player = 28800 }, timeLimit = 900,
            police = { alertOnStart = false, code = '10-91', message = 'Intrusion at Humane Labs', blipTime = 200, heat = 3 },
            rewards = { cash = { min = 15000, max = 25000, account = 'bank' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'zone', radius = 10.0, seconds = 240, pos = P(3616.0, 3730.0, 28.7) },
            stages = {
                { type = 'guards', label = 'Perimeter guards', guards = { { model = 's_m_y_blackops_01', weapon = 'WEAPON_CARBINERIFLE', pos = P(3540.0, 3680.0, 28.1), heading = 0.0, accuracy = 50, armour = 100 }, { model = 's_m_y_blackops_01', weapon = 'WEAPON_SMG', pos = P(3533.0, 3690.0, 28.1), heading = 180.0, accuracy = 50, armour = 100 } }, optional = true },
                { type = 'hack', label = 'Hack the server rack', pos = P(3545.0, 3676.0, 28.1), heading = 90.0, item = 'trojan_usb', consume = true, minigame = { id = 'hack', difficulty = 4 }, alarm = { chance = 0.35 } },
                { type = 'keypad', label = 'Open cold storage', pos = P(3550.0, 3670.0, 28.1), heading = 180.0, minigame = { id = 'keypad', difficulty = 3 }, keypad = { code = '4471', reveal = 'leader' } },
                { type = 'grab', label = 'Take the samples', pos = P(3553.0, 3666.0, 28.1), heading = 180.0, duration = 10, prop = { model = 'prop_security_case_01', pos = P(3553.0, 3666.0, 28.1), heading = 0.0, remove = true } },
                { type = 'deliver', label = 'Deliver to the fence', pos = P(3616.0, 3730.0, 28.7), heading = 260.0, loot = { { name = 'money', min = 2500, max = 4500, chance = 1.0 } } },
                { type = 'escape', label = 'Get clear', target = { pos = P(3616.0, 3730.0, 28.7), radius = 10.0 } },
            },
        },
    },
    {
        id = 'pawn_shop', name = 'Pawn shop', category = 'pawn', difficulty = 1,
        description = 'Keypad the back room, drill the deposit boxes, grab what fits in the bag.',
        anchor = P(412.3, -1490.9, 29.3), heading = 300.0,
        blueprint = {
            name = 'Pawn Shop', category = 'pawn', difficulty = 1,
            start = { mode = 'target', pos = P(412.3, -1490.9, 29.3), heading = 300.0, radius = 1.5, label = 'Rob the pawn shop' },
            requirements = { police = 1, items = { { name = 'drill', count = 1 } }, crew = { min = 1, max = 3 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 3000, player = 6000 }, timeLimit = 360,
            police = { alertOnStart = false, code = '10-68', message = 'Pawn shop robbery', blipTime = 100, heat = 1 },
            rewards = { cash = { min = 750, max = 2000, account = 'black_money' }, items = { { name = 'rolex', min = 1, max = 3, chance = 0.7 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 90.0, seconds = 60 },
            stages = {
                { type = 'search', label = 'Search the counter for the code', pos = P(413.5, -1489.0, 29.3), heading = 120.0, duration = 6 },
                { type = 'keypad', label = 'Open the back room', pos = P(417.0, -1493.0, 29.3), heading = 210.0, minigame = { id = 'keypad', difficulty = 2 }, keypad = { code = '', reveal = 'stage' }, alarm = { chance = 0.3 } },
                { type = 'drill', label = 'Drill the deposit boxes', pos = P(420.0, -1496.0, 29.3), heading = 210.0, item = 'drill', minigame = { id = 'drill', difficulty = 2 }, duration = 18, loot = { { name = 'money', min = 400, max = 1000, chance = 1.0 }, { name = 'goldchain', min = 1, max = 2, chance = 0.5 } } },
                { type = 'escape', label = 'Get out', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'casino_vault', name = 'Casino vault (silent)', category = 'casino', difficulty = 5,
        description = 'A silent approach: keycards, hacked cameras, a vault keypad and gold you have to carry out slowly.',
        anchor = P(925.3, 46.1, 80.9), heading = 60.0,
        blueprint = {
            name = 'Casino Vault', category = 'casino', difficulty = 5,
            start = { mode = 'npc', pos = P(925.3, 46.1, 80.9), heading = 60.0, radius = 2.0, label = 'Talk to the inside man', npc = { model = 'a_m_y_business_02', scenario = 'WORLD_HUMAN_STAND_MOBILE' } },
            requirements = { police = 4, items = { { name = 'security_card_02', count = 1 }, { name = 'laptop', count = 1 } }, crew = { min = 3, max = 6 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 28800, player = 57600 }, timeLimit = 1800,
            police = { alertOnStart = false, code = '10-90', message = 'Casino vault breach', blipTime = 300, heat = 5 },
            rewards = { cash = { min = 60000, max = 100000, account = 'black_money' }, items = { { name = 'goldbar', min = 6, max = 12, chance = 1.0 } }, split = 'even', bonus = { noAlarm = 0.3, fast = 0.1, fastSeconds = 900 } },
            escape = { enabled = true, mode = 'zone', radius = 15.0, seconds = 300, pos = P(960.0, 20.0, 80.0) },
            stages = {
                { type = 'hack', label = 'Loop the security feed', pos = P(930.0, 40.0, 80.9), heading = 60.0, item = 'laptop', minigame = { id = 'hack', difficulty = 5 }, alarm = { chance = 0.2 } },
                { type = 'cameras', label = 'Service corridor cameras', cameras = { { pos = P(935.0, 35.0, 83.0), heading = 240.0, pitch = -25.0, fov = 60.0, range = 12.0 } } },
                { type = 'keypad', label = 'Vault door', pos = P(940.0, 30.0, 72.0), heading = 150.0, minigame = { id = 'keypad', difficulty = 4 }, keypad = { code = '', reveal = 'leader' } },
                { type = 'carry', label = 'Carry the gold out', pos = P(944.0, 26.0, 72.0), heading = 150.0, prop = { model = 'hei_prop_heist_gold_bar', pos = P(944.0, 26.0, 72.0), heading = 0.0, remove = true }, target = { pos = P(960.0, 20.0, 80.0), radius = 5.0 }, loot = { { name = 'goldbar', min = 2, max = 4, chance = 1.0 } } },
                { type = 'escape', label = 'Reach the exit', target = { pos = P(960.0, 20.0, 80.0), radius = 15.0 } },
            },
        },
    },
    {
        id = 'yacht_party', name = 'Yacht (party crash)', category = 'yacht', difficulty = 3,
        description = 'A yacht moored off Vespucci with private security on deck. Get past them and work your way through what is lying around.',
        anchor = P(-2043.25, -1032.14, 11.98), heading = 0.0,
        blueprint = {
            name = 'Yacht Job', category = 'yacht', difficulty = 3,
            start = { mode = 'target', pos = P(-2043.25, -1032.14, 11.98), heading = 0.0, radius = 2.0, label = 'Board the yacht' },
            requirements = { police = 2, items = { { name = 'lockpick', count = 1 } }, crew = { min = 1, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 7200, player = 14400 }, timeLimit = 600,
            police = { alertOnStart = false, code = '10-31', message = 'Break-in reported on a yacht', blipTime = 150, heat = 3 },
            rewards = { cash = { min = 6000, max = 11000, account = 'black_money' }, items = { { name = 'rolex', min = 1, max = 3, chance = 0.7 }, { name = 'diamond', min = 1, max = 1, chance = 0.3 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 160.0, seconds = 120 },
            alarm = { radius = 70.0, sound = true },
            blip = { enabled = true, sprite = 455, color = 3, scale = 0.85, label = 'Yacht', show = 'always' },
            stages = {
                { type = 'guards', label = 'Private security on deck', guards = {
                    { model = 's_m_m_highsec_01', pos = P(-2045.30, -1026.74, 11.91), heading = 303.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_highsec_01', pos = P(-2047.91, -1035.59, 11.90), heading = 283.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_highsec_02', pos = P(-2068.73, -1024.59, 11.91), heading = 241.0, weapon = 'WEAPON_CARBINERIFLE' },
                } },
                { type = 'lockpick', label = 'Pick the cabin door', pos = P(-2051.92, -1031.92, 11.87), heading = 90.0, item = 'lockpick', minigame = { id = 'lockpick', difficulty = 3 }, alarm = { chance = 0.4 } },
                { type = 'search', label = 'Search the cabin', pos = P(-2053.33, -1033.30, 11.87), heading = 90.0, anim = 'search', duration = 10,
                  loot = { { name = 'money', min = 1500, max = 3000, chance = 1.0 }, { name = 'rolex', min = 1, max = 2, chance = 0.6 } } },
                { type = 'grab', label = 'Take what is on the table', pos = P(-2058.58, -1029.30, 12.01), heading = 180.0, anim = 'grab_low', duration = 8, optional = true,
                  loot = { { name = 'jewels', min = 2, max = 5, chance = 0.8 } } },
                { type = 'safe', label = 'Crack the cabin safe', pos = P(-2072.64, -1019.72, 11.82), heading = 0.0, minigame = { id = 'safe', difficulty = 3 }, duration = 12, optional = true,
                  loot = { { name = 'money', min = 2000, max = 4000, chance = 1.0 }, { name = 'diamond', min = 1, max = 1, chance = 0.3 } } },
                { type = 'escape', label = 'Get off the boat', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    -- ── Banks ────────────────────────────────────────────────
    -- (The Legion Square Fleeca that used to sit here was our own layout,
    -- not the pack's: the pack has one Fleeca, the Great Ocean Highway one
    -- above. Its seeded copy is retired by the server, see RETIRED_PRESETS.)
    {
        id = 'paleto_bank', name = 'Blaine County Savings (Paleto)', category = 'bank', difficulty = 4,
        description = 'Kill the power at the box outside first, then work the gates and the trolleys. Far from the city, so the answer is slow but heavy.',
        anchor = P(-105.81, 6467.89, 31.62), heading = 45.0,
        blueprint = {
            name = 'Paleto Bank', category = 'bank', difficulty = 4,
            start = { mode = 'target', pos = P(-105.81, 6467.89, 31.62), heading = 45.0, radius = 1.5, label = 'Rob the bank' },
            requirements = { police = 3, items = { { name = 'electronickit', count = 1 }, { name = 'thermite', count = 1, consume = true } }, crew = { min = 2, max = 5 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 10800, player = 21600 }, timeLimit = 900,
            police = { alertOnStart = true, code = '10-90', message = 'Bank robbery, Paleto Bay', blipTime = 240, heat = 4 },
            rewards = { cash = { min = 15000, max = 27500, account = 'black_money' }, items = { { name = 'goldbar', min = 1, max = 3, chance = 0.6 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 220.0, seconds = 180 },
            alarm = { radius = 90.0, sound = true },
            blip = { enabled = true, sprite = 500, color = 3, scale = 0.85, label = 'Blaine County Savings', show = 'always' },
            stages = {
                { type = 'breaker', label = 'Kill the power at the box', pos = P(-100.90, 6478.69, 30.45), heading = 135.0, item = 'electronickit', anim = 'work', minigame = { id = 'sequence', difficulty = 3 }, duration = 8 },
                -- The pack's doors by model: the two teller gates, then the
                -- vault door the trolleys sit behind.
                { type = 'keypad', label = 'Open the first gate', pos = P(-105.90, 6472.15, 31.87), heading = 170.0, minigame = { id = 'keypad', difficulty = 4 }, keypad = { reveal = 'stage' },
                  door = { model = 'v_ilev_bank4door02', pos = P(-111.48, 6463.94, 31.98), action = 'unlock' } },
                { type = 'thermite', label = 'Burn the inner gate open', pos = P(-109.65, 6462.11, 31.98), heading = 45.0, item = 'thermite', consume = true, minigame = { id = 'thermite', difficulty = 4 }, duration = 12, alarm = { chance = 0.8 },
                  door = { model = 'v_ilev_bank4door01', pos = P(-109.65, 6462.11, 31.98), action = 'open' } },
                { type = 'keypad', label = 'Open the vault door', pos = P(-104.61, 6473.44, 31.80), heading = 170.0, minigame = { id = 'keypad', difficulty = 5 }, keypad = { reveal = 'leader' },
                  snap = { models = { 'v_ilev_cbankvauldoor01' }, radius = 4.0 },
                  -- Turned from 45.45 to 130.45, qb-bankrobbery's angles.
                  door = { model = 'v_ilev_cbankvauldoor01', pos = P(-104.61, 6473.44, 31.80), action = 'open', yaw = 45.45, openYaw = 130.45 } },
                { type = 'grab', label = 'Empty the first trolley', pos = P(-106.66, 6477.47, 31.10), heading = 270.0, anim = 'grab', duration = 8,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(-106.66, 6477.47, 31.10), heading = 270.0 },
                  loot = { { name = 'money', min = 2000, max = 4000, chance = 1.0 } } },
                { type = 'grab', label = 'Empty the second trolley', pos = P(-102.34, 6476.72, 31.10), heading = 90.0, anim = 'grab_low', duration = 8, optional = true,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(-102.34, 6476.72, 31.10), heading = 90.0 },
                  loot = { { name = 'money', min = 2000, max = 4000, chance = 1.0 }, { name = 'goldbar', min = 1, max = 2, chance = 0.5 } } },
                { type = 'carry', label = 'Carry the last box out', pos = P(-104.61, 6473.44, 31.80), heading = 170.0, optional = true,
                  prop = { model = 'hei_prop_heist_box', pos = P(-104.61, 6473.44, 31.80) } },
                { type = 'escape', label = 'Get out of Paleto', target = { pos = P(-115.31, 6458.32, 31.47), radius = 12.0 } },
            },
        },
    },
    {
        id = 'bobcat_security', name = 'Bobcat Security depot', category = 'vault', difficulty = 4,
        description = 'The depot where the cash vans are loaded. Four guards on the yard, a gate to open and the red room vault at the back.',
        anchor = P(888.30, -2123.51, 31.23), heading = 85.0,
        blueprint = {
            name = 'Bobcat Security', category = 'vault', difficulty = 4,
            start = { mode = 'target', pos = P(892.29, -2107.85, 31.50), heading = 180.0, radius = 1.5, label = 'Break into the depot' },
            requirements = { police = 3, items = { { name = 'electronickit', count = 1 }, { name = 'thermite', count = 1, consume = true } }, crew = { min = 2, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 10800, player = 18000 }, timeLimit = 780,
            police = { alertOnStart = false, code = '10-31', message = 'Break-in at the security depot', blipTime = 200, heat = 3 },
            rewards = { cash = { min = 9000, max = 17000, account = 'black_money' }, items = { { name = 'goldbar', min = 1, max = 2, chance = 0.5 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 160.0, seconds = 120 },
            alarm = { radius = 80.0, sound = true },
            blip = { enabled = true, sprite = 500, color = 5, scale = 0.85, label = 'Bobcat Security', show = 'always' },
            stages = {
                { type = 'keypad', label = 'Open the yard gate', pos = P(908.44, -2121.28, 31.38), heading = 175.0, minigame = { id = 'keypad', difficulty = 3 }, keypad = { reveal = 'stage' },
                  door = { model = 'v_ilev_rc_door2', pos = P(908.44, -2121.28, 31.38), action = 'unlock' } },
                { type = 'guards', label = 'Yard security', guards = {
                    { model = 's_m_m_security_01', pos = P(882.25, -2111.52, 31.23), heading = 294.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_security_01', pos = P(881.17, -2117.36, 31.23), heading = 168.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_armoured_01', pos = P(882.68, -2132.64, 31.23), heading = 256.0, weapon = 'WEAPON_CARBINERIFLE' },
                    { model = 's_m_m_armoured_01', pos = P(896.69, -2133.29, 31.23), heading = 292.0, weapon = 'WEAPON_PISTOL' },
                } },
                { type = 'cameras', label = 'Depot cameras', cameras = {
                    { pos = P(889.91, -2107.78, 32.74), heading = 90.0 },
                    { pos = P(890.10, -2127.67, 33.20), heading = 0.0 },
                } },
                { type = 'thermite', label = 'Burn the red room open', pos = P(887.95, -2130.17, 31.58), heading = 85.0, item = 'thermite', consume = true, minigame = { id = 'thermite', difficulty = 4 }, duration = 12, alarm = { chance = 0.6 }, alert = { enabled = true, code = '10-31', message = 'Vault breached at the security depot' } },
                { type = 'grab', label = 'Clear the vault shelves', pos = P(888.12, -2129.87, 29.23), heading = 85.0, anim = 'grab', duration = 10,
                  loot = { { name = 'money', min = 4000, max = 8000, chance = 1.0 }, { name = 'goldbar', min = 1, max = 2, chance = 0.5 } } },
                { type = 'grab', label = 'Empty the loading trolley', pos = P(888.88, -2121.92, 30.70), heading = 180.0, anim = 'grab_low', duration = 8, optional = true,
                  prop = { model = 'hei_prop_hei_cash_trolly_01', pos = P(888.88, -2121.92, 30.70), heading = 180.0 },
                  loot = { { name = 'money', min = 1500, max = 3000, chance = 1.0 } } },
                { type = 'escape', label = 'Leave the yard', target = { pos = P(919.18, -2121.67, 30.49), radius = 12.0 } },
            },
        },
    },

    -- ── Shops ────────────────────────────────────────────────
    {
        id = 'gas_station', name = 'Petrol station till', category = 'store', difficulty = 1,
        description = 'Gun on the clerk at the Davis 24/7, smash the tills, clear the fridges and the safe in the corner while the pumps keep running.',
        anchor = P(-48.79, -1757.77, 28.42), heading = 224.8,
        blueprint = {
            name = 'Petrol Station', category = 'store', difficulty = 1,
            -- Davis Avenue 24/7, laid out from the reference pack: the clerk
            -- faces north-west, the counter runs across in front of him.
            start = { mode = 'target', pos = P(-48.79, -1757.77, 28.42), heading = 224.8, radius = 1.3, label = 'Rob the station' },
            requirements = { police = 1, items = {}, crew = { min = 1, max = 2 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 1800, player = 3600 }, timeLimit = 300,
            police = { alertOnStart = false, code = '10-68', message = 'Robbery at a petrol station', blipTime = 90, heat = 1 },
            rewards = { cash = { min = 350, max = 950, account = 'black_money' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 70.0, seconds = 60 },
            stages = {
                { type = 'holdup', label = 'Gun on the clerk', pos = P(-48.79, -1757.77, 28.42), heading = 224.8, duration = 10,
                  npc = { model = 'mp_m_shopkeep_01', pos = P(-47.45, -1759.12, 28.42), heading = 44.8, drop = 'prop_poly_bag_money' },
                  alarm = { chance = 0.35 }, alert = { enabled = true, code = '10-68', message = 'Robbery at a petrol station' },
                  loot = { { name = 'money', min = 250, max = 550, chance = 1.0 } } },
                { type = 'register', label = 'Smash the first till', pos = P(-49.14, -1758.59, 28.42), heading = 224.8, optional = true,
                  snap = { models = TILLS, radius = 2.0 },
                  loot = { { name = 'money', min = 100, max = 400, chance = 1.0 } } },
                { type = 'register', label = 'Smash the second till', pos = P(-47.83, -1757.03, 28.42), heading = 224.8, optional = true,
                  snap = { models = TILLS, radius = 2.0 },
                  loot = { { name = 'money', min = 100, max = 400, chance = 1.0 } } },
                { type = 'search', label = 'Clear the first fridge', pos = P(-52.75, -1751.09, 28.42), heading = 270.0, anim = 'search', duration = 6, optional = true,
                  loot = { { name = 'money', min = 50, max = 175, chance = 1.0 } } },
                { type = 'search', label = 'Clear the second fridge', pos = P(-52.27, -1753.25, 28.42), heading = 270.0, anim = 'search', duration = 6, optional = true,
                  loot = { { name = 'money', min = 50, max = 175, chance = 1.0 } } },
                { type = 'safe', label = 'Crack the safe in the corner', pos = P(-41.42, -1749.24, 28.42), heading = 270.0, anim = 'minisafe', minigame = { id = 'safe', difficulty = 2 }, optional = true,
                  prop = { model = 'prop_ld_int_safe_01', pos = P(-41.72, -1749.52, 28.42), heading = 270.0, remove = false },
                  loot = { { name = 'money', min = 250, max = 750, chance = 1.0 } } },
                { type = 'escape', label = 'Drive off', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'pharmacy_night', name = 'Pharmacy, night shift', category = 'store', difficulty = 2,
        description = 'The shutter is down and the alarm is armed. Cut in, clear the cabinet and go before the patrol swings past.',
        anchor = P(-661.3, 232.3, 81.9), heading = 175.0,
        blueprint = {
            name = 'Night Pharmacy', category = 'store', difficulty = 2,
            start = { mode = 'target', pos = P(-661.3, 232.3, 81.9), heading = 175.0, radius = 1.3, label = 'Break into the pharmacy' },
            requirements = { police = 1, items = { { name = 'boltcutter', count = 1 } }, crew = { min = 1, max = 3 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 3600, player = 7200 }, timeLimit = 300,
            police = { alertOnStart = false, code = '10-31', message = 'Break-in at a pharmacy', blipTime = 120, heat = 2 },
            rewards = { cash = { min = 1250, max = 3000, account = 'black_money' }, items = { { name = 'medkit', min = 1, max = 3, chance = 0.6 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 90.0, seconds = 75 },
            stages = {
                { type = 'cut', label = 'Cut the shutter lock', pos = P(-661.3, 232.3, 81.9), heading = 175.0, item = 'boltcutter', anim = 'cut', minigame = { id = 'wires', difficulty = 2 }, duration = 8 },
                { type = 'disable_alarm', label = 'Silence the alarm', pos = P(-658.4, 236.8, 81.9), heading = 260.0, anim = 'work', minigame = { id = 'circuit', difficulty = 2 } },
                { type = 'search', label = 'Clear the cabinet', pos = P(-664.2, 237.7, 81.9), heading = 90.0, anim = 'search', duration = 10, loot = { { name = 'medkit', min = 1, max = 3, chance = 0.8 }, { name = 'money', min = 400, max = 1100, chance = 1.0 } } },
                { type = 'escape', label = 'Get clear', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },

    -- ── ATMs ─────────────────────────────────────────────────
    {
        id = 'atm_rope', name = 'ATM (rope and tow)', category = 'atm', difficulty = 2,
        description = 'Tie a rope to the machine, get in the pickup and drag it off its slab, then break it open where it lands.',
        anchor = P(1138.29, -469.15, 66.72), heading = 260.0,
        blueprint = {
            name = 'ATM Tow Job', category = 'atm', difficulty = 2,
            -- Every point here snaps to the real ATM prop, so the prompt and
            -- the rope land on the machine itself and not on a coordinate.
            start = { mode = 'target', pos = P(1138.29, -469.15, 66.72), heading = 260.0, radius = 1.5, label = 'Rip out the ATM' },
            requirements = { police = 1, items = { { name = 'rope', count = 1, consume = true } }, crew = { min = 1, max = 3 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 3000, player = 6000 }, timeLimit = 300,
            police = { alertOnStart = false, code = '10-64', message = 'Someone is towing an ATM', blipTime = 120, heat = 2 },
            rewards = { cash = { min = 1000, max = 2500, account = 'black_money' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 90.0, seconds = 60 },
            alarm = { radius = 50.0, sound = true },
            blip = { enabled = true, sprite = 108, color = 5, scale = 0.8, label = 'ATM', show = 'always' },
            stages = {
                { type = 'plant', label = 'Tie the rope to the ATM', pos = P(1138.29, -469.15, 66.72), heading = 260.0,
                  item = 'rope', consume = true, anim = 'rope', minigame = { id = 'skillcheck', difficulty = 2 }, duration = 8,
                  snap = { models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' }, radius = 6.0 },
                  -- tie: this is the stage that fixes the rope to the machine.
                  tow = { tie = true, radius = 6.0 } },
                { type = 'vehicle', label = 'Get in the pickup and pull it free',
                  vehicle = { model = 'bison', pos = P(1141.60, -472.20, 66.72), heading = 260.0, spawn = true, plate = 'TOWJOB' },
                  snap = { models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' }, radius = 6.0 },
                  pos = P(1138.29, -469.15, 66.72),
                  tow = { pullDistance = 4.0, radius = 6.0 },
                  alarm = { chance = 0.6 }, alert = { enabled = true, code = '10-64', message = 'ATM ripped out of the wall' } },
                { type = 'drill', label = 'Break it open on the ground', pos = P(1138.29, -469.15, 66.72), heading = 260.0,
                  anim = 'drill', minigame = { id = 'drill', difficulty = 2 }, duration = 12,
                  snap = { models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' }, radius = 30.0 },
                  loot = { { name = 'money', min = 600, max = 1500, chance = 1.0 } } },
                { type = 'escape', label = 'Leave the area', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'atm_drill', name = 'ATM (quiet drill)', category = 'atm', difficulty = 1,
        description = 'The slow way in. No bang, no rope, just a drill and the nerve to stand there while it works.',
        anchor = P(-846.98, -341.32, 38.68), heading = 120.0,
        blueprint = {
            name = 'ATM Drill', category = 'atm', difficulty = 1,
            start = { mode = 'target', pos = P(-846.98, -341.32, 38.68), heading = 120.0, radius = 1.4, label = 'Drill the ATM' },
            requirements = { police = 1, items = { { name = 'drill', count = 1 } }, crew = { min = 1, max = 2 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 2400, player = 4800 }, timeLimit = 210,
            police = { alertOnStart = false, code = '10-64', message = 'ATM tampering reported', blipTime = 90, heat = 1 },
            rewards = { cash = { min = 600, max = 1600, account = 'black_money' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 60.0, seconds = 45 },
            alarm = { radius = 45.0, sound = true },
            blip = { enabled = true, sprite = 108, color = 5, scale = 0.8, label = 'ATM', show = 'always' },
            stages = {
                { type = 'drill', label = 'Drill the lock out', pos = P(-846.98, -341.32, 38.68), heading = 120.0,
                  item = 'drill', minigame = { id = 'drill', difficulty = 2 }, duration = 18,
                  snap = { models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' }, radius = 6.0 },
                  alarm = { chance = 0.3 } },
                { type = 'grab', label = 'Take the cassette', pos = P(-846.98, -341.32, 38.68), heading = 120.0, anim = 'grab_low', duration = 6,
                  snap = { models = { 'prop_atm_01', 'prop_atm_02', 'prop_atm_03', 'prop_fleeca_atm' }, radius = 6.0 },
                  loot = { { name = 'money', min = 450, max = 1100, chance = 1.0 } } },
                { type = 'escape', label = 'Walk away', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },

    -- ── Art ──────────────────────────────────────────────────
    {
        id = 'art_gallery', name = 'Art gallery (night)', category = 'jewelry', difficulty = 3,
        description = 'Lasers on the floor, one painting worth the whole job. Kneel under the beams, cut it out and walk.',
        anchor = P(-1387.4, -586.2, 30.3), heading = 30.0,
        blueprint = {
            name = 'Art Gallery', category = 'jewelry', difficulty = 3,
            start = { mode = 'target', pos = P(-1387.4, -586.2, 30.3), heading = 30.0, radius = 1.5, label = 'Break into the gallery' },
            requirements = { police = 2, items = { { name = 'electronickit', count = 1 }, { name = 'boltcutter', count = 1 } }, crew = { min = 1, max = 3 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 8400, player = 16800 }, timeLimit = 600,
            police = { alertOnStart = false, code = '10-31', message = 'Break-in at an art gallery', blipTime = 150, heat = 3 },
            rewards = { cash = { min = 6000, max = 11000, account = 'black_money' }, items = { { name = 'jewels', min = 2, max = 6, chance = 0.5 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 120.0, seconds = 120 },
            stages = {
                { type = 'scanner', label = 'Spoof the door scanner', pos = P(-1387.4, -586.2, 30.3), heading = 30.0, item = 'electronickit', anim = 'tablet', minigame = { id = 'fingerprint', difficulty = 3 } },
                { type = 'lasers', label = 'Get under the beams', pos = P(-1383.0, -580.4, 30.3), heading = 30.0, anim = 'minisafe', minigame = { id = 'skillcheck', difficulty = 4 }, duration = 10, alarm = { chance = 0.5 } },
                { type = 'cut', label = 'Cut the canvas out', pos = P(-1380.6, -577.5, 30.3), heading = 30.0, item = 'boltcutter', anim = 'cut', minigame = { id = 'wires', difficulty = 3 }, duration = 12 },
                { type = 'carry', label = 'Carry it to the car', pos = P(-1380.6, -577.5, 30.3), heading = 30.0, prop = { model = 'hei_prop_heist_box', pos = P(-1380.6, -577.5, 30.3) } },
                { type = 'escape', label = 'Get clear', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },

    -- ── Vehicles and transport ───────────────────────────────
    {
        id = 'money_truck', name = 'Security van (in transit)', category = 'truck', difficulty = 3,
        description = 'Stop the van on its route, blow the rear doors and empty it before the escort catches up.',
        anchor = P(1585.1, -994.6, 60.0), heading = 300.0,
        blueprint = {
            name = 'Security Van', category = 'truck', difficulty = 3,
            start = { mode = 'marker', pos = P(1585.1, -994.6, 60.0), heading = 300.0, radius = 2.0, label = 'Hit the van' },
            requirements = { police = 2, items = { { name = 'thermite', count = 1, consume = true } }, crew = { min = 1, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 5400, player = 10800 }, timeLimit = 420,
            police = { alertOnStart = true, code = '10-80', message = 'Armoured van under attack', blipTime = 180, heat = 3 },
            rewards = { cash = { min = 4500, max = 9000, account = 'black_money' }, items = { { name = 'markedbills', min = 1, max = 4, chance = 0.6 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 150.0, seconds = 120 },
            stages = {
                { type = 'vehicle', label = 'The van itself', vehicle = { model = 'stockade', pos = P(1585.1, -994.6, 60.0), heading = 300.0, spawn = true } },
                { type = 'guards', label = 'The two guards', guards = { { model = 's_m_m_armoured_01', pos = P(1587.5, -991.7, 60.0), heading = 120.0, weapon = 'WEAPON_PISTOL' }, { model = 's_m_m_armoured_01', pos = P(1582.4, -997.2, 60.0), heading = 300.0, weapon = 'WEAPON_PUMPSHOTGUN' } } },
                { type = 'thermite', label = 'Blow the rear doors', pos = P(1583.0, -996.5, 60.0), heading = 120.0, item = 'thermite', consume = true, minigame = { id = 'thermite', difficulty = 3 }, duration = 10 },
                { type = 'grab', label = 'Empty the back', pos = P(1583.0, -996.5, 60.0), heading = 120.0, anim = 'grab', duration = 10, loot = { { name = 'money', min = 2000, max = 4500, chance = 1.0 } } },
                { type = 'escape', label = 'Get out of the area', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'truck_hijack', name = 'Container rig (port)', category = 'truck', difficulty = 3,
        description = 'A Packer parked up in Cypress Flats. Take the rig, run it down to the container yard at the port, deal with the seven men there, grind a container open and load what you can before the drop.',
        anchor = P(988.51, -2532.91, 28.38), heading = 356.7,
        blueprint = {
            name = 'Container Rig', category = 'truck', difficulty = 3,
            -- The reference pack's truck robbery, on its coordinates: the rig
            -- in Cypress Flats, the container yard and its seven guards at the
            -- port, the drop on the other side of the river.
            start = { mode = 'target', pos = P(986.6, -2532.9, 28.4), heading = 90.0, radius = 1.6, label = 'Take the rig' },
            requirements = { police = 1, items = { { name = 'boltcutter', count = 1 } }, crew = { min = 1, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 3600, player = 7200 }, timeLimit = 900,
            police = { alertOnStart = false, code = '10-31', message = 'Rig stolen in Cypress Flats', blipTime = 120, heat = 2 },
            rewards = { cash = { min = 2500, max = 5500, account = 'black_money' }, items = { { name = 'goldbar', min = 1, max = 1, chance = 0.3 } }, split = 'even' },
            escape = { enabled = true, mode = 'zone', radius = 12.0, seconds = 420, pos = P(-459.08, -1714.87, 18.64) },
            stages = {
                { type = 'vehicle', label = 'Take the rig', vehicle = { model = 'packer', pos = P(988.51, -2532.91, 28.38), heading = 356.7, spawn = true, plate = 'HAULER' },
                  alarm = { chance = 0.3 }, alert = { enabled = true, code = '10-31', message = 'A Packer was just stolen in Cypress Flats' } },
                { type = 'guards', label = 'The yard crew', guards = {
                    { model = 's_m_y_dockwork_01', pos = P(65.15, -2483.75, 6.01), heading = 47.9, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_y_dockwork_01', pos = P(70.93, -2474.47, 6.01), heading = 97.6, weapon = 'WEAPON_MICROSMG' },
                    { model = 's_m_m_security_01', pos = P(93.37, -2487.91, 6.00), heading = 70.3, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_security_01', pos = P(87.29, -2497.17, 6.00), heading = 45.9, weapon = 'WEAPON_PUMPSHOTGUN' },
                    { model = 's_m_y_dockwork_01', pos = P(73.50, -2480.00, 6.01), heading = 60.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_y_dockwork_01', pos = P(80.20, -2478.50, 6.01), heading = 85.0, weapon = 'WEAPON_MICROSMG' },
                    { model = 's_m_m_security_01', pos = P(90.00, -2485.00, 6.01), heading = 75.0, weapon = 'WEAPON_PISTOL' } } },
                { type = 'cut', label = 'Grind the container open', pos = P(68.10, -2491.38, 6.00), heading = 54.3, item = 'boltcutter', anim = 'cut', minigame = { id = 'wires', difficulty = 3 }, duration = 10,
                  snap = { models = { 'prop_container_03b' }, radius = 6.0 } },
                { type = 'search', label = 'Take what fits', pos = P(68.10, -2491.38, 6.00), heading = 54.3, anim = 'search', duration = 10, optional = true,
                  snap = { models = { 'prop_container_03b' }, radius = 6.0 },
                  loot = { { name = 'money', min = 750, max = 1750, chance = 1.0 } } },
                { type = 'carry', label = 'Load a crate onto the rig', pos = P(68.10, -2491.38, 6.00), heading = 54.3,
                  prop = { model = 'hei_prop_heist_box', pos = P(69.20, -2489.90, 6.00), heading = 54.3 },
                  target = { pos = P(85.61, -2490.03, 6.20), radius = 8.0 } },
                { type = 'escape', label = 'Deliver the load', target = { pos = P(-459.08, -1714.87, 18.64), radius = 12.0 } },
            },
        },
    },
    {
        id = 'train_freight', name = 'Freight train containers', category = 'train', difficulty = 3,
        description = 'The freight sitting in the yard north of the city, guards walking the line. Grind the container locks open one by one, out in the open the whole time.',
        anchor = P(2916.98, 4592.43, 47.80), heading = 316.0,
        blueprint = {
            name = 'Freight Train', category = 'train', difficulty = 3,
            start = { mode = 'marker', pos = P(2916.98, 4592.43, 47.80), heading = 316.0, radius = 2.0, label = 'Rob the containers' },
            requirements = { police = 2, items = { { name = 'boltcutter', count = 1 } }, crew = { min = 1, max = 4 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 7200, player = 14400 }, timeLimit = 600,
            police = { alertOnStart = false, code = '10-31', message = 'Containers being opened on the freight line', blipTime = 150, heat = 2 },
            rewards = { cash = { min = 3500, max = 7500, account = 'black_money' }, items = { { name = 'goldbar', min = 1, max = 2, chance = 0.4 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 200.0, seconds = 150 },
            alarm = { radius = 90.0, sound = true },
            blip = { enabled = true, sprite = 795, color = 5, scale = 0.85, label = 'Freight Train', show = 'always' },
            stages = {
                { type = 'guards', label = 'The men walking the line', guards = {
                    { model = 's_m_m_security_01', pos = P(2904.03, 4572.19, 48.20), heading = 159.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_security_01', pos = P(2898.91, 4566.85, 48.11), heading = 137.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_armoured_01', pos = P(2912.68, 4583.54, 48.37), heading = 204.0, weapon = 'WEAPON_PUMPSHOTGUN' },
                } },
                { type = 'cut', label = 'Grind the first container', pos = P(2918.48, 4594.04, 48.06), heading = 316.0, item = 'boltcutter', anim = 'weld', minigame = { id = 'wires', difficulty = 3 }, duration = 12, alarm = { chance = 0.4 } },
                { type = 'search', label = 'Empty the first container', pos = P(2916.98, 4592.43, 47.80), heading = 316.0, anim = 'search', duration = 10,
                  loot = { { name = 'money', min = 1250, max = 2500, chance = 1.0 } } },
                { type = 'cut', label = 'Grind the second container', pos = P(2903.81, 4578.49, 48.06), heading = 316.0, anim = 'weld', minigame = { id = 'wires', difficulty = 3 }, duration = 12, optional = true },
                { type = 'search', label = 'Empty the second container', pos = P(2903.76, 4578.44, 47.80), heading = 316.0, anim = 'search', duration = 10, optional = true,
                  loot = { { name = 'goldbar', min = 1, max = 2, chance = 0.5 } } },
                { type = 'carry', label = 'Carry a crate to the car', pos = P(2903.76, 4578.44, 47.80), heading = 316.0, optional = true,
                  prop = { model = 'hei_prop_heist_box', pos = P(2903.76, 4578.44, 47.80) } },
                { type = 'escape', label = 'Leave the line', target = { pos = P(2891.08, 4564.92, 47.80), radius = 14.0 } },
            },
        },
    },
    {
        id = 'vehicle_theft', name = 'Stolen to order', category = 'custom', difficulty = 2,
        description = 'Three cars parked up in a guarded yard in the north. Take the one on the list, hotwire it and bring it to the drop without a scratch.',
        anchor = P(2141.99, 4782.83, 40.33), heading = 48.0,
        blueprint = {
            name = 'Stolen To Order', category = 'custom', difficulty = 2,
            start = { mode = 'target', pos = P(2141.99, 4782.83, 40.33), heading = 48.0, radius = 1.6, label = 'Steal the car' },
            requirements = { police = 1, items = { { name = 'advancedlockpick', count = 1 } }, crew = { min = 1, max = 2 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 3600, player = 7200 }, timeLimit = 480,
            police = { alertOnStart = false, code = '10-91', message = 'Vehicle theft in progress', blipTime = 120, heat = 2 },
            rewards = { cash = { min = 2500, max = 5500, account = 'black_money' }, items = {}, split = 'leader' },
            escape = { enabled = true, mode = 'zone', radius = 16.0, seconds = 300, pos = P(1736.85, 3284.95, 41.50) },
            alarm = { radius = 60.0, sound = true },
            blip = { enabled = true, sprite = 161, color = 5, scale = 0.85, label = 'Stolen To Order', show = 'always' },
            stages = {
                { type = 'guards', label = 'The yard watchmen', guards = {
                    { model = 'g_m_y_mexgoon_01', pos = P(2131.41, 4785.00, 40.97), heading = 13.0, weapon = 'WEAPON_PISTOL' },
                    { model = 'g_m_y_mexgoon_02', pos = P(2130.62, 4779.67, 40.97), heading = 8.0, weapon = 'WEAPON_PISTOL' },
                    { model = 'g_m_y_mexgoon_03', pos = P(2138.62, 4784.83, 40.97), heading = 50.0, weapon = 'WEAPON_MICROSMG' },
                } },
                { type = 'vehicle', label = 'The car on the list', vehicle = { model = 'sultan', pos = P(2141.99, 4782.83, 40.33), heading = 48.0, spawn = true, plate = 'ORDER01' } },
                { type = 'lockpick', label = 'Get the door open', pos = P(2141.99, 4782.83, 40.33), heading = 48.0, item = 'advancedlockpick', anim = 'lockpick_stand', minigame = { id = 'lockpick', difficulty = 3 }, alarm = { chance = 0.4 } },
                { type = 'terminal', label = 'Hotwire it', pos = P(2141.99, 4782.83, 40.33), heading = 48.0, anim = 'tablet', minigame = { id = 'circuit', difficulty = 3 }, duration = 10 },
                { type = 'escape', label = 'Drive it to the drop', target = { pos = P(1736.85, 3284.95, 41.50), radius = 16.0 } },
            },
        },
    },

    -- ── Sites ────────────────────────────────────────────────
    {
        id = 'ammunation_depot', name = 'Weapon containers (docks)', category = 'warehouse', difficulty = 4,
        description = 'Weapon crates in sealed containers, four armed guards on the yard. Grinder work, and no quiet way out.',
        anchor = P(1139.2, -3193.2, 5.9), heading = 180.0,
        blueprint = {
            name = 'Weapon Containers', category = 'warehouse', difficulty = 4,
            start = { mode = 'target', pos = P(1139.2, -3193.2, 5.9), heading = 180.0, radius = 2.0, label = 'Raid the containers' },
            requirements = { police = 3, items = { { name = 'boltcutter', count = 1 } }, crew = { min = 2, max = 5 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 10800, player = 21600 }, timeLimit = 720,
            police = { alertOnStart = false, code = '10-71', message = 'Armed men at the container yard', blipTime = 200, heat = 4 },
            rewards = { cash = { min = 5000, max = 10000, account = 'black_money' }, items = { { name = 'ammo', min = 60, max = 180, chance = 0.8 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 180.0, seconds = 150 },
            stages = {
                { type = 'guards', label = 'Yard security', guards = { { model = 's_m_m_armoured_01', pos = P(1144.2, -3194.9, 5.9), heading = 187.0, weapon = 'WEAPON_CARBINERIFLE' }, { model = 's_m_m_armoured_01', pos = P(1131.1, -3193.3, 5.9), heading = 190.0, weapon = 'WEAPON_CARBINERIFLE' }, { model = 's_m_m_armoured_01', pos = P(1131.6, -3178.9, 5.9), heading = 352.0, weapon = 'WEAPON_PISTOL' }, { model = 's_m_m_armoured_01', pos = P(1146.1, -3178.8, 5.9), heading = 315.0, weapon = 'WEAPON_PISTOL' } } },
                { type = 'cut', label = 'Grind the first container', pos = P(1136.2, -3181.6, 4.9), heading = 0.0, item = 'boltcutter', anim = 'weld', minigame = { id = 'wires', difficulty = 4 }, duration = 14, alarm = { chance = 0.5 } },
                { type = 'search', label = 'Take what fits', pos = P(1136.2, -3183.0, 4.9), heading = 0.0, anim = 'search', duration = 10, loot = { { name = 'money', min = 1500, max = 2500, chance = 1.0 }, { name = 'ammo', min = 60, max = 180, chance = 0.9 } } },
                { type = 'cut', label = 'Grind the second container', pos = P(1140.3, -3190.6, 4.9), heading = 180.0, anim = 'weld', minigame = { id = 'wires', difficulty = 4 }, duration = 14, optional = true },
                { type = 'carry', label = 'Carry a crate to the car', pos = P(1140.3, -3189.2, 4.9), heading = 180.0, prop = { model = 'hei_prop_heist_box', pos = P(1140.3, -3189.2, 4.9) } },
                { type = 'escape', label = 'Get off the docks', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'cargo_ship', name = 'Container ship', category = 'warehouse', difficulty = 5,
        description = 'A container ship anchored off the coast, sixteen men on deck. Find the captain cabin key, cut the containers and get the crates off before anyone gets organised.',
        anchor = P(-358.92, -4082.68, 9.31), heading = 130.0,
        blueprint = {
            name = 'Container Ship', category = 'warehouse', difficulty = 5,
            start = { mode = 'target', pos = P(-358.92, -4082.68, 9.31), heading = 130.0, radius = 2.0, label = 'Board the ship' },
            requirements = { police = 4, items = { { name = 'laptop', count = 1 }, { name = 'boltcutter', count = 1 } }, crew = { min = 3, max = 6 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 14400, player = 28800 }, timeLimit = 900,
            police = { alertOnStart = false, code = '10-71', message = 'Boarding reported on a cargo ship', blipTime = 240, heat = 5 },
            rewards = { cash = { min = 12500, max = 24000, account = 'black_money' }, items = { { name = 'goldbar', min = 2, max = 5, chance = 0.7 } }, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 250.0, seconds = 200 },
            alarm = { radius = 110.0, sound = true },
            blip = { enabled = true, sprite = 473, color = 5, scale = 0.9, label = 'Container Ship', show = 'always' },
            stages = {
                { type = 'search', label = 'Find the captain cabin key', pos = P(-402.27, -4117.35, 26.55), heading = 130.0, anim = 'search', duration = 10,
                  loot = { { name = 'money', min = 250, max = 750, chance = 0.5 } } },
                { type = 'guards', label = 'The deck crew', guards = {
                    { model = 's_m_m_dockwork_01', pos = P(-304.22, -4041.59, 14.30), heading = 122.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_dockwork_01', pos = P(-307.92, -4035.26, 14.30), heading = 27.0, weapon = 'WEAPON_PISTOL' },
                    { model = 's_m_m_armoured_01', pos = P(-329.25, -4060.97, 9.31), heading = 156.0, weapon = 'WEAPON_CARBINERIFLE' },
                    { model = 's_m_m_armoured_01', pos = P(-339.44, -4053.75, 9.32), heading = 340.0, weapon = 'WEAPON_CARBINERIFLE' },
                } },
                { type = 'hack', label = 'Take the door control', pos = P(-342.73, -4061.62, 16.80), heading = 310.0, item = 'laptop', minigame = { id = 'hack', difficulty = 5 }, duration = 14, alarm = { chance = 0.5 } },
                { type = 'cut', label = 'Cut the first container open', pos = P(-360.42, -4092.22, 16.80), heading = 310.0, item = 'boltcutter', anim = 'weld', minigame = { id = 'wires', difficulty = 5 }, duration = 14, alert = { enabled = true, code = '10-71', message = 'Containers being opened on a cargo ship' } },
                { type = 'grab', label = 'Clear the first pallet', pos = P(-339.69, -4081.32, 8.32), heading = 130.0, anim = 'grab', duration = 10,
                  loot = { { name = 'goldbar', min = 1, max = 3, chance = 0.9 } } },
                { type = 'grab', label = 'Clear the second pallet', pos = P(-341.20, -4079.59, 8.32), heading = 130.0, anim = 'grab_low', duration = 10, optional = true,
                  loot = { { name = 'goldbar', min = 1, max = 2, chance = 0.8 }, { name = 'money', min = 1500, max = 3500, chance = 1.0 } } },
                { type = 'carry', label = 'Carry the last crate off', pos = P(-349.90, -4069.37, 8.32), heading = 130.0,
                  prop = { model = 'hei_prop_heist_box', pos = P(-349.90, -4069.37, 8.32) } },
                { type = 'escape', label = 'Get off the water', target = { pos = P(-391.28, -4133.34, 1.44), radius = 14.0 } },
            },
        },
    },

    -- ── People ───────────────────────────────────────────────
    {
        id = 'npc_mugging', name = 'Mugging (pedestrian)', category = 'custom', difficulty = 1,
        description = 'One person, one alley, thirty seconds. Hands up, take the wallet, walk away before anyone films it.',
        anchor = P(-1176.0, -890.0, 13.9), heading = 120.0,
        blueprint = {
            name = 'Alley Mugging', category = 'custom', difficulty = 1,
            start = { mode = 'npc', pos = P(-1176.0, -890.0, 13.9), heading = 120.0, radius = 1.4, label = 'Rob them',
                npc = { model = 'a_m_y_business_01', scenario = 'WORLD_HUMAN_SMOKING' } },
            requirements = { police = 0, items = {}, crew = { min = 1, max = 2 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 1200, player = 2400 }, timeLimit = 150,
            police = { alertOnStart = false, code = '10-91', message = 'Mugging reported', blipTime = 60, heat = 1 },
            rewards = { cash = { min = 150, max = 600, account = 'black_money' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 50.0, seconds = 45 },
            stages = {
                -- The victim is the smoker you started on: he takes his place
                -- for the hold-up, hands go up, the wallet comes out.
                { type = 'holdup', label = 'Gun on him', pos = P(-1176.0, -890.0, 13.9), heading = 120.0, duration = 6, alarm = { chance = 0.25 },
                  npc = { model = 'a_m_y_business_01', pos = P(-1176.0, -890.0, 13.9), heading = 120.0, drop = 'prop_ld_wallet_01' },
                  loot = { { name = 'money', min = 100, max = 400, chance = 1.0 } } },
                { type = 'escape', label = 'Walk away', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'npc_dealer', name = 'Rob a street dealer', category = 'custom', difficulty = 2,
        description = 'He is holding cash and product and he is not calling the police. He might call someone worse.',
        anchor = P(96.0, -1926.0, 20.8), heading = 320.0,
        blueprint = {
            name = 'Street Dealer', category = 'custom', difficulty = 2,
            start = { mode = 'npc', pos = P(96.0, -1926.0, 20.8), heading = 320.0, radius = 1.4, label = 'Rob the dealer',
                npc = { model = 'g_m_y_ballasout_01', scenario = 'WORLD_HUMAN_DRUG_DEALER' } },
            requirements = { police = 0, items = {}, crew = { min = 1, max = 3 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 2400, player = 4800 }, timeLimit = 240,
            police = { alertOnStart = false, code = '10-71', message = 'Shots reported in the projects', blipTime = 90, heat = 2 },
            rewards = { cash = { min = 750, max = 2000, account = 'black_money' }, items = {}, split = 'even' },
            escape = { enabled = true, mode = 'leave', radius = 80.0, seconds = 60 },
            stages = {
                { type = 'guards', label = 'His two friends', guards = { { model = 'g_m_y_ballasout_01', pos = P(99.0, -1922.0, 20.8), heading = 140.0, weapon = 'WEAPON_PISTOL' }, { model = 'g_m_y_ballasout_01', pos = P(92.0, -1929.0, 20.8), heading = 320.0, weapon = 'WEAPON_MICROSMG' } } },
                { type = 'search', label = 'Take the stash', pos = P(96.0, -1926.0, 20.8), heading = 320.0, anim = 'search', duration = 8, loot = { { name = 'money', min = 450, max = 1250, chance = 1.0 } } },
                { type = 'escape', label = 'Get off the block', target = { pos = P(0, 0, 0), radius = 5.0 } },
            },
        },
    },
    {
        id = 'npc_courier', name = 'Intercept a courier', category = 'custom', difficulty = 2,
        description = 'A courier with a locked case, tracked the whole way. Take it, break the lock somewhere else.',
        anchor = P(-53.0, -1096.0, 26.4), heading = 340.0,
        blueprint = {
            name = 'Courier Intercept', category = 'custom', difficulty = 2,
            start = { mode = 'npc', pos = P(-53.0, -1096.0, 26.4), heading = 340.0, radius = 1.4, label = 'Take the case',
                npc = { model = 's_m_m_ups_01', scenario = 'WORLD_HUMAN_CLIPBOARD' } },
            requirements = { police = 1, items = { { name = 'lockpick', count = 1 } }, crew = { min = 1, max = 3 }, blacklistJobs = { 'lspd', 'fbi' } },
            cooldown = { global = 3600, player = 7200 }, timeLimit = 300,
            police = { alertOnStart = false, code = '10-91', message = 'A courier was robbed in the street', blipTime = 90, heat = 2 },
            rewards = { cash = { min = 1250, max = 3000, account = 'black_money' }, items = { { name = 'markedbills', min = 1, max = 3, chance = 0.5 } }, split = 'even' },
            escape = { enabled = true, mode = 'zone', radius = 12.0, seconds = 180, pos = P(-337.0, -1450.0, 30.5) },
            stages = {
                -- Nothing is handed over: the case is on the ground next to
                -- him and the next stage picks it up.
                { type = 'holdup', label = 'Gun on the courier', pos = P(-53.0, -1096.0, 26.4), heading = 340.0, duration = 6, alarm = { chance = 0.4 },
                  npc = { model = 's_m_m_ups_01', pos = P(-53.0, -1096.0, 26.4), heading = 340.0, drop = 'none' } },
                { type = 'carry', label = 'Take the case', pos = P(-53.0, -1096.0, 26.4), heading = 340.0, prop = { model = 'prop_ld_case_01', pos = P(-53.0, -1096.0, 26.4) } },
                { type = 'escape', label = 'Get it to the drop', target = { pos = P(-337.0, -1450.0, 30.5), radius = 12.0 } },
            },
        },
    },
    {
        id = 'blank', name = 'Blank (start from nothing)', category = 'custom', difficulty = 2,
        description = 'An empty blueprint with sensible defaults. Place the start point, add stages.',
        anchor = P(0, 0, 0), heading = 0.0,
        blueprint = { name = 'New Heist', category = 'custom', difficulty = 2, stages = {} },
    },
}

-- ─── Outfit sets ─────────────────────────────────────────────
-- Freemode ped component ids: 1 mask, 3 torso/arms, 4 legs, 5 bag, 6 shoes,
-- 7 accessory, 8 undershirt, 9 armour, 10 decals, 11 jacket. Props: 0 hat,
-- 1 glasses, 2 ears, 6 watch, 7 bracelet.
-- These presets are STARTING POINTS drawn from the base game wardrobe; the
-- creator's CAPTURE MY OUTFIT stores exactly what the admin wears (any
-- clothing pack), which is the reliable way to dress a crew.
C.Outfits = {
    robber = {
        label = 'Robber (mask and gloves)',
        male = {
            components = { ['1'] = { drawable = 52, texture = 0 }, ['3'] = { drawable = 17, texture = 0 }, ['4'] = { drawable = 10, texture = 0 },
                           ['6'] = { drawable = 25, texture = 0 }, ['8'] = { drawable = 15, texture = 0 }, ['11'] = { drawable = 55, texture = 0 } },
            props = {},
        },
        female = {
            components = { ['1'] = { drawable = 52, texture = 0 }, ['3'] = { drawable = 15, texture = 0 }, ['4'] = { drawable = 9, texture = 0 },
                           ['6'] = { drawable = 25, texture = 0 }, ['8'] = { drawable = 2, texture = 0 }, ['11'] = { drawable = 48, texture = 0 } },
            props = {},
        },
    },
    guard = {
        label = 'Security guard (disguise)',
        male = {
            components = { ['1'] = { drawable = 0, texture = 0 }, ['3'] = { drawable = 0, texture = 0 }, ['4'] = { drawable = 24, texture = 0 },
                           ['6'] = { drawable = 10, texture = 0 }, ['8'] = { drawable = 31, texture = 0 }, ['11'] = { drawable = 4, texture = 0 } },
            props = { ['0'] = { drawable = -1, texture = 0 } },
        },
        female = {
            components = { ['1'] = { drawable = 0, texture = 0 }, ['3'] = { drawable = 14, texture = 0 }, ['4'] = { drawable = 25, texture = 0 },
                           ['6'] = { drawable = 27, texture = 0 }, ['8'] = { drawable = 34, texture = 0 }, ['11'] = { drawable = 7, texture = 0 } },
            props = { ['0'] = { drawable = -1, texture = 0 } },
        },
    },
    worker = {
        label = 'Maintenance worker (hi-vis)',
        male = {
            components = { ['1'] = { drawable = 0, texture = 0 }, ['3'] = { drawable = 0, texture = 0 }, ['4'] = { drawable = 36, texture = 0 },
                           ['6'] = { drawable = 24, texture = 0 }, ['8'] = { drawable = 59, texture = 0 }, ['11'] = { drawable = 58, texture = 0 } },
            props = { ['0'] = { drawable = 13, texture = 0 } },
        },
        female = {
            components = { ['1'] = { drawable = 0, texture = 0 }, ['3'] = { drawable = 14, texture = 0 }, ['4'] = { drawable = 35, texture = 0 },
                           ['6'] = { drawable = 24, texture = 0 }, ['8'] = { drawable = 36, texture = 0 }, ['11'] = { drawable = 49, texture = 0 } },
            props = { ['0'] = { drawable = 12, texture = 0 } },
        },
    },
    suit = {
        label = 'Suit (casino floor)',
        male = {
            components = { ['1'] = { drawable = 0, texture = 0 }, ['3'] = { drawable = 4, texture = 0 }, ['4'] = { drawable = 10, texture = 0 },
                           ['6'] = { drawable = 10, texture = 0 }, ['8'] = { drawable = 10, texture = 0 }, ['11'] = { drawable = 28, texture = 0 } },
            props = {},
        },
        female = {
            components = { ['1'] = { drawable = 0, texture = 0 }, ['3'] = { drawable = 3, texture = 0 }, ['4'] = { drawable = 37, texture = 0 },
                           ['6'] = { drawable = 29, texture = 0 }, ['8'] = { drawable = 3, texture = 0 }, ['11'] = { drawable = 7, texture = 0 } },
            props = {},
        },
    },
    mask_only = {
        label = 'Mask only',
        male = { components = { ['1'] = { drawable = 52, texture = 0 } }, props = {} },
        female = { components = { ['1'] = { drawable = 52, texture = 0 } }, props = {} },
    },
}

function C.Outfit(id)
    return C.Outfits[id]
end

--- Public list for pickers: presets first, then whatever the blueprint captured.
function C.OutfitList(customs)
    local out = {}
    for id, set in pairs(C.Outfits) do out[#out + 1] = { id = id, label = set.label, custom = false } end
    table.sort(out, function(a, b) return a.id < b.id end)
    if type(customs) == 'table' then
        local extra = {}
        for id, set in pairs(customs) do extra[#extra + 1] = { id = id, label = (type(set) == 'table' and set.label) or id, custom = true } end
        table.sort(extra, function(a, b) return a.id < b.id end)
        for _, row in ipairs(extra) do out[#out + 1] = row end
    end
    return out
end

function C.Template(id)
    for _, t in ipairs(C.Templates) do
        if t.id == id then return t end
    end
    return nil
end

--- Public list for the NUI library (no blueprints, just cards).
function C.TemplateList()
    local out = {}
    for _, t in ipairs(C.Templates) do
        out[#out + 1] = {
            id = t.id, name = t.name, category = t.category, difficulty = t.difficulty,
            description = t.description, stages = #((t.blueprint and t.blueprint.stages) or {}),
            hasCoords = not (t.anchor.x == 0 and t.anchor.y == 0 and t.anchor.z == 0),
        }
    end
    return out
end

--- Names of every model the catalog knows (for validation sets).
function C.KnownModels()
    local set = {}
    for _, r in ipairs(C.GuardPeds) do set[r.model] = true end
    for _, r in ipairs(C.NpcPeds) do set[r.model] = true end
    for _, r in ipairs(C.Vehicles) do set[r.model] = true end
    for _, r in ipairs(C.LootProps) do set[r.model] = true end
    for _, m in ipairs(C.DoorModels) do set[m] = true end
    return set
end

--- Classifies a model name with ScanKinds. Returns kind, label or nil.
function C.ClassifyModel(name)
    name = tostring(name or ''):lower()
    if name == '' then return nil end
    for _, k in ipairs(C.ScanKinds) do
        for _, pat in ipairs(k.patterns) do
            if name:find(pat, 1, true) then return k.kind, k.label end
        end
    end
    return nil
end

--- Nearest gazetteer entries to a position.
function C.Nearest(pos, count, maxDist)
    pos = HC.Pos(pos)
    local rows = {}
    for _, g in ipairs(C.Gazetteer) do
        local d = HC.Dist(pos, g.pos)
        if not maxDist or d <= maxDist then
            rows[#rows + 1] = { id = g.id, name = g.name, category = g.cat, dist = math.floor(d), pos = HC.Pos(g.pos) }
        end
    end
    table.sort(rows, function(a, b) return a.dist < b.dist end)
    local out = {}
    for i = 1, math.min(count or 3, #rows) do out[i] = rows[i] end
    return out
end
