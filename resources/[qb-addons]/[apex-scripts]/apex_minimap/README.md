# Apex Minimap Studio: `apex_minimap`

Design the GTA V minimap **in-game**: paint over the real map atlas, drop zone
highlights, text and logos, restyle everything with one-click themes, and
export a **ready-to-ensure minimap resource** at the base map's native
resolution. There is no live/in-game preview: the new map shows up once the
exported resource is installed and the server is restarted. The studio walks
you through it after every export.

Built on the **Apex UI design system**: unhued neutrals with a single blue
accent that only ever means *state*, solid surfaces with inner light and
two-layer shadows, elevated buttons over recessed inputs, self-hosted Geist +
Geist Mono, and not one `backdrop-filter` anywhere (CEF composites it as
opaque black over a transparent NUI page). Paced latent-event transport
(confirmed pieces at a speed that follows the connection), zero database.

---

## Install

1. Drop `apex_minimap` into `resources/`.
2. `server.cfg`:
   ```cfg
   ensure apex_minimap
   add_ace group.admin apex.minimap allow
   add_principal identifier.license:YOUR_LICENSE group.admin
   ```
3. In game: `/minimapstudio` (configurable in `shared/config.lua`).

No database. Projects persist to JSON files in `data/`.

### Updating

Replace the whole `apex_minimap` folder with the new one, then put back your
own `shared/config.lua` and your `data/` folder (that is where the saved
projects live). Settings added in a newer version simply use their defaults
in an older config.

> 2.0.1 needed its new `shared/utils.lua`: a server that kept its old `shared/`
> folder got `callback error: project:load ... attempt to call a nil value
> (field 'SendLarge')` and could not open or save projects. Since 2.0.2 the
> transfer code no longer depends on anything in `shared/`, and
> `shared/utils.lua` is back to the 2.0.0 file.

## Access: five methods, and they add up

Everything lives in `shared/config.lua` > `Config.access`, and is checked
**server-side every time**: opening the studio, saving, exporting, every
blob transfer. The client is never trusted.

| # | Method | Gives access to | Default |
|---|---|---|---|
| 1 | `everyone` | anyone at all | off |
| 2 | `ace` | whoever holds the ace permission | **on** |
| 3 | `groups` | a framework role (admin, god, owner…) | off |
| 4 | `jobs` | a job, from a minimum grade | off |
| 5 | `identifiers` | a hand-picked list | off |

Each has its own switch and you can turn on as many as you like: someone
gets in as soon as the **first enabled method** says yes, so enabling one
never takes access away from anyone who already had it. All five work the
same on ESX Legacy, QBCore, QBox and standalone. The framework is only
consulted by `groups` and `jobs`, and `groups` also falls back to plain
aces, so it works with no framework at all.

> ⚠ An `add_ace` in `server.cfg` only takes effect when the cfg is read,
> i.e. at server **startup**: restarting the resource is not enough. This
> is by far the most common cause of "I'm admin and it says no access".
> To apply it right now, paste the two lines into the server console.

> ⚠ The `license:` prefix is not written twice.
> `add_principal identifier.license:c14af5… group.admin` is the correct
> line; `identifier.license:license:c14af5…` matches nobody.

**Locked out?** Run `/minimapstudio_access` in game. The server console
then prints every method with its verdict for you (`PASS` / `no`) and why,
plus all of your identifiers ready to paste into `identifiers.list`. Any
player can run it. It only reports about themselves. From the server
console: `minimapstudio_access <server id>`.

Configs written for the old `mode = 'ace' | 'jobs' | 'everyone'` format
keep working: they are **translated**, not ignored (`frameworkAdmin` turns
on `groups`, `aceOnly` turns off `acceptOwnerAces`, and so on). 35
automated cases cover the five methods across the three frameworks,
standalone, and every legacy form.

## What's in the studio

