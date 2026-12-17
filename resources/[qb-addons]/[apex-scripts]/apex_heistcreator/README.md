# Apex Heist Creator

**Build any robbery inside the game, in minutes, without touching code.** Banks, stores, ATMs, jewellers, houses, armoured trucks, vaults, warehouses, casinos, labs, pawn shops, yachts, trains, or anything you invent: a heist is a chain of stages you place directly in the world, each with its own minigame, required item, synchronised animation, loot, alarm chance and police alert. Save it, flip it LIVE, and your players can rob it. An AI designer reads the place you are standing in and proposes a complete heist, or turns one sentence into a blueprint.

Works on ESX Legacy, QBCore, QBox and standalone. No database. 10 languages.

Version 1.0.0 "Blueprint".

## Features

- **In-game creator**: opens straight into a freecam (W A S D, Q E, SHIFT, mouse wheel for speed, right drag to look). Click in the world to place every point while a see-through ghost plays the exact animation there; the arrow keys or the wheel turn it. CTRL+Z / CTRL+Y, a command palette (CTRL+K), autosave and draft recovery.
- **31 stage types**: lockpick, hack, drill, thermite, cut, keypad, safe, grab loot, door, carry, deliver, escape, guards, cameras, getaway vehicle, hold position, search, disable alarm, outfit, fuse box, terminal, fingerprint scanner, power breaker, radio jammer, vent shaft, vault dial, camera loop, laser grid, plant a charge, **hold up a cashier** and **smash a till**. Every stage's animation, minigame and item can be swapped freely.
- **16 built-in minigames**: lockpick, hack, drill, thermite, keypad, safe dial, wires, skill check, circuit, signal match, fingerprint, lights out, sequence, maze, rotary lock, anagram, plus a progress bar. Bridges to ox_lib, ps-ui, howdy-hackminigame, memorygame and lockpick.
- **Synchronised animations with real props**: drill, thermite charge, laptop, duffel bag, cash trolley scenes, keypads, vault doors that swing open for everyone.
- **World pieces**: armed guards, CCTV cones that trip the alarm, real map doors (unlock, open, lock or swing), loot props that disappear when taken, cash trolleys that empty, carry-and-deliver, getaway vehicles, an ATM ripped off its slab with a tow rope, and an escape phase (leave the area or reach a zone).
- **World props**: props that stay in the world for every player, heist running or not, and come back after every restart.
- **Preview everything**: stage animations, guards, props, cameras, the start NPC, the blip, an outfit set on you, door actions, the alarm siren, the police alert and every minigame.
- **28 ready-made heists** seeded on the first boot (Fleeca banks, Pacific Standard, Paleto, Vangelico, 24/7 and LTD stores, ATMs, houses, trucks, warehouses, labs, yachts, trains, docks, street robberies) plus a template library with USE HERE.
- **Crews**: invite nearby players, shared HUD, even / leader / each reward splits.
- **Police**: minimum cops online, dispatch bridges for ps-dispatch, cd_dispatch, qs-dispatch, core_dispatch, rcore_dispatch, tk_dispatch, origen_police and Pluto Department Creator, **any other dispatch adapted in five lines of config**, plus a built-in alert with a flashing blip, alarms with a siren, silent alarm chances per stage.
- **Requirements and pacing**: required items, crew size, blacklisted jobs, opening hours and weekdays, global and per player cooldowns, a time limit, and server heat that locks the city when it runs too hot.
- **Rewards**: cash accounts, item drops with chances, per-stage loot, and bonuses for no alarm and a fast run, with a live payout preview.
- **Outfit sets**: dress the whole crew when the heist starts, or change into a disguise at a stage. Five presets plus CAPTURE MY OUTFIT.
- **TEST**: a private dry run of the draft that hands you the gear and pays nothing. LIVE publishes the heist to players with no restart.
- **AI designer**: design from the surroundings, design from a description, balance a draft, ask questions. Every proposal is validated on the server before it reaches the editor.
- **Player HUD**: the step list, the timer, the crew, the keypad code, the police state. F6 gives it the mouse, F7 hides it.
- **Admin console**: active heists, force stop, cooldowns, heat, stats. JSON import and export.
- **Item images**: transparent PNG icons in `install/images/`, with `install/ITEMS.md`.

## Installation

1. Copy the `apex_heistcreator` folder into your resources.
2. In `server.cfg`, start it AFTER your framework, ox_lib, your inventory and your target resource:
   ```cfg
   ensure apex_heistcreator
   ```
