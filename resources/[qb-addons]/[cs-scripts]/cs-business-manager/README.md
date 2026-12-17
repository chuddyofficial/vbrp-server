# cs-business-manager

Advanced Business Management System for FiveM — **QBCore / Qbox / ESX**, selectable with one line in `config.lua`.

## Features

- Universal framework bridge (`bridge/`) — script code never touches QBCore/ESX/Qbox directly
- Employee management: hire, fire, promote, demote
- Business grades/ranks with per-grade permissions
- Boss menu / management tablet (NUI) with live employee list and finances
- Business bank accounts (deposit/withdraw), independent of framework society accounts
- Clock in/out with duty sync and time tracking
- Multiple business locations, all configured from `config.lua`
- Discord webhook logging (hire/fire/promote/demote/deposit/withdraw/clock in-out)
- Optional database persistence via `oxmysql` (falls back to in-memory state when disabled)
- `ox_target` and `qb-target` support, auto-detected

## Requirements

- QBCore, Qbox (`qbx_core`), or ESX (`es_extended`)
- `oxmysql` (only required if `Config.UseDatabase = true`)
- `ox_target` or `qb-target` (optional, for interaction points)

## Installation

1. Drop `cs-business-manager` into your server's `resources` folder.
2. Run `sql/install.sql` against your database (skip if `Config.UseDatabase = false`).
3. Add `ensure cs-business-manager` to your `server.cfg`, after your framework and `oxmysql`.
4. Open `config.lua` and:
   - Set `Config.Framework` (`"auto"` works for most setups)
   - Add your businesses to `Config.Businesses`
   - Set a Discord webhook in `Config.Discord` if you want logging
5. Make sure each business's `job` exists in your framework's job list.

## Configuration

Everything is controlled from `config.lua` — framework, target system, database toggle, Discord logging, default grades, and the list of businesses (location, blip, job, grades). No other file needs editing for a standard setup.

```lua
Config.Framework = "auto" -- "auto" | "qb" | "qbox" | "esx"
```

## Permissions

Grade permissions are defined per business (or fall back to `Config.DefaultGrades`):

- `hire`, `fire`, `promote`/`demote`
- `withdraw`, `deposit`
- `manage` (implied for any grade with `isBoss = true`)

## License

MIT — see [LICENSE](LICENSE).