| Area | What it does |
| --- | --- |
| **Base maps** | Pick the starting map from the left rail (**Original, Color, Past Gen, Realistic, Realistic Dawn, Satellite**) each with its style-matched Cayo Perico island. Switching keeps your edits on top |
| **Atlas canvas** | The full map (6 tiles) with pan/zoom, tile boundaries, pixel grid and world-coordinate readout |
| **Tools** | Brush (normal/marker), eraser, flood fill, eyedropper, zone highlights (with labels), text (10 fonts), shapes (rect/ellipse/line/arrow), image/logo import (file, drag-drop or Ctrl+V) |
| **Themes** | One-click restyles (Noir, Midnight, Blueprint, Vintage, Emerald, Inferno, Toner) plus hue/saturation/brightness/contrast/tint fine-tuning |
| **Postals** | Draw postal codes on the map (import OCRP/Oulsen JSON/CSV, or auto-generate a grid), full text styling (font, size, outline, shadow, opacity) with per-code overrides, and an optional in-game `/gps` script bundled into the export |
| **Layers** | Every text/shape/zone/image is a movable, editable layer with visibility, lock, duplicate and reorder |
| **Colour picker** | The studio's own picker everywhere (FiveM's CEF has no working `<input type=color>`): saturation/hue, hex, an eyedropper that samples the map, recent colours, colours already in the map |
| **Layer styles** | Text: letter spacing, italic, outline width, shadow/glow, background box or pill. Zones: hatched/cross/dotted patterns, border colour/width/style, label font/size. Shapes: dashed/dotted, rounded corners, fill opacity, double-headed arrows. Images: rounded corners |
| **Colour changes** | Themes tab: turn any colour of the base map into another (the sea, the land, the roads) with an adjustable reach. The export applies exactly the same maths to the native tiles |
| **My looks** | Save the current theme + tint + colour changes under a name, per player, for any project |
| **Radar preview** | A GTA-style radar window over the canvas (square or round, 200-1800 m) that follows the mouse or stays pinned |
| **Projects** | Save/load/rename/delete named projects with thumbnails (each remembers its base map), per player; asks before replacing unsaved work; autosave + recovery |
| **Export** | Stages the tiles; `tools/make_ytd.bat` builds a complete standalone minimap resource (with the Cayo `.gfx`, road-hiding `.ydd` files, and the `/gps` postals script if enabled). After every export the studio shows the install steps, ending with the server restart |
| **Appearance** | `/minimapstudiosettings` (or the sliders icon in the rail). Presets, accent/canvas/text with a live WCAG contrast readout, corner radius, glow, edge veil, animations, dock side, import/export theme codes, and an admin push to every player |

## Where projects are stored (v2)

Projects are written **flat** into `data/` (`data/project_<id>.json` +
`data/projects_index.json`): v1 wrote to `data/state/`, a folder that was never
shipped and that `SaveResourceFile` does not create, so saving failed on clean
installs. Every write is read back to prove it happened.

The resource folder is not safe storage: a Keymaster update or a reinstall
re-extracts it. So the index and every project up to 1 MB are **also kept in the
server KVP**, which updates do not touch; loading falls back to it when the file
is gone. Projects with big paint layers live in the file only. Back up `data/`
before updating. Projects saved by v1 in `data/state/` still open.

### Saving on a slow connection (v2.0.1+)

Up to v2.0.0 a save went to the server as **one** latent event at a fixed
1 MB/s. A latent event does not look at the connection, so on a home upload
slower than that a big project flooded the link: the game's own traffic queued
behind it, FiveM dropped the player with *"Timed out after 60 seconds"*, and
the studio said *"The server did not answer the save"*. The autosave sent the
same payload every few minutes, so it happened even without pressing Save.

Every big transfer (save, autosave, export tiles, "Save atlas PNG", opening a
project) now goes **in pieces, each confirmed by the other side**. The speed
follows the connection: it starts low, rises while pieces arrive on time and
drops as soon as they lag. The canvas header shows the save's percentage, and
the only time limit left is 60 s *without progress*. Pressing Save cancels an
autosave that is still uploading, and the autosave no longer re-sends a map
that has not changed. The speeds are `Config.limits.upload*KBps` /
`download*KBps`; the defaults suit any connection.

