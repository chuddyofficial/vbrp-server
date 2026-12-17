# Apex Heist Creator, installation

Works on ESX Legacy, QBCore, QBox and standalone. Nothing is stored in a database:
heists are JSON files in `data/`.

## 1. Copy the folder

Copy `apex_heistcreator` into your resources folder (for example `resources/[apex]/`).
Keep the folder name exactly `apex_heistcreator`.

Make sure the `data/` folder came with it (it holds a `.keep` file). Some unzip tools skip
dot-files and drop the folder. The resource still works without it (files are written flat
at the resource root as `data__*`), but the console will tell you how to heal the layout.

## 2. Start order in server.cfg

Add the ensure line AFTER your framework and after ox_lib, ox_inventory and ox_target when
you use them:

```
ensure es_extended        # or qb-core / qbx_core
ensure ox_lib             # optional
ensure ox_inventory       # optional
ensure ox_target          # optional
ensure apex_heistcreator
```

With `ensure [category]` folders, the category that holds `apex_heistcreator` must come
after the category that holds the framework.

## 3. Give yourself access

The creator and the admin console are locked behind an ace by default. Add to server.cfg:

```
add_ace group.admin apex.heistcreator allow
```

If you are not in `group.admin` yet, also add (replace the hex with your license):

```
add_principal identifier.license:xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx group.admin
```

An ace added to server.cfg only takes effect when the cfg is executed, that is at server
START. Restarting the resource is not enough.

Stuck outside? Run `/heistcreator_access` in game: the server console prints every check,
the verdict for each one, your identifiers, and the two lines to paste. Other methods
(framework groups, jobs with a minimum grade, a hand-picked list of identifiers, or
everyone) are switched on in `config.lua` under `Config.access`.

## 4. AI designer key (optional)

The AI tab designs a complete heist from a sentence, or from the place you are standing in.
It needs a Gemini key (free at https://aistudio.google.com/apikey). Put it in server.cfg,
never in config.lua:

```
set apex_heistcreator_ai_key "your-key-here"
```

`gemini_api_key` and `apex_mapbuilder_ai_key` are also accepted. Without a key the AI tab
explains what is missing and everything else keeps working.

## 5. Items

The heists reference items (lockpick, drill, thermite, gold bars, marked bills and so on).
`config.lua` lists the guaranteed minimum in `Config.items`; the creator also offers every
item your inventory knows.

- **ox_inventory**: open `install/ox_inventory_items.lua`, paste the entries into
  `ox_inventory/data/items.lua` and restart ox_inventory. `lockpick`, `money` and
  `black_money` already exist there.
- **ESX Legacy without ox_inventory**: run `install/esx_items.sql` on your database.
- **QBCore / QBox**: add the same items to `qb-core/shared/items.lua` (or to ox_inventory
  when QBox uses it). `markedbills` is used for dirty money rewards when it exists;
  otherwise dirty money is paid as cash.

Heists that start by USING an item (start mode "item") need that item to be usable. With
ESX, QBCore and QBox the resource registers the item itself. With ox_inventory the item
needs the `server = { export = 'apex_heistcreator.usableItem' }` line the snippet already
carries.

## 6. Commands

- `/heistcreator` opens the creator (design, save, publish, test, import, export, AI).
- `/heistadmin` opens the admin console (active heists, cooldowns, heat, stats, force stop).
- `/heistcreator_access` prints your access report to the server console.
- Console only: `heistcreator_reload` re-reads `data/` and re-syncs every player;
  `heistcreator_list` prints every heist in the store;
  `heistcreator_ai_test <text>` sends one prompt to the AI and prints the answer.

## 7. First heist

1. Stand where the heist begins and type `/heistcreator`.
2. Pick a template from the drawer (placed at your position or at its real map location) or
   start blank.
3. Place the start point and each stage in the world (cursor or "place here").
4. Set requirements (cops online, items, crew size), rewards and police response.
5. Press TEST to run it alone with no cooldown, then SAVE, then PUBLISH (live).

Published heists appear for every player after a `heistsSync`, which happens on publish and
on player load. Cooldowns, rewards, item checks and police counts are decided on the server.

## 8. Police

`Config.police.jobs` lists the jobs that count as police and receive alerts. Dispatch
bridges (ps-dispatch, cd_dispatch, qs-dispatch, core_dispatch, linden_outlawalert,
rcore_dispatch, tk_dispatch, origen_police) are probed automatically; the built-in alert
(notification plus a blip) always works.

## Images and the item list

1. Copy every PNG from `install/images/` into `ox_inventory/web/images/` (the file name is the item name, ox_inventory picks it up by itself).
2. Open `install/ITEMS.md` for the full list: every item, what it is for, and its picture.
3. Players press F6 (`/heistmenu`) during a heist to click ABORT, INVITE and the crew picker. ESC hands the mouse back.