3. Give your admins access to the creator:
   ```cfg
   add_ace group.admin apex.heistcreator allow
   ```
   An `add_ace` in `server.cfg` only takes effect at server START. Restarting the resource is not enough.
4. Optional, for the AI designer. Get a free Gemini key at https://aistudio.google.com/apikey and put it in `server.cfg` (never in `config.lua`, which ships open):
   ```cfg
   set apex_heistcreator_ai_key "your-key-here"
   ```
5. Items. With ox_inventory paste `install/ox_inventory_items.lua` into `ox_inventory/data/items.lua` and copy `install/images/*.png` into `ox_inventory/web/images/`. With the ESX inventory run `install/esx_items.sql`. Every item is optional: a heist only needs the items you put in its stages.
6. Restart the server. On the first boot the ready-made heists are written into `data/` and go live.

## Commands

| Command | Who | What |
|---|---|---|
| `/heistcreator` | admins | Opens the creator (`Config.command`). |
| `/heistadmin` | admins | Opens the admin console (`Config.adminCommand`). |
| `/heistcreator_access` | anyone | Prints why you can or cannot open the creator, with your identifiers. |
| `/heistgoto [name]` | admins | Teleports to a heist's start point; no argument lists them. |
| `/heisttestmode on\|off\|auto` | admins | Waives requirements on real heists while you try a build. |
| `/heistrope` / `/heistrope print` | admins | Tunes where the tow winch sits on a vehicle / prints the tuned block. |
| `/heistmenu` (F6) | players | Gives the heist HUD the mouse: ABORT, INVITE, crew picker. |
| `/heisthud` (F7) | players | Hides or shows the heist panel. |
| `/heistabort` | players | Aborts the current heist (twice within 5 seconds). |
| `/heistdispatch [test\|fields]` | admins | Lists the dispatch bridges, says which one is active, flags dispatch resources running with no bridge. `test` fires a real alert at your feet, `fields` prints the payload a mapper receives. |
| `heistcreator_reload` | console | Reloads every heist from `data/`. |
| `heistcreator_list` | console | Lists the heists. |
| `heistcreator_presets [force]` | console | Seeds the ready-made heists again; `force` restores the untouched ones. |
| `heistcreator_ai_test [mode] [text]` | console | Runs the AI chain without anyone in game. |

Players can rebind F6 and F7 in the FiveM key bindings.

## Quick start: a bank heist in two minutes

1. Stand at the bank and type `/heistcreator`.
2. Open TEMPLATES in the rail and press **USE HERE** on "Fleeca Bank (classic)". Every point lands around you with your heading.
3. Go to **STAGES**. Select a stage, press **PLACE** and click the exact spot in the world. The ghost shows the animation; the arrows turn it.
4. For a door stage stand next to the real door and press **PICK DOOR**.
5. Check **SECURITY** (police, alarm, escape) and **REWARDS** (cash, items, split).
6. **SAVE** (CTRL+S), **TEST** (CTRL+T) to play it alone as a dry run, then switch **LIVE** on.

## The creator

| Section | What you set |
|---|---|
| OVERVIEW | Name, category, difficulty, description, icon, blip, the crew OUTFIT, WORLD PROPS, and the START (target, marker, item or NPC, label, radius). |
| STAGES | The ordered list. Add, reorder, duplicate, delete. Each stage shows only the rows its type needs. |
| SECURITY | Police alert on start, dispatch code and message, blip time, heat, minimum cops. Alarm sound, seconds, radius. Escape mode, radius, seconds, zone. |
| REWARDS | Cash min / max and account, item rows with chances, split, bonuses, payout preview. |
| ACCESS | Required items, crew size, blacklisted jobs, schedule and weekdays, cooldowns, time limit, LIVE and ENABLED, the list of problems that block going live. |
| AI | Surroundings scan, design from what is around you, design from a description, balance, ask. |
| TEST | Test run, stop, minigame gallery, admin console, export / import. |

Every stage has: label, hint (shown in the HUD), radius, heading, required item, consume, break chance, minigame and difficulty 1 to 5, duration, animation, alarm chance, its own police alert, loot rows, optional flag and time limit.

## Playing a heist