Export > **In game** sets how the built resource behaves: outdoor radar zoom,
the nearest-postal HUD (position, size, label, number colour), the name of the
`/gps` command and whether blips are short-range. Everything is written into the
generated Lua as plain values you can still edit by hand.

## Base maps

Six base maps ship under `templates/<id>/` (tiles) with their Cayo Perico
`.gfx` matched to each style. The picker is built from
`html/tiles/maps.json`. The realistic/satellite maps are native **4096px**
uncompressed (A8R8G8B8); the studio works at 2048 and the export rebuilds
each tile at its native size automatically. To add or rename maps, drop a
`templates/<id>/` folder and run `node tools/extract_tiles.js` (edit
`MAP_META` there for labels/order). Default map: `Config.defaultMap`.

## The assistant

An in-studio helper: how do I do X, why is nothing happening, how do I
install what I exported. It answers about **this** studio and refuses
everything else, and it is handed a snapshot of what you have open right
now (tool, layers, base map, postals, zoom, unsaved state), which is the
difference between "you have no layer selected" and a generic paragraph.
Its suggestions become buttons that switch tool or open a tab; nothing it
returns can touch your map.

**The key goes in `server/ai_key.lua`.** That file only runs on the
server. `shared/config.lua` is a `shared_script`, i.e. it is downloaded by
every client that joins. A key written there travels inside every copy of
the resource and anyone can read and spend it. `Config.ai.apiKey` and the
`apex_minimap_ai_key` convar are both still accepted (as are the
apex_mapbuilder / apex_clothing keys), but the server-only file is the one
to use. A free Gemini key: https://aistudio.google.com/apikey

Everything else lives in `Config.ai`: provider (gemini / openai / custom),
model, timeout and the per-player rate limits. Test the whole chain from
the server console with `apexmm_ai_test how do I add text`.

## Sharpness

The editor works at 1024 px per tile so the whole atlas plus paint layers
fit in what CEF can hold. What you see is picked by the real pixel density
of your screen (zoom × Windows scaling), so the image is never stretched:

| Badge | Source | When |
|---|---|---|
| **1K** | working atlas (or its half/quarter copies) | zoomed out |
| **2K** | `html/tiles/<map>/minimap_r_c.png`, 2048 per tile | from about 1:1 |
| **4K** | `html/tiles/<map>/hd/minimap_r_c.png`, the native 4096 | close up, if installed |

Only the tiles on screen are loaded, with the theme and colour changes
applied, and they are released again when you zoom out (at most six 2K
and four 4K tiles in memory).

The 4K level ships for the **Original** map. To add it to other maps run
**`tools/make_hd_tiles.bat`** (or `node tools/extract_tiles.js --hd color satellite`,
`--hd all`, `--hd-remove all`) and restart the resource. Every player
downloads these files once (about 30 MB for Original, more for the
satellite styles), so only add the maps you actually edit. The export is
not affected: it always builds from the native templates.

## World bounds (why postals used to be off)

`Config.worldBounds` is what turns a world coordinate into a map pixel, so
it decides where postal codes land, where a blip you place ends up in game,
and which area a map extension covers. It used to hold a guess
(8440 × 12440 world units) that squeezed the map ~6% in X and ~8% in Y:
postals ended up roughly 125 px off.

The values shipped now were **measured**: a minimap generated by
fivem-tools bakes the postal numbers into its tiles, so the numbers are
ground truth. Reading 11 codes spread across the atlas and least-squares
fitting an isotropic (square-pixel) mapping gives a maximum residual of
**1.1 px** in edit space. Only change them if you have a better measurement.

## Postals & the /gps script

Open the **Postals** tab, then **Import** a postal set (JSON `[{code,x,y}]`
or CSV `code,x,y`: OCRP / Oulsen exports work) or hit **Grid** to generate
one. Toggle **Show postal codes** to draw them on the map (they bake into the
export), and keep **Bundle /gps script** on to ship a `postals.lua` in the
exported resource: it shows the nearest postal on the HUD and adds `/gps`
(no args = nearest; `/gps <code>` = waypoint). Style everything (font, size,
outline, shadow, opacity) and override a single postal by its code.

