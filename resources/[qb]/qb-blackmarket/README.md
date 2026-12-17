# qb-blackmarket

QBCore black market. Hack into Lester's wifi with a `darklaptop` + `vpn`, get Crazy Jack's location, then buy illegal goods from him before he moves again.

Jack only sells custom pistols (the 927 Pistol Pack + the NoobySloth custom pistols: Desert Eagle, FNX-45, M9A3, M1911, Glock 18C), ammo (all calibers), drugs, special tech, and meds — no base GTA V weapons, SMGs, rifles, shotguns, or heavy weapons. Basic pistols and knives are sold through the regular Ammunation shop (`qb-shops`) instead, which also stocks 9mm ammo for the one pistol it sells (the G19 Grip).

## Requirements
- `vpn` and `darklaptop` items in `qb-core/shared/items.lua` (see below)
- `oxmysql`
- `PolyZone`
- `qb-target`
- `qb-inventory` (the shop UI pulls item images directly from `qb-inventory/html/images/`, see `Config.ImageResource`)
- `mhacking` (or any resource exposing `mhacking:show` / `mhacking:hide` / `mhacking:start`)
- `qb-phone` (the `z-phone`-style build using the `zp_emails` table — mail notifications insert directly into that table)

`qb-menu` is not required — the shop is a custom NUI page (see below).

Add to `qb-core/shared/items.lua`:

```lua
vpn                          = { name = 'vpn', label = 'vpn', weight = 700, type = 'item', image = 'vpn.png', unique = true, useable = false, shouldClose = false, combinable = nil, description = 'vpn for good use' },
darklaptop                   = { name = 'darklaptop', label = 'Laptop', weight = 700, type = 'item', image = 'laptop.png', unique = true, useable = true, shouldClose = true, combinable = nil, description = 'this laptop need vpn to make it work' },
```

## What's new in this version
- **Server-authoritative purchases.** Prices, stock, and item validity all live in `server/main.lua` / `config.lua`. The client never dictates what something costs.
- **Per-item stock with auto-restock** (`Config.RestockTime`), so Jack can run out of high-tier weapons instead of selling infinite RPGs.
- **Hack cooldown** (`Config.Hacking.cooldown`), enforced server-side per citizenid, so `darklaptop` can't be spammed to keep re-rolling Jack's spawn point for free.
- **VPN can actually burn.** `Config.Hacking.vpnBurnChance` / `vpnBurnChanceOnFail` control the odds your `vpn` item gets consumed after a hack attempt — previously this was just a notification with no item removed.
- **Jack de-spawns properly.** The ped and its `qb-target` options get removed on resource stop, on relocation, and after `Config.JackDespawnTime` seconds, instead of leaving a trail of permanent peds behind.
- **Fixed dead mail notification.** The old code fired `qb-phone:server:sendNewMail`, which has no handler on this server's phone build — it silently did nothing. Location delivery now inserts into `zp_emails` directly and pushes the waypoint immediately.
- **Fixed a duplication/free-item exploit** in the old buy handler, which called `AddItem` unconditionally before checking the player's cash.

## Shop UI
The buy menu is a fully custom NUI (`html/index.html` + `html/app.js`, styles injected inline — no separate CSS file, no external fonts/CDN):
- Header with title, search bar, live cash total, and a close button.
- Category tabs, auto-populated from each item's `category` in `Config.Items`.
- A card grid: image (pulled live from `qb-inventory/html/images/<item>.png` via `nui://`), name, price, stock, and an "Add to Cart" / "Out of Stock" button.
- Clicking "Add to Cart" opens a quantity modal (+/-, direct input, capped by current stock and a server-side max of 20 per purchase) showing the running total, then confirms the purchase.
- Cash and stock update live in the UI immediately after every purchase, driven by values the server actually applied — never just what the client assumed.
- Closes on the "X" button, clicking outside the quantity modal, `ESC`, or resource stop.

All purchases are fully server-validated regardless of what the UI shows: item existence, stock, license (if configured on an item), and cash are all re-checked in `server/main.lua`.

Note: an earlier custom-NUI attempt on this server failed to render at all (the server correctly sent data, the client correctly called `SendNUIMessage`, but the page's own script never executed) and was temporarily replaced with a `qb-menu`-based UI to unblock testing. A minimal static-HTML smoke test later confirmed the environment can render custom NUI pages after all, so the shop was rebuilt as fully custom HTML again. If the shop ever goes blank again, `client/main.lua`'s `RegisterNUICallback('nuiReady', ...)` prints a confirmation line the moment the page's JS actually executes — if that line never appears in the console after opening the shop, the page failed to load again and is worth investigating at the CEF/client level rather than in this resource's code.

## Config
All tunables live in `config.lua`:
- `Config.HackZone` — PolyZone points/minZ/maxZ for where `darklaptop` can be used
- `Config.Hacking` — minigame difficulty/rounds, cooldown, VPN burn odds
- `Config.model` / `Config.Coords` — Jack's ped model and possible spawn points
- `Config.JackDespawnTime` / `Config.JackMinHealth` — how long Jack stays, and the HP floor before he refuses to trade
- `Config.Items` — the shop catalog: `{ price, stock, category, license? }` per item name (must exist in `qb-core/shared/items.lua`)
- `Config.RestockTime` — seconds until stock resets (0 disables auto-restock)
- `Config.MenuHeader` — title shown at the top of the shop UI
- `Config.ImageResource` / `Config.ImagePath` — where the UI pulls item images from (defaults to `qb-inventory`'s image folder)

## Flow
1. Go to Lester's house and use `darklaptop` (requires a `vpn` in your inventory).
2. Win the hacking minigame.
3. You get an email and a waypoint to Crazy Jack's current location.
4. Find Jack, interact with him via `qb-target`, and buy from the stocked catalog.

## Admin command
`/adminbreach` — **currently open to every player (testing mode), no permission check.** Skips the VPN requirement, the hack zone, the cooldown, and the minigame entirely: it marks Jack as available for that player and immediately sends the location/waypoint, exactly as if the hack had just succeeded. Useful for testing the shop or ped spawn without repeatedly playing the minigame.

Before going live, lock it back down in `server/main.lua`: add `if not QBCore.Functions.HasPermission(src, 'admin') then return end` back into the command handler and change the trailing permission argument on `QBCore.Commands.Add` from `'user'` to `'admin'`.