1. The start point shows as a target (ox_target / qb-target), a marker badge with E, an NPC to talk to, or an item to use.
2. The leader may invite nearby players first.
3. The server checks: heist live, nobody already in a heist, heat lock, cooldowns, schedule, cops online, blacklisted jobs, required items.
4. The HUD lists the stages, the timer, the crew, the keypad code when found and the police state. Any member can do the current stage; optional stages can be done any time.
5. An alarm can trip by chance, a camera can see you, a stage can carry its own alert. A Disable alarm stage silences everything.
6. Escape: leave the radius or reach the zone. The result screen shows the time, the stages, the alarm state, the bonuses and the rewards.

## Config reference

Two files: `config.lua` for the script, `config_dispatch.lua` for police
alerts. Both stay open and editable on the escrowed build.

| Block | What it controls |
|---|---|
| `Config.dispatch` (`config_dispatch.lua`) | Which dispatch your server uses, the alert style, the standalone alert, your own hook, and one editable entry per dispatch system. |
| `Config.command`, `Config.adminCommand`, `Config.keybind` | Creator commands and an optional key. |
| `Config.hudCommand`, `Config.hudKey`, `Config.hudHideCommand`, `Config.hudHideKey` | The player HUD menu (F6) and hide (F7). |
| `Config.locale` | Server default language: `en`, `pt`, `pt-br`, `es`, `fr`, `de`, `it`, `ro`, `pl`, `tr`. Each user can pick their own in Settings. |
| `Config.access` | The five access methods for the creator (everyone, ace, groups, jobs, identifiers). |
| `Config.framework`, `Config.inventory`, `Config.notify`, `Config.interaction` | Bridges, all `auto` by default. |
| `Config.marker`, `Config.target` | The marker badge and the target zone distances. |
| `Config.worldProps` | How close players stand before world props are spawned. |
| `Config.presets` | Which ready-made heists are seeded and live. |
| `Config.testMode` | What `/heisttestmode` waives. |
| `Config.police` | Police jobs, minimum cops, heat rules. Alerts live in `config_dispatch.lua`. |
| `Config.runtime` | Plausibility checks, invites, crew radius, attempts per stage, alarm sound, guards, cameras, bonus defaults. |
| `Config.rope` | Tow rope and winch offsets per vehicle. |
| `Config.creator` | Freecam feel, limits, autosave, hide HUD, placement ghost. |
| `Config.minigames` | Provider (`auto` = built-in) and per-difficulty tuning. |
| `Config.items` | Items offered in the pickers. The inventory's own list is merged in. |
| `Config.theme` | Accent, surface, radius, opacity defaults. |
| `Config.ai` | Provider, key (leave empty, use the convar), limits, scan radius, models. |
| `Config.webhook` | Discord embed on start, end and save. |
| `Config.debug` | Verbose prints. |

## Permissions

Five methods, each with its own switch, stacked: a creator gets in as soon as the first enabled one says yes. Out of the box only `ace` is on (`apex.heistcreator`, plus the owner aces `command`, `txadmin.everything`, `group.admin`). `groups` reads ESX groups and QB / QBox permissions. `jobs` needs a framework. `identifiers` is a hand-picked list and needs nothing. `/heistcreator_access` prints every check and its verdict. Players never need any of this to play a heist.

## Languages

English is the key: the strings in the code are English, and each file in `locales/` maps them to a language. Shipped: Português, Português (Brasil), Español, Français, Deutsch, Italiano, Română, Polski, Türkçe. Anything a translation does not cover appears in English. Each player picks their language in the creator's Settings; `Config.locale` is the server default. To add a language, copy a file in `locales/`, translate the values, and add its line to `fxmanifest.lua`.

## Data files

- `data/heists.json`: the index. `data/heist_<id>.json`: one blueprint per heist.
- `data/state.json`: cooldowns, heat, stats. `data/rope.json`: tuned winch offsets.
- `data/autosave_<license>.json`: the creator's recovery draft.
- If `data/` cannot be written, files fall back flat into the resource root as `data__<name>.json`. Every write is verified by reading it back.

## Exports and hooks

Server exports: `GetHeist(id)`, `ListHeists()`, `GetLiveHeists()`, `IsPlayerAllowed(src)`, `GetVersion()`, `usableItem` (ox_inventory `server.export` target).

Server events for your own scripts:

- `apex_heistcreator:heistSaved` `{ id, name, source, live }` after every save.
- `apex_heistcreator:started` `{ instanceId, heistId, name, category, leaderId, leaderName, crewIds, crewNames, crewSize, test }`.
- `apex_heistcreator:ended` `{ instanceId, heistId, name, category, reason, seconds, stagesDone, stagesTotal, alarm, paidCash, leaderId, leaderName, crewIds, crewNames, test }` (reason: completed, failed, timeout, aborted, admin, disconnect).

