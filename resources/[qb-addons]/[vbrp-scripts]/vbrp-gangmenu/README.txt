vbrp-gangmenu
=============
Gang management application for Vice Beach Roleplay. One NUI app: dashboard, members, funds, stash, vehicles,
territories, ranks and permissions, activity log, settings. It reuses qb-core (gangs, players), qb-management (the gang
money ledger), qb-inventory (stash), qb-gangs (turf and drug data), player_vehicles (fleet) and qb-target (world
interactions). All rules are enforced on the server; the client and the NUI only render and forward requests.

OPEN IT
-------
/gangmenu            (players without a gang get a notice and nothing opens)
Optional key: RegisterKeyMapping with NO default; players bind it in Settings > Key Bindings > FiveM ("Open gang menu").
qb-target: stash zone and garage zone per gang (see Config.Gangs). The garage zone opens the Vehicles page.

INSTALL
-------
1. Copy this folder to resources/[qb-addons]/vbrp-gangmenu (or any bracket folder).
2. MERGE the staged qb-gangs patch (_STAGING/qb-gangs/server/main.lua, see "qb-gangs changes" below). Without it the
   Territories page says "unavailable" and no rep is earned from turf/drugs; everything else works.
3. server.cfg: ensure oxmysql, qb-core, qb-inventory, qb-management, qb-gangs, qb-target, THEN vbrp-gangmenu.
   (the owner edits server.cfg; this task did not.)
4. Tables are created automatically at start. sql/install.sql mirrors them for manual installs.
5. Edit config.lua: stash/garage coordinates per gang are PLACEHOLDERS (taken from the qb-gangs turf list). Move them.

QB-GANGS CHANGES (staged copy: _STAGING/qb-gangs/server/main.lua, nothing else changed)
  * exports GetTurfState() / GetTurfConfig() / GetDrugInfo(): read-only snapshots of ownership, capture progress and
    drug config (no turf logic duplicated).
  * three server-local events fired after the existing logic: 'qb-gangs:server:turfCaptured'(turf, gang, previousOwner),
    'qb-gangs:server:turfIncome'(gang, turfCount, amount), 'qb-gangs:server:drugSold'(gang, citizenid, amount, total).
    They are plain AddEventHandler events, clients cannot trigger them.

HOW THE PARTS WORK
------------------
Ranks: read from QBCore.Shared.Gangs[gang].grades (any number of grades; the grade with isboss is the boss).
  Permissions per rank resolve in this order: database override (edited in the menu) > Config.Gangs.<gang>.ranks[level]
  > Config.DefaultRankPermissions (highest default level <= the grade level). Boss always has everything.
  Rank names: same order. Editing needs manage_permissions, only for ranks below your own (a boss may edit any non-boss
  rank and rename the boss rank), and you cannot grant a permission you do not hold.
Members: promote/demote/set rank/remove only on lower ranks; boss grades cannot be changed or removed by anyone else;
  the last boss cannot leave; non-boss cannot grant a rank at or above their own; a boss may grant a boss grade
  (Config.Boss.allowPromoteToBoss). Offline members are changed with a conditional UPDATE on players.gang, online ones
  through Player.Functions.SetGang + Save. Invites: target must be online, within Config.Invite.maxDistance, without a
  gang; they get an accept/decline prompt (60 s); everything is re-validated at acceptance.
Funds: the money is the qb-management ledger (org type 'gang', Config.Funds.ledger = 'checking', the same one qb-gangs
  pays turf income into) through exports['qb-management']:ApplyLedgerTransaction / GetLedgerBalance. Deposit: integer
  checks, cap, cooldown, account whitelist, RemoveMoney then ledger credit (refund on failure). Withdraw: the amount is
  first RESERVED with a single INSERT ... SELECT that only succeeds while the member's rank limit and the gang daily
  limit (rolling 24 h) still have room, then the ledger is debited and the money paid; failed steps roll back and mark
  the row failed. Per-gang lock + per-player cooldown stop duplicate requests. History comes from mgmt_transactions.
Stash: qb-inventory id gang_<name>, size from Config.Stash (+ per level), permission manage_stash, server distance
  check to Config.Gangs.<gang>.stash, opens are logged.
