<div align="center">

# ox_lib

A comprehensive FiveM development library that streamlines resource creation through shared utilities, UI components, and common framework abstractions.

[![](https://img.shields.io/github/downloads/overextended/ox_lib/total?style=for-the-badge&logo=github)](https://github.com/overextended/ox_lib/releases/latest/download/ox_lib.zip)
[![](https://img.shields.io/github/downloads/overextended/ox_lib/latest/total?style=for-the-badge&logo=github)](https://github.com/overextended/ox_lib/releases/latest/download/ox_lib.zip)
[![](https://img.shields.io/github/v/release/overextended/ox_lib?style=for-the-badge&logo=github)](https://github.com/overextended/ox_lib/releases/latest/)\
[![](https://badges.5metrics.dev/ox_lib/serverRank.svg?style=for-the-badge)](https://5metrics.dev/resource/ox_lib)
[![](https://badges.5metrics.dev/ox_lib/servers.svg?style=for-the-badge)](https://5metrics.dev/resource/ox_lib)
[![](https://badges.5metrics.dev/ox_lib/players.svg?style=for-the-badge)](https://5metrics.dev/resource/ox_lib)

For guidelines to contributing to the project, and to see our Contributor License Agreement, see [CONTRIBUTING.md](./CONTRIBUTING.md)\
For additional legal notices, refer to [NOTICE.md](./NOTICE.md).

</div>

## Apex Edition: installation

1. **Replace, never duplicate.** Delete every other `ox_lib` folder inside `resources/` first. The Qbox and QBCore txAdmin recipes already install one (usually in `resources/[ox]/`). With two folders of the same name, FXServer silently runs only one of them.
2. Copy this whole `ox_lib` folder in. `web/build/` is the compiled UI and must be there.
3. Start it before your framework and every script that uses it:

```cfg
ensure oxmysql
ensure ox_lib
ensure qbx_core      # or qb-core / es_extended
ensure ox_target
ensure ox_inventory
```

4. The server must use a license key from the Cfx.re account that bought this asset. The `.fxap` file in the folder is how the server checks the purchase, so keep it.

## Commands

| Command | What it does |
|---|---|
| `/oxlibsettings` or `/oxlib` | Opens the interface settings: theme, colours, notification position and sound. Admins can also apply a theme to every player. |
| `/oxlibdemo` | Shows each ox_lib interface once, with sample data. |
| `/oxlibtest` or `/oxtest` | Runs every interface with all its options and styles. `/oxlibtest list` lists the sections, `/oxlibtest notify` runs one of them, `/oxlibtest stop` stops. |
| `/ox_lib` | The original ox_lib settings: notification position and sound, and the language. |

Theme admins are players with any of these aces: `ox_lib.themeadmin`, `command`, `group.admin`, `qbcore.admin`, `txadmin.everything`, or the Qbox/QBCore `admin`/`god` permission, or an ESX `admin`/`superadmin` group. To grant it on its own: `add_ace group.admin ox_lib.themeadmin allow`.

## 📚 Documentation

https://overextended.dev/ox_lib

## 💾 Download

This edition is downloaded from [portal.cfx.re](https://portal.cfx.re) (Granted Assets). Do not replace it with the upstream release zip: that removes the Apex UI.

## 📦 npm package

https://www.npmjs.com/package/@overextended/ox_lib

## 🖥️ Lua Language Server

- Install [Lua Language Server](https://luals.github.io/#install) to ease development with annotations, type checking, diagnostics, and more.
- Download [fivem-lls-addon](https://github.com/overextended/fivem-lls-addon) to add support for native declarations and other platform-specific functionality.
