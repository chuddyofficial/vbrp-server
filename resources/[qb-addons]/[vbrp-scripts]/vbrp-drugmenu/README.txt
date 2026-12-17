VBRP DRUG MENU (vbrp-drugmenu)
==============================

1. FINDINGS AND ARCHITECTURE DECISION
-------------------------------------
What exists today

vbrp-drugcreator (staff-built pipeline)
  - Staff place Grow Zones (4 slots, 20 min grow, 1 raw_drug_plant per slot) and
    Labs (types joint/pill/powder/liquid/syringe), each lab gets one recipe
    (output item + strain + effect preset). Tables: drugcreator_growzones,
    drugcreator_growzone_slots (ready_at in ms), drugcreator_labs,
    drugcreator_recipes. Exports: GetLab, SetLabRecipe, BroadcastLabs,
    RegisterRecipeItem. Callbacks are client driven (plantSlot, harvestSlot,
    processAtLab).
  - Zones and labs have NO owner and NO price: planting is free and needs no seed,
    crafting is free (pill/liquid/syringe consume 'chemicals' from the inventory),
    nothing ever sells the output. It emits no events and writes no log.
  - PROBLEM: items 'raw_drug_plant' and 'chemicals' are not in items.lua, so
    AddItem/RemoveItem fail and harvest / pill / liquid / syringe crafting cannot
    work today. Entries are in items_to_add.lua.
  - Security note (not changed): plantSlot / harvestSlot callbacks do not check
    distance or zone ownership, so a cheater can harvest from anywhere.
qb-gangs
  - Drug run: free coke_brick pickups (3 points, 1 brick, 300 s cooldown per
    point per citizenid), sell at 2 points for random $800-1400 (avg $1100), 60 s
    cooldown per citizenid, 35% ps-dispatch alert. Turf income: $750 per owned
    turf per 15 min paid to the gang account (qb-management). Table gang_turfs.
    No exports, no events, no log.
qb-blackmarket
  - Sells meth/cokebaggy/crack/xtc/oxy at $150-400 and coke_brick $5500 /
    weed_brick $4500. Buy only, never buys drugs. Note: the /adminbreach command is
    open to everyone ("testing"), unrelated to this menu but worth closing.
qb-shootout
  - A Ballas wave arena paying $100 per wave. Not a drug system; nothing to hook.
Police
  - qb-policejob / ps-mdt have no drug-specific code (generic evidence only).
    ps-dispatch has a client export DrugSale(), which this menu reuses.
Items (shared/items.lua) already present
  joint, cokebaggy, crack_baggy, xtcbaggy, coke_brick (unique), weed_brick, oxy,
  meth, six weed_<strain> 2g bags, empty_weed_bag, plus seeds/fertilizer.

Decision: NEW COMPANION RESOURCE, no modified copy of any existing resource
  - Nothing in the two existing resources needs to change for the menu to work.
  - Production and locations are read from the drugcreator tables (read-only SQL),
    its config is parsed read-only from its config.lua (LoadResourceFile in a
    sandbox env), same for qb-gangs (pickup/sell points, prices, turfs). If a file
    cannot be read the menu falls back to its own config and says so.
  - Who produced/sold what: qb-inventory fires 'qb-log:server:CreateLog' with a
    Reason string for every AddItem/RemoveItem. The reasons vbrp-drugcreator and
    qb-gangs use ('vbrp-drugcreator:harvest', ':process', 'qb-gangs:pickup',
    'qb-gangs:sell') are recognised (server/hooks.lua) and written to
    vbrp_drug_log. Zero patches. Weakness: it parses a log string, so if qb-inventory
    changes its log format the hook silently stops (menu actions keep logging).
    Optional hardening patches are in section 7.
  - The menu adds what the old loops lack: an operation stock, supplies as a money
    sink, processing, a capped sales channel with fee / saturation / heat /
    seizures, reputation, per-rank permissions and history.

2. WHAT IT DOES
---------------
/drugmenu (or qb-target on Config.TargetSpots) opens the app for authorised
members. Sections: Overview, Inventory, Production, Processing, Distribution,
Sales, Supply, Members, Locations, History, Permissions.
  - Inventory: operation stock in DB (vbrp_drug_stock). Deposit from your pockets,
    withdraw, per item cap 2000, 100 per action. Needs an ops spot.
  - Production: read-only live view of grow zones (ready/growing/empty, countdown)
    and labs (type, recipe, input, time, menu price) + your 24h activity.
  - Processing: server-timed jobs (vbrp_drug_jobs). Recipes in Config.Recipes
    (cut_coke, bag_weed, press_oxy, cook_meth). Inputs are taken from stock at start
    (conditional UPDATE), output arrives on collect. Slots 2 (+1 at level 2, +1 at 4).
  - Distribution: hand stock to an online member within 10 m.
  - Sales: wholesale sale at qb-gangs sell points (or Config.Buyers). Price is
    base * (1+rep bonus) * saturation, minus 12% fee. Shows the street prices
    qb-gangs uses, the recent deals, the hourly cap and seizure risk.
  - Supply: what recipes and lab types need vs what is held; buy supplies for cash.
  - Members: produced / units sold / menu sales / deposited per member (7 or 30 d).
  - Locations: ops spots, owned turfs, pickups, buyers, grow zones, labs; waypoint.
  - History: paged transaction log with filter.
  - Permissions: boss sets the minimum rank per function (stored per operation).
