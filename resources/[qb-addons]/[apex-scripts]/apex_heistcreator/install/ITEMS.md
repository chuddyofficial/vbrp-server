# Items and images

Everything the shipped heists ask for, in one place. If an item is missing
from your inventory the heist still runs, but that reward pays **nothing** and
the console prints:

```
[heistcreator] reward item "x" does not exist in ox_inventory: nothing was given.
```

## The 23 items

| item | label | what uses it | needed to start? |
|---|---|---|---|
| `lockpick` | Lockpick | lockpick stages, Bobcat, stolen to order | yes |
| `advancedlockpick` | Advanced Lockpick | harder lockpick stages | yes |
| `boltcutter` | Bolt Cutter | cut stages, trailer, pharmacy, train, docks | yes |
| `drill` | Drill | drill stages, Fleeca, Bobcat, ATM | yes |
| `thermite` | Thermite | thermite stages, ATM, Paleto, van, ship | yes, consumed |
| `c4` | C4 | plant stages | yes, consumed |
| `rope` | Heavy Rope | ATM tow job | yes, consumed |
| `laptop` | Laptop | hack stages, Pacific, cargo ship | yes |
| `hackerdevice` | Hacking Device | frequency stages | yes |
| `trojan_usb` | Trojan USB | terminal stages | yes |
| `electronickit` | Electronics Kit | alarms, cameras, fuse boxes, gallery | yes |
| `security_card_01` | Security Card A | keycard doors | yes |
| `security_card_02` | Security Card B | keycard doors | yes |
| `heist_bag` | Duffel Bag | carry stages, starts a heist by use | usable |
| `goldbar` | Gold Bar | reward: banks, vaults, ship, train | reward |
| `markedbills` | Marked Bills | reward: banks, courier | reward |
| `jewels` | Jewels | reward: Vangelico, gallery | reward |
| `diamond` | Diamond | reward: casino, vaults | reward |
| `rolex` | Rolex | reward: jewellery, house | reward |
| `goldchain` | Gold Chain | reward: jewellery, house | reward |
| `painting` | Painting | reward: art gallery | reward |
| `medkit` | Medical Kit | reward: pharmacy | reward |
| `ammo` | Ammunition | reward: weapon containers | reward |

Money is **not** an item: `money`, `cash`, `bank` and `black_money` are paid
straight into an account, and they are the first entries in the editor's item
picker.

## Installing

### ox_inventory

1. Paste `install/ox_inventory_items.lua` into `ox_inventory/data/items.lua`,
   inside the returned table. Items you already have keep yours: skip those.
2. Copy every PNG from `install/images/` into `ox_inventory/web/images/`.
3. `ensure ox_inventory`, then `ensure apex_heistcreator`.

### ESX (items in the database)

Run `install/esx_items.sql`. Images go in whatever your inventory uses.

### QBCore

Add the same names to `qb-core/shared/items.lua` with
`image = '<name>.png'`, and copy the PNGs into `qb-inventory/html/images/`.

## Images

`install/images/` holds a 256x256 PNG for each of the items above, drawn for
this pack: real transparency, no background plate, sized for the inventory
grid. They are generated art, not screenshots, so they redistribute with the
resource.

`lockpick` is the one exception: it is such a common item that the pack does
not ship an image for it, and your inventory almost certainly has one.

## Checking your server

The editor's item picker only lists items your server actually has, plus the
three money accounts, plus "Type an item name..." for anything else. A reward
naming an item the server does not have is flagged in red right there, so the
usual cause of "the heist paid nothing" is visible before you save.

If a heist pays nothing at all, check in this order:

1. **REWARDS**: is the cash range still 0 to 0, and the item list empty?
2. Was it the creator's **TEST** button? That is a dry run: the result screen
   says "What this would pay" and hands over nothing. Set
   `Config.creator.testRewards = true` to be paid for real while testing.
3. Console: any `reward item "x" does not exist` lines?
