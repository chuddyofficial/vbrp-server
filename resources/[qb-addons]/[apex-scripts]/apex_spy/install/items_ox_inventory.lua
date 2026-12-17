-- APEX SPY, ox_inventory items. Paste into ox_inventory/data/items.lua.
-- Images are served straight from this resource (nui://apex_spy/...), so
-- there is nothing to copy into ox_inventory/web/images.
-- consume = 0 on every device: the item is only taken when the device
-- actually lands in the world, and given back when it is picked up.

['spy_station'] = {
    label = 'Listening post',
    weight = 6500, stack = false, close = true, consume = 0,
    description = 'Laptop, cable and antenna. The command centre of the network.',
    client = { export = 'apex_spy.useStation', image = 'nui://apex_spy/inventory_images/spy_station.png' },
},
['spy_tracker'] = {
    label = 'GPS tracker',
    weight = 120, stack = true, close = true, consume = 0,
    description = 'Sticks to a vehicle and shows where it goes and how fast.',
    client = { export = 'apex_spy.useTracker', image = 'nui://apex_spy/inventory_images/spy_tracker.png' },
},
['spy_mic'] = {
    label = 'Hidden microphone',
    weight = 90, stack = true, close = true, consume = 0,
    description = 'Sticks to a surface and hears anyone nearby.',
    client = { export = 'apex_spy.useMic', image = 'nui://apex_spy/inventory_images/spy_mic.png' },
},
['spy_wire'] = {
    label = 'Body wire',
    weight = 70, stack = true, close = true, consume = 0,
    description = 'A hidden chest mic planted on someone, or worn by you.',
    client = { export = 'apex_spy.useWire', image = 'nui://apex_spy/inventory_images/spy_wire.png' },
},
['spy_camera'] = {
    label = 'Spy camera',
    weight = 380, stack = true, close = true, consume = 0,
    description = 'Fits to a surface and is watched live from the laptop.',
    client = { export = 'apex_spy.useCamera', image = 'nui://apex_spy/inventory_images/spy_camera.png' },
},
['spy_repeater'] = {
    label = 'Signal repeater',
    weight = 520, stack = true, close = true, consume = 0,
    description = "Stands on the ground to extend the signal's reach.",
    client = { export = 'apex_spy.useRepeater', image = 'nui://apex_spy/inventory_images/spy_repeater.png' },
},
['spy_earpiece'] = {
    label = 'Earpiece',
    weight = 20, stack = false, close = true, consume = 0,
    description = 'Keeps the audio and alerts with you away from the laptop.',
    client = { export = 'apex_spy.useEarpiece', image = 'nui://apex_spy/inventory_images/spy_earpiece.png' },
},
['spy_detector'] = {
    label = 'Bug detector',
    weight = 420, stack = false, close = true, consume = 0,
    description = 'A handheld tool that finds hidden devices.',
    client = { export = 'apex_spy.useDetector', image = 'nui://apex_spy/inventory_images/spy_detector.png' },
},
['spy_battery'] = {
    label = 'Device battery',
    weight = 40, stack = true, close = true, consume = 0,
    description = 'Swap into a device to bring it back to 100%.',
    client = { export = 'apex_spy.useBattery', image = 'nui://apex_spy/inventory_images/spy_battery.png' },
},
