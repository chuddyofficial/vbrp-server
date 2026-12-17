# ox_target — Apex Edition

A complete visual overhaul of [Overextended's ox_target](https://github.com/overextended/ox_target) (v1.18.1) plus a full in-game customization panel — the **Target Studio**. The upstream API, exports and `qtarget` compatibility are untouched, so every resource that already uses ox_target keeps working.

## What's different

- **Eye indicator** — pressing the targeting key shows a hand-drawn SVG eye (lids, iris, pupil, glint) that blinks when it locks a target. No crosshair by default. 7 styles available: `eye`, `iris`, `dot`, `ring`, `diamond`, `reticle`, `crosshair`.
- **No backdrop-filter, ever** — FiveM's CEF can render `backdrop-filter` as solid black boxes. The whole NUI uses layered gradients, hairline borders and stacked shadows instead.
- **Apex design system** — brand `#1F5EFF` over a neutral near-black surface stack, Inter typography, spring easings.
- **Target Studio (`/oxtarget`)** — admin panel with **8 templates** (Apex, Tarkov, Ghost, Neon, Crimson, Emerald, Royal, Amber), full theme / indicator / animation / sound controls and a **live preview that uses the exact same renderer as the game**. Saving persists server-side (`data.json`, no database) and syncs to every player instantly.
- **Custom targets in-game** — admins create job-gated interaction points (sphere/box, event / server event / command / notification) from the Studio; everything is validated and sanitised server-side.
- **Demo NPC (`/targetnpc`)** — spawns a frozen ped with showcase options, perfect for previews and video recording. Run again to remove.
- **Synthesised UI sounds** — hover/select blips generated in the NUI, no audio files.

## Installation

1. Drop the `ox_target` folder into your resources and **delete every other `ox_target` folder** (the Qbox recipe installs one in `resources/[ox]/`). With two folders of the same name, FXServer silently runs only one of them.
2. Make sure `ox_lib` and your framework start **before** it. Option `groups` (job/gang restrictions) work with Qbox, QBCore, ESX, ox_core and ND_Core:

```cfg
ensure ox_lib
ensure qbx_core      # or qb-core / es_extended
ensure ox_target
```

3. (Optional) set the UI language: `setr ox:locale pt`
4. Restart the server. Done — no database, no build step.

## Admin access

`/oxtarget` and `/targetnpc` are checked on the server. Any of these gives access:

- the ACE `ox_target.admin`: `add_ace group.admin ox_target.admin allow`
- the ACE `command.oxtarget`, which admins already have through the usual `add_ace group.admin command allow`
- the Qbox or QBCore `admin` / `god` permission
- an ESX group listed in `Config.adminGroups` (default: `admin`, `superadmin`)

Anyone else gets "You don't have permission to use this command."

## Configuration

Everything visual in `config.lua` is just the **default** — the Target Studio overrides it live and persists the result. Commands, admin access and the zone sprite colours also live there.

## Credits & license

Based on **ox_target** by [Overextended](https://github.com/overextended), released under the **MIT License** (see `LICENSE`). Keep the `LICENSE` file with the resource.
