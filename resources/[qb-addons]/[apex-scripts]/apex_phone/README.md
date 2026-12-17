# Apex Phone (apex_phone) v1.0.0

A full smartphone for FiveM with two complete operating systems in one resource:

- **PearOS 27** (iOS style) on the PearPhone 18 Pro Max and the PearPhone Fold
- **Nova UI 8.5** (Android style) on the NOVA S26 Ultra and the NOVA Fold8

The item a player uses decides which system opens. Apps, account, phone number, messages and calls are shared
between both systems, so a PearPhone player can call, text and video call a NOVA player normally.

Also included: AirBuds and Slate Buds earbuds (3D props on the head), eSIM cards with QR activation and up to 3
lines per phone, an in-world phone shop with a 3D product viewer, an in-game admin panel (`/phoneadmin`) with a
custom job app builder, and the Vera assistant (optional, Google Gemini).

---

## Requirements

| Resource | Required | Notes |
|---|---|---|
| `oxmysql` | **Yes** | The only hard dependency. |
| Framework | Auto | `qbx_core` (QBox), `qb-core` (QBCore) or `es_extended` (ESX), detected at start. Standalone mode is also available (`Config.Framework = 'standalone'`). |
| Voice | Optional | `pma-voice`, `saltychat` or `mumble-voip` for call audio (`Config.Voice = 'auto'`). Only pma-voice has been used in production; the other two follow their public APIs. |
| `ox_inventory` | Optional | Recommended. Items, metadata and the shop use it first. `qb-inventory` and the ESX / QB inventories also work through the framework. |
| `ox_target` | Optional | Phone shop interaction (`Config.Shop.interaction.mode = 'auto'` falls back to a key press). |
| `ox_lib` | Optional | Used for the confirmation dialog of `/phonewipe` when running. |
| `screenshot-basic` | Optional | Only for the Face Key face photo. The Camera app does not need it. |

Optional integrations, detected automatically when started: `qb-houses` (Home app), `qb-weathersync` (Weather app).

## Installation

1. Put the `apex_phone` folder in your `resources` folder.
2. In `server.cfg`, start it **after** `oxmysql`, your framework and your voice resource:
   ```
   ensure oxmysql
   ensure qb-core        # or qbx_core / es_extended
   ensure pma-voice
   ensure apex_phone
   ```
3. Stop any other phone resource (`qb-phone`, `esx_phone`, ...) so two phones do not fight over the same key.
4. **No SQL file is needed.** Every `apex_phone_*` table is created automatically on the first start
   (`CREATE TABLE IF NOT EXISTS` in the server files), and missing columns or indexes are added on later starts.
5. Add the items (see below), then restart the server or run `restart ox_inventory` and `restart apex_phone`.
6. Give your staff the admin permission (see **Admin permission**).

### Inventory items

By default the phone only opens with one of the device items in the inventory (`Config.RequireItem = true`).

- **ox_inventory:** copy every entry of [`inventory_items.lua`](inventory_items.lua) **inside** the `return { ... }`
  of `ox_inventory/data/items.lua`. The item images are served by this resource
  (`nui://apex_phone/inventory_images/<item>.png`), so you do not have to copy any PNG.
- **Other inventories:** create items with the same names (list in [`ITENS_OX_INVENTORY.md`](ITENS_OX_INVENTORY.md))
  and use the PNG files from `inventory_images/` as icons. Usable items are registered through the framework.

Full item guide: [`ITENS_OX_INVENTORY.md`](ITENS_OX_INVENTORY.md).

## Opening the phone

| Input | Action |
|---|---|
| `F1` (`Config.OpenKey`) | Open / close. Opens the first device in the inventory (or the last one used). Players can rebind it in the FiveM key settings. |
| Use a device item | Opens that device (its OS, frame colour and prop). Using the same item again closes it. |
| `Esc` | Close |
| `Config.Command` | Optional chat command to open (empty by default). |
| `Config.VeraKey` | Optional key for the Vera assistant with the phone closed (empty by default). Never use F2 with ox_inventory. |

## Commands

All commands below are admin only (or the server console).

