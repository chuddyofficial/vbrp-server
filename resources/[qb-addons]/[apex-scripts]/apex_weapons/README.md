# Apex Weapon Lab (`apex_weapons`)

**FiveM Weapon Meta Editor · AI Assistant · Real-time XML.**
The most complete in-game weapons.meta editor: 140+ CWeaponInfo
properties in a categorised studio, live preview through runtime
natives, an AI tuning assistant, a built-in testing range with a
ballistics debug HUD, a cinematic recoil designer with a spray
recorder, presets with share codes, floating damage numbers and a
live XML view with export and a self-contained hot-load.

Compatible with **ESX Legacy, QBCore and QBox** (auto-detected, with a
standalone fallback). Ships in **6 languages**: EN, PT, ES, FR, DE, IT
(`Config.locale`, one file per language in `locales/`, per-key English
fallback). Zero database. One resource, nothing else to install.

---

## Install

1. Drop `apex_weapons` into `resources/`.
2. `server.cfg`:
   ```cfg
   ensure apex_weapons

   # hot-load: the lab restarts ITSELF to mount a freshly written meta
   add_ace resource.apex_weapons command.restart allow

   # grant access (ESX/QBox/txAdmin):
   add_ace group.admin apex.weapons allow
   # QBCore admins live under qbcore.*:
   add_ace qbcore.admin apex.weapons allow
   add_ace qbcore.god   apex.weapons allow
   ```
3. In game: **`/weapons`**.

Everything an installer should touch lives in `shared/config.lua`.
Without the `command.restart` ace everything still works: a write
lands in `meta/weapons_custom.meta` and the lab tells you to run
`restart apex_weapons` in the server console to mount it.

## AI assistant key

The assistant needs an API key that **never leaves the server**. Put it
in `server.cfg` as a convar (never in `config.lua`, that file ships open):

```cfg
set apex_weapons_ai_key "AIza..."
```

Providers: `gemini` (default, free tier at aistudio.google.com),
`openai`, or `custom` (pre-wired for Groq's OpenAI-compatible
endpoint). Test from the **server console** without being in game:

```
weaponlab_ai_test make the pistol a 2 headshot kill
```

Ask things like *"how many headshots does this take?"* or *"make this
require 4 headshots"* and the answer arrives with review-and-apply diff
cards. Every proposed change is validated server-side against the real
field catalog and clamped to its range before you ever see a button.

## How editing works

Two tiers, badged per field in the UI:

- **LIVE**: fields with a runtime native (damage modifier, recoil
  shake amplitude, accuracy spread where the artifact supports it).
  These apply the instant you drag the slider, are broadcast so every
  client simulates the same numbers, persist in `data/overrides.json`
  and are pushed to players who join later. The capability is
  **probed at runtime**, never assumed: on an older artifact a field
  simply shows META instead of silently doing nothing.
- **META**: everything else. Values land in the live XML view; use
  **Write & hot-load** or **Export .meta**.

### Write & hot-load (self-contained)

The resource mounts its own `meta/weapons_custom.meta` through
`data_file 'WEAPONINFO_FILE_PATCH'`. Writing a weapon stores a
**patch item** that carries only the fields you edited, rebuilds the
file and restarts `apex_weapons`, which re-mounts it for every client:

1. The lab parks your bench state, the resource restarts (about two
   seconds, nobody is kicked).
2. Every client re-equips the weapon in hand so the new CWeaponInfo
   takes hold, and the lab reopens on the same weapon with your other
   edits intact.
3. Live overrides for the written weapon are folded into the meta
   (they would otherwise stack on top of the new base value).

The XML tab lists every weapon currently in the file with a **Revert**
button. Reverting removes the patch; vanilla values come back for a
player once they reconnect.

**Export .meta** writes the full item (every catalog field, class
defaults for anything untouched) to `exports/<weapon>.meta` to merge
into your own streamed meta by hand.