## Working on the canvas

The canvas behaves like an image editor, not like a form:

- **Text is typed where it lands.** Pick the text tool, click the map and
  type: the caret blinks on the map, the letters appear in the final font
  and size. `Enter` finishes,
  `Esc` throws it away, an empty label is discarded instead of leaving a dead
  layer behind. Double-click any label (on the map or in the layer list) to
  edit it again; `Enter`/`F2` edits the selected one.
- **A real transform box:** 8 handles plus a rotation handle, all rotation
  aware. `Shift` keeps the proportions, `Alt` scales from the centre,
  `Shift` while rotating snaps to 15°. Scaling a label scales its font size
  and keeps the opposite corner nailed down.
- **Snapping with guides** to the atlas edges, the centre, the tile seams and
  the other layers' edges/centres: hold `Ctrl` to ignore it. `Shift` while
  moving keeps a straight line, `Alt` while moving duplicates.
- **Selection you can predict:** the hit test follows the actual shape (a
  polygon zone ignores clicks inside its box but outside the shape; a line
  only answers near the stroke), what is under the cursor lights up before
  you click, the cursor tells you what the next click does, and `Alt`+click
  reaches whatever is underneath. `Esc` drops the selection (and only closes
  the studio when nothing is selected).
- **Everything is live:** inspector fields write on every keystroke (one undo
  entry per pause, not per letter), sliders redraw as they move, and the
  layer list stops rebuilding itself every time you select something.

## Map extensions (add-on maps like Roxwood)

GTA fences the player inside a fixed square. An add-on map built outside it
shows up on the minimap but the player walks into an invisible wall on the
way there: `ExtendWorldBoundaryForPlayer` is the native that moves the fence.

Open the **Extensions** tab, hit **Draw the area on the map** and drag over
the region the add-on covers (or type the world coordinates). The area is
kept in world coordinates, drawn over the atlas while you design so you can
paint the add-on exactly where it sits, and saved with the project.

The package export then ships an **`extensions.lua`** inside the generated
resource: one `ExtendWorldBoundaryForPlayer` call per corner of each area,
re-applied on `playerSpawned` (a fresh spawn resets the fence) and undone
with `ResetWorldBoundaryForPlayer` when the resource stops.

## Appearance (theme engine)

The studio derives its **whole palette from three colours**: accent, canvas
and text. The accent ramp is generated in HSL (mixing with white/black muddies
the hue), the ink on top of the accent is picked by real WCAG contrast (a made
up luminance threshold puts black text on Apex blue, which is unreadable), and
the surface/line/text stack is interpolated from the canvas at fixed
fractions. Any accent therefore works, not just blue.

- Open it with **`/minimapstudiosettings`** or the sliders icon in the left rail.
- Tabs: **Themes** (presets + your saved looks + import/export theme codes),
  **Colors** (accent/canvas/text with a live AAA/AA/LOW readout and the derived
  ramp), **Interface** (radius, glow, edge veil, animations), **Layout** (dock
  side), **Server** (push one look to everyone).
- Per-player themes persist in a **KVP**; the server-wide theme lives in
  `GlobalState` + `data/theme.json` and **wins until it is cleared**.
- Pushing a server theme needs the ace `apex_minimap.themeadmin`:
  ```cfg
  add_ace group.admin apex_minimap.themeadmin allow
  ```
- The starting point is `Config.theme` in `shared/config.lua`, which is also
  what the **Defaults** button restores.

## Export quality (resource size)

The **Quality** control in the Export tab decides which template each tile is
rebuilt into: and that is what dictates the size of the finished resource:

| | Tiles | Per tile | Six tiles + sea copies |
| --- | --- | --- | --- |
| **Full** | native composite: the base map's own template, at that map's native size and format | 0.5-34 MB | ~6-400 MB |
| **Light** | 2048, DXT5 compressed (`templates/_light/`) | ~0.5 MB | **~6 MB** |

