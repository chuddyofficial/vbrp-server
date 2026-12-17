# vbrp-mechanic

Mechanic business system for Vice Beach Roleplay. Replaces `chs-mechanic`.

## What it does

- **Customers pay, the shop earns.** A mechanic builds a work order in the tablet and sends a quote to the customer standing next to them. The customer accepts and pays (bank or cash) into the **shop account** (qb-management, org type `job`). The mechanic does the work, and when the last job is finished the shop pays the mechanic a **commission** (set by the boss).
- **Condition that matters.** Every vehicle has 8 systems (engine, transmission, brakes, suspension, tyres, cooling, electrical, body). Driving wears them (distance, speed, hard stops, crashes: the driver reports, the server calculates). A worn system changes how the car drives: less power, weaker brakes, less grip, stalls, misfires, overheating, flickering lights, no-starts, tyre blow-outs (all in `Config.Effects`).
- **Real parts.** Repairs consume part items from the mechanic's inventory. Parts come from the **parts counter** (paid from the shop account, daily limit per mechanic, or from the mechanic's own money) or are **crafted** there from materials.
- **Tuning.** Engine, brakes, transmission, suspension stages, turbo, engine swaps (levels 3 to 8), handling fine-tune (4 sliders, level 6) and a dyno run.
- **Customisation studio.** Every colour, wheel, body mod, glass, plate, xenon, underglow, livery and extra the car supports, previewed live on the car, nothing saved or charged until the customer accepts. The finished look is written to the vehicle's garage record.
- **Levels.** Mechanics earn XP from jobs and crafting; levels unlock repairs, tuning stages, swaps, handling tune, customisation (`Config.Levels`, the Home tab lists what unlocks when).
- **Roadside work.** With the mechanic toolbox: repairs up to 70 % at a higher price, anywhere. Anyone can use the limp-home kits (`repairkit`, `advancedrepairkit`, `tirerepairkit`) to get a broken car moving.
- **Boss tab.** Shop account, takings, labour multiplier, commission, staff levels and earnings.
- **Stations.** Placed in game from the tablet (Stations tab): service bays, parts counters, shop stash. The position is read from the placing player on the server.

## Install

1. Folder goes in `resources/[qb-addons]/[vbrp-scripts]/vbrp-mechanic` (started by `ensure [vbrp-scripts]`). Tables are created automatically (`vbrp_mech_*`).
2. `server.cfg`: add `stop chs-mechanic` after `ensure [chs-scripts]`, and delete the old `chs-mechanic` folder from the host.
3. `permissions.cfg` has `vbrp.mechadmin` (senior admin, operations director, developer, owner) for the Stations admin tools.
4. New items are in `qb-core/shared/items.lua`: `part_tires`, `part_electrical`, `mechanic_toolbox` (placeholder icons copied into qb-inventory).
5. A boss places the stations: stand in the middle of a bay and use the tablet's Stations tab.

## Players

- `mechanic_tablet` item or `/mechanic`: opens the tablet in the right mode (bay, parts counter, roadside, home).
- `mechanic_diagusb` item: scanner, read-only diagnostics of the vehicle you sit in or stand next to.
- ox_target on each station.

## For other scripts

```lua
exports['vbrp-mechanic']:GetCondition(plate)            -- { engine = 87.5, brakes = 40.2, ... } or nil
exports['vbrp-mechanic']:SetCondition(plate, 'all', 100) -- or one system name
```

## Not tested in game

Everything here was written and syntax-checked but not run on a live server. See the test list in `_DEPLOY/README.txt`.
