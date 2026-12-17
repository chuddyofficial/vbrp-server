vbrp-farming - vineyard / winery career + food vendor career (QBCore)

INSTALL
1. Copy this folder to resources\[qb-addons]\vbrp-farming (do not copy PROGRESS.txt / OWNER_COORDINATES.txt if you do not want them).
2. Merge the entries of items_to_add.lua into qb-core\shared\items.lua. Optionally apply jobs_patch.lua to qb-core\shared\jobs.lua
   (extra vineyard grades for career promotions). Restart qb-core.
3. Database: tables are created automatically on start. sql\install.sql contains the same statements if you prefer to run it by hand.
4. server.cfg, after qb-core, qb-target, qb-inventory, qb-menu, qb-input, progressbar, oxmysql (and after vbrp-careers if used):
       ensure vbrp-farming
   Optional: ox_lib (skill check bonus on some grape picks), vbrp-careers (XP / levels / pay multiplier / promotions).
5. Fill the food vendor coordinates (OWNER_COORDINATES.txt) and verify the vineyard ones with /farmpos.
6. Optional: add ['vb_hotdog'] to the Eat list in qb-smallresources\config.lua so hot dogs can be eaten.

HOW IT WORKS
- Vineyard job `vineyard` (on duty): buy shears, basket, yeast, bottles at the supplies ped -> pick/prune/treat vine rows ->
  press grapes -> add yeast at the tanks (22 min real time) -> bottle -> sell to the wine buyer or deliver daily restaurant contracts.
- Food vendor job `hotdog` (on duty): buy a permit + ingredients at the supplier -> cook at the grill -> load the cart at the stand
  -> serve customers. Stock goes stale, pay is capped per hour.
- All prices, rewards, timers and caps are decided by the server. Tunables are in config.lua, config_vineyard.lua, config_vendor.lua.