Vehicles: catalogue = Config.Gangs.<gang>.vehicles or Config.Vehicles.default; models must exist in qb-core shared
  vehicles (invalid ones are skipped with a console warning). Units are player_vehicles rows with garage gang_<name>
  and citizenid GANG<NAME> (so they never show up in a member's personal garage). manage_vehicles adds units to the
  fleet (capped per model; priced units, if you set priceFactor/price, are bought from the gang ledger by a boss only),
  removes stored units and recalls vehicles. Anyone whose rank (minGrade) and gang level (minLevel) fit can take a
  stored unit: conditional UPDATE state 1->0, server-chosen free spawn bay, server-spawned entity, one vehicle out per
  member. Returning is validated against the server-tracked entity and distance. A reconcile loop returns lost or
  abandoned units; all gang units are put back in the garage on resource start.
Territories: read-only list from qb-gangs. Capture progress of other gangs, income and drug operations need
  manage_territories / manage_drugs. (qb-gangs exposes no management hooks, so none are offered.)
Reputation: Config.Levels curve, hourly and daily caps (Config.Rep), sources wired to the qb-gangs events.

TABLES
------
vbrp_gang_stats (gang, rep, level), vbrp_gang_logs (gang, citizenid, action, details, created_at), vbrp_gang_rep_log,
vbrp_gang_ranks (rank overrides), vbrp_gang_settings (motto, description, colour), vbrp_gang_fund_tx (withdrawal
reservations and deposit records for limits), vbrp_gang_seen (last seen).

EXPORTS (server)
----------------
exports['vbrp-gangmenu']:AddRep(gang, amount, reason, citizenid)   -> applied amount, new total (capped per hour/day)
exports['vbrp-gangmenu']:GetStats(gang)                            -> { rep, level, title, nextRep, progress, ... }
exports['vbrp-gangmenu']:Log(gang, citizenid, action, details)     -> true (details: string or table)
exports['vbrp-gangmenu']:GetRankPermissions(gang, level)           -> { perm = true, ... } or nil
exports['vbrp-gangmenu']:HasGangPermission(src, perm)              -> boolean
Events: none are accepted from clients. The only net events are vbrp-gangmenu:server:openStash (qb-target) and the
callbacks vbrp-gangmenu:server:call / :getLocations; the call gateway whitelists actions, rate limits per player
(Config.RateLimit) and rebuilds the player's gang/grade/permissions from server data on every request.

PERMISSIONS
-----------
invite, remove, promote, demote, deposit, manage_funds (withdraw), manage_vehicles, manage_stash, manage_drugs,
manage_territories, view_logs, manage_settings, manage_permissions. Defaults: Config.DefaultRankPermissions.

NOTES
-----
* qb-management still has its own boss-zone gang menu (qb-gangmenu:* events). It does not conflict (different command,
  different events) but duplicates hire/fire without the rank rules here; consider removing Config.GangMenus there.
* Optional extra grades: gangs_patch.lua.
* Gang vehicles keep fuel/engine/body/mods saved at return; the livery chosen at registration is stored in mods.vbrpLivery.

WHAT TO TEST IN GAME (nothing here was run)
-------------------------------------------
1. /gangmenu as boss and as Recruit; as a player without a gang (must refuse). Esc closes; Esc closes dialogs first.
2. Invite a nearby gangless player: prompt appears, accept joins as the lowest grade, decline cools down; the target
   cannot be far away; an already-ganged target is refused.
3. Promote/demote/remove: Shot Caller cannot touch another Shot Caller or the boss; boss cannot be removed; last boss
   cannot leave; offline member promotion/removal works and survives a relog.
4. Ranks page: edit a rank name and permissions; a Shot Caller cannot grant a permission they lack.
5. Funds: deposit cash and bank; withdraw within the rank allowance; over-limit, over-cap, rapid double click, two
   members at once; the balance matches qb-management's own boss/gang screen.
6. Stash: opens next to the configured spot, refused elsewhere, refused for ranks without manage_stash.
7. Vehicles: add to fleet, take out (spawns at a free bay, keys, fuel, livery), return at the garage, recall, destroyed
   vehicle returns after the reconcile interval, restart of the resource returns vehicles; a Recruit cannot take a
   minGrade 2 vehicle even by sending the plate manually.
8. Territories after the qb-gangs patch; capture a turf and check rep, log and the dashboard feed.
9. Rep caps: AddRep via exports beyond Config.Rep.hourlyCap is truncated.
10. Placeholder coordinates: stash and garage spots, spawn bay clearance, qb-target zone heights.
