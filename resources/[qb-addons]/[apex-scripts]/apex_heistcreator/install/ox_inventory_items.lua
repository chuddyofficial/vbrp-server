--[[
    APEX HEIST CREATOR, install/ox_inventory_items.lua
    Paste these entries into ox_inventory/data/items.lua (inside the big
    `return { ... }` table). `lockpick`, `money` and `black_money` ship with
    ox_inventory already and are NOT repeated here.

    Every entry is plain on purpose: no images are referenced, so nothing
    breaks when the png does not exist. Add `client = { image = '<name>.png' }`
    yourself if you drop icons into ox_inventory/web/images.

    The tool items carry `server = { export = 'apex_heistcreator.usableItem' }`
    so a heist whose start mode is "item" can be started by using the item.
    Remove that line from any item you do not want to be usable.
]]

--[[ ---- paste from here ---- ]]

['advancedlockpick'] = {
    label = 'Advanced Lockpick',
    weight = 500,
    stack = true,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['drill'] = {
    label = 'Drill',
    weight = 3000,
    stack = false,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['thermite'] = {
    label = 'Thermite',
    weight = 1000,
    stack = true,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['laptop'] = {
    label = 'Laptop',
    weight = 2000,
    stack = false,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['hackerdevice'] = {
    label = 'Hacking Device',
    weight = 800,
    stack = false,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['trojan_usb'] = {
    label = 'Trojan USB',
    weight = 50,
    stack = true,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['boltcutter'] = {
    label = 'Bolt Cutter',
    weight = 2500,
    stack = false,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['c4'] = {
    label = 'C4 Charge',
    weight = 1500,
    stack = true,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['electronickit'] = {
    label = 'Electronic Kit',
    weight = 1000,
    stack = true,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['security_card_01'] = {
    label = 'Security Card A',
    weight = 10,
    stack = true,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['security_card_02'] = {
    label = 'Security Card B',
    weight = 10,
    stack = true,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

['goldbar'] = {
    label = 'Gold Bar',
    weight = 12000,
    stack = true,
    close = true,
},

['diamond'] = {
    label = 'Diamond',
    weight = 20,
    stack = true,
    close = true,
},

['rolex'] = {
    label = 'Rolex',
    weight = 150,
    stack = true,
    close = true,
},

['goldchain'] = {
    label = 'Gold Chain',
    weight = 100,
    stack = true,
    close = true,
},

['markedbills'] = {
    label = 'Marked Bills',
    weight = 100,
    stack = true,
    close = true,
},

['painting'] = {
    label = 'Painting',
    weight = 4000,
    stack = false,
    close = true,
},

['jewels'] = {
    label = 'Jewels',
    weight = 40,
    stack = true,
    close = true,
},

['heist_bag'] = {
    label = 'Duffel Bag',
    weight = 1500,
    stack = false,
    close = true,
    server = { export = 'apex_heistcreator.usableItem' },
},

--[[ ---- paste until here ---- ]]

['rope'] = {
    label = 'Heavy Rope',
    weight = 2500,
    stack = true,
    close = true,
    description = 'Long enough to hook an ATM to a tow vehicle.',
},

['ammo'] = {
    label = 'Ammunition',
    weight = 20,
    stack = true,
    close = false,
    description = 'Loose rounds, the kind that comes out of a raided container.',
},

['medkit'] = {
    label = 'Medical Kit',
    weight = 600,
    stack = true,
    close = true,
    description = 'Pharmacy stock. Worth more to the wrong people.',
},