`Config.dispatch.customAlert(d)` receives every alert first; return `true` to handle it yourself and skip everything else.

## Dispatch: pick yours, or use no dispatch at all

Everything about police alerts is in **`config_dispatch.lua`**, and all of it
is data. `server/dispatch.lua` knows nothing about any dispatch resource: it
only reads that file, so adding one never means touching the script.

Open the file and set one line:

```lua
mode = 'auto',          -- find it for me
mode = 'standalone',    -- I have no dispatch, use the one built into this script
mode = 'ps-dispatch',   -- I know which one I have
```

**Ready to go**: ps-dispatch, cd_dispatch, qs-dispatch, core_dispatch,
rcore_dispatch, tk_dispatch, origen_police and **Pluto Department Creator**
(`plt_departments`). Every one of them is an entry in the file you can edit:
change a field name, add one your build wants, or delete an entry you will
never use.

**Standalone** needs nothing installed: a notification and a flashing police
blip on every on-duty officer, for the heist's blip time. It also fires
alongside a real dispatch while `alsoBuiltin` is true (so an officer with the
dispatch UI closed still sees the call), and it always fires when a dispatch
is missing or broken, so an alert is never lost.

In game, **`/heistdispatch`** prints which dispatch is active, every entry in
the file with its state, and **any dispatch resource running here that nothing
points at**, with a snippet ready to paste. `/heistdispatch test` fires a real
alert at your feet; `/heistdispatch fields` lists every value a payload gets.

### A dispatch that is not in the list

Add an entry to `bridges` in the same file. No code change, and it survives
updates:

```lua
['my_dispatch'] = {
    serverExport = 'SendAlert',          -- exports['my_dispatch']:SendAlert(payload)
    payload = function(d)
        return {
            coords  = vector3(d.pos.x, d.pos.y, d.pos.z),
            job     = d.jobs,
            code    = d.code,
            title   = d.title,
            message = d.message,
            blip    = { sprite = d.sprite, colour = d.color, scale = d.scale, time = d.blipTime },
        }
    end,
},
```

Use whichever your dispatch offers:

| Key | Call it makes |
|---|---|
| `serverExport` | `exports[resource]:Name(payload)` |
| `serverEvent` | `TriggerEvent(name, payload)` on the server |
| `clientEvent` | `TriggerClientEvent(name, officer, payload)` for each officer on duty (`broadcast = true` sends once to `-1`) |
| `send` | Your own function; return `true` when it handled the alert |

Naming more than one tries them in that order, which is how a single entry
covers several versions of the same dispatch: an export that does not exist
on a given build raises and the next one gets its turn. `resource` names the
resource that must be running when it differs from the entry name. An entry
named after one we ship **replaces** it.

`payload = function(d)` receives (`/heistdispatch fields`): `code`, `message`,
`title`, `location`, `pos` `{x,y,z}`, `heistName`, `heistId`, `instanceId`,
`category`, `blipTime`, `source`, `jobs`, `sprite`, `color`, `scale`,
`radius`, `priority`, `flash`, `sound`. The blip values come from
`alertStyle`, so one edit restyles every dispatch at once.

## Troubleshooting

