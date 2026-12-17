# ch-startup

CH Services server startup monitor for Vice Beach RP — resource health checks, dependency validation, live database connectivity testing, and Discord alerting (startup summary + runtime crash/stuck-resource/database alerts).

## What it checks

- **Resource states** — grouped health check across every resource in `Config.ResourceGroups`
- **Dependencies** — flags a resource that's running while something it needs (e.g. `qb-core`, `oxmysql`) isn't, using `Config.Dependencies`
- **Database connectivity** — not just "is oxmysql running," but an actual `SELECT 1` through `MySQL.scalar.await`
- **Stuck resources** — a resource sitting in `starting`/`stopping` past `Config.StuckStateTimeout` gets flagged once
- **Crashes** — a resource that stops right after being flagged stuck gets reported as a likely crash, not a normal restart
- **Database outages mid-session** — a background watchdog re-tests the DB connection every 30s and reports when it drops or recovers

## Branding (v5)

The Discord embeds use the Vice Beach Roleplay look: brand pink for a clean boot, yellow for warnings, red for critical issues, a branded author line, footer and timestamp. To show the VBRP badge in the embed icon, thumbnail and footer add a public https image link in server.cfg:

```n   setr ch_startup_logo "https://your-host/vbrp_badge.png"
```

Names, tagline and colours live in `Config.Branding`.

## Bulk packs

`Config.AutoGroups` counts every resource whose folder path contains a given text (addon cars, police cars, maps, EUP), so new packs are checked automatically. Only packs that are not running are listed by name. Resources stopped on purpose go in `Config.IgnoreResources`.

## Console command

`startupreport` (server console only) runs every check again and posts a fresh embed, handy while tuning the design.

## Setup

1. Add to `server.cfg`, **after** `oxmysql` and your framework:
   ```
   ensure ch-startup
   ```
2. Set your Discord webhook as a convar in `server.cfg` — **do not** put it in any committed file:
   ```
   setr ch_startup_webhook "https://discord.com/api/webhooks/XXXX/YYYY"
   ```
   Optionally set a role to @mention on critical issues via `Config.Discord.MentionRoleId` in `config.lua`.
3. Edit `config.lua`:
   - `Config.ResourceGroups` — your actual resource list, grouped however you like
   - `Config.Dependencies` — resource → list of resources it requires
   - `Config.StuckStateTimeout` / `Config.StuckStateCheckInterval` — tune to your server's normal startup time so you don't get false positives on slow-starting resources

## Notes

- This resource is specific to this server's configuration (resource list, job names, Discord webhook) — it isn't meant to be redistributed as-is.
- The webhook is read via `GetConvar("ch_startup_webhook", "")` at send time, so rotating it only requires editing `server.cfg` and restarting — no code changes.