**Full quality is a NATIVE COMPOSITE. Zero upscale.** The map itself never
leaves the game. Per tile the studio uploads only an *overlay*: what you drew
(paint, text, zones, postals, images) on a transparent background, rendered
straight at the map's native resolution. `make_ytd` takes the base pixels
**directly from the template `.ytd` itself**, applies your theme to them
pixel-for-pixel, and composites the overlay on top. Nothing is resampled
anywhere: where the overlay is transparent and the theme is neutral, the output
is byte-identical to the original map. The build prints
`Quality: NATIVE COMPOSITE` when this path is active.

> **If your exports used to come out soft, this is why.** Every export used to
> upload the composed design *as well* (25-55 MB of base64 for six tiles) and
> the transport silently drops anything over `Config.limits.maxTransferBytes`
> (24 MB). So the studio dropped the native overlays to squeeze under the cap,
> the build fell back to the small 2048 mould, and the map came out at half
> resolution and DXT-compressed. The cap was the real cause, not the builder.
> Since v1.9.0 the export uploads **one tile per transfer and waits for the
> server to confirm it**, so nothing is ever dropped and nothing is ever
> silently downgraded. A staging slot the export did not fill is truncated to
> zero bytes, so leftovers from an older run can never be mixed in.

**The classic path never stretches a design to fill a bigger template.** Plain
PNGs dropped into `tools/png_in/` by hand (or exports from older versions)
still go through the classic path: `make_ytd` resizes the design into whatever
template it is given and encodes in that template's exact format. Where the
base map's own template is larger than the design, pouring one into the other
would be a plain upscale (soft in game and 16× the VRAM) so the build picks
a template the size of the design instead, and prints why.
`node tools/make_ytd.js --stretch` forces the base map's own template back.

## Export > install > start (step by step)

The studio never changes the map in game by itself. The export is the only
way out, and the new map appears after these steps. The studio shows the same
list (with your resource name and the real folders on your server) in a window
right after every export, and keeps it in the Export tab.

1. **Export.** In the studio: **Export tab > Run Export**. On Full quality a
   native-resolution overlay per tile lands in `tools/png_in/`
   (`overlay_<r>_<c>.png.b64`) plus your theme in `export.json`; on Light, the
   composed tiles themselves (`minimap_<r>_<c>.png.b64`). Tiles go up one at
   a time, so the progress bar is real and a big design cannot outgrow the
   transfer limit.
2. **Build.** On the server machine, double-click **`tools/make_ytd.bat`**
   (needs Node.js). Wait for `Done`.
3. **Copy.** Move `tools/out/<name>/` into your server's `resources/`. It is a
   complete resource (`.ytd` tiles + `sea` variants, blank `.ydd` road-hiders,
   Cayo `.gfx`, `config.lua`, `map.lua`, `fxmanifest.lua`).
4. **server.cfg.** Add `ensure <name>`, below your framework and core
   resources.
5. **One minimap only.** Remove or comment out the `ensure` of any other custom
   minimap pack: two packs replace the same tiles and the wrong one wins.
6. **Restart the whole server** (txAdmin > Restart Server, or stop and start
   FXServer). `ensure <name>` / `restart <name>` on a running server is **not
   enough**: minimap tiles are streamed assets that only load when the server
   starts.
7. **Reconnect.** Every player reconnects. Anyone who still sees the old map
   closes FiveM and clears the cache folder (FiveM Application Data > `data` > 
   `cache`).

The `.ytd` files are built by swapping pixels inside the ORIGINAL tile
templates (`templates/`), so they are valid by construction. No OpenIV, no
CodeWalker.

## Import a minimap you already have

Any custom minimap (one you bought, downloaded or drew yourself) can become
a base map you paint on inside the studio.

**Windows**: drag the folder (or the `.zip`) onto **`tools/import_map.bat`**.
Or copy the files into `tools/map_in/` and double-click it.

**Linux / macOS**: works headless over SSH:

