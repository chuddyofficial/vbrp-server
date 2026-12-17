-- Everything the placement tool can place. TAB walks through this list.
--
-- id        unique name
-- group     heading in the tool and in the saved file
-- label     what it is
-- kind      point    -> vector3                  (standing position, like your character's coordinates)
--           point4   -> vector4                  (position + heading)
--           box      -> vector4 + zone size      (ox_target / PolyZone box: length, width, height; arrow keys resize)
--           ped      -> vector4 + model preview
--           vehicle  -> vector4 + car preview    (multi = true: a list of bays, DELETE removes the last one)
--           poly     -> corners (vector2) + minZ/maxZ  (click each corner, ENTER finishes)
--           door     -> aim at a door: model hash, heading, coords for qb-doorlocknui (multi = true for double doors)
-- where     the file and key the result belongs to
-- hint      one line shown in the tool
-- current   where it is configured right now (drawn orange so you can see what has to move)
-- size      zone size for box entries (and shown as an outline for point entries): length (forward), width (sideways), height
-- model     preview model for ped / vehicle entries
-- zOffset   overrides Config.StandingZ / Config.VehicleZ for this entry
-- NOTE: keep the id of an entry unchanged once you used it, the saved file refers to it.

PlacerEntries = {}

local function add(e)
    PlacerEntries[#PlacerEntries + 1] = e
end

------------------------------------------------------------
-- Free placement (not tied to any config)
------------------------------------------------------------
add({ id = 'free_point',   group = 'Free placement', label = 'Free point (vector3)',  kind = 'point',   where = 'anywhere', hint = 'Any standing position.' })
add({ id = 'free_point4',  group = 'Free placement', label = 'Free point + heading (vector4)', kind = 'point4', where = 'anywhere', hint = 'Scroll rotates the heading.' })
add({ id = 'free_ped',     group = 'Free placement', label = 'Free ped',              kind = 'ped',     where = 'anywhere', model = Config.FreePedModel, hint = 'Scroll turns the ped. The model comes from Config.FreePedModel.' })
add({ id = 'free_box',     group = 'Free placement', label = 'Free third-eye / box zone', kind = 'box', where = 'anywhere', size = { length = 1.5, width = 1.5, height = 2.0 }, hint = 'Arrows resize (up/down length, left/right width, PgUp/PgDn height). Prints PolyZone and ox_target lines.' })
add({ id = 'free_vehicle', group = 'Free placement', label = 'Free vehicle bays',      kind = 'vehicle', multi = true, where = 'anywhere', hint = 'Click once per bay, scroll turns the car, DELETE removes the last bay.' })
add({ id = 'free_poly',    group = 'Free placement', label = 'Free polygon zone',     kind = 'poly',    where = 'anywhere', hint = 'Click each corner in order, PgUp/PgDn sets the height, ENTER finishes.' })
add({ id = 'free_door',    group = 'Free placement', label = 'Door (qb-doorlocknui)', kind = 'door',    multi = true, where = 'qb-doorlocknui: use /newdoor in game, or paste into config', hint = 'Aim at a door and click. Click both halves of a double door.' })

------------------------------------------------------------
-- PD duty computer
------------------------------------------------------------
add({
    id = 'pdt_terminal', group = 'PD duty computer', label = 'Duty computer (sit spot + third eye)', kind = 'box',
    where = '[qb-pd]/pd-duty-terminal/config.lua   Config.Terminal.coords + Config.Terminal.heading',
    hint = 'Aim at the floor where the officer sits, turn the arrow to face the screen. Zone is 0.6 x 0.6.',
    current = { vector4(90.3790, -416.3906, 49.9674, 161.5269) },
    size = { length = 0.6, width = 0.6, height = 2.0 },
})

------------------------------------------------------------
-- qb-policejob  (Config.Locations)
------------------------------------------------------------
add({
    id = 'pj_duty', group = 'qb-policejob', label = 'Duty sign-in spot', kind = 'point',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.duty[1]',
    hint = 'Where an officer presses [E] to go on/off duty (box 1.75 x 1).',
    current = { vector3(440.085, -974.924, 30.689) },
    size = { length = 1.0, width = 1.75, height = 2.0 },
})
add({
    id = 'pj_vehicle_1', group = 'qb-policejob', label = 'Old garage bay 1 (policejob)', kind = 'vehicle',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.vehicle[1]',
    hint = 'Old police garage: menu spot and where the car spawns. qb-policegarage replaced it, move or leave.',
    current = { vector4(448.159, -1017.41, 28.562, 90.654) },
})
add({
    id = 'pj_vehicle_2', group = 'qb-policejob', label = 'Old garage bay 2 (policejob)', kind = 'vehicle',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.vehicle[2]',
    hint = 'Second bay of the old police garage.',
    current = { vector4(471.13, -1024.05, 28.17, 274.5) },
})
add({
    id = 'pj_stash', group = 'qb-policejob', label = 'Personal stash', kind = 'point',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.stash[1]',
    hint = 'Officer personal stash (box 1.5 x 1.5).',
    current = { vector3(453.075, -980.124, 30.889) },
    size = { length = 1.5, width = 1.5, height = 2.0 },
})
add({
    id = 'pj_armory', group = 'qb-policejob', label = 'Armory', kind = 'box',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.armory[1]',
    hint = 'On-duty police shop. Third eye box 1.5 x 1.5, heading = the 4th number.',
    current = { vector4(79.3960, -362.5158, 41.3317, 181.1763) },
    size = { length = 1.5, width = 1.5, height = 2.5 },
})
add({
    id = 'pj_locker', group = 'qb-policejob', label = 'Locker room (outfits)', kind = 'box',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.locker[1]   (also vbrp-lockers lspd_hq_personal)',
    hint = 'Outfit menu. vbrp-lockers uses the same spot for the personal locker.',
    current = { vector4(82.3736, -366.1962, 41.3317, 244.5573) },
    size = { length = 1.5, width = 1.5, height = 2.5 },
})
add({
    id = 'pj_impound', group = 'qb-policejob', label = 'Police impound', kind = 'point',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.impound[1]',
    hint = 'Impound a car / pull one out (box 1 x 1, heading 180). Stand where the car should be.',
    current = { vector3(436.68, -1007.42, 27.32) },
    size = { length = 1.0, width = 1.0, height = 2.0 },
})
add({
    id = 'pj_helicopter', group = 'qb-policejob', label = 'Helipad (take / store heli)', kind = 'box',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.helicopter[1]',
    hint = 'Box 10 x 10. The heli spawns here facing the heading.',
    current = { vector4(449.168, -981.325, 43.691, 87.234) },
    size = { length = 10.0, width = 10.0, height = 2.0 },
})
add({
    id = 'pj_trash', group = 'qb-policejob', label = 'Police trash can', kind = 'point',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.trash[1]',
    hint = 'Bin (box 1 x 1.75).',
    current = { vector3(439.0907, -976.746, 30.776) },
    size = { length = 1.75, width = 1.0, height = 2.0 },
})
add({
    id = 'pj_fingerprint', group = 'qb-policejob', label = 'Fingerprint scanner', kind = 'point',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.fingerprint[1]',
    hint = 'Scans the nearest person (box 2 x 1).',
    current = { vector3(100.4261, -391.0791, 41.3317) },
    size = { length = 1.0, width = 2.0, height = 2.0 },
})
add({
    id = 'pj_evidence_1', group = 'qb-policejob', label = 'Evidence drawer 1', kind = 'point',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.evidence[1]',
    hint = 'Evidence stash (box 2 x 1). Slots are numbered per drawer.',
    current = { vector3(442.1722, -996.067, 30.689) },
    size = { length = 1.0, width = 2.0, height = 2.0 },
})
add({
    id = 'pj_evidence_2', group = 'qb-policejob', label = 'Evidence drawer 2', kind = 'point',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.evidence[2]',
    hint = 'Evidence stash.',
    current = { vector3(451.7031, -973.232, 30.689) },
    size = { length = 1.0, width = 2.0, height = 2.0 },
})
add({
    id = 'pj_evidence_3', group = 'qb-policejob', label = 'Evidence drawer 3', kind = 'point',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.evidence[3]',
    hint = 'Evidence stash.',
    current = { vector3(455.1456, -985.462, 30.689) },
    size = { length = 1.0, width = 2.0, height = 2.0 },
})
add({
    id = 'pj_station_blip', group = 'qb-policejob', label = 'Station map blip', kind = 'point4',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Locations.stations[1].coords',
    hint = 'Map icon "Police Station". Put it on the front of the building.',
    current = { vector4(428.23, -984.28, 29.76, 3.5) },
})
add({
    id = 'pj_forensics_ped', group = 'qb-policejob', label = 'Forensics scientist ped', kind = 'ped',
    where = '[qb-pd]/qb-policejob/config.lua   Config.Forensics.ped.coords',
    model = 's_m_m_scientist_01',
    hint = 'Talk to him to analyse evidence. Face him towards the room.',
    current = { vector4(102.9217, -388.4102, 41.3317, 190.0) },
})
for i, lane in ipairs({
    { player = vector4(90.6036, -368.2056, 41.3402, 333.5233), target = vector3(93.1772, -362.5154, 41.3363) },
    { player = vector4(92.3266, -368.8318, 41.3686, 340.3507), target = vector3(95.4302, -359.7650, 41.3317) },
    { player = vector4(93.6513, -369.3123, 41.3412, 331.5894), target = vector3(96.2195, -362.1732, 41.3317) },
    { player = vector4(94.9576, -369.7868, 41.3403, 352.5878), target = vector3(96.9905, -365.1129, 41.3407) },
    { player = vector4(96.6216, -370.3907, 41.3642, 341.1226), target = vector3(98.8729, -364.1537, 41.3317) },
    { player = vector4(97.7426, -370.7942, 41.3419, 355.8131), target = vector3(101.9611, -360.3965, 41.3317) },
}) do
    add({
        id = ('pj_range_player_%d'):format(i), group = 'qb-policejob shooting range', label = ('Range lane %d: shooter spot'):format(i), kind = 'point4',
        where = ('[qb-pd]/qb-policejob/config.lua   Config.ShootingRange.lanes[%d].player'):format(i),
        hint = 'Where the officer stands. /rangeammo works within 3 m of it.',
        current = { lane.player },
    })
    add({
        id = ('pj_range_target_%d'):format(i), group = 'qb-policejob shooting range', label = ('Range lane %d: target prop'):format(i), kind = 'point',
        where = ('[qb-pd]/qb-policejob/config.lua   Config.ShootingRange.lanes[%d].target'):format(i),
        hint = 'Where the target (prop_target_01a) is created. Aim at the floor under it.',
        current = { lane.target },
    })
end

------------------------------------------------------------
-- PD garage (qb-policegarage), vehicle workshop and vehicle shop
------------------------------------------------------------
add({
    id = 'pg_menu', group = 'PD garage (qb-policegarage)', label = 'Garage terminal (the [E] spot)', kind = 'box',
    where = '[qb-pd]/qb-policegarage/config.lua   Config.MenuLocation',
    hint = 'The [E] prompt and fleet panel open here. Zone 3 x 3 (Config.Zone).',
    current = { vector4(78.0862, -384.6801, 39.0181, 4.0341) },
    size = { length = 3.0, width = 3.0, height = 2.0 },
})
add({
    id = 'pg_store', group = 'PD garage (qb-policegarage)', label = 'Vehicle depot (return a car here)', kind = 'box',
    where = '[qb-pd]/qb-policegarage/config.lua   Config.StoreLocation',
    hint = 'Officers drive the car into this zone and press [E] to return it. Name floats above it. Default 5 x 4.',
    current = { vector4(78.0862, -384.6801, 39.0181, 4.0341) },
    size = { length = 5.0, width = 4.0, height = 3.0 },
})
add({
    id = 'pg_bays', group = 'PD garage (qb-policegarage)', label = 'Garage bays (where cars spawn)', kind = 'vehicle', multi = true,
    where = '[qb-pd]/qb-policegarage/config.lua   Config.SpawnPoints',
    hint = 'One click per bay. A bay counts as occupied when a car is within 3 m. Scroll turns the car.',
    current = { vector4(78.0862, -384.6801, 39.0181, 4.0341), vector4(75.3211, -384.9027, 39.0181, 4.0341), vector4(72.5733, -385.1102, 39.0181, 4.0341) },
})
add({
    id = 'pg_workshop', group = 'PD garage (qb-policegarage)', label = 'Vehicle workshop', kind = 'point4',
    where = '[qb-pd]/qb-policegarage/config.lua   Config.WorkshopLocation',
    hint = 'Repair / livery point (radius Config.WorkshopRadius = 8 m).',
    current = { vector4(64.2919, -424.7119, 38.3669, 327.8061) },
})
add({
    id = 'pvs_ped', group = 'PD vehicle shop (qb-policevehicleshop)', label = 'Fleet salesman ped', kind = 'ped',
    where = '[qb-pd]/qb-policevehicleshop/config.lua   Config.Ped.coords',
    model = 'cs_siemonyetarian',
    hint = 'Players third-eye him to browse vehicles.',
    current = { vector4(80.1100, -386.0265, 39.0166, 153.1478) },
})
add({
    id = 'pvs_preview', group = 'PD vehicle shop (qb-policevehicleshop)', label = 'Preview car spot', kind = 'vehicle',
    where = '[qb-pd]/qb-policevehicleshop/config.lua   Config.PreviewCoords',
    hint = 'Where the free-cam preview car is shown.',
    current = { vector4(76.6757, -394.4571, 38.3669, 315.7001) },
})
add({
    id = 'pvs_bay_main', group = 'PD vehicle shop (qb-policevehicleshop)', label = 'Delivery bay "Main Bay"', kind = 'vehicle',
    where = '[qb-pd]/qb-policevehicleshop/config.lua   Config.DeliverySpawns[1].coords',
    hint = 'Where a bought car is delivered.',
    current = { vector4(65.1317, -391.8442, 38.3669, 260.3862) },
})
add({
    id = 'pvs_bay_north', group = 'PD vehicle shop (qb-policevehicleshop)', label = 'Delivery bay "North Bay"', kind = 'vehicle',
    where = '[qb-pd]/qb-policevehicleshop/config.lua   Config.DeliverySpawns[2].coords',
    hint = 'Delivery bay.',
    current = { vector4(53.7058, -422.3394, 38.3668, 248.6506) },
})
add({
    id = 'pvs_bay_south', group = 'PD vehicle shop (qb-policevehicleshop)', label = 'Delivery bay "South Bay"', kind = 'vehicle',
    where = '[qb-pd]/qb-policevehicleshop/config.lua   Config.DeliverySpawns[3].coords',
    hint = 'Delivery bay.',
    current = { vector4(116.9450, -399.8372, 39.4458, 310.4429) },
})

------------------------------------------------------------
-- Other scripts that hold PD positions
------------------------------------------------------------
add({
    id = 'mgmt_lspd', group = 'Other scripts', label = 'LSPD boss menu', kind = 'point',
    where = '[qb]/qb-management/config.lua   Config.Locations.lspd',
    hint = 'Rank / payroll / management for the LSPD.',
    current = { vector3(448.0333, -973.2350, 30.6896) },
})
add({
    id = 'mgmt_fbi', group = 'Other scripts', label = 'FBI boss menu (inside the old MRPD)', kind = 'point',
    where = '[qb]/qb-management/config.lua   Config.Locations.fbi',
    hint = 'Only move it if the FBI is housed in the new building too.',
    current = { vector3(441.5, -982.0, 30.7) },
})
add({
    id = 'clothing_police', group = 'Other scripts', label = 'Police clothing room', kind = 'point',
    where = '[qb]/qb-clothing/config.lua   Config.ClothingRooms[1].coords   (zone 2 x 2)',
    hint = 'Old clothing room. The new locker room is the policejob locker, move this one next to it or delete the entry.',
    current = { vector3(454.43, -988.85, 29.00) },
    size = { length = 2.0, width = 2.0, height = 2.0 },
})
add({
    id = 'clothing_police_cam', group = 'Other scripts', label = 'Police clothing room camera', kind = 'point4',
    where = '[qb]/qb-clothing/config.lua   Config.ClothingRooms[1].cameraLocation',
    hint = 'Where the clothing camera stands, facing the room.',
    current = { vector4(454.42, -990.52, 30.69, 358.48) },
})
add({
    id = 'shop_lspd_ped', group = 'Other scripts', label = 'qb-shops "Police Shop" ped', kind = 'ped',
    where = '[qb]/qb-shops/config.lua   [\'lspd\'].coords',
    model = 'mp_m_securoguard_01',
    hint = 'A second armory ped at the old MRPD. Move it or delete the shop entry (the policejob armory replaced it).',
    current = { vector4(461.8498, -981.0677, 30.6896, 91.5892) },
})
add({
    id = 'shop_lspd_delivery', group = 'Other scripts', label = 'qb-shops "Police Shop" delivery', kind = 'vehicle',
    where = '[qb]/qb-shops/config.lua   [\'lspd\'].delivery',
    hint = 'Where the shop delivery truck stops.',
    current = { vector4(459.0441, -1008.0366, 28.2627, 271.4695) },
})
add({
    id = 'fuel_heli_pump', group = 'Other scripts', label = 'Helipad fuel pump prop', kind = 'point4',
    where = '[qb-addons]/[cdn-scripts]/cdn-fuel/shared/config.lua   AirAndWaterVehicleFueling.locations[1].prop.coords',
    hint = 'The pump prop next to the helipad (z is the prop position).',
    current = { vector4(442.08, -977.15, 42.69, 269.52) },
})
add({
    id = 'fuel_heli_zone', group = 'Other scripts', label = 'Helipad refuel zone (polygon)', kind = 'poly',
    where = '[qb-addons]/[cdn-scripts]/cdn-fuel/shared/config.lua   AirAndWaterVehicleFueling.locations[1].PolyZone',
    hint = 'Four corners around the helipad, height range goes in "minmax" (min / max are absolute z).',
    absoluteZ = true,
    currentPoly = { points = { vector2(439.96, -973.0), vector2(458.09, -973.04), vector2(458.26, -989.47), vector2(439.58, -989.94) }, minZ = 40.0, maxZ = 50.0 },
})
add({
    id = 'spawn_pd', group = 'Other scripts', label = 'Spawn selector: "Police Department" spawn', kind = 'point4',
    where = '[qb]/qb-spawn/shared/settings.lua   Config.Spawns[3].Spawn_Coords',
    hint = 'Where a player appears when they pick the police department on the spawn screen. Put it outside the front doors.',
    current = { vector4(392.1220, -916.3400, 28.7762, 246.7242) },
})
add({
    id = 'spawn_pd_cam', group = 'Other scripts', label = 'Spawn selector: "Police Department" camera', kind = 'point',
    where = '[qb]/qb-spawn/shared/settings.lua   Config.Spawns[3].Cam_Coords',
    hint = 'The camera that looks at the spawn (aim it from a distance, about 20 m away).',
    current = { vector3(411.1994, -1025.6599, 29.3998) },
    zOffset = 0.0,
})
add({
    id = 'luxu_tp', group = 'Other scripts', label = 'Staff teleport "Mission Row Police"', kind = 'point4',
    where = 'luxu_admin/config/teleports.lua   quick[1].coords',
    hint = 'Where staff land when they pick the PD in the teleport list.',
    current = { vector4(432.76, -982.06, 30.70, 274.96) },
})
add({
    id = 'radio_pd', group = 'Other scripts', label = 'Car radio contact "Mission Row PD"', kind = 'point',
    where = '[qb-addons]/[other]/apex_carradio/config.lua   (line ~303)',
    hint = 'Cosmetic: the PD address in the radio contact list.',
    current = { vector3(428.4, -981.7, 30.7) },
})

------------------------------------------------------------
-- Old PD job garages in qb-garages (probably replaced by qb-policegarage)
------------------------------------------------------------
add({
    id = 'gar_police_take', group = 'qb-garages (old PD garage)', label = 'Job garage "Police": take-out point', kind = 'point',
    where = '[qb]/qb-garages/config.lua   Config.Garages.police.takeVehicle',
    hint = 'Only needed if you still use this garage. qb-policegarage is the current one.',
    current = { vector3(-598.68, -393.93, 30.52) },
    zOffset = 0.0,
})
add({
    id = 'gar_police_zone', group = 'qb-garages (old PD garage)', label = 'Job garage "Police": parking zone', kind = 'poly',
    where = '[qb]/qb-garages/config.lua   Config.Garages.police.zone (shape, minZ, maxZ)',
    hint = 'Click the corners in order. minZ must touch the floor, maxZ above the tallest car.',
    absoluteZ = true,
    currentPoly = { points = { vector2(-602.68939208984, -388.06701660156), vector2(-602.88342285156, -422.99731445312), vector2(-585.80163574219, -422.53378295898), vector2(-585.55786132812, -388.12634277344) }, minZ = 30.16, maxZ = 32.16 },
})
add({
    id = 'gar_police_spawns', group = 'qb-garages (old PD garage)', label = 'Job garage "Police": spawn bays', kind = 'vehicle', multi = true,
    where = '[qb]/qb-garages/config.lua   Config.Garages.police.spawnPoint',
    hint = 'One click per bay.',
    current = {
        vector4(-599.45, -390.23, 30.84, 268.99), vector4(-599.36, -393.44, 30.84, 270.1), vector4(-599.4, -397.24, 30.84, 270.45),
        vector4(-599.35, -404.57, 30.84, 269.21), vector4(-599.4, -408.16, 30.84, 268.9), vector4(-599.36, -411.81, 30.84, 268.64),
        vector4(-599.39, -415.55, 30.84, 271.82), vector4(-599.32, -419.12, 30.84, 270.44), vector4(-599.4, -422.72, 30.84, 269.79),
        vector4(-588.07, -419.53, 30.84, 269.79), vector4(-588.39, -411.94, 30.84, 267.92), vector4(-588.3, -408.18, 30.84, 270.31),
        vector4(-588.03, -404.73, 30.84, 269.7),
    },
})
add({
    id = 'gar_depotpolice_zone', group = 'qb-garages (old PD garage)', label = 'Depot "leo": parking zone', kind = 'poly',
    where = '[qb]/qb-garages/config.lua   Config.Garages.depotpolice.zone',
    hint = 'Police depot zone (this garage is a separate depot from qb-policegarage).',
    absoluteZ = true,
    currentPoly = { points = { vector2(-573.55285644531, -388.16152954102), vector2(-579.34020996094, -388.18280029297), vector2(-579.46160888672, -406.25006103516), vector2(-573.62390136719, -406.42141723633) }, minZ = 30.16, maxZ = 32.16 },
})
add({
    id = 'gar_depotpolice_spawns', group = 'qb-garages (old PD garage)', label = 'Depot "leo": spawn bays', kind = 'vehicle', multi = true,
    where = '[qb]/qb-garages/config.lua   Config.Garages.depotpolice.spawnPoint',
    hint = 'One click per bay.',
    current = {
        vector4(-576.16, -390.5, 30.84, 90.16), vector4(-576.76, -393.95, 30.84, 89.36), vector4(-576.82, -397.59, 30.84, 89.07),
        vector4(-576.72, -401.63, 30.84, 90.58), vector4(-576.84, -404.74, 30.84, 89.41),
    },
})

------------------------------------------------------------
-- Which scripts read each entry from the database (restarted when the entry changes), and entries that are not wired up
------------------------------------------------------------
local USERS = {
    pdt_terminal = { 'pd-duty-terminal' },
    pj_locker = { 'qb-policejob', 'vbrp-lockers' },
    pg_menu = { 'qb-policegarage' }, pg_store = { 'qb-policegarage' }, pg_bays = { 'qb-policegarage' }, pg_workshop = { 'qb-policegarage' },
    pvs_ped = { 'qb-policevehicleshop' }, pvs_preview = { 'qb-policevehicleshop' }, pvs_bay_main = { 'qb-policevehicleshop' },
    pvs_bay_north = { 'qb-policevehicleshop' }, pvs_bay_south = { 'qb-policevehicleshop' },
    mgmt_lspd = { 'qb-management' }, mgmt_fbi = { 'qb-management' },
    clothing_police = { 'qb-clothing' }, clothing_police_cam = { 'qb-clothing' },
    shop_lspd_ped = { 'qb-shops' }, shop_lspd_delivery = { 'qb-shops' },
    fuel_heli_pump = { 'cdn-fuel' }, fuel_heli_zone = { 'cdn-fuel' },
    spawn_pd = { 'qb-spawn' }, spawn_pd_cam = { 'qb-spawn' },
    gar_police_take = { 'qb-garages' }, gar_police_zone = { 'qb-garages' }, gar_police_spawns = { 'qb-garages' },
    gar_depotpolice_zone = { 'qb-garages' }, gar_depotpolice_spawns = { 'qb-garages' },
}
local UNUSED = { free_door = true, luxu_tp = true, radio_pd = true }

for i = #PlacerEntries, 1, -1 do
    local e = PlacerEntries[i]
    if UNUSED[e.id] then
        table.remove(PlacerEntries, i)
    elseif USERS[e.id] then
        e.resources = USERS[e.id]
    elseif e.id:sub(1, 3) == 'pj_' then
        e.resources = { 'qb-policejob' }
    end
end