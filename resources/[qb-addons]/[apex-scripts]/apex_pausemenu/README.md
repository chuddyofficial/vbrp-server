# Apex Pause Menu (`apex_pausemenu`)

By **Apex Scriptz** — a premium, drop-in replacement for the default GTA V
pause menu, built as a clean cinematic NUI dashboard. Player & server info,
socials, project news, an in-menu launcher for the GTA map + game settings,
server rules, unlimited custom info pages, a 3D keybinds manager, and a
permission-gated admin editor suite.

Compatible with **ESX Legacy**, **QBCore**, and **QBox** (auto-detected at
runtime), with a standalone fallback so the menu still opens on a bare server.

---

## Highlights

- **Replaces the default pause menu** — opens on the pause/ESC key and on `/pausemenu`.
- **Cinematic, premium UI** — full-bleed design over the blurred world, ambient
  brand aurora + drifting particles, mouse parallax, count-up stats, a smooth
  staggered entrance, and native GTA **UI sounds** (open/close/navigate/hover).
- **Native character headshot** — the player's real in-game face in the profile
  card (`RegisterPedheadshot` → `nui-img`, like apex_bossmenu). No camera, no
  zoom, no external service.
- **Player & server info** — name, server ID, copyable CID, job, gang, cash,
  bank, playtime, online/max players, plus the live in-game **clock & location**.
  Every element is individually toggleable.
- **Pages carousel** — auto-rotating page summaries on the home screen (pauses
  on hover) with a "See more" that opens the full page.
- **Socials** — Discord / TikTok / YouTube / Instagram / Store (add/remove any).
- **Project News** — cyclable announcements with rich text, optional image and
  GPS waypoint.
- **Map & Game Settings launchers** — jump straight into the native GTA frontends.
- **Server Rules** — collapsible rule points with subpoints and rich-text bodies.
- **Custom Pages** — unlimited info pages with icons, rich text, inline images,
  and an optional "Set GPS" waypoint.
- **3D Keybinds Manager** — a tactile 3D keyboard you click to assign keys, with
  bound/in-use highlighting and duplicate-key protection, plus live key capture.
- **Admin Editor Suite** — rich-text editor (bold/italic/underline, lists, links,
  images), edit ⇄ preview, drag-to-reorder, and a SAVE bar. Fully
  permission-gated and server-validated.
- **UI Settings** — dark/light theme, accent-colour picker (custom hex), and a
  language selector. Player choices are saved locally (per player).
- **Localization** — English, Portuguese, Spanish, French, German (EN is the
  master/fallback). Add your own easily.
- **Branding** — configurable wordmark + logo image (URL or local file).

---

## Requirements

| Resource | Required | Notes |
| --- | --- | --- |
| **oxmysql** | ✅ Yes | Stores rules / pages / keybinds / announcements. |
| ESX Legacy / QBCore / QBox | ⚙️ One (auto-detected) | Standalone fallback works without any. |
| ox_lib / apex_notify / okok / mythic | Optional | Auto-detected for notifications; built-in NUI toast otherwise. |

No `screenshot-basic` is needed — the profile photo uses the native GTA headshot.

---

## Installation

1. Drop the `apex_pausemenu` folder into your `resources/` directory
   (e.g. `resources/[apex]/apex_pausemenu`).
2. Add it to your `server.cfg` **after** oxmysql and your framework:
   ```cfg
   ensure oxmysql
   ensure es_extended      # or qb-core / qbx_core
   ensure apex_pausemenu
   ```
3. (Optional) Import `install.sql` — **not required**, the table is created
   automatically on first start.
4. (Optional) Grant the admin permission so staff can edit content — see
   **Admin Access** below.
5. Restart the server. The menu opens with the pause/ESC key or `/pausemenu`.

---

## Configuration

All settings live in `shared/config.lua` (open source — edit freely). Highlights:

| Key | Purpose |
| --- | --- |
| `Config.brand.name` | Wordmark text (last word is accented). Default `'Apex Roleplay'`. |
| `Config.brand.logo` | Header logo — a URL, an `nui://` path, or a local file (e.g. `'logo.png'`). |
| `Config.brand.tagline` | Small blurb under the profile name. |
| `Config.theme` | Colour tokens forwarded to the NUI (brand accent + status colours). |
| `Config.currency` | `symbol` + `position` (`'before'`/`'after'`) for cash/bank formatting. |
| `Config.maxPlayers` | Displayed max; `0` = auto from `sv_maxClients`. |
| `Config.openCommand` | Key-mapping command for the open key (default `'+esc'` → ESCAPE). |
| `Config.escGuard` | ESC guard — stops the menu opening on the same press that closed another UI. |
| `Config.features` | Per-element toggles, honoured by both the NUI and the server. |
| `Config.socials` | The sidebar social buttons (add/remove freely). |
| `Config.navExtra` | Optional custom nav buttons (`command` or `url` actions). |
| `Config.sounds` | Native UI sounds (open/close/nav/hover). `enabled = false` to mute. |
| `Config.mapAnim` | Optional map-holding emote (off by default via `features.mapAnimation`). |
| `Config.defaults` | Seed rules / pages / keybinds / announcements used until an admin saves. |
| `Config.locale` | Default + fallback language (`'en' | 'pt' | 'es' | 'fr' | 'de'`). |
| `Config.framework` | `'auto'` (recommended) or force `'esx' | 'qb' | 'qbx'`. |