- **"You do not have access to the heist creator"**: run `/heistcreator_access`. An `add_ace` only applies at server start.
- **No start points in the world**: the heist must be LIVE and ENABLED, and the resource must start after ox_target / qb-target.
- **The AI answers HTTP 0**: FiveM aborts responses silent for 5 seconds; the resource streams and retries. Check the key with `heistcreator_ai_test`.
- **"The server could not write"**: the `data/` folder is missing or read-only; the flat fallback keeps working and the console prints the fix.
- **Items missing**: install the snippets from `install/`, or point the stages at items your inventory already has.
- **A minigame never opens**: `Config.minigames.provider` names a resource that is not started; set it back to `auto`.
- **A stage succeeds but its door stays shut**: another resource (qb-doorlock, ox_doorlock) manages that door. 1.0.2 and later unlock it for the run; with `Config.debug = true` the console prints "is held by another resource". qb-bankrobbery also works the Fleeca doors, so disable the banks you run as heists there. On 1.0.3 a door that "opened once and never again" is fixed too; if it still stays shut, `Config.debug = true` prints how many door objects were found at the spot ("0 object(s)" means the door block points at the wrong place or the wrong model: stand next to the door and press PICK DOOR on that stage).
- **A thermite stage burns but nothing opens**: give the stage its door (every stage with a point has a DOOR block since 1.0.3: stand at the door and press PICK DOOR). With no door set, a thermite or plant stage opens the door right where the charge was set.
- **Guards never show up, so the heist cannot go on**: 1.0.3 counts the post as cleared when no guard could be created, and the console says why ("no guard could be created" or "was removed right after it was created"). The second one means an anticheat or `sv_entityLockdown` deletes peds created by clients: allow apex_heistcreator there. Guards are put down once the crew leader is within `Config.runtime.guards.spawnRange` (150 m).
- **The house burglary rooms cannot be reached**: they are an interior under the city. From 1.0.3 the picked front door says "Go inside" and a point inside says "Go outside". The same works for any heist: the ENTRANCE block of a stage.
- **Stuck in a heist**: `/heistadmin` and STOP the instance, or `heistcreator_reload` in the console.
- **The alert never reaches my dispatch**: `/heistdispatch` says which dispatch is active and whether your resource is even running. `/heistdispatch test` fires one at your feet. If yours is listed as unwired, paste the snippet it prints into `bridges` in `config_dispatch.lua`.
- **I have no dispatch at all**: set `mode = 'standalone'` in `config_dispatch.lua`. Officers get a notification and a blip with nothing else installed.

## Changelog

- 1.0.3: doors, thermite, guards and entrances.
  - Fixed doors that opened once and then stayed shut on every later run (the Fleeca counter door): a door is no longer taken over as a mission entity, which made the game stand a second, shut copy of it on the same spot, and every copy of a door at its spot is now worked.
  - A door the game does not swing (a plain object) with no open angle is now turned open a quarter turn instead of being "unlocked" in place, where it still blocked the way. The Paleto and Pacific vault doors carry their real angles, and heists saved before get the catalog's angles for the doors at the catalog's spots.
  - Doors a stage opens are held shut from the start of the run until that stage succeeds, also doors the game swings (locked through the door system), so a gate no longer stands open before its keypad.
  - Every stage with a point now has a DOOR block in the editor (keypad, thermite, lockpick, hack and the rest), with CLEAR. Before, only the Door stage showed it, so a thermite stage could never be given the door it was meant to burn. PICK DOOR now also finds doors of custom buildings (by model name, or registered by a door lock).
  - Thermite and plant charges are left on the door and burn there, seen by the whole crew. A charge on a stage with no door opens the door it was set on.
  - Guards: a post where no guard could be created counts as cleared instead of blocking the heist forever; the server counts the guards that were really created; guards wait for the ground to load, are put down once the leader is within range, and one that falls through the map counts as down; guards fight on every crew member's screen. Automatic stages (guards, cameras, escape) are asked for again when the first request was lost or the leader was busy.
  - New ENTRANCE block on stages: once the stage is done its point says "Go inside" and takes the crew to an interior anywhere on the map; "Go outside" brings them back. The escape does not count while the crew is inside, and a run that ends with someone inside takes them out. The house burglary uses it for its rooms.
  - USE HERE keeps an entrance's interior where it is and now also moves a hold-up's cashier.
  - GO TO / /heistgoto no longer stop working after a trip that failed half way.
- 1.0.2: fixed doors that stayed shut after their stage succeeded when another resource already manages them (qb-doorlock ships the Fleeca vault bars locked for the police; ox_doorlock and other door locks do the same). The game binds a door to one door-system entry, so the heist now unlocks that resource's entry, keeps it unlocked for the rest of the run, and gives the lock back when the heist ends. With `Config.debug = true` the console says which door was taken over.
- 1.0.1: dispatch rework. New `config_dispatch.lua`: every dispatch system is an editable entry there and the script itself has none hardcoded, so you pick the one you own, use the standalone alert with nothing installed, or add your own in five lines. **Pluto Department Creator** (`plt_departments`) added. An entry can name several call shapes and falls through, so one entry covers several builds of the same dispatch. Fixed: cd_dispatch alerts went out as a client event when that system handles them on the server. Alerts now carry `title`, `location` and `source`, and one `alertStyle` restyles every dispatch. New `/heistdispatch` with a live test, a field reference and a report of dispatch resources running with nothing pointed at them. A config written for 1.0.0 keeps working.
- 1.0.0: first release.
