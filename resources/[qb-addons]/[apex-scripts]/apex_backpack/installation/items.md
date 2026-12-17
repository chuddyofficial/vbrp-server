# Apex Backpack — Inventory Items

Apex Backpack registers its **containers and lock items as normal inventory items**.
Add the block below to your inventory's item list, then copy every PNG from the
bundled `[IMAGES]/` folder into your inventory's web images folder.

> The item **names** below must match `shared/config.lua` (`Config.Backpacks`,
> `Config.Wallet`, `Config.Lock`). If you rename an item in the config, rename it
> here too.

---

## ox_inventory  →  `ox_inventory/data/items.lua`

```lua
-- ====================================================
-- Apex Backpack — containers & lock items
-- Image filenames must exist in ox_inventory/web/images
-- ====================================================
['apex_backpack_scout'] = {
    label = 'Scout Backpack', weight = 1000, stack = false, close = true, consume = 0,
    description = 'A tactical backpack. Use it to open its storage.',
    client = { image = 'apex_backpack_scout.png', export = 'apex_backpack.openContainer' },
},
['apex_backpack_ranger'] = {
    label = 'Ranger Backpack', weight = 1200, stack = false, close = true, consume = 0,
    description = 'A tactical backpack. Use it to open its storage.',
    client = { image = 'apex_backpack_ranger.png', export = 'apex_backpack.openContainer' },
},
['apex_backpack_raider'] = {
    label = 'Raider Backpack', weight = 1400, stack = false, close = true, consume = 0,
    description = 'A tactical backpack. Use it to open its storage.',
    client = { image = 'apex_backpack_raider.png', export = 'apex_backpack.openContainer' },
},
['apex_backpack_nomad'] = {
    label = 'Nomad Backpack', weight = 1500, stack = false, close = true, consume = 0,
    description = 'A tactical backpack. Use it to open its storage.',
    client = { image = 'apex_backpack_nomad.png', export = 'apex_backpack.openContainer' },
},
['apex_backpack_operator'] = {
    label = 'Operator Backpack', weight = 1800, stack = false, close = true, consume = 0,
    description = 'A tactical backpack. Use it to open its storage.',
    client = { image = 'apex_backpack_operator.png', export = 'apex_backpack.openContainer' },
},
['apex_wallet'] = {
    label = 'Wallet', weight = 150, stack = false, close = true, consume = 0,
    description = 'Holds your cash and documents only.',
    client = { image = 'wallet.png', export = 'apex_backpack.openContainer' },
},
['apex_padlock'] = {
    label = 'Combination Padlock', weight = 200, stack = true, close = true, consume = 0,
    description = 'Use it on a backpack to protect it with a PIN.',
    client = { image = 'apex_padlock.png', export = 'apex_backpack.usePadlock' },
},
['apex_fingerprint'] = {
    label = 'Biometric Lock', weight = 200, stack = true, close = true, consume = 0,
    description = 'Use it on a backpack to lock it to your fingerprint.',
    client = { image = 'apex_fingerprint.png', export = 'apex_backpack.useFingerprint' },
},
```

**Images:** copy everything in `[IMAGES]/` →
`ox_inventory/web/images/`.

---

## qb-inventory / qs / ps / lj / codem / tgiann / origen

These inventories run items through the framework's **usable items** instead of
ox's `client.export`. Apex Backpack **registers all 8 items as usable by
itself** on start (QBCore, QBox and ESX), so you only add the items and their
images (same **names**, any weight/label you like). There is no code to paste.

### QBCore / QBox → `qb-core/shared/items.lua`