Players can override the **theme**, **accent colour**, and **language** locally
from the UI Settings panel; those preferences are stored in the browser's
`localStorage` (`apex_pausemenu:settings`) and do not affect other players.

### Rebinding the open key

The open key is registered through FiveM's key-mapping system, so each player
can rebind it under **Settings → Key Bindings → FiveM** in-game. Change
`Config.openCommand` only if you need a different mapping name.

### The ESC guard (closing another menu must not open this one)

ESC opens this menu **exactly when it would have opened GTA's own pause menu**.
Every script that uses ESC for its own menu has to keep GTA's pause menu shut
while that menu is open, and it does so by blocking the pause key: NativeUI,
RageUI, vMenu, rpemotes, phones, inventories, scripted cameras… With
`Config.escGuard.letGameDecide = true` (the default) the pause menu lets GTA
decide: if GTA would open its pause menu, nobody else claimed the press, and
this menu opens in its place; if another script blocked the key, nothing opens.
That works for menus this resource has never heard of, with nothing to list.

On top of that, ESC is ignored outright while another NUI has focus, while the
native GTA frontend (map/settings) is up, during a warning message or a player
switch, while an ESX menu is open (`blockEsxMenus`), and while any
`Config.escGuard.blockStates` flag is set on `LocalPlayer.state` (defaults to
ox_inventory's `invOpen`). After any of those end, the key must be fully
released and `Config.escGuard.graceMs` (default `350`) must elapse before it
counts again, so the ESC that closed an inventory never reopens anything.

If one of your own resources uses ESC without taking NUI focus, the clean fix
is to block the pause key while its menu is open, which also keeps GTA's menu
shut without this resource:

```lua
DisableControlAction(0, 200, true)   -- every frame while your menu is open
```

or call this right before it hands the key back:

```lua
exports['apex_pausemenu']:SuppressPauseKey(500)   -- ms; optional, defaults to graceMs
```

If some script on your server blocks the pause key **all the time**, ESC will
never open this menu; set `letGameDecide = false` to go back to the old
behaviour (ESC always opens it, even over other menus).

Debugging: set `Config.debug = true` and the client console prints the reason
each time a pause-key press is ignored, or call
`exports['apex_pausemenu']:IsPauseKeyBlocked()` to read the current state.
"another NUI has focus" on every press means a resource is leaving NUI focus
on; "another script blocked GTA's pause key" on every press means a script
blocks the key permanently (see above).

---

## Admin Access

Admin Mode (the in-menu editors for rules, pages, keybinds, and announcements)
is gated **server-side**. A player is treated as an admin if **any** of:

1. They hold the ACE permission `Config.adminAce` (default `apex_pausemenu.admin`), **or**
2. Their framework group is in `Config.adminGroups` (default `{ 'admin', 'superadmin', 'god' }`), **or**
3. Their current job is in `Config.adminJobs` (default `{ 'staff' }`).

### Granting the ACE (recommended)

```cfg
# Give everyone in the "admin" principal the editor permission
add_ace group.admin apex_pausemenu.admin allow

# ...or grant a specific player by identifier
add_principal identifier.fivem:1234567 group.admin
add_ace identifier.fivem:1234567 apex_pausemenu.admin allow
```

Run `refresh` in the server console (or restart) after editing. The server
re-validates permissions on every save, so a non-admin cannot persist changes
even if they spoof the UI. Only admins ever see the floating **ADMIN MODE**
button.

---

## Persistence (database)

Editable content is stored via **oxmysql** in one table, `apex_pausemenu_data`
(one JSON row per collection):

| Data | Row id (`apex_pausemenu_data.id`) |
| --- | --- |
| Rules | `rules` |
| Pages | `pages` |
| Keybinds | `keybinds` |
| Announcements | `announcements` |

The table is **auto-created on first start** (the bundled `install.sql` is
optional/reference). If a row is missing or empty, the matching
`Config.defaults.*` table seeds it — so the menu is never empty out of the box.
To reset a collection, delete its row (or `TRUNCATE apex_pausemenu_data`) and
restart the resource.

---

## Localization

Locale tables live in `shared/locales/` (`en`, `pt`, `es`, `fr`, `de`). English
is the master and fallback — any key missing from another language falls back to
the English string. Add a new language by dropping a `shared/locales/<code>.lua`
file (same keys as `en.lua`) and listing it in `fxmanifest.lua`.

---

## Open source & escrow

Everything in `shared/`, `html/`, `client/`, and `server/` is listed in
`escrow_ignore`, so the config, framework bridge, locales, the entire NUI, and
all Lua stay **open and editable** even in an escrowed build.

## Support

Issues and feature requests: the Apex Scriptz Discord (set your own links in
`Config.socials`).
