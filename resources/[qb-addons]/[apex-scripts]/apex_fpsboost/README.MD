# Apex FPS Boost - FiveM Performance Optimizer

## Description
**Apex FPS Boost** is an advanced client-side performance optimization system for FiveM servers, built with a focus on real-world FPS gains, per-player persistence, and a modern in-game UI panel.

The script gives every player full control over their graphical and world settings without leaving the game, with changes applied instantly via native calls and saved automatically to the database for next login.

The system uses a modern NUI interface powered by JavaScript, matching the design language of the full **Apex Scriptz** suite.

---

# Features

## Graphics Optimization
- Toggle shadows, reflections, particles, grass, post FX, ambient occlusion
- Toggle motion blur, depth of field, tessellation, long shadows
- LOD multiplier slider (0.1 – 2.0)
- Shadow distance slider (100 – 2000 m)
- Render distance slider (500 – 3000 m)
- Distance scaling slider (0.0 – 1.0)

## World Density Control
- Pedestrian density multiplier
- Vehicle density multiplier
- Toggle ambient peds, ambient vehicles, parked vehicles

## Weather & Atmosphere
- Toggle rain, wind, volumetric fog, distant lights

## Preset System
- Ultra, High, Medium, Low, Potato Mode
- One-click apply — all settings updated instantly
- Active preset highlighted in the UI

## Database Persistence
- Settings saved per-player via oxmysql
- Automatically restored on next login
- Session-only mode available (`Config.SaveToDB = false`)

## Built-In Panel
- Live FPS counter in the panel header
- Enable All / Disable All with one click
- Named profile label
- Reset to defaults at any time

## Notification Bridge
- Compatible with `apex_notify`, `okokNotify`, `ox_lib`
- Automatic ESX / QBCore / QBox fallback
- Native GTA V help text as last resort

## Optimized Performance
- Per-frame density multipliers on a dedicated thread
- Lightweight — zero polling outside the optimization thread
- No framework hard dependency (auto-detect at runtime)

## Framework Compatibility
- ESX
- QBCore
- QBox
- Standalone

---

# Usage

## Open the panel (server-side)

```lua
exports['apex_fpsboost']:OpenPanel(source)
```

## Open the panel (client-side)

```lua
exports['apex_fpsboost']:OpenPanel()
```

## Get current player settings (server-side)

```lua
local settings = exports['apex_fpsboost']:GetSettings(source)
-- returns table matching Config.Defaults structure
```

## Get current player settings (client-side)

```lua
local settings = exports['apex_fpsboost']:GetSettings()
```

## Apply settings programmatically (client-side)

```lua
exports['apex_fpsboost']:ApplySettings({
    pedDensity     = 0.0,
    vehicleDensity = 0.0,
    grass          = false,
})
```

---

# Commands

| Command | Description |
|---|---|
| `/fpsboost` | Toggle the FPS Boost panel open/close |

Default keybind: **F6** (configurable in `shared/config.lua`)

---

# Configuration

All options are documented inside `shared/config.lua`.

Key settings:

| Option | Default | Description |
|---|---|---|
| `Config.Locale` | `'pt'` | UI language (`'en'` or `'pt'`) |
| `Config.Command` | `'fpsboost'` | Console command |
| `Config.Keybind` | `'F6'` | Default keybind |
| `Config.NotifyResource` | `'apex_notify'` | Notification bridge |
| `Config.SaveToDB` | `true` | Persist settings to database |
| `Config.UIColors` | — | Panel colour theme |
| `Config.Defaults` | — | Default optimisation values |
| `Config.Presets` | — | One-click preset definitions |

---

# Database

The resource automatically creates the required table on startup:

```sql
CREATE TABLE IF NOT EXISTS `apex_fpsboost_settings` (
    `identifier`  VARCHAR(60)  NOT NULL,
    `settings`    LONGTEXT     NOT NULL,
    `updated_at`  TIMESTAMP    DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`)
);
```

Requires **oxmysql**.

---

# ACE Permissions

```
add_ace group.superadmin apex_fpsboost.admin allow
```

Grants admin access regardless of `Config.AdminGroups`.

---

# Dependencies

| Dependency | Required |
|---|---|
| oxmysql | Yes (if `Config.SaveToDB = true`) |
| apex_notify | No (optional notify bridge) |

---

# Installation

1. Copy `apex_fpsboost` into your resources folder
2. Add `ensure apex_fpsboost` to your `server.cfg`
3. Restart the server — the database table is created automatically