```lua
apex_backpack_scout    = { name = 'apex_backpack_scout',    label = 'Scout Backpack',      weight = 1000, type = 'item', image = 'apex_backpack_scout.png',    unique = true,  useable = true, shouldClose = true, description = 'A tactical backpack. Use it to open its storage.' },
apex_backpack_ranger   = { name = 'apex_backpack_ranger',   label = 'Ranger Backpack',     weight = 1200, type = 'item', image = 'apex_backpack_ranger.png',   unique = true,  useable = true, shouldClose = true, description = 'A tactical backpack. Use it to open its storage.' },
apex_backpack_raider   = { name = 'apex_backpack_raider',   label = 'Raider Backpack',     weight = 1400, type = 'item', image = 'apex_backpack_raider.png',   unique = true,  useable = true, shouldClose = true, description = 'A tactical backpack. Use it to open its storage.' },
apex_backpack_nomad    = { name = 'apex_backpack_nomad',    label = 'Nomad Backpack',      weight = 1500, type = 'item', image = 'apex_backpack_nomad.png',    unique = true,  useable = true, shouldClose = true, description = 'A tactical backpack. Use it to open its storage.' },
apex_backpack_operator = { name = 'apex_backpack_operator', label = 'Operator Backpack',   weight = 1800, type = 'item', image = 'apex_backpack_operator.png', unique = true,  useable = true, shouldClose = true, description = 'A tactical backpack. Use it to open its storage.' },
apex_wallet            = { name = 'apex_wallet',            label = 'Wallet',              weight = 150,  type = 'item', image = 'wallet.png',                 unique = true,  useable = true, shouldClose = true, description = 'Holds your cash and documents only.' },
apex_padlock           = { name = 'apex_padlock',           label = 'Combination Padlock', weight = 200,  type = 'item', image = 'apex_padlock.png',           unique = false, useable = true, shouldClose = true, description = 'Use it on a backpack to protect it with a PIN.' },
apex_fingerprint       = { name = 'apex_fingerprint',       label = 'Biometric Lock',      weight = 200,  type = 'item', image = 'apex_fingerprint.png',       unique = false, useable = true, shouldClose = true, description = 'Use it on a backpack to lock it to your fingerprint.' },
```

### ESX → `items` table

```sql
INSERT INTO items (name, label, weight, rare, can_remove) VALUES
  ('apex_backpack_scout',    'Scout Backpack',      1, 0, 1),
  ('apex_backpack_ranger',   'Ranger Backpack',     1, 0, 1),
  ('apex_backpack_raider',   'Raider Backpack',     1, 0, 1),
  ('apex_backpack_nomad',    'Nomad Backpack',      2, 0, 1),
  ('apex_backpack_operator', 'Operator Backpack',   2, 0, 1),
  ('apex_wallet',            'Wallet',              0, 0, 1),
  ('apex_padlock',           'Combination Padlock', 0, 0, 1),
  ('apex_fingerprint',       'Biometric Lock',      0, 0, 1);
```

**Images:** copy everything in `[IMAGES]/` into your inventory's image folder.

### origen_inventory

- **Items:** origen reads the framework's items, so use the QBCore/QBox block
  or the ESX SQL above. If you also give the items an ox-style
  `client = { export = 'apex_backpack.openContainer' }`, that is fine: a use
  that arrives through both paths only opens the menu once.
- **`provide 'ox_inventory'` / `provide 'qb-inventory'`:** you can leave those
  lines in origen's `fxmanifest.lua` either way. Apex Backpack looks for
  `origen_inventory` before ox and qb, so it always uses the origen adapter
  (the console prints `Inventory adapter: origen` on start).
- **Shop:** the shop NPC opens a built-in menu. It charges `cash`, then `bank`
  (`Config.Store.accounts`) and gives the item through origen.
- **Locks:** the server opens a backpack's stash only after the PIN /
  fingerprint check passes. If origen's server open does not show up, the
  client opens it with origen's `openInventory` export; origen's
  `openInventory` hook still refuses a locked backpack without the PIN.

### qb-inventory 2.x / older qb builds (ps, lj)

- qb-inventory 2.x (the 2024 rewrite) only opens stashes from the server, so
  Apex Backpack calls its `OpenInventory` export. Older builds without that
  export get the old `inventory:server:OpenInventory` event with the real
  stash size.
- Keep `shouldClose = true` on the items (as in the block above). The script
  closes an inventory that is still open before it opens a stash, but a
  player flagged busy (handcuffed) cannot open it and is told so.
- The shop NPC opens the built-in buy menu on every qb build.

> No framework at all (standalone)? Then nothing can register usable items.
> Call the **client** exports from your inventory's item-use handler:
> `exports.apex_backpack:openContainer({ name = itemName })`,
> `exports.apex_backpack:usePadlock()`, `exports.apex_backpack:useFingerprint()`.

---

## Giving items for testing

```
# ox_inventory / QBCore / ESX (server console / admin)
/giveitem <id> apex_backpack_raider 1
/giveitem <id> apex_padlock 1
/giveitem <id> apex_fingerprint 1
/giveitem <id> apex_wallet 1
```

Or just buy them from the in-game **Backpack Shop** NPC.
