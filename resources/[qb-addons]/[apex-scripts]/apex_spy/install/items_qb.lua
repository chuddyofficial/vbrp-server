-- APEX SPY, QBCore / QBox items. Paste into qb-core/shared/items.lua.
-- Copy the PNGs from apex_spy/inventory_images/ to your inventory's image folder
-- (qb-inventory/html/images/ or ox_inventory/web/images/ on QBox).
-- The resource registers the usable-item callbacks itself.

['spy_station']  = { name = 'spy_station',  label = 'Listening post',    weight = 6500, type = 'item', image = 'spy_station.png',  unique = true,  useable = true, shouldClose = true, description = 'Laptop, cable and antenna. The command centre of the network.' },
['spy_tracker']  = { name = 'spy_tracker',  label = 'GPS tracker',       weight = 120,  type = 'item', image = 'spy_tracker.png',  unique = false, useable = true, shouldClose = true, description = 'Sticks to a vehicle and shows where it goes and how fast.' },
['spy_mic']      = { name = 'spy_mic',      label = 'Hidden microphone', weight = 90,   type = 'item', image = 'spy_mic.png',      unique = false, useable = true, shouldClose = true, description = 'Sticks to a surface and hears anyone nearby.' },
['spy_wire']     = { name = 'spy_wire',     label = 'Body wire',         weight = 70,   type = 'item', image = 'spy_wire.png',     unique = false, useable = true, shouldClose = true, description = 'A hidden chest mic planted on someone, or worn by you.' },
['spy_camera']   = { name = 'spy_camera',   label = 'Spy camera',        weight = 380,  type = 'item', image = 'spy_camera.png',   unique = false, useable = true, shouldClose = true, description = 'Fits to a surface and is watched live from the laptop.' },
['spy_repeater'] = { name = 'spy_repeater', label = 'Signal repeater',    weight = 520,  type = 'item', image = 'spy_repeater.png', unique = false, useable = true, shouldClose = true, description = "Stands on the ground to extend the signal's reach." },
['spy_earpiece'] = { name = 'spy_earpiece', label = 'Earpiece',          weight = 20,   type = 'item', image = 'spy_earpiece.png', unique = true,  useable = true, shouldClose = true, description = 'Keeps the audio and alerts with you away from the laptop.' },
['spy_detector'] = { name = 'spy_detector', label = 'Bug detector',      weight = 420,  type = 'item', image = 'spy_detector.png', unique = true,  useable = true, shouldClose = true, description = 'A handheld tool that finds hidden devices.' },
['spy_battery']  = { name = 'spy_battery',  label = 'Device battery',    weight = 40,   type = 'item', image = 'spy_battery.png',  unique = false, useable = true, shouldClose = true, description = 'Swap into a device to bring it back to 100%.' },
