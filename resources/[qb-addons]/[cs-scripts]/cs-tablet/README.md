# cs-tablet

Universal modular tablet for FiveM — **QBCore / Qbox / ESX**, one config, job-gated modules.

## Modules

- **Profile** — name, identifier, job/grade
- **Banking** — balances, player-to-player bank transfer
- **Businesses** — read-only balance view, bridges into [`cs-business-manager`](https://github.com/chuddyofficial/cs-business-manager) if installed
- **MDT** — landing app for police/EMS jobs (extend freely)
- **Dispatch** — send alerts to all on-duty units for configured jobs
- **Citizen Lookup** — search players by name against your framework's own player table
- **Vehicle Lookup** — search owned vehicles by plate
- **Warrants** — issue/clear warrants, shown automatically on citizen lookup
- **Reports** — case-numbered incident reports
- **Notes** — private per-player notes
- **Announcements** — server-wide bulletin board

Every module can be enabled/disabled and job-restricted independently from `config.lua` — nothing else needs to change.

## Requirements

- QBCore, Qbox (`qbx_core`), or ESX (`es_extended`)
- `oxmysql` (required — notes/reports/warrants/announcements/citizen & vehicle lookup all use it)
- `ox_target` or `qb-target` (optional; not required for the tablet itself, included for future zone-based modules)

## Installation

1. Drop `cs-tablet` into your server's `resources` folder.
2. Run `sql/install.sql` against your database.
3. Add `ensure cs-tablet` to your `server.cfg`, after your framework and `oxmysql`.
4. Add a `tablet` item to your framework's items if you want item-based access (or rely on the `/tablet` command).
5. Open `config.lua`:
   - Set `Config.Framework` (`"auto"` works for most setups)
   - Enable/disable modules and set per-module `jobs` gates in `Config.Modules`
   - If using `cs-business-manager`, fill in `Config.BusinessJobMap` to match its `Config.Businesses`

## Configuration

```lua
Config.Framework = "auto" -- "auto" | "qb" | "qbox" | "esx"

Config.Modules.mdt = {
    enabled = true,
    label = "MDT",
    icon = "shield",
    jobs = { "police", "sheriff" }, -- nil = available to everyone
}
```

## License

MIT — see [LICENSE](LICENSE).
