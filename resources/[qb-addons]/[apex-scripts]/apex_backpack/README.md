# 🎒 Apex Backpack

Tactical **backpacks & wallet** for FiveM with **PIN padlocks** and a **biometric
fingerprint lock** — built on a clean inventory-agnostic core. Backpacks show on
the player's back as a **3D prop or a clothing component**, sell from an in-world
**shop NPC**, and every container is a real, persistent stash.

> Verified on **ox_inventory**. Ships with ready-to-use adapters for
> **qb · ps · lj · qs · tgiann · codem · origen** inventories (`shared/inventory.lua`).
> On every inventory except ox, the items are registered as usable through the
> framework (QBCore / QBox / ESX) automatically.

---

## ✨ Features

- **5 backpack tiers** — Scout (12) · Ranger (24) · Raider (36) · Nomad (42) · Operator (60 slots), escalating weight & price.
- **Custom NUI locks** — a PIN padlock keypad and a biometric scanner whose
  fingerprint **fills up as it scans** (green = granted, red = denied).
- **Per-tier visuals** — each backpack shows on your back as a **prop** (3D object)
  or as **clothing** (ped component slot 5), configurable per tier.
- **Wallet** — a whitelist-only container (cash & documents only).
- **In-world shop** — NPC + blip, supports **multiple shop locations**, `[E]` prompt or `ox_target`.
  Inventories without a shop API (origen) get a built-in buy menu (`Config.Store.accounts`).
- **Anti-dupe rules** — anti-nesting, one-backpack-only (toggle), server-side lock gate (ox hooks).
- **Configurable notifications** — `ox` / `qb` / `esx` / `custom` provider, plus an override hook.
- **5 locales** — English, Português, Español, Français, Deutsch (missing keys fall back to English).
- **Open-source** config, framework layer, integrations, inventory layer, locales and the whole NUI.

---

## 📦 Dependencies

| Resource | Status | Why |
|---|---|---|
| `ox_lib` | **Required** | UI, callbacks, context menus |
| `oxmysql` | **Required** | Lock persistence |
| An inventory | **Required** | `ox_inventory` (verified) · qb / ps / lj / qs / tgiann / codem / origen |
| `ox_target` | Optional | Only if a shop uses `useTarget = true` |
| `es_extended` / `qb-core` / `qbx_core` | One of (optional) | Framework auto-detected; works standalone too |

---

## 🚀 Installation

1. **Extract** `apex_backpack` into your `resources/` folder (e.g. `resources/[RecordKit]/apex_backpack`).
2. **Add the items** to your inventory and copy the images — see [`installation/items.md`](installation/items.md).
3. **Database** — the `apex_backpacks` table auto-creates on first start via oxmysql. A reference schema is in `[SQL]/apex_backpack.sql` (you do **not** need to run it manually).
4. **server.cfg** — start it after your framework, oxmysql and inventory:
   ```cfg
   ensure oxmysql
   ensure ox_lib
   ensure ox_inventory          # or your inventory
   ensure es_extended           # or qb-core / qbx_core (optional)
   ensure apex_backpack
   ```
5. **Configure** — open `shared/config.lua`, set the shop location(s), tiers, prices and visuals. Restart.

---

## ⚙️ Configuration (open-source)

Everything lives in `shared/config.lua`:

- `Config.Inventory` — `'auto'` or force `ox` / `qb` / `ps` / `lj` / `qs` / `tgiann` / `codem` / `origen`.
- `Config.notify.provider` — `'auto'` / `'ox'` / `'qb'` / `'esx'` / `'custom'`.
- `Config.Backpacks` — tiers: slots, weight, price, `canLock`, optional `whitelist`/`blacklist`, and `visual = { type = 'prop' | 'clothing', ... }`.
- `Config.Wallet` — whitelist-only container.
- `Config.Store` — one config, **many shop locations** (`locations = { ... }`), shared ped/blip/interaction defaults with per-location overrides.
- `Config.Lock` — PIN length, max attempts, scan time, lock item names.
- `Config.OneBackpackOnly`, `Config.PreventNesting`, `Config.PreventStashingContainers` — anti-dupe rules.

The inventory layer (`shared/inventory.lua`), the framework layer
(`shared/framework.lua`), the integrations layer (`shared/integrations.lua`), the
locales and the entire `build/html` NUI are **open-source and editable forever**.

---

## 🔌 Item-use exports (client)

| Export | Used by |
|---|---|
| `apex_backpack.openContainer` | every backpack tier + the wallet |
| `apex_backpack.usePadlock` | the `apex_padlock` item |
| `apex_backpack.useFingerprint` | the `apex_fingerprint` item |

Custom notification routing:

```lua
-- client: take over notifications entirely (any resource)
function Integrations.OnNotify(message, ntype, opts)
    exports['myNotify']:Send(ntype, message)
    return true -- skip the built-in
end
```

---

## 🧰 Troubleshooting

**The backpack menu shows but its storage does not open.** Since 2.0.4 the
player always gets a message when an open fails, and both consoles say why:

- server: `Container not opened: <reason>` (`not_owner`, `locked`, `busy`, `open_failed`);
- client (F8): `container <serial> did not open (inventory: <name>, reason: <reason>)`.

On origen the server opens the stash first; if no inventory shows up within
1.5 s the client opens it with origen's `openInventory` export (F8 prints
`opening it from the client`). On qb-inventory 2.x only the server can open
stashes; `busy` there means the player's inventory is flagged as in use
(e.g. handcuffed). The start-up line `Inventory adapter: <name>` must match
your inventory; force it with `Config.Inventory` if it does not.

---

## 📝 Changelog

- **2.0.4** — The backpack storage opens again on origen_inventory and on
  qb-inventory 2.x. On origen the client opens the stash when the server's
  open does not show up, and the hooks read origen's slot numbers (a hook
  error could block item moves). On qb-inventory 2.x the server opens the
  stash, because the old client event is gone. The serial is saved on the
  used slot, and items are read from PlayerData, which fixes the padlock
  saying "not carrying a backpack". Old qb builds get the real stash size.
  A failed open now tells the player and logs why. A correct PIN keeps the
  backpack openable for 10 seconds.
- **2.0.3** — origen_inventory: own adapter (it no longer gets mistaken for
  ox_inventory when origen provides it), stashes open from the server,
  built-in shop menu. Usable items are registered automatically on every
  non-ox inventory, which fixes "You are not carrying a backpack" and items
  that did nothing when used.

---

## 🌍 Locales

Set `Config.locale = 'en' | 'pt' | 'es' | 'fr' | 'de'`. Add your own by dropping a
`build/locales/xx.lua` file. Any missing key falls back to English.

---

## 🛟 Support

Need help, a preview, or custom integration? Join the **Apex Scriptz Discord**.

© Apex Scriptz — All rights reserved.
