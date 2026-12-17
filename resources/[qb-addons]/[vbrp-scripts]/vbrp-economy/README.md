# vbrp-economy

Core backend for the VBRP civilian economy: database, XP/rep/levels, Beach Coins, stats, achievements storage, settings, boosters, Discord logging and security helpers. **Server-only.** It registers **no net events**; nothing a client sends can award or change anything.

Start order: after `qb-core` and `oxmysql`, **before** every resource that calls it (`ensure vbrp-economy`).

## Install
1. Copy the folder to `resources/[qb-addons]/vbrp-economy` (any folder), `ensure vbrp-economy` before the other VBRP economy resources.
2. Tables are created automatically on start (`CREATE TABLE IF NOT EXISTS`, versioned in `vbrp_schema`). `install.sql` / `migrations/` are for reference.
3. Optional Discord webhooks in `server.cfg` (plain `set`, **not** `setr`, so they never replicate to clients):
```
set vbrp_wh_economy  "https://discord.com/api/webhooks/..."
set vbrp_wh_store    ""
set vbrp_wh_admin    ""
set vbrp_wh_referral ""
set vbrp_wh_mining   ""
set vbrp_wh_security ""
set vbrp_flag_kick   "false"
```
Empty / missing = that channel is silently disabled. URLs are never stored in files and never printed.

## Convars
| Convar | Meaning |
|---|---|
| `vbrp_wh_economy` | coin changes, boosters, level-ups, XP batches/large awards, aggregate summaries |
| `vbrp_wh_store` | `/shop` purchases (written by vbrp-shop via `Log('store', ...)`) |
| `vbrp_wh_admin` | admin actions, setting changes (`/econadmin`) |
| `vbrp_wh_referral` | referrals and referral rewards |
| `vbrp_wh_mining` | rare/legendary finds, summarised mining rewards |
| `vbrp_wh_security` | flags, exploit attempts, strike-limit events |
| `vbrp_flag_kick` | `true`/`1`: kick after 3 flags of severity>=2 within 10 min. Default `false` (log only) |

## Return-value conventions
`src` = player source (number) or citizenid (string). All-digit strings are treated as sources. Unknown citizenids (not in `players`) are rejected. Results are plain tables. Exports yield while the DB is warming up (max 60 s).

## Contract exports
| Export | Returns |
|---|---|
| `AwardXP(src, track, amount, reason)` | `{ok=true, gained, xp, level, leveledUp, multiplier}` or `{ok=false, error}` (`invalid_track`, `invalid_amount`, `over_cap`, `no_player`, `db_not_ready`). Rejects NaN/inf/negative/over `Config.MaxXPPerCall` (500) and flags severity 2. Fires `vbrp:server:levelUp(citizenid, track, newLevel)` once per level crossed + toast. |
| `AwardRep(src, track, amount, reason)` | `{ok=true, rep, tier, tierIndex, gained}`; cap `Config.MaxRepPerCall` (25); rep clamped 0..1000 |
| `GetProgress(src, track)` | `{xp, level, nextLevelXp, levelXp, maxed, rep, repTier}` or nil |
| `GetProfile(src)` | `{citizenid, coins, general, tracks={[track]=...}, boosters, stats}` or nil |
| `GetCoins(src)` | number |
| `AddCoins(src, amount, reason, actor)` | `ok, newBalance` (failure: `false, 0, reason`). Positive integers only, cap `Config.MaxCoinsPerCall`. |
| `RemoveCoins(src, amount, reason, actor)` | `ok, newBalance` via atomic `UPDATE ... WHERE coins >= ?`; failure `false, currentBalance, 'insufficient_funds'` |
| `IncStat(src, stat, n)` | new total, or `nil, reason`. `n` default 1, positive integer. Fires `vbrp:server:statChanged(citizenid, stat, total)` |
| `GetStat(src, stat)` | number (0 if unset) |
| `GrantAchievement(src, id)` | `true` if newly granted, `false` otherwise (idempotent; `INSERT IGNORE`) |
| `HasAchievement(src, id)` | bool |
| `GetAchievements(src)` | array of `{id, unlockedAt}` (unix seconds), oldest first |
| `GetSetting(key, default)` | value or default |
| `SetSetting(key, value, actor)` | `true` or `false, reason`; `nil` value deletes; audited + logged to `admin`; broadcasts local event `vbrp-economy:server:settingChanged(key, newValue, oldValue)` |
| `ActivateBooster(src, kind, multiplier, minutes, source)` | `{ok, kind, multiplier, expiresAt, remaining}`. Kinds `xp`, `rep`, `mining_luck`. Highest multiplier wins, durations extend. |
| `GetBoosters(src)` | array of `{id, kind, multiplier, expiresAt, remaining, source}` |
| `Log(channel, title, fields, colorInt)` | bool. `fields` = array of `{name=, value=, inline=}` (or a flat map). Never errors. |
| `Flag(src, code, detail, severity)` | true. Severity 1-3, logged to `security` + `vbrp_audit` |
| `RateLimit(src, key, windowSeconds, maxCalls)` | `true` = allowed (sliding window per src+key). Heavy denial triggers an `event_spam` flag. |
| `CheckPayoutCap(src, source, amount)` | `true, remaining` = allowed AND recorded; `false, remaining` = refused. Default 6000/hour/source; override with setting `payout.hourly_cap.<source>`. `source` must match `[%w_.:-]{1,48}`. |
| `NearCoords(src, vec3, radius)` | bool (ped 0 -> false) |
| `IsAdmin(src)` | bool: QBCore `admin`/`god` or ACE `vbrp.econadmin`; console (0) is admin |