```bash
bash tools/import_map.sh /path/to/the/minimap      # folder, .zip or .png
bash tools/import_map.sh                           # or use tools/map_in/
```

Then `restart apex_minimap` and it is in the Maps rail, badged **MINE**.
The studio's *Use my own map* button at the foot of that rail spells out the
same three steps in game.

It works out what you gave it. You never have to name or convert anything:

| What you drop in | What happens |
| --- | --- |
| A whole resource folder | It digs through `stream/` for the tiles |
| `minimap_<r>_<c>.ytd` (or `minimap_sea_*`) | Decoded straight from the `.ytd` |
| `.dds` tiles | DXT1 / DXT3 / DXT5 or 32-bit |
| `.png` tiles | Used as-is |
| A `.zip` of any of the above | Unpacked in memory |
| ONE big PNG of the whole map | Sliced into the six tiles (the atlas is 2:3, so 4096×6144 is ideal) |

Missing tiles are filled from the stock GTA map rather than left blank, and
the tool tells you which ones. `.rar`/`.7z` need extracting first, and `.jpg`
needs re-saving as `.png`.

If the pack brought real `.ytd` tiles, those become the export template for
that map, so a full-quality export keeps its native size and format.

```bash
node tools/import_map.js --label "Roxwood" --desc "Roxwood County"
node tools/import_map.js --list
node tools/import_map.js --remove roxwood      # only maps you imported
```

## Adding / swapping base maps by hand

1. Drop a new `templates/<id>/` folder holding the `minimap_<r>_<c>.ytd`
   tiles (plus optional `ydd/`, `gfx/`, `minimap_lod_128.ytd`).
2. Run `node tools/extract_tiles.js`: regenerates `html/tiles/<id>/*.png`
   and rewrites `html/tiles/maps.json`. Add a label in `MAP_META` at the top
   of that script. Folders starting with `_` (like `templates/_light`) are
   build assets and are skipped; imported maps are left untouched.
3. Restart the resource. The new map appears in the left rail.

## Config quick reference (`shared/config.lua`)

- `Config.command` / `Config.keybind`: `/minimapstudio`, optional key.
  (`/<command>settings` opens straight into the appearance window.)
- `Config.access`: `ace` (default `apex.minimap`), `jobs` or `everyone`.
- `Config.theme`: starting palette and UI feel (accent, canvas, text, radius,
  glow, veil, animations, dock side). Players can override it per-account.
- `Config.editor.historyMemoryMB`: memory ceiling of the undo history (320).
- `Config.editor.autosaveSeconds`: crash-recovery copy while there are unsaved
  changes (180; 0 = off).
- `Config.export.downloadDir`: where "Save atlas PNG" writes ('' = `data/`).
- `Config.limits.maxTransferBytes`: biggest single save / export tile (24 MB).
- `Config.limits.upload*KBps` / `download*KBps`: start, floor and ceiling of
  the adaptive transfer speed (64/24/768 up, 192/32/1024 down).
- `Config.worldBounds`: world↔pixel mapping for the statusbar readout only.
- `Config.export.seaVariants`: also emit `minimap_sea_*.ytd` (keep on).

## Files

```
apex_minimap/
├─ shared/ locales/          config + utils + en/pt (open source, escrow_ignore)
├─ client/                   apex_lib (bus), main (UI lifecycle)
├─ server/                   apex_lib, main (framework bridge), projects (JSON store), export (staging), theme (server look)
├─ html/                     the NUI studio (Apex UI design system)
│  ├─ css/style.css          every token, component recipe and CEF workaround
│  ├─ js/theme.js            the theme engine (3 colours > whole palette) + settings window
│  ├─ fonts/                 Geist + Geist Mono (self-hosted; CEF has neither)
│  └─ tiles/                 base atlas PNGs (from tools/extract_tiles.js)
├─ templates/                original .ytd/.ydd/.gfx used as export templates
├─ tools/                    extract_tiles.js, make_ytd.js/.bat, png_in/, out/
└─ data/                     projects + theme.json (created at runtime)
```
