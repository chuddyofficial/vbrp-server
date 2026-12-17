# APEX HUD — the fully buildable HUD creator

Every player designs their own HUD, in game, with a real editor: drag every
widget anywhere, pick a different **model** for each one, recolour everything,
and save. No web panel, no database, no rebuilding the UI.

Works on **ESX Legacy · QBCore · QBox** — set one line in the config.

---

## Installation

1. Drop the `apex_hud` folder into `resources/[RecordKit]/` (or any folder your
   `server.cfg` starts).

2. Add it to `server.cfg`, **after** your framework:

   ```cfg
   ensure apex_hud
   ```

3. Open `shared/config.lua` and set your framework:

   ```lua
   Config.Framework = 'esx'   -- 'esx' | 'qb' | 'qbx'
   ```

4. **Disable your old HUD** (and any separate seatbelt / speedometer /
   square-minimap resource), otherwise you will see two of everything.

5. Restart the server. Players press **Y** (or type `/hudcreator`) to build
   their HUD.

### Requirements

- FiveM artifacts **build 5104+**
- A framework: ESX Legacy, QBCore or QBox
- **No database.** Every player's HUD is stored client-side (KVP), so there is
  no SQL to import and nothing to back up.

---

## Commands

| Command | Who | What it does |
|---|---|---|
| `/hudcreator` (key **Y**) | per `Config.Access.creator` | Opens the HUD Creator |
| `/hudsettings` | same | Legacy alias for the same thing |
| `/vehiclecontrol` (key **Z**) | everyone | Doors / windows / seats / lights panel |
| `/seatbelt` (key **B**) | everyone | Toggle the seatbelt |
| `/togglehud` | everyone | Hide or show the whole HUD (screenshots, cinematics) |
| `/minimapfix` | everyone | In-game radar alignment mode (arrows · SHIFT · ENTER) |
| `/hudshowcase` | admin | Content-creation mode on a magenta chroma background |
| `/setstress <n>` | everyone | Only when the optional stress system is enabled |

Every command name and key is configurable in `shared/config.lua`.

---

## Access control

Five additive methods per level, always re-checked **server-side**. A player
passes as soon as the first enabled method says yes.

```lua
Config.Access = {
    creator = {   -- who can open the HUD Creator      (default: everyone)
        everyone    = { enabled = true },
        ace         = { enabled = false, permissions = { 'apex.hud.creator' } },
        groups      = { enabled = false, list = { 'admin' } },
        jobs        = { enabled = false, list = { police = 0 } },
        identifiers = { enabled = false, list = { 'license:...' } },
    },
    admin = { ... },   -- who sees "Apply to all" and can use /hudshowcase
}
```

ACE example:

```cfg
add_ace group.admin apex.hud.admin allow
```

---

## Apply to all

An admin builds a HUD in the Creator, then **holds** the *Apply to all* button.
Every player online receives that exact layout, and so does everyone who joins
later (it survives restarts). The server re-checks admin access before the push
is accepted — a leaked event changes nothing.

---

## Exports

### Client

```lua
exports['apex_hud']:SetHudHidden(true)               -- hide the whole HUD
exports['apex_hud']:IsHudUiHidden()                  -- boolean

exports['apex_hud']:SetCustomStat('hygiene', 80)     -- your own vitals bar
exports['apex_hud']:GetCustomStat('hygiene')

exports['apex_hud']:UpdatePlayerInfoField('gang', 'Ballas')
exports['apex_hud']:GetPlayerInfoField('gang')

exports['apex_hud']:SetSpeedLimit(80)                -- override the sign
exports['apex_hud']:ClearSpeedLimit()
exports['apex_hud']:GetCurrentSpeedLimit()
exports['apex_hud']:IsInSpeedZone()
exports['apex_hud']:GetCardinalDirection()           -- 'N', 'NE', ...

exports['apex_hud']:GetStress()                      -- optional stress system
exports['apex_hud']:SetStress(0)
exports['apex_hud']:AddStress(5)
exports['apex_hud']:RemoveStress(5)
```

### Server

```lua
exports['apex_hud']:GetPlayerStress(src)
exports['apex_hud']:SetPlayerStress(src, 0)
exports['apex_hud']:AddPlayerStress(src, 5)
exports['apex_hud']:RemovePlayerStress(src, 5)
```

Custom stats and custom identity fields can also be driven by **player state
bags** — declare the bag name in `Config.CustomStats` / `Config.CustomInfoFields`
and the HUD listens to it by itself.

---

## Custom content

```lua
Config.CustomStats = {
    { id = 'hygiene', label = 'Hygiene', icon = 'droplet',
      defaultValue = 100, color = '#4E9CE5', stateBag = 'hygiene' },
}

Config.CustomInfoFields = {
    { id = 'gang', label = 'Gang', icon = 'users',
      dataPath = 'gang.label', defaultValue = 'None' },
}
```

Custom stats appear inside the vitals cluster, inherit whatever model the
player chose, and are colourable by each player in the Creator.

---

## Server defaults & locks

Force part of the design and leave the rest to your players:

```lua
Config.Defaults      = { ['theme.accent'] = '#C8FF00' }   -- new players start here
Config.LockedSettings = { 'theme.accent' }                -- and cannot change it
```

Locked paths show as locked in the Creator and always use the config value.

---

## Minimap

The native GTA radar is masked into a **square** or **round** frame and follows
the minimap widget wherever the player puts it. Calibration for both shapes
ships baked in `Config.MinimapCalibration`.

If your resolution or safe zone ever needs a nudge, run `/minimapfix`:

- **arrows** move 1 px · **CTRL + arrows** 10 px · **SHIFT + arrows** resize
- **ENTER** saves into the player's own HUD · **BACKSPACE** cancels
- every change prints the exact numbers to the **F8** console

---

## Translations

`shared/locales.lua` holds every string of the script **and** of the whole
Creator interface. English and Portuguese ship included; add a language by
copying the `Locales.en` block and changing `Config.Locale`.

---

## Escrowed build

`shared/config.lua`, `shared/locales.lua`, `client/cl_bridge.lua` (the framework
bridge), `client/cl_stress.lua`, `server/sv_access.lua`, `server/sv_customize.lua`
and this README stay **fully open** after Keymaster protection — so you can
configure, translate, adapt the bridge to a custom framework and change access
rules without asking us for anything.

An **open-source build** ships alongside it, with nothing protected at all.

---

Apex Scripts · https://apexscripts.xyz
