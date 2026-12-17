vbrp-careers
============
Career progression core plus two careers: Sanitation (job `garbage`) and Courier & Freight (job `trucker`).

INSTALL
1. Copy this folder to resources/[qb-addons]/vbrp-careers (do not copy PROGRESS.txt, items_to_add.lua, jobs_patch.lua).
2. Paste the two lines from jobs_patch.lua over the `trucker` and `garbage` lines in qb-core/shared/jobs.lua.
3. ensure vbrp-careers (after qb-core, qb-target, qb-inventory, qb-menu, progressbar, oxmysql, cdn-fuel, vbrp-multijob).
   The table vbrp_career_progress is created automatically (sql/install.sql is the same statement).
4. Walk to every coordinate in config_sanitation.lua / config_courier.lua (all marked VERIFY) and fix what is off.

PLAYER GUIDE
- Hold the job, be on duty, stand at the depot desk (blip on the map), choose the option.
- Sanitation: a route is assigned at random. Drive the truck (marked on the map) to each stop, park within about 35 m,
  use the target option on the glowing stop. The truck fills; when it is full a processing yard stop appears. After the
  last stop unload, then hand the truck in at the depot. Green blips are optional side tasks (litter, hazmat at level 3+).
- Courier: choose one of three assignments, load the van at the depot, deliver every parcel, hand the van in.
  Fragile parcels dislike crashes, express and cold chain parcels have a clock.
- /careers   level, XP and pay multiplier of every career
- /endshift  end the route (unpaid work is forfeited, no fine)
- /skipstop  skip a stop that cannot be reached (max 2 per route, no pay, small XP loss)

FAILURE CONDITIONS (route closes, small fine and XP loss if work was already done)
- the work vehicle is destroyed or lost, left more than 160 m away for 90 s, the hard time limit passes,
  no progress for 15 minutes, going off duty or changing job.

EXPORTS (server side, fixed names)
  exports['vbrp-careers']:RegisterCareer(key, { label, job, levels = { { xp, title, payMult, grade }, ... } })
  exports['vbrp-careers']:AddXP(src, key, amount)      -> newXp, newLevel, leveledUp
  exports['vbrp-careers']:GetProgress(src, key)        -> { xp, level, title, nextXp, payMult }  (nil for an unknown career)
  exports['vbrp-careers']:GetPayMult(src, key)         -> number (1.0 when unknown)
EVENT
  vbrp-careers:server:ready   fired once the table exists. Register at start AND on this event:

    local function register() exports['vbrp-careers']:RegisterCareer('mining', { ... }) end
    AddEventHandler('vbrp-careers:server:ready', register)
    if GetResourceState('vbrp-careers') == 'started' then register() end

  Levels are ascending by xp; level 1 is the first entry; `grade` (optional) is the job grade the player is moved to
  when they hold `job` and Config.AutoPromote is true (never demotes; ignored if the grade does not exist in jobs.lua).

PAY BALANCE
- Paycheck baseline: $50 every 10 minutes on duty = $300/h at grade 0, whether or not the player works.
- Job-script pay is cash, multiplied by GetPayMult, capped per citizen per rolling hour
  (Config.Sanitation.hourlyCap = 2000, Config.Courier.hourlyCap = 2400). The cap is held in memory (resets on restart).
- Tune base pay in config_sanitation.lua kinds[*].pay and config_courier.lua parcels[*].pay.

ANTI-EXPLOIT SUMMARY
- Server picks route, stops, vehicle model, plate, timers and pay. The client only receives stop positions to draw.
- A task needs a server-issued one-time nonce; completion needs >= 85% of the duration on the server clock,
  the player's SERVER position within the stop radius (+3 m, 2D) and on foot, plus the truck close to the stop.
- One active job per player; job/duty re-checked on every request and every 2 s.
- Vehicles are created server side in free bays from config (never a client model/plate) and deleted on end,
  disconnect and resource stop.

KNOWN LIMITS
- Job vehicles are not rows in player_vehicles (temporary entities); keys are given with vehiclekeys:client:SetOwner.
- Health checks use the server natives GetVehicleBodyHealth / GetVehicleEngineHealth; if they are unreliable on your
  build the damage bonuses/penalties simply degrade to "no damage".