Authorisation (server): player gang in Config.AllowedGangs (or job in
Config.AllowedJobs) and rank >= the 'manage_drugs' permission (default Enforcer);
each function has its own permission. Boss passes everything. Optional extra check
against a gang dashboard (Config.GangMenu, off by default).

3. FILES
--------
fxmanifest.lua, config.lua, sql/install.sql, items_to_add.lua, README.txt
server/db.lua (tables), util.lua (auth, locks, spots, stock, log, rep, pricing),
data.lua (read handlers), actions.lua (write handlers), hooks.lua (external
logging), main.lua (single callback dispatcher, retention, exports)
client/main.lua (command, NUI bridge, qb-target, dispatch)
html/index.html, style.css, script.js

4. TABLES (created automatically, also in sql/install.sql)
-------------------------------------------------------
vbrp_drug_log (id, gang, citizenid, action, item, amount, value, note, created_at)
vbrp_drug_stock (gang, item, amount)  PK(gang,item)
vbrp_drug_org (gang, xp, heat, heat_at, xp_day, xp_day_start)
vbrp_drug_jobs (id, gang, citizenid, recipe, batches, out_item, out_amount, ready_at, state)
vbrp_drug_perms (gang, perm, min_grade)
"gang" holds the gang name, or "job:<name>" for dealer jobs. Log retention: 30 days
and 50,000 rows (pruned hourly). Log actions: sell, sell_ext (qb-gangs, estimated),
deposit, withdraw, distribute, process_start, process_collect, supply_buy, seized,
harvest, process_ext, pickup_ext, perm_change.

5. COMMANDS, EXPORTS, EVENTS
---------------------------
Command /drugmenu. Client export Open().
Server exports: CanUseMenu(src), HasDrugPermission(src, perm), GetOrgReputation(org),
GetOrgHeat(org), GetOrgStock(org), AddOrgHeat(org, n), AddOrgXp(org, n),
LogExternal(src, action, item, amount).
Only network surface: the QBCore callback 'vbrp-drugmenu:server:call' (action name +
plain parameters). Everything else is server side.

6. SERVER VALIDATION (every write action)
-----------------------------------------
  - rank/permission re-read from PlayerData on the server for each call;
  - action whitelist, item whitelist (config), quantities whole numbers with caps;
  - prices, fees, caps, recipes and yields only from config / DB, never the client;
  - position from GetEntityCoords(GetPlayerPed(src)) for ops spot / buyer / handover;
  - inventory removed first and stock updated with conditional UPDATEs
    (UPDATE ... SET amount = amount - n WHERE amount >= n, affected rows must be 1);
    on any failure the earlier step is rolled back;
  - one in-flight action per operation (lock) + per-player rate limits (1 s writes,
    0.4 s reads) + 20 s sale cooldown per citizen;
  - job collect is a conditional UPDATE (state queued -> collected AND ready_at <= now);
  - hourly sales value and per-supply hourly caps are summed from the log under the lock.

7. OPTIONAL PATCHES TO EXISTING RESOURCES (NOT required, not applied)
--------------------------------------------------------------------
Only if you prefer explicit events over the log parsing (then set
Config.Hooks.parseInventoryLogs = false to avoid double logging):
  vbrp-drugcreator/server/growzones.lua after the harvest success line:
    exports['vbrp-drugmenu']:LogExternal(src, 'harvest', Config.RawPlantItem, 1)
  vbrp-drugcreator/server/recipes.lua before cb(true, recipe.itemName, ...):
    exports['vbrp-drugmenu']:LogExternal(src, 'process_ext', recipe.itemName, 1)
  qb-gangs/server/main.lua after cooldowns[index] = now:
    exports['vbrp-drugmenu']:LogExternal(src, 'pickup_ext', Config.Drugs.item, Config.Drugs.packageWeight)
  qb-gangs/server/main.lua after sellCooldowns[citizenid] = now:
    exports['vbrp-drugmenu']:LogExternal(src, 'sell_ext', Config.Drugs.item, amount)