The XML item is built from: runtime snapshot (real damage / clip size /
fire rate read from the running game), then an imported .meta if you
loaded one, then your edits, then per-class defaults for anything
untouched.

## Addon weapons and importing a .meta

The catalog only knows the base game. Any weapon your server streams
can still be edited by name:

1. Open the weapon picker (click the weapon chip) and type the name in
   **Add an addon weapon by name**, for example `weapon_mygun`. The lab
   equips it and puts it on the bench; it stays listed under
   **Custom weapons** on this client. Holding the weapon also switches
   the bench to it, like any vanilla weapon.
2. The game only reports a handful of values at runtime (damage, clip,
   fire rate, shake, spread), so the other fields open on class
   defaults. To start from the weapon's **real** values, go to the XML
   tab and press **Import .meta**:
   - paste its `<Item type="CWeaponInfo">` (or a whole weapons.meta:
     every item in it is imported), or
   - leave the box empty and the lab loads `imports/<weapon>.meta`
     (or `exports/<weapon>.meta`) from inside the resource.
3. Imported values become the **baseline**: nothing shows as edited
   until you change it, and **Write & hot-load** still stores only your
   own edits as a patch. The five values the running game reports stay
   authoritative over the file (the live-damage math needs the real
   base), so import a meta that is actually loaded, or expect those
   five to show the game's numbers.

The addon weapon's own resource must keep streaming its meta: the lab's
patch file only overrides fields on weapons that already exist.

## Testing range

Enter from the **Range** tab: you are teleported to a clear firing
line (position remembered), ambient life is suppressed, weather is
forced clear. Includes infinite ammo, floating damage numbers and the
**ballistics debug HUD**: live RPM, DPS, average hit, accuracy %,
headshot %, shots, last-kill STK/TTK and the recoil pattern you are
actually producing.

**Target manager**: all targets are LOCAL peds (other players never
see them, the server never spawns anything):

| Behavior   | Layouts     | Health presets |
|------------|-------------|----------------|
| Stationary | Firing line | 100            |
| Patrol     | Arena       | 200            |
| Armored    | Staggered   | 500            |
| Fleeing    | 10 to 50 m  | God (auto-heal, still measurable) |
| Combat     | 1 to 12 peds| auto-respawn   |

## Recoil designer

Per-class profiles: vertical/horizontal kick, side bias, randomness,
climb rate, recovery, smoothing, layered blur pulse and a muzzle ring,
applied through interpolated gameplay-camera motion, zero meta edits.
The **recorder** captures your real per-shot aim deviation as a spray
pattern you can replay as authored recoil. Profiles save to
`data/recoil.json`; turn on `Config.recoil.applyToEveryone` to make
them a server-wide gameplay feature.

## Presets

Save complete tunes (values + flags + optional recoil profile) to
`data/presets.json`, apply them to any weapon, and move them between
servers with **share codes** (base64, copy-paste).

## Files

```
apex_weapons/
├── shared/    config, framework bridge, weapon/field/flag catalogs
├── server/    access, live-override registry, presets, AI proxy, meta writer
├── client/    editor, live apply, sync, range, targets, stats, recoil, damage numbers
├── html/      the studio NUI (Apex design system)
├── meta/      weapons_custom.meta (auto-written patch file, mounted by fxmanifest)
├── data/      overrides.json · presets.json · recoil.json · meta_items.json · meta_state.json
├── imports/   drop <weapon>.meta files here for Import .meta
└── exports/   <weapon>.meta exports
```

## Notes & limits

- Hot-load mounts on resource restart; peds must re-equip the weapon
  and the lab triggers that automatically.
- The patch file only ever carries edited fields, so untouched values
  keep their real vanilla numbers. The full-item **Export** fills the
  rest with class-sensible defaults (or the imported values): review it
  before merging.
- Addon weapons are edited by name and can import their own .meta (see
  above). The LIVE tier works for any weapon hash.
- `Config.damageNumbers.scope`: `range` (default) / `always` / `off`.