| Command | What it does |
|---|---|
| `/phoneadmin` | In-game admin panel: phone settings, enabled apps, phone shop, custom job apps, webhooks and the change log. Everything saved there is stored in the database and overrides `config.lua`; "Reset" goes back to the config. |
| `/phonegive [id] [item]` | Gives one phone item to a player. |
| `/apexdevices [id]` | Gives every device and both earbuds (`Config.DeviceGrantCommand`, empty disables it). |
| `/phoneopen [id] [app]` | Opens a player's phone, optionally on an app. |
| `/phonenumber [id] [new]` | Shows or changes a player's number. |
| `/phonereset [id]` | Factory resets a player's phone account. |
| `/phonenotify <target> <app> <text>` | Sends a phone notification. |
| `/testnotif [id] [app]` | Sends a test notification. |
| `/phonepos` | Live editor for the phone position in the hand. |
| `/phonewipe` | Wipes **all** phone data of all players. Shows a summary and a 4 digit code; `/phonewipe confirm <code>` runs it. A backup copy of every table (`zbak_apexphone_<date>_*`) is made first unless you add `nobackup`; add `all` to also wipe the admin panel settings. `/phonewipe backups` lists backups, `/phonewipe dropbackup <stamp>` deletes one. Restart `apex_phone` afterwards. |
| `/phoneshowcase seed\|clear\|status` | Fills the server with English demo data (14 fictional people, chats, posts, bills...) for screenshots and videos; `clear` removes exactly what `seed` created. |
| `phoneshop_items` | Server console only: re-checks which shop items exist in the inventory. |

Players can use `/camtest` to print a camera viewfinder diagnostic to the F8 console.

### Admin permission

Admin = the framework admin permission (QBCore `admin`/`god`, QBox `admin`, ESX group `admin`/`superadmin`)
**or** the ACE `apex_phone.admin`, for example in `server.cfg`:

```
add_ace group.admin apex_phone.admin allow
```

## Configuration

| File | What is in it |
|---|---|
| `config.lua` | Everything: framework, keys, scale and position on screen, default language and theme, devices, wallpapers, PIN rules, SIM and eSIM, calls and voice, camera, messages, media limits, maps, services, billing, marketplace, garages, social apps, music library, Eats restaurants, browser, Vera AI, admin panel, custom apps and the phone shop. |
| `config_recado.lua` | Limits of the Recado messenger app (pins, forwards, polls, channels, communities, GIF provider). |
| `shared/admin_schema.lua` | Which settings the admin panel is allowed to change. |
| `client/framework.lua`, `server/framework.lua` | Framework bridge (players, money, jobs, items, notifications). |
| `server/shop_bridge.lua` | Money and item bridge of the phone shop (ox_inventory first). |
| `server/ai_key.lua` | The Gemini API key for Vera (server side only). |
| `locales/*.lua` | In-game texts outside the phone (notifications, chat, command help, key names). |

Useful keys in `config.lua`:

- `Config.Framework = 'auto'`: forces `'qb'`, `'qbx'`, `'esx'` or `'standalone'` if you run more than one.
- `Config.DefaultLanguage = 'en'`: language of new accounts. 15 languages: `en`, `es`, `zh-Hans`, `zh-Hant`, `ja`,
  `fr`, `de`, `ru`, `pt`, `it`, `ko`, `nl`, `tr`, `pl`, `sv`. Each player can change it in Settings.
- `Config.OpenKey`, `Config.Scale`, `Config.Offset`, `Config.AllowWalking`, `Config.BlockWhenDead`.
- `Config.Devices` / `Config.DeviceOrder`: items, props, frame colour and OS of every device.
- `Config.NumberFormat = '555-####'`, `Config.SyncNumberToCharInfo`, `Config.Sim` (eSIM item, lines per phone).
- `Config.Voice = 'auto'`, `Config.CallTimeout`.
- `Config.Shop`: phone shop locations, vendors, blips, categories, products and prices.
- `Config.Music.Library`: songs of the built in music catalogue (YouTube video ids).
- `Config.WelcomeMail` / `Config.BillMail` / `Config.Sim.carrier`: carrier and system mail texts.
- `Config.Debug = false`: set to `true` for extra logs in the server console, F8 and the NUI.

Webhooks for the admin log and the custom job apps are set in `/phoneadmin` (stored in the database, never in the files).