Also worth doing in drugcreator (security): server-side distance check in plantSlot /
harvestSlot / processAtLab.

8. INSTALL
----------
  1. Paste items_to_add.lua entries into qb-core/shared/items.lua (restart qb-core).
  2. Copy the folder to resources/[qb-addons]/vbrp-drugmenu, add "ensure vbrp-drugmenu"
     after qb-core, oxmysql, qb-inventory, vbrp-drugcreator and qb-gangs.
  3. (optional) fill Config.OpsSpots / Config.Buyers / Config.TargetSpots.
Ops spots default to turfs the gang owns (qb-gangs capture). Until a gang owns a turf
or you add Config.OpsSpots, deposit/withdraw/process need RequireSpot = false.

9. BALANCE NOTES (all numbers are in config.lua with the reasoning)
------------------------------------------------------------------
Existing income, from reading the code
  - qb-gangs street run, solo: 2 close pickup points, 300 s cooldown each, about
    10-20 bricks/h, avg $1100 each = about $11-22k/h. Theoretical solo ceiling
    (3 points, 60 s sell cooldown) is about $40k/h. Cooldowns are per citizenid, so
    a crew of 5 is about $55-110k/h. Turf: $3000/h per turf to the gang account.
  - drugcreator: free production, no price (about 12 plants/h per zone).
What the menu adds
  - Menu sales hard cap: $15,000 gross per operation per rolling hour (about one
    extra solo runner no matter how big the crew is), minus 12% fee.
  - Prices are below street (brick $1000 vs avg $1100) and far below the Black Market
    buy prices, so no buy-low-sell-high loop. Processing adds only +10% (coke),
    -2% (weed bagging), about +20% (oxy), about +8% (meth) before the fee. Supplies
    cost money. Heat above 50 can seize up to 25% of a sale (30% chance at heat 100).
  - Level bonuses are capped at +10% price, +10% yield, 10% supply discount.
Estimates (net, per hour, menu channel only)
  - Solo, own labs: grow zone chain 12 joints/h x $40 x 0.88 = about $420/h per zone;
    pills 3 chemicals ($45) -> $70 x 0.88 = +$16 each, at most about 100/h = about
    $1.6k/h. Realistic solo about $0.5-2.5k/h. If a solo instead moves qb-gangs bricks
    through cut_coke it nets about $970-1150 per brick, which is not better than the
    $1100 street sale, so the menu does not inflate the existing loop.
  - Full crew of 5 with enough supply: capped at $15k gross = $13.2k net, minus
    supplies (about $2-4k) and seizures (up to about 7% at high heat) = about $9-11k/h.
  Total extra is the same order of magnitude as one solo runner.
Tuning knobs: Sales.hourlyGrossCap, feePct, floorMult, Heat.*, Supplies prices,
Products prices/depth, Recipes, Reputation.*.

10. KNOWN LIMITS / ASSUMPTIONS
------------------------------
  - Stock is by item name only. Metadata (drugcreator strain / effect preset) is lost on
    deposit; withdrawn lab items fall back to the 'high' effect (consume.lua default).
  - sell_ext value/heat are estimates (qb-gangs picks random prices internally).
  - Grow zones and labs are global, so Production is not per gang; attribution is by
    the member who did the action (log hook).
  - XP is awarded for menu sales/processing and (small) for external actions, capped
    at 4000 xp per operation per day.
  - Not run in game. Callback names, NUI wiring and SQL were checked by reading code and
    luaparse/node --check only. players.gang JSON queries need MySQL 5.7+/MariaDB 10.2+.

11. WHAT TO TEST IN GAME
------------------------
  1. Start: no console errors, 5 vbrp_drug_* tables exist, no "not in items.lua" warnings
     after items_to_add.lua is applied.
  2. /drugmenu as non-gang (refused), as Recruit (refused), as Enforcer (opens),
     all 11 sections load; Permissions editable only as boss; changes take effect.
  3. Capture a turf (or add an ops spot): deposit/withdraw 1 and many, unique item
     coke_brick, full inventory (partial return), away from spot (refused).
  4. Buy supplies (cash drops, stock rises, hourly limit message), start cut_coke x2,
     second slot, no free slot, collect early (refused) and on time (+rep).
  5. Sell at a qb-gangs sell point: payout, fee, saturation drop, hourly cap message,
     level lock, seizure at high heat (seed heat via export AddOrgHeat), dispatch alert.
  6. Do a grow zone harvest / lab craft / qb-gangs pickup+sale with a gang char and check
     Members and History show them (verifies the qb-log hook).
  7. Distribute to a nearby member and to one beyond 10 m (refused).
  8. Two members clicking Sell/Withdraw at once: stock never goes negative.
  9. Restart the resource mid-job: job and stock persist.