## Extra exports (not in the contract, safe to ignore)
`GetWallet(src)` -> `{coins, lifetimeEarned, lifetimeSpent}` - `GetStats(src)` -> map - `GetBoosterMultiplier(src, kind)` -> number (1.0 if none; use for `mining_luck`) - `ListSettings(prefix?)` - `ClaimOnce(key, ttlSeconds)` (idempotency: true first time, false for repeats within TTL) - `LogAggregate(channel, title, who, values, color)` (many small events -> one summary embed every 5 min; use for mining reward summaries) - `Audit(actor, action, target, detail, severity)` - `GetTransactions({citizenid?, kind?, limit?, offset?})` - `GetAudit({action?, target?, minSeverity?, limit?, offset?})` - `XpForLevel(level)`, `LevelForXp(xp)`, `GetTracks()`, `IsReady()`.

## Local server events
`vbrp:server:levelUp (citizenid, track, newLevel)`, `vbrp:server:statChanged (citizenid, stat, total)`, `vbrp-economy:server:settingChanged (key, value, old)`. All fired with `TriggerEvent` (server-local). Client toast: `vbrp:client:toast (kind, title, message, durationMs)`.

## Discord channels
`economy`, `store`, `admin`, `referral`, `mining`, `security` -> convars `vbrp_wh_<channel>`. Queue per channel, batched up to 10 embeds/message (<5500 chars), honours 429 `retry_after`, fields truncated to 1024 (title 256, max 25 fields), `allowed_mentions = {parse={}}`, footer `VBRP DEV`.

## Data rules
- Level formula (cumulative): `floor(120 * L^1.7)`, max level 50. L10=6014, L25=28554, L50=92774.
- Multipliers: `xp.multiplier` x `xp.multiplier.<track>` x best active `xp` booster; rep: `rep.multiplier` x best `rep` booster.
- XP/rep/stats/payout buckets are cached in memory and written on level-up, tier-up, every 45 s, on player drop / character unload, on `txAdmin` shutdown and on resource stop. **Coins are never cached**; every change is one atomic SQL statement (plus per-citizen lock) and writes a `vbrp_transactions` row (`amount` is signed, `kind` = `add`/`remove`).
- `vbrp_boosters.expires_at` is **unix seconds (BIGINT)**; `vbrp_payouts.hour_bucket` = `floor(unix/3600)`; `vbrp_settings.v` holds JSON.

## Console
`vbrp_econ_status` (server console only): tables ok + row counts, cache sizes, which webhook channels are configured (yes/no only), queue stats.

## Tests
- `lua tests/levels_test.lua` (pure Lua, level math).
- `tests/smoke_mock.lua`: end-to-end logic check against mocked natives/MySQL (needs a Lua 5.4 host that sets global `ROOT` to this folder). Real DB behaviour needs a server start.