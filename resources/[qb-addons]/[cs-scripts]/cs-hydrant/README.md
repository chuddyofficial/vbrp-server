# cs-hydrant

Advanced fire hydrant interaction system for QBCore — tools, skill checks, water pressure/quality, districts, bursts, job integration, persistence, and anti-exploit hardening.

## Core loop

- `/hydrant` toggles hydrant targeting on/off for that player.
- **Unscrew Cap** — the server picks whichever configured tool (drill, wrench, or bare hands on an already-jammed cap) the player is actually carrying; the client never tells the server which tool to use. Runs an ox_lib skill check (if `Config.Minigame = "ox_lib"` and ox_lib is running) scaled by tool + player skill level. A minor fail costs time, a moderate fail jams the cap, a critical fail bursts the hydrant.
- **Drink Water** / **Fill Bottle** — restores thirst or fills an empty bottle with water carrying that hydrant's quality and district as item metadata. Both cost hydrant/district water pressure.
- **Close Cap** — available to whoever opened the hydrant (or fire department).
- **Inspect** — shows a vague quality label to civilians; fire/EMS see the exact quality and pressure numbers.
- Fire-only: **Lock/Unlock**, **Repair** (burst/jammed hydrants), **Flush** (clears contamination).
- **Thaw** — appears once a hydrant freezes in snow/blizzard weather.

## State machine

Every hydrant has one authoritative state, owned entirely by the server (`server/state.lua`) and mirrored to clients through `GlobalState` state bags keyed by rounded world coordinates (`hydrant:<x>_<y>_<z>`) — no manual placement, no polling, and late joiners pick up current state automatically:

**Closed → Open → (auto-closes after `Config.HydrantOpenDuration`) → Closed**, with side branches to **Jammed** (moderate skill-check fail), **Burst** (critical fail, or a fast-moving vehicle impact), **Locked** (fire department), **Frozen** (random roll during snow/blizzard weather), and **Contaminated** (quality dropped below `Config.Quality.ContaminatedThreshold`).

## Water pressure & districts

Hydrants are grouped into `shared/districts.lua` polygons, each with its own shared pressure pool and base quality modifier (industrial worse, Vinewood better). Drinking or filling bottles costs pressure, which regenerates slowly; low pressure weakens the thirst restore and spray visuals. Admins can trigger a district-wide outage.

## Water quality & contamination

Quality degrades the longer a hydrant sits open, eventually flipping to Contaminated. Drinking contaminated water without `Config.Quality.PurificationItem` applies sickness (stress, occasional vomit animation, slow health drain, screen blur). Filled bottles keep the quality they were filled with forever.

## Bursts

A critical skill-check fail or a vehicle hitting an open hydrant above `Config.Burst.VehicleImpactMinSpeed` can burst it: geyser particle + sound, ragdoll/knockback near the hydrant, vehicle pushback, wetness, and an automatic fire-department dispatch alert. Needs a fire department repair before it can be used again.

## Witnesses, wetness, weather

Using a loud tool (drill) near ambient NPCs has a configurable chance of generating a police dispatch alert. Drinking, filling, or standing near a spray applies visible wetness that dries over time and, if sustained too long in freezing weather, a stamina penalty.

## Skill progression

Each player has a hydrant skill (QBCore metadata, `Config.Skill.metadataKey`) that gains XP on successful unscrews. Higher levels mean faster progress bars, easier/fewer skill-check penalties, and less tool durability loss. Lifetime stats (hydrants opened, liters drunk, bursts caused, XP) persist in `cs_hydrant_stats`.

## Persistence & logging

With `Config.UseDatabase = true`, hydrant state/pressure/quality/locks and district supply survive restarts (`sql/cs-hydrant.sql`, flushed every `Config.PersistSaveInterval`). Discord webhook logging (`Config.Discord`) covers unscrews, bursts, contamination, locks, outages, and witness events.

## Anti-exploit

- Every distance check uses the player's actual server-side ped position — never client-reported coordinates.
- Timed interactions (unscrew, drink, fill, repair, flush, thaw) are gated by a one-time server-issued nonce that's checked for ownership, expiry, and elapsed-time-vs-configured-duration before being honored, which stops replayed or skipped progress bars.
- Every net event is rate-limited per player (`Config.AntiExploit.rateLimit`); repeated abuse calls `Config.AntiExploit.flagExport` if you wire one up.

## Admin tools

`/hydrantadmin` (QBCore permission-gated) opens an ox_lib context menu: force-close every hydrant, toggle the 3D debug overlay (hydrant id/state/pressure/quality), teleport to any active hydrant, and toggle district outages.

## Requirements

- `qb-core`, `oxmysql`
- `qb-target` or `ox_target` (auto-detected)
- `ox_lib` — used for the skill check minigame, notifications/progress bar if you set `Config.Notify`/`Config.ProgressBar` to `"ox"`, and the admin menu. Without it, the unscrew step runs as a plain progress bar and QBCore's own notify/progressbar are used.
- Optional: `ox_inventory` or `ps-inventory` (else falls back to `qb-inventory` item helpers), `ps-dispatch`/`cd_dispatch`/`qb-dispatch` (auto-detected; alerts are skipped if none are running)

## Installation

1. Drop `cs-hydrant` into `resources`.
2. Run `sql/cs-hydrant.sql`.
3. Add `ensure cs-hydrant` after `qb-core`, `oxmysql`, and whichever target/inventory/dispatch resources you run.
4. Add the `drill` and `wrench` items to your QBCore shared items if they aren't already there (QBCore's default heist items include `drill`). Add `purification_tablets`, `empty_bottle`, and `hydrant_water_bottle` if you want bottle filling / contamination handling.
5. Review `shared/config.lua` and `shared/districts.lua` — district polygons are placeholder boxes and should be redrawn to match your map.

## Not wired up (intentionally)

- **Police billing** — `Config.PoliceFinesEnabled` / `Config.PoliceFineExport` are left as a stub since billing resources vary too much per server; point the export at your own.
- **Anticheat flagging** — `Config.AntiExploit.flagExport` is the same kind of stub; point it at your anticheat's export.

## License

MIT — see [LICENSE](LICENSE).


## Server API (v2.1)

For `vbrp-firefighter` and other server scripts (details in `server/hose.lua`):

- `exports['cs-hydrant']:GetNearestHydrant(coords, radius)` - nearest tracked hydrant `{ key, coords, state, pressure, quality, effectivePressure, districtId, outage, distance }` or nil.
- `exports['cs-hydrant']:GetHydrantState(coords)` - state table for the hydrant at coords.
- `exports['cs-hydrant']:UseHose(src, coords)` - on-duty firefighter draws water for a hose; returns `ok, info|reason`. The caller must check there is an active fire incident.
- `TriggerEvent('cs-hydrant:server:hoseUsed', src, coords)` - same, as a local server event; result via `cs-hydrant:server:hoseResult (src, ok, info)`.
- Listen: `cs-hydrant:server:stateChanged (key, coords, newState, oldState)`, `cs-hydrant:server:ready`. Trigger: `cs-hydrant:server:triggerBurst (coords, causedBySrc)`.

New config: `MaxTrackedHydrants`, `Pressure.DistrictDropPerOpenHydrant/DistrictFloor/MinToDraw`, `JammedAutoResolveMinutes`, `Burst.AutoRepairMinutes/VehicleImpactCooldown`, `Repair` (bounded firefighter payout), `Hose`, `IllegalOpen.Fine`, `FireRequiresOnDuty`, `FreezeCheckMinutes/FreezeChance`, `Minigame = "auto"` (vbrp-lockpick with ox_lib fallback). Database tables are created automatically.