## Vera AI assistant (optional)

Vera Chat uses the Google Gemini API. Without a key the rest of the phone works normally; only the Vera chat
and voice requests fail with a "no key" error. To turn Vera off completely set `Config.AI.enabled = false`.

1. Create a free API key at Google AI Studio (https://aistudio.google.com/app/apikey).
2. Put it in `server.cfg` (recommended, use `set` and never `setr`):
   ```
   set apex_phone_gemini_key "YOUR_KEY_HERE"
   ```
   or in `server/ai_key.lua` (`Config.AI.ApiKey`). The convar wins over the file.
3. Restart `apex_phone`.

Never put the key in `config.lua`: it is a shared script and every player downloads it.
Tune it in `Config.AI` (models, limits per player, voice wake word, `serverName` and `serverInfo`, the text the
assistant knows about your server). The free Gemini tier has a daily request limit; `Config.AI.voice.perDay` is a
server wide cap.

## Exports (short list)

Server:

```lua
exports['apex_phone']:SendMail(citizenidOrNumber, { sender = 'Fleeca', subject = 'Receipt', body = '...' })
exports['apex_phone']:CreateBill(citizenidOrNumber, { senderName = 'LSPD', amount = 350, reason = 'Fine', society = 'police' })
exports['apex_phone']:SendNotification(src, { app = 'bank', title = 'Bank', msg = 'Payment received' })
exports['apex_phone']:SendMessage(fromNumber, toNumber, 'text')
exports['apex_phone']:GetNumber(citizenid) / GetCitizenId(number) / GetSourceByNumber(number)
exports['apex_phone']:OpenApp(src, 'messages') / ClosePhone(src) / IsPhoneOpen(src)
exports['apex_phone']:RegisterApp({ id = 'myapp', name = 'My App', url = 'nui://myres/html/index.html', icon = { label = 'MA', color = '#FF9F0A' } })
exports['apex_phone']:GetFramework()   -- 'qb' | 'qbx' | 'esx' | 'standalone'
```

Client:

```lua
exports['apex_phone']:OpenPhone() / ClosePhone() / IsPhoneOpen() / OpenApp(id)
exports['apex_phone']:GetPhoneNumber() / StartCall('555-1234') / SetWaypoint(x, y, name)
exports['apex_phone']:SendNotification(app, title, msg)
```

Item exports used by the inventory: `apex_phone.useDevice`, `apex_phone.useEarbuds`, `apex_phone.useSlateBuds`,
`apex_phone.useEsim`.

## Troubleshooting

- **The phone does not open:** the player needs one of the device items (`Config.RequireItem = true`). Check the
  item names in your inventory match `Config.Devices`. Give one with `/phonegive`.
- **Old key still opens something else / F1 does nothing:** FiveM stores key binds per command name in each
  player's profile. The key can be changed in Settings > Key Bindings > FiveM.
- **No framework detected (console warning at start):** start `apex_phone` after your framework, or force `Config.Framework`.
- **Database errors on start:** make sure `oxmysql` starts first and the database user can `CREATE` and `ALTER` tables.
- **No call audio:** check `Config.Voice` and that your voice resource starts before `apex_phone`.
- **Props invisible or the client freezes:** do not run another resource that streams the same models
  (`apex_pear18_*`, `apex_s26_*`, `apex_fold_*`, `apex_airpod_*`, `apex_slate_*`, `apex_esim_card`).
- **Map tiles do not load:** the Maps app downloads tiles from the internet (`Config.Map.tileUrl`); GPS and
  waypoints still work offline.
- **Vera does not answer:** set the Gemini key (see above) and check the server console for the API error.
- **Shop item missing:** run `phoneshop_items` in the server console; it lists catalogue items that do not exist
  in the inventory.
- Turn on `Config.Debug = true` and read the server console and F8 for details.

## Known limitations

- Video mode saves a still frame (the NUI cannot record video files).
- Voice messages depend on the FiveM CEF granting microphone access.
- Recado video calls are simulated and messages are not end to end encrypted (they are stored in the database).
- Fonts included in `html/fonts/` are licensed under the SIL Open Font License 1.1 (license files next to them).

(c) Apex Scripts. All rights reserved.
