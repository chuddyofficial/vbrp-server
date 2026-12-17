# Apex Map Builder

Version 3.1.0, "Forge"

An in-game map editor for FiveM. You fly a freecam through the live world, place
props from the full base-game catalogue, arrange them with a real transform
gizmo, repeat them with an array rig, paint them with a scatter brush, light the
result, and then save the map, export it in five formats or publish it as a
complete standalone resource.

The editor is a workstation, not an overlay: a tool rail on the left, a
contextual panel on the right (tool controls, selection inspector, scene
outliner), a status bar with a live world readout, and a command palette that
searches every command and every prop.

The right panel has two densities. It opens in **SIMPLE**, which shows only the
controls needed to do the job, and one switch in the top bar turns on
**ADVANCED**, which shows everything. See *Simple and advanced* below.

Maps are plain JSON files inside the resource. There is no database and no SQL.

---

## Requirements

* A FiveM server on artifact **5104** or newer (declared in `fxmanifest.lua`).
* Nothing else. No framework, no database, no external resource, no internet
  access at runtime, fonts, icons and prop thumbnails all ship with the
  resource.

ESX Legacy, QBCore and QBox are detected automatically and are only ever used to
read a player's job when access mode `jobs` is selected. On any other setting the
editor is fully standalone.

---

## Install

1. Copy the `apex_mapbuilder` folder into your `resources/` directory.
2. Add it to `server.cfg`:

   ```cfg
   ensure apex_mapbuilder
   ```

   If you use job-based access, start it after your framework:

   ```cfg
   ensure es_extended      # or qb-core / qbx_core
   ensure apex_mapbuilder
   ```

3. Grant yourself access (default mode is `ace`):

   ```cfg
   add_ace group.admin apex.mapbuilder allow
   ```

4. Restart the server. The console prints a banner with the active access mode,
   the number of stored maps and prefabs, and the exact `add_ace` line to copy.

The resource writes into its own folder (`data/`, `exports/`), so it must not be
mounted read-only.

---

## Access control

Access is checked **server-side** when the editor opens and again on every save,
duplicate, delete, prefab write and publish. The client is never trusted.

There are **five methods and each one has its own switch**. Turn on as many as
you like: a builder gets in as soon as the first enabled one says yes, so the
methods stack rather than compete, and switching one on can never take access
away from someone who already had it. Out of the box only `ace` is on.

All five behave identically on ESX Legacy, QBCore, QBox and standalone. The
framework is only consulted for `groups` and `jobs`.

| Method | Grants access to | Default |
|---|---|---|
| `everyone` | Anyone at all. Development servers only; the console warns at every boot while it is on. | off |
| `ace` | Anyone holding one of `ace.permissions`. Also accepts the aces every framework and txAdmin template already grants the owner (`command`, `txadmin.everything`, `group.admin`) unless `acceptOwnerAces = false`. | **on** |
| `groups` | A framework rank: ESX `users.group`, QBCore and QBox permissions. Each name is also tried as the aces `<name>`, `group.<name>`, `qbcore.<name>` and `qbx.<name>`, so it works with no framework too. | off |
| `jobs` | A job at or above a minimum grade. Needs a framework. | off |
| `identifiers` | A hand-picked list, matched against every identifier the player carries. Needs neither a framework nor an ace, which makes it the way back in when a server's permission setup is broken. | off |

```lua
Config.access = {
    everyone = { enabled = false },

    ace = {
        enabled = true,
        permissions = { 'apex.mapbuilder' },
        acceptOwnerAces = true,
        ownerAces = { 'command', 'txadmin.everything', 'group.admin' },
    },

    groups = { enabled = false, list = { 'owner', 'god', 'superadmin', 'admin' } },

    jobs = { enabled = false, list = { mapper = 0, police = 3 } },

    identifiers = { enabled = false, list = { 'license:c14af5…', 'discord:1234…' } },

    framework = 'auto',           -- auto | es_extended | qbx_core | qb-core
}
```

Grant the default ace with:

```cfg
add_ace group.admin apex.mapbuilder allow
```

⚠ An `add_ace` typed into `server.cfg` only takes effect when the cfg is exec'd,
which happens at server **start**. Restarting the resource is not enough.

**Locked out? Run `/mapbuilder_access` in game.** The server console then prints
every check, the verdict for each one, and all of your identifiers, ready to
paste into `identifiers.list`. Configs written for 3.0.0 (a single `mode`
string) keep working exactly as they did.

---

## Opening the editor

* Chat command: `/mapbuilder` (rename it with `Config.command`).
* Optional key binding: set `Config.keybind = 'F7'` and players can rebind it in
  the GTA keyboard settings.

Running the command again closes the editor. On close the world clock and
weather are restored, the camera is destroyed and your ped is returned to the
position it was standing in when you opened.

While the editor is open your ped is frozen, invisible and collision-free, and
follows the camera so the world streams in wherever you fly.

---

## The interface

### Top bar

Wordmark, then the map chip (click it for the map browser, it shows the current
map name and a dot when there are unsaved changes), the **SIMPLE | ADVANCED**
mode switch, the object / light / removal counters with the object-pool meter,
undo and redo (hold either one, or click the caret, for the history list),
**SAVE**, **PUBLISH**, import, export, settings, help and exit.

### Tool rail

One click per tool, no hidden menus: Select, Place, Array, Scatter, Light,
Prefab, Erase, Measure. Every rail button shows its letter and its digit
shortcut on hover.

Below the tools sit the option toggles, grid step (opens a popover), surface
snap, magnet snap, gizmo mode, transform space, followed by the camera popover
(focus, top-down, bookmarks, waypoint, coordinates), the environment popover
(time, weather, night preview) and the panel collapse button.

### Right panel

Three stacked groups, numbered in order from the top:

1. **Tool**, the active tool's controls, and one **HOW TO USE** block that names
   the mouse and key actions for that tool. Every number field can be typed into,
   stepped with the arrow keys (×10 with SHIFT) and **scrubbed by dragging its
   label**.
2. **Selection**, transform (position and rotation, world or local space, with a
   delta mode), dimensions, flags (frozen, collision, visible, locked, layer,
   texture variant, LOD distance), batch operations and quick actions. With
   nothing selected it is one short line, not a lesson.
3. **Scene**, the outliner: the object tree with search and multi-select, the
   light list, and in ADVANCED also the layer list and the removed world props.

Each tool is explained once per screen. The status bar carries a phase-aware hint
line that names the next action; the panel does not repeat it.

`TAB` collapses the panel for a clean view.

### Simple and advanced

The switch sits in the top bar, right after the map chip. It is remembered per
player, stored with your other settings (KVP, per machine) and restored the next
time you open the editor, so you set it once. The command palette carries the
same toggle, search for *mode*. Switching is instant: nothing is lost, no
selection is dropped and no panel has to be reopened.

**SIMPLE** is the default. It keeps the controls a build actually needs and hides
the rest:

| Tool | What SIMPLE keeps |
|---|---|
| Select | Snap to grid, the MOVE / ROTATE handle switch, the selection inspector (position, rotation, the four flags) and the quick actions |
| Place | The prop card, where it lands (ground / height / on top) and keep dropping |
| Array | Pattern, how many, spacing with the auto-fit switch, **APPLY** |
| Scatter | The prop palette, area kind, brush size, how dense, **APPLY** |
| Light | Type, colour, brightness, reach, night preview |
| Prefab | The list and save selection |
| Erase | Radius and the erase-all toggle |
| Measure | The readout and clear |

At the bottom of the panel SIMPLE shows **OBJECTS IN THIS MAP**, and **LIGHTS**
once the map has any.

**ADVANCED** adds everything else, exactly as it has always been: grid origin,
angle step and the rest of the snapping block, world / local space, magnet,
align to normal, the world grid, the per-tool ADVANCED disclosures (jitter and
seeds, deltas, cones and animation, slope and water filters, spacing modes,
path and stair geometry), the cursor readouts, the section index badges, and the
**LAYERS**, groups and **REMOVED WORLD PROPS** sections in the outliner.

Nothing is removed in SIMPLE, only hidden: every control listed anywhere in this
document is reachable in ADVANCED, and every keyboard shortcut works in both
modes.

### Status bar

Live cursor world coordinates, distance to the surface, surface material, the
model under the cursor, the active tool with a per-tool hint line, and on the
right the grid step, fly speed, selection count and the UI frame rate.

### Command palette

`CTRL+K` or `SPACE`. Fuzzy-searches every registered command, including the ones
your keyboard has no binding for, and the entire prop catalogue. Picking a prop
arms the place tool with it.

### Prop library drawer

`B`, the Place tool's model card, or the library commands in the palette. It
carries the full catalogue with search, category filter, favourites, recents and
your own collections.

**Browsing never touches the game.** The catalogue is the prop list that ships
with the resource (`html/props.json`), filtered by `IsModelValid`, no vehicles,
no peds, no LOD or SLOD meshes. Nothing is spawn-tested to build it. The
pictures are real photographs of each prop, packed into the sprite atlases that
ship alongside it (`html/atlas.json` + `html/img/atlas/a##.jpg`); a card is a CSS
background offset into an atlas sheet, so a drawer full of them costs the engine
nothing.

Two switches in the drawer head say what browsing costs:

* **WITH PICTURE**, the atlas is also the quality signal: a model that has a
  cell in it is a real, photographable archetype. The chip is on by default and
  keeps the grid to those props, which is what makes the catalogue trustworthy
  without testing anything. The count on the chip is how many props survive it.
  Switch it off to browse every valid model, picture or not; your choice is
  remembered per machine. Favourites, recents and collections always show
  everything.
* **3D PREVIEW**, off by default. With it on, hovering a card *also* spawns the
  real prop rotating in front of the camera. It creates and deletes an object
  per hover, so it is an opt-in: the switch only appears when
  `Config.propPreview.live` is on.

**Hovering a card** paints the same atlas cell large in a preview panel beside
the drawer, the picture, the model name in mono, its category as a quiet chip,
whether it is starred, and what click, star and menu each do. No object is
created to show it.

The eyedropper adopts the model of any prop already in the world, streamed
resources included.

### Context menu

Right-click an object for a menu with its model, place/duplicate/delete, the
frozen / collision / visible / locked flags, layer assignment and the world-prop
eraser. Right-click *and drag* looks around instead.

---

## Tools

Each tool has two default shortcuts: a letter on the rail and a digit. Both are
rebindable.

### Select, `V` / `1`

Picking, marquee selection and direct manipulation through the gizmo.

* **Snapping**, grid step (segmented presets plus a free value), grid origin
  (world or selection), angle step, snap rotation, keep objects on the surface,
  magnet, align to surface normal, draw the world grid at the cursor.
* **Gizmo**, move / rotate, world / local space, outline the selection.
* Dragging a gizmo axis, plane quad or ring moves or rotates the whole selection.
  With **magnet** on, bounding-box faces snap to the prop you drag over.
  **ALT+drag** clones the selection before moving it.

| Input | Action |
|---|---|
| LMB | Pick the prop under the cursor |
| SHIFT+LMB drag | Marquee select |
| CTRL+LMB | Toggle in the selection |
| ALT+drag gizmo | Clone-drag |
| ALT+wheel | Rotate the selection by the angle step |
| CTRL+wheel | Nudge the selection up/down by the grid step |
| Wheel | Fly speed |

### Place, `B` / `2`

Drops single props, or paints a trail while the button is held.

* **Model**, picked from the library or with the eyedropper.
* **Mode**, `SURFACE` (drop on whatever the cursor hits), `FREE` (hold a fixed
  height), `STACK` (stack on top of the hovered prop).
* **Height offset**, **Heading**, **Random heading**, **Random tilt** (± pitch and
  roll), **Drag spacing** (minimum gap while painting), **Keep placing**.

| Input | Action |
|---|---|
| LMB | Drop the prop |
| LMB drag | Paint a trail at the drag spacing |
| Wheel | Rotate the heading (SHIFT+wheel for 1° steps) |
| CTRL+wheel | Height offset / distance |
| X | Stop placing |

### Array, `R` / `3`

Repeats the **whole selection** as a cluster, preserving the relative transforms
inside it. A blue drag handle appears in the world: drag it and the array grows
along the drag, the count coming from length ÷ spacing. The numeric fields mirror
the handle in both directions, and the readout reads `24 × 2.50 m = 60.00 m`.

Modes:

* **Line**, count, spacing or **auto-fit**, padding.
* **Grid**, count X/Y, spacing X/Y or auto-fit, padding, stagger (offsets every
  second row by a fraction of the X spacing).
* **Radial**, count, radius, arc start/end, face the centre.
* **Path**, click a polyline, the points become a Catmull-Rom spline and the
  copies are distributed by even arc length; optional align to the path
  direction.
* **Stair**, steps, rise, run and twist per step (twist builds spiral stairs).

**Auto-fit** is the precision feature: the spacing comes from the selection's own
bounding box plus the padding, so fences, walls and kerbs tile seamlessly.

Shared controls: per-step rotation and offset delta, position and rotation
jitter with a seed (`REROLL` or `SHIFT+R`), drop every copy to the ground, align
every copy to the surface normal. Apply creates one undo entry and one group.

| Input | Action |
|---|---|
| Drag the handle | Grow the array (length, columns, pivot or steps, per mode) |
| Wheel | Count |
| SHIFT+wheel | Spacing / arc / run |
| ALT+wheel | Rows (grid mode) |
| LMB | Add a path point (path mode) |
| DEL | Remove the nearest path point |
| ENTER | Apply |
| ESC / X | Cancel |

### Scatter, `F` / `4`

A painter with a weighted prop palette.

* **Area**, `BRUSH` (hold LMB and paint, ALT+LMB erases), `RECT` (drag),
  `CIRCLE` (drag centre to edge), `POLY` (click corners, drag a handle to move
  one, DEL removes the nearest).
* **Prop palette**, any number of models with relative weights, so 60/30/10
  scatters the first prop six times more often than the last. Add from the
  library or with the eyedropper.
* **Density**, props per 100 m², or an exact spacing, plus a blue-noise minimum
  distance so nothing overlaps.
* **Variation**, rotation mode (random, aligned, radial to the area centre,
  fixed) with a jitter range, Z offset, Z jitter and a seed.
* **Filters**, maximum slope, align to the surface normal, never place on water.

The ghost preview and the live count update as you paint; the panel warns when
the plan hits the per-apply cap. `CLEAR AREA` removes every prop already inside
the current area. Apply creates one undo entry and one group.

| Input | Action |
|---|---|
| LMB | Paint or drag the area |
| ALT+LMB | Erase mode |
| Wheel | Brush radius |
| SHIFT+wheel | Density |
| CTRL+wheel | Spacing |
| ENTER | Apply |
| ESC / X | Cancel |

### Light, `L` / `5`

A real light rig. Lights stay selectable and editable after placement, live.

* **Type**, `POINT` or `SPOT`. A spot is aimed with the rotate gizmo and has an
  inner cone, an outer cone and an edge-hardness slider.
* **Colour**. HSV picker, hex field and a kelvin temperature scale, plus the
  colour presets from the config.
* **Shape**, range, intensity, falloff.
* **Animation**, none, flicker, pulse, strobe or candle, with speed and amount.
* **Rig**, on/off, cast shadows, **night preview** (overrides the clock to 23:00
  clear and restores the world with one click), attach to a placed object (the
  light keeps its offset and follows the prop), detach, duplicate, delete and
  *copy settings to every light in the scene*.

Lights serialize into the map, into every export and into the published resource.

| Input | Action |
|---|---|
| LMB | Place a light |
| LMB on a light handle | Select it and edit it live |
| Wheel | Range |
| SHIFT+wheel | Intensity |
| ALT+drag gizmo | Clone the light |
| SHIFT+N | Toggle the night preview |
| DEL | Delete the selected light |

### Prefab, `P` / `6`

Named clusters of objects, stored on the server and shared by every builder.

* Type a name and save the current selection; the cluster is stored relative to
  its own centroid and heading, so it drops anywhere at any rotation.
* The list shows every prefab with its object count and author, and lets you
  place, rename or delete it.
* Placing arms a ghost preview of the whole cluster.

| Input | Action |
|---|---|
| LMB | Drop the prefab |
| Wheel | Rotate the cluster by the angle step |
| ESC / X | Cancel |

### Erase, `N` / `7`

Removes props that belong to the *world*, not to your map. Objects you placed are
skipped, delete those with the selection instead.

* **Radius**, zero erases only the prop under the cursor.
* **Erase every instance of that model in the radius**, clears a whole row of
  bins or fences in one click.
* Removals are hides, never deletions: they are listed in the outliner, undoable,
  restorable in bulk, and they serialize with the map and the published resource.

| Input | Action |
|---|---|
| LMB | Erase the prop under the cursor |
| ALT+LMB | Erase everything inside the radius |
| Wheel | Radius |
| CTRL+Z | Undo the last erase |

### Measure, `M` / `8`

A multi-segment ruler. Nothing is ever spawned.

Click to drop points; each segment is labelled in the world with its length and
its dx/dy/dz, and the panel table lists every segment plus the total length and
the angle to the horizon. `COPY READOUT` puts the whole table on the clipboard,
`CLEAR` resets the tape.

---

## Keyboard and mouse

Every binding below is a default and can be remapped in **Settings → Keybinds**,
which also flags conflicts.

### Camera

| Key | Action |
|---|---|
| `W` `A` `S` `D` | Fly forward / left / back / right |
| `E` / `Q` | Fly up / down |
| `SHIFT` | Boost |
| `CTRL` | Precision speed |
| Wheel (unclaimed) | Fly speed |
| RMB drag | Look around |
| `C` | Focus the selection |
| `CTRL+T` | Top-down view |
| `CTRL+1…9` | Store a camera bookmark |
| `ALT+1…9` | Fly to a camera bookmark |

### Tools

| Key | Action |
|---|---|
| `V` / `1` | Select |
| `B` / `2` | Place (opens the library when no model is armed) |
| `R` / `3` | Array |
| `F` / `4` | Scatter |
| `L` / `5` | Light |
| `P` / `6` | Prefab |
| `N` / `7` | Erase |
| `M` / `8` | Measure |
| `ENTER` | Apply the pending array or scatter |
| `X` | Cancel the active tool |
| `ESC` | Close the top overlay, otherwise cancel the tool |
| `SHIFT+R` | Reroll the random seed |
| `G` | Gizmo: move / rotate |

### Edit and selection

| Key | Action |
|---|---|
| `CTRL+Z` / `CTRL+Y` | Undo / redo |
| `CTRL+SHIFT+H` | History panel |
| `CTRL+D` | Clone the selection |
| `CTRL+C` / `CTRL+X` / `CTRL+V` | Copy / cut / paste at the cursor |
| `DEL` | Delete the selection |
| `END` | Drop to ground |
| `CTRL+G` / `CTRL+SHIFT+G` | Group / ungroup |
| `SHIFT+I` | Isolate the selection |
| `CTRL+SHIFT+A` | Select everything |
| `CTRL+SHIFT+I` | Invert the selection |
| `CTRL+F` | Search the outliner |

### File and application

| Key | Action |
|---|---|
| `CTRL+S` / `CTRL+SHIFT+S` | Save / save as |
| `CTRL+O` | Maps browser |
| `CTRL+E` | Import / export panel |
| `CTRL+SHIFT+P` | Publish |
| `CTRL+N` | New map |
| `CTRL+K` or `SPACE` | Command palette |
| `CTRL+,` | Settings |
| `F1` | Help and shortcuts |
| `TAB` | Collapse the right panel |
| `SHIFT+N` | Night preview |

### Mouse

| Gesture | Action |
|---|---|
| LMB | Use the active tool, or select |
| LMB drag | Drag a gizmo axis, a tool handle or a brush stroke |
| SHIFT+LMB drag | Marquee select |
| CTRL+LMB | Add to or remove from the selection |
| ALT+LMB | Erase under the cursor (scatter and erase tools) |
| ALT + gizmo drag | Clone-drag |
| RMB drag | Look around |
| RMB click | Context menu |
| Wheel | Context action, rotate ghost, brush radius, array count, light range |
| SHIFT+wheel | Density / fine step |
| Drag a field label | Scrub the number (SHIFT faster, ALT finer) |
| Double-click an outliner row | Rename it |

---

## Layers and groups

**Layers** organise a build. Each layer has a name, a visibility toggle, a lock
toggle and an object count, and one layer is always the active one, anything you
place lands there. Hidden layers are not rendered; locked layers cannot be picked
or dragged. Assign the current selection to a layer from the layer row or from the
selection inspector.

**Groups** bind objects together. `CTRL+G` groups the selection, `CTRL+SHIFT+G`
dissolves it. Picking any member selects the whole group, so it moves, rotates
and clones as one piece. Array and scatter applies create a group automatically,
which makes a whole fence line or a whole forest a single click to move later.

Layers and groups are saved with the map, exported in the JSON and carried into
the published resource.

The **LAYERS** section and the group controls live in ADVANCED. A map built
entirely in SIMPLE mode still works: everything lands on the default layer, and
array and scatter still group their output.

---

## Saving, loading and autosave

Maps live on the server as plain files inside the resource:

| File | Contents |
|---|---|
| `data/maps.json` | The index: id, name, author, counters, timestamps |
| `data/map_<id>.json` | One map body per map |
| `data/autosave_<license>.json` | Per-builder recovery slots, three deep |
| `data/prefabs.json` | The shared prefab store |

* `CTRL+S` saves the current map; the first save asks for a name.
* `CTRL+O` opens the browser: every saved map with its object, light and removal
  counts, its author and when it was last touched. From there you can load,
  duplicate, rename, delete or start a new map.
* Loading a map with unsaved changes asks first. The map chip in the top bar
  carries a dirty dot until you save.
* **Autosave** runs every `Config.editor.autosaveMinutes` minutes and writes to
  your own recovery slot, not over the saved map. When you open the editor after
  a crash and your newest autosave is more recent than your last real save, the
  maps panel offers to restore it.

Every write is size-capped, type-checked and path-sanitised on the server.

---

## Import and export

`CTRL+E` opens the Import / Export panel.

**Export** builds the current scene into one of six text formats, ready to copy:

| Format | Extension | Notes |
|---|---|---|
| Apex JSON | `.json` | The native format, objects, lights, removals, layers, groups, metadata. Re-importable. |
| Lua table | `.lua` | A readable table you can paste into a script. |
| CodeWalker YMAP | `.ymap.xml` | `CMapData` XML, ready for CodeWalker. |
| Menyoo Spooner | `.xml` | `SpoonerPlacements` XML. |
| CSV | `.csv` | Model, position, rotation per row, for spreadsheets and external tooling. |
| **Resource** | — | The complete ready-to-run resource (`fxmanifest.lua` + `client.lua` + `map.json` + `README.md`) as ONE text bundle. |

**RESOURCE** is for the builder who cannot reach the server's filesystem:
Publish writes `exports/<slug>/` on the server's disk, this hands you the very
same files — built by the very same pipeline, so the two can never behave
differently — as copyable text. Every line starting with `-- ═══ FILE:`
begins a new file: create a folder named after the slug in `resources/`,
split the text into those files, add `ensure <slug>` to `server.cfg`. The
bundle is built server-side (the map does a round trip), uses your
`Config.publish` defaults, and skips the CodeWalker YMAP — export the YMAP
tab separately if you want that source too.

**Import** takes pasted text and auto-detects the format: Apex JSON, Menyoo XML,
CodeWalker YMAP XML and CSV. Turn on **Additive** to merge into the current scene
instead of replacing it. Malformed and truncated files are rejected with a
readable reason, and oversized pastes are refused rather than dropped in
silently.

---

## Custom props (streamed addon models)

The shipped catalog covers the ~22k base-game props. Anything **your server
streams itself** — addon `.ydr` / `.yft` models from a props pack — can be
registered in the drawer's **CUSTOM** tab and then behaves like any other
prop: searchable, categorised, placeable with every tool, exported and
published like the rest.

Two ways to register them:

- **Add by name** — paste one or many model names (one per line, or separated
  by commas / spaces) and press **ADD PROPS**.
- **Import from a resource** — type the name of the resource that streams the
  props and press **SCAN**. The server lists that resource's `stream/` folder;
  every `.ydr` / `.yft` filename **is** a model name, so no tooling is needed.
  The scan then shows what is new, what the catalog already knew and what does
  not load, and **ADD THEM ALL** registers the new ones in one click.

Everything offered or placed is validated against the running game first
(`IsModelValid`): a name only counts while the resource streaming it is
started. The list itself is **shared by every builder** on the server and
stored in `data/custom_props.json`; entries whose stream resource is stopped
stay listed with a `NOT STREAMED` badge instead of disappearing, and the
**REFRESH** button re-checks them after you start the resource.

Notes:

- The scan runs a directory listing on the server machine (`dir /b /s` on
  Windows, `find` on Linux). Some game-panel hosts block child processes; the
  scan then says so and pasting names still works. `Config.customProps.allowScan
  = false` turns the scan off entirely.
- A published map that uses custom props spawns them **by name**, so the
  server that runs it must stream the same assets. The generated `README.md`
  of the published resource lists exactly which models (and which resource
  provided them) whenever that applies.
- `Config.customProps.enabled = false` hides the tab and rejects the events
  server-side; `Config.customProps.max` caps the shared list (default 500).

---

## Publishing a resource

`CTRL+SHIFT+P`, or the **PUBLISH** button. Name the resource, the panel shows the
slug that will be written and the exact list of files, then publish. What ends
up in the build (lights, world-prop removals, the YMAP source, the LOD distance)
is governed by `Config.publish`.

**Since 3.2.0 a publish is live the moment it finishes.** The resource is
written straight into your server's `resources/` tree —

```
resources/[apex_maps]/<slug>/
```

— then FXServer is asked to `refresh` and the resource is started for
everyone on the server. Apex Map Builder starts every published map again at
each server boot, so nothing has to be copied and `server.cfg` needs no edit.
(Add `ensure <slug>` — or `ensure [apex_maps]` for all of them — only if you
want the maps to run even while `apex_mapbuilder` itself is stopped.)

| File | Purpose |
|---|---|
| `fxmanifest.lua` | Manifest for the generated resource. |
| `client.lua` | Plain, commented, standalone Lua: spawns the props, applies the removals, drives the light rig. |
| `map.json` | The full map data, re-importable into the editor. |
| `README.md` | Install notes, counts and the build stamp. |
| `<slug>.ymap.xml` | CodeWalker source, when `Config.publish.includeYmap` is on. |

**Exactly one copy of a map exists in the world.** The editor's working copy
is networked (everyone sees what you build) and the published map is a
resource every client builds, so the two would otherwise show every prop
twice. Three rules keep that from happening:

* **A live publish is a hand-over.** The working copy is stored in Maps
  (under the map's id, or as a new map — `Config.publish.saveOnPublish`), the
  editor clears its scene, and the restarted resource is the only copy, for
  you as well. You are looking at the published result the moment the
  Published panel closes.
* **Loading a live map into the editor makes its live copy step aside, on
  every client**, for as long as you have it open (the server broadcasts it;
  a player joining meanwhile asks first). Everyone sees your working copy
  instead — live editing. A second builder opening the same live map is
  warned.
* **Closing the editor with a live map open stores it (when it changed) and
  clears it**, so the live copy comes back with nothing on top of it. Your
  changes are in Maps; publish to make them live.

The map name decides the slug, so a live map is recognised by its name.

**Taking a map offline.** Published maps are started at every **server
boot** (not when `apex_mapbuilder` alone is restarted mid-session: a map you
stopped by hand stays stopped). To retire one, in the server console:

```
mapbuilder_maps                 -- every published map, its state and folder
mapbuilder_offline <slug>       -- stop it and keep it stopped at boot; the folder is kept
mapbuilder_online <slug>        -- bring it back (publishing the same name again does too)
```

Delete the folder under `resources/[apex_maps]/` to remove a map for good.
In game the same commands work for anyone who passes the editor's access
check.

> **The folder is created through the Node.js bridge** (`server/fs.js`):
> a plain `fs.mkdir` on the server's Node.js runtime — the same runtime
> txAdmin runs on, so it exists on effectively every server — with no
> CitizenFX VFS, no child process and no `os.createdir` involved. Every
> folder and every file is then proven by reading real bytes back, never by
> a return value. Two older mechanisms stay behind it as fallbacks: on
> Windows only, the in-process `os.createdir` (safe there; the SIGSEGV it
> causes is exclusive to the POSIX backend), and a shell `mkdir` in a child
> process.

> **One `server.cfg` line may be needed on some hosts, and the panel tells
> you when.** To see a folder that appeared after boot, the editor runs the
> console command `refresh`, and FXServer only lets a resource run console
> commands it holds an ace for. Without that ace the publish still lands
> completely and the map starts at the **next server restart**; with it the
> map goes live the instant you publish:
>
> ```
> add_ace resource.apex_mapbuilder command.refresh allow
> ```
>
> The Published panel shows the line ready to copy, and the console prints
> it too. Starting and stopping the map itself uses natives and needs no ace.

> **Fallbacks, in order, when `resources/` cannot be written on a host:**
> `exports/<slug>/` inside this resource (one copy-and-`ensure` away), then
> the flat `<slug>__*` layout in `exports/` plus a `<slug>__0_INSTALL.txt`
> with the exact finish-by-hand steps, then `exports__<slug>__*` at the
> resource root if even `exports/` is missing. A publish never fails because
> a host is strange; it lands somewhere less convenient and says where. The
> map store has the same protection: with `data/` missing, saves, autosaves
> and prefabs write flat at the root as `data__*` files and keep working, and
> the boot banner recreates the folder when it can. `Config.publish.dest =
> 'exports'` opts into the old layout on purpose.

The generated `client.lua` is meant to be read and edited. It spawns objects
**client-side and non-networked**, so the map costs zero server entities and
never fights entity sync; it exposes three tunables at the top
(`LIGHT_DISTANCE`, `MODEL_TIMEOUT`, `SPAWN_BUDGET`); it restores every removed
world prop and deletes every object it created when the resource stops; and it
exports `getObjects()` so other scripts (targets, zones) can reach the props.

Lights attached to an object keep following it in the published build, the
editor rewrites the attachment as an index into the object array on the way out.

Publishing the same name again overwrites the folder, so keep any hand edits to
`client.lua` in a patch of your own.

---

## Prefabs

Prefabs are shared: they live in `data/prefabs.json` on the server and everyone
with access sees the same list.

* Select some objects, open the Prefab tool, name it and save. The cluster is
  stored relative to its centroid and to the primary object's heading.
* Placing one arms a ghost of the whole cluster; the wheel rotates it, LMB drops
  it, and the result is a single undo entry.
* Rename and delete act on the shared store for everyone.
* `Config.prefabs.max` caps how many prefabs are kept and
  `Config.prefabs.maxObjects` caps how big one prefab may be.

---

## Theme customiser and settings

`CTRL+,` opens Settings with three sections:

* **Keybinds**, every registered action, grouped, with click-to-capture
  rebinding, conflict highlighting and a reset.
* **Editor**, fly speed, boost multiplier, ray distance, selection outlines,
  hide the game HUD, networked objects, autosave interval and the pool warning
  threshold.
* **Theme**, accent colour (HSV picker plus six presets), surface tint (hue and
  strength, plus six presets), corner radius and panel opacity.

Theme changes preview live; **Save settings** writes them to your own profile
(KVP, per machine) so they come back next session. `Config.theme` sets the
starting point for anyone who has not customised it.

The SIMPLE / ADVANCED mode rides in the same profile, under the key `uiMode`
(`simple` or `advanced`, `simple` for a new player). It is set from the top-bar
switch rather than from this dialog, and it is saved the moment you flip it.

Help (`F1`) lists every binding and every mouse gesture, and the guided tour can
be restarted at any time from the command palette.

---

## Configuration reference

Everything below lives in `config.lua`, which stays open and editable in every
build. Restart the resource after editing.

### General

| Option | Meaning |
|---|---|
| `Config.command` | Chat command that toggles the editor (default `mapbuilder`). |
| `Config.keybind` | Optional default key for `RegisterKeyMapping`; `''` = none. |
| `Config.debug` | Prints internal `MB.Log()` lines to the F8 console. |

### Access

| Option | Meaning |
|---|---|
| `Config.access.everyone.enabled` | No restriction at all. Dev servers only. |
| `Config.access.ace.enabled` | Turn the ace check on or off. On by default. |
| `Config.access.ace.permissions` | Ace names that grant access; any one is enough. |
| `Config.access.ace.acceptOwnerAces` | Also accept the aces every template grants the owner. |
| `Config.access.ace.ownerAces` | Which those are (`command`, `txadmin.everything`, `group.admin`). |
| `Config.access.groups.enabled` | Turn the framework-rank check on. |
| `Config.access.groups.list` | Rank names, e.g. `owner`, `god`, `superadmin`, `admin`. |
| `Config.access.jobs.enabled` | Turn the job check on. |
| `Config.access.jobs.list` | Table of job name = minimum grade. |
| `Config.access.identifiers.enabled` | Turn the hand-picked list on. |
| `Config.access.identifiers.list` | Identifiers, e.g. `license:…`, `fivem:…`, `discord:…`. |
| `Config.access.framework` | `auto` probes es_extended, qbx_core, qb-core; or force one. |

### Editor

| Option | Meaning |
|---|---|
| `camSpeed` | Base fly speed in m/s. |
| `camSpeedMin` / `camSpeedMax` | Clamp for the scroll-adjusted fly speed. |
| `camScrollStep` | Multiplier applied per wheel notch to the fly speed. |
| `camFastMul` / `camSlowMul` | Boost and precision multipliers. |
| `camSmooth` | Seconds to reach ~63 % of the target velocity; 0 is instant. |
| `camFov` | Freecam field of view in degrees. |
| `lookSens` / `invertLook` | Right-mouse look sensitivity and inversion. |
| `camTween` | Seconds a scripted camera move takes. |
| `camTweenMaxDist` | Jumps longer than this are instant instead of tweened. |
| `bookmarks` | Number of camera bookmark slots. |
| `rayDistance` | Maximum cursor raycast distance in metres. |
| `gridSteps` | Grid steps offered in the UI; `0` means off. |
| `grid` | Active grid step at boot. |
| `gridOrigin` | `world` or `selection`. |
| `angleStep` | Rotation snap in degrees. |
| `snapSurface` | Drop placements onto the surface under the cursor. |
| `snapAngle` | Apply the angle step while rotating. |
| `alignNormal` | Lay placements flat on the surface normal. |
| `magnet` | Bounding-box face snap while dragging the gizmo. |
| `gizmoMode` | `move` or `rotate` at boot. |
| `gizmoSpace` | `world` or `local` at boot. |
| `showGrid` | Draw a blue world grid under the cursor. |
| `outlines` | Silhouette outlines on hover and selection. |
| `hideHud` | Hide the game HUD and radar while editing. |
| `networked` | Spawn objects networked so everyone sees the build in progress. |
| `undoDepth` | Undo history depth per session. |
| `ymapLodDist` | Default LOD distance written to YMAP entities and the inspector. |
| `poolWarn` | First object-pool warning. |
| `poolWarnHard` | Second warning; the counter turns red. |
| `poolCap` | Hard stop, spawning is refused past this. |
| `autosaveMinutes` | Minutes between recovery saves; `0` disables autosave. |

### Prop validation sweep, opt-in

The sweep is **not** how the catalogue is built. The catalogue is shipped data
filtered by `IsModelValid`; the sweep is a separate, optional spawn test that
proves each archetype can really be instantiated on your game build. It spawns
things, so it is off by default, see the Troubleshooting entry below.

| Option | Meaning |
|---|---|
| `Config.validation.enabled` | `false` by default. `true` additionally lets the sweep start on its own a few seconds after the editor opens, dev boxes only. Either way it is always available on demand through `/mapbuilder_validate` (editor open; run it again to stop it) and the command palette. |
| `Config.validation.loadTimeout` | Milliseconds to wait for each model to stream in. |
| `Config.validation.pause` | Milliseconds between tests; higher is gentler on FPS. |

### Prop pictures

| Option | Meaning |
|---|---|
| `Config.propImages.enabled` | Use the shipped sprite atlases; `false` falls back to flat category tiles and leaves the **WITH PICTURE** filter inert, since there is then nothing to filter on. |
| `Config.propImages.index` | Atlas index file (`atlas.json`). |
| `Config.propImages.sheet` | Atlas path pattern; `{n}` is the zero-padded sheet number. |
| `Config.propImages.onlyWithImage` | Starting state of the library's **WITH PICTURE** filter. `true` opens the catalogue on the props the atlas has a photograph of. The user can flip it in the drawer and the choice is remembered per machine. |
| `Config.propImages.hoverPreview` | Paint the big atlas picture in the drawer while hovering a card. Pure CSS, no engine call. |

### Live 3D prop preview, opt-in

| Option | Meaning |
|---|---|
| `Config.propPreview.live` | Master switch for the in-world hover preview. `false` by default; with it off the drawer does not even offer the **3D PREVIEW** toggle. |
| `Config.propPreview.spin` | Rotation speed of the floating prop, in degrees per second. |
| `Config.propPreview.fill` | Framed size: the fraction of the view height every prop is scaled to fill, so a gate and a mug read the same. |
| `Config.propPreview.minDistance` | Never park the preview closer to the camera than this (m). |

### Lights

| Option | Meaning |
|---|---|
| `Config.lights.presets` | Colour presets offered in the light panel. |
| `Config.lights.kelvins` | Temperature stops for the kelvin scale. |
| `Config.lights.defaults` | Values a freshly added light starts with (type, rgb, range, intensity, falloff, cones, shadow, animation). |
| `Config.lights.drawDistance` | Lights further than this are not drawn. |
| `Config.lights.max` | Safety cap on placed lights per map. |

### Time and weather

| Option | Meaning |
|---|---|
| `Config.env.weathers` | Weather types offered in the environment popover. |
| `Config.env.nightPreview` | Hour, minute and weather used by the night preview. |
| `Config.env.defaultHour` / `defaultMinute` | Clock the editor starts overriding with. |

### Scatter defaults

| Option | Meaning |
|---|---|
| `area` | `brush`, `rect`, `circle` or `poly`. |
| `brushRadius` | Brush radius in metres. |
| `density` | Props per 100 m². |
| `spacingMode` / `spacing` | `density` (props per 100 m²) or `spacing` (exact grid step). |
| `minDist` | Blue-noise minimum distance between props. |
| `slopeMax` | Reject ground steeper than this. |
| `alignNormal` | Lay props on the terrain normal. |
| `avoidWater` | Never place on water. |
| `zOffset` / `zJitter` | Height offset and its random range. |
| `rotMode` / `rotJitter` | Rotation mode and its ± range. |
| `seed` | Deterministic layout seed. |
| `maxPerApply` | Maximum props one apply may create. |

### Array defaults

| Option | Meaning |
|---|---|
| `mode` | `line`, `grid`, `radial`, `path` or `stair`. |
| `count` / `spacing` | Copies and the gap between them. |
| `gapMode` | `bounds` derives the spacing from the selection's bounds, `fixed` uses `spacing`. |
| `padding` | Extra gap added in `bounds` mode. |
| `countX` / `countY` / `spacingY` / `stagger` | Grid mode layout. |
| `radius` / `arcStart` / `arcEnd` / `faceCenter` | Radial mode layout. |
| `rise` / `run` / `twist` | Stair mode geometry. |
| `alignPath` | Rotate each copy along the spline in path mode. |
| `deltaRot` / `deltaOffset` | Rotation and offset added per step. |
| `jitterPos` / `jitterRot` / `seed` | Randomisation and its seed. |
| `groundSnap` / `alignNormal` | Drop copies to the ground and lay them on the normal. |
| `maxPerApply` | Maximum copies one apply may create. |

### Prefabs, publish and theme

| Option | Meaning |
|---|---|
| `Config.prefabs.enabled` | Turn the shared prefab store on or off. |
| `Config.prefabs.max` | Prefabs kept in the shared file. |
| `Config.prefabs.maxObjects` | Objects one prefab may contain. |
| `Config.publish.folder` | Output folder inside this resource. |
| `Config.publish.prefix` | Prefix added to the generated slug. |
| `Config.publish.author` | Author written into the generated manifest. |
| `Config.publish.includeYmap` | Also write `<slug>.ymap.xml`. |
| `Config.publish.includeLights` | Rebuild the light rig in the generated client. |
| `Config.publish.includeHides` | Re-apply world-prop removals in the generated client. |
| `Config.publish.lodDist` | LOD distance written per object. |
| `Config.customProps.enabled` | Turn the shared custom-prop list (CUSTOM tab) on or off. |
| `Config.customProps.allowScan` | Allow the "import from a resource" stream scan. |
| `Config.customProps.max` | Ceiling for the shared custom-prop list. |
| `Config.theme.accent` | Starting accent colour of the UI. |
| `Config.theme.surface` | Starting surface colour; the UI derives the rest. |
| `Config.theme.radius` | Corner radius in pixels (0-14). |
| `Config.theme.alpha` | Panel opacity (0.70-1.00). |

---

## Performance

**Object pool.** GTA's object pool holds roughly 2 300 objects **for the whole
game**, not just for the editor, and filling it takes the game down. The budget
is therefore shared: placed objects *and* every live preview ghost (array,
scatter, prefab, placement, library preview) count against the same number.

The top bar shows a live meter of that shared figure, hover it to see how many
of them are preview ghosts. At `poolWarn` (800) you get a toast and the counter
turns amber, at `poolWarnHard` (1200) it turns red, and at `poolCap` (1500) the
editor refuses to spawn anything else, leaving the rest of the pool to the game.
Preview-heavy tools ask for a budget before they build and stop cleanly when it
runs out, reporting the cap in their panel instead of walking the pool off a
cliff.

Published maps do not carry this limit, but the same physical ceiling applies, split very large builds across several resources.

**Networked objects.** With `Config.editor.networked = true` everything you place
is a networked entity, so other players watch the map appear while you build.
That costs server entities and sync bandwidth. Turn it off (config or Settings →
Editor) to build locally; the published resource always spawns client-side and
non-networked regardless.

**Tool caps.** One scatter apply is capped by `Config.scatter.maxPerApply` (800)
and one array apply by `Config.array.maxPerApply` (500); the panel warns before
you hit either. The scatter and array previews use a bounded ghost pool, and the
prefab preview caps its ghosts, so previewing a huge plan never spawns the whole
thing.

**Lights** are per-frame draw calls. They are culled beyond
`Config.lights.drawDistance` (150 m) and capped at `Config.lights.max` (300) per
map. Shadow-casting lights are considerably more expensive than plain ones, use
them sparingly.

**Browsing props is free.** The library reads a JSON list that ships with the
resource and paints JPEG atlases that ship with it too. Opening the drawer,
scrolling twelve thousand cards and hovering every one of them makes no native
calls at all. The only two things that can spawn while you browse, the
validation sweep and the in-world 3D preview, are both off by default and both
named in the config.

**Validation sweep** (opt-in). When you do run it, it tests a few models at a
time far below the map, with a `Config.validation.pause` gap between tests, and
stops as soon as every model has a cached verdict, so it only ever has work to do
once per game build. It is the one part of the editor that deliberately
instantiates arbitrary archetypes, which is exactly why it no longer runs on its
own. See Troubleshooting.

---

## Troubleshooting

**"You do not have access to the map builder."**
Run **`/mapbuilder_access`** in game. The server console then prints every
access check, whether it passed, and every identifier you carry. That names the
thing to change instead of leaving you guessing.

The usual causes: the `add_ace` line was added to `server.cfg` while the server
was already running (it only applies at server **start**, restarting the
resource is not enough); the boot banner shows no checks enabled at all; or a
`jobs` / `groups` check is on but the framework resource starts *after* this
one. As a last resort, put your `license:…` from the report into
`Config.access.identifiers.list` and switch that check on: it needs neither a
framework nor an ace.

**"The server did not answer the access request."**
The open handshake timed out after six seconds, the server side of the resource
is not running, or it errored at boot. Check the console.

**The game crashed while I was browsing props.**
That was the validation sweep, and it is why it is now off. Older builds
spawn-tested the entire ~12,700-model catalogue in the background the first time
you opened the editor, a real `CreateObject` per archetype, and a handful of
GTA archetypes hard-crash the game the moment they are instantiated. The old
live 3D hover preview did the same thing at browse speed: an object created and
deleted every time the mouse crossed a card.

Neither runs any more. The catalogue is built from shipped data and the pictures
come from the shipped atlas, so nothing is spawned while you are only looking.
Both features survive as deliberate opt-ins for a dev box:

* the sweep, `/mapbuilder_validate` with the editor open (run it again to stop
  it), the same entry in the command palette, or `Config.validation.enabled =
  true` to let it start by itself;
* the in-world preview, `Config.propPreview.live = true`, then the **3D
  PREVIEW** switch in the drawer head.

The crash armor is unchanged and still worth knowing about: every spawn test
stamps a `mb_try_*` KVP marker before the create and clears it after, so if the
game dies mid-test the next session turns that marker into a permanent blacklist
entry and the same prop can never take the game down twice.

**Props are missing from the library.**
Most likely the **WITH PICTURE** chip in the drawer head, which is on by default:
it keeps the grid to the props the shipped atlas has a photograph of, and the
count on the chip is how many that is. Click it to browse the whole valid
catalogue. Beyond that filter, the catalogue drops vehicles, peds, LOD and SLOD
meshes, anything `IsModelValid` refuses on your game build, and anything the
editor has learned is unspawnable, a model that genuinely refused to spawn when
you tried to place it, or one that crashed the game in an earlier session.
Verdicts are cached in KVP (`mb_ok_*`, `mb_bad_*`).

**A prop I know exists is not in the list at all.**
Turn off **WITH PICTURE** first, a valid model with no atlas cell is hidden by
default. If it is still absent, the catalogue comes from `html/props.json`:
models added by another streamed resource are not in it — register those in
the drawer's **CUSTOM** tab (paste the names, or scan the resource that
streams them) and they join the catalogue for every builder. The
**eyedropper** still adopts any prop you can see in the world, including
streamed ones.

**A custom prop shows `NOT STREAMED` / will not place.**
The model only answers while the resource streaming it is started. Start that
resource (`ensure <its name>`), then press **REFRESH** in the CUSTOM tab. If
it stays unplaceable, the name is not an archetype on your build — a texture
dictionary (`.ytd`) or a drawable dictionary entry is not a placeable model.

**Thumbnails are blank or the cards show flat tiles.**
The pictures are sprite atlases (`html/atlas.json` + `html/img/atlas/a##.jpg`)
shipped with the resource and listed in `fxmanifest.lua`. If you repackage the
resource, keep both, without them there are no card pictures, no big hover
preview, and the **WITH PICTURE** filter has nothing to filter on and goes inert.
Set `Config.propImages.enabled = false` to fall back to the flat category tiles
deliberately.

**Nothing saves / publish reports a failure.**
The server writes with `SaveResourceFile` into this resource's own folder, so the
folder must be writable and must not be inside a read-only mount or a packed
archive. The console prints the exact path it tried to write. Map names are
slugified before they touch the filesystem; a name with no usable characters is
rejected with a message.

A **missing `data/` or `exports/` folder no longer fails anything**: many
unzip tools skip the `.keep` dot-files and lose the empty folders with them,
so the store now falls back to flat `data__*` / `exports__*` files at the
resource root and keeps working, while the console (at every start, and on
the first fallback write) prints exactly how to heal the layout. If the error
toast says the resource folder is **not writable**, that is the real message:
fix the mount/permissions, nothing inside the resource can route around a
read-only filesystem.

**The published map does not appear in game.**
Confirm `ensure <slug>` is in `server.cfg` and that the folder was copied out of
`exports/` into `resources/`. The generated client prints a
`map ready, n/m object(s)` line when it finishes; a shortfall there means those
models failed to stream in within `MODEL_TIMEOUT`.

**The panel looks empty, or a control I read about is missing.**
You are in SIMPLE mode, which hides everything a build does not strictly need.
Switch to **ADVANCED** with the mode switch in the top bar, next to the map chip,
and every control comes back. The choice is remembered, so you only do this once.
There is no state to lose: switching modes keeps the selection, the active tool
and any pending array or scatter.

**A shortcut does something unexpected.**
Two actions may share a combo, the first registered one wins. Settings →
Keybinds highlights the conflicts; rebind either side.

**The world is stuck at night / the weather is wrong after closing.**
The editor restores the clock and weather on close and on resource stop. If a
different script also overrides them, it wins; check for a weather sync resource
fighting the night preview.

---

## Exports and events (integration API)

For server owners wiring the editor into their own resources: admin panels,
deploy bots, Discord logging, backups. Everything below is additive and safe,
no export can bypass the permission gate or write into the map store.

### Server exports

```lua
-- Version string, e.g. '3.1.0'
exports.apex_mapbuilder:GetVersion()

-- Metadata of every saved map, newest first. Never the map body.
-- -> { { id, name, by, objects, lights, hides, created, updated, version }, ... }
local maps = exports.apex_mapbuilder:ListMaps()

-- One map, decoded into the v2 table the editor saves (objects/lights/hides/
-- layers/groups), or nil if the id is unknown.
local map = exports.apex_mapbuilder:GetMap(id)     -- { id, name, data }

-- The same map as the raw JSON string (cheap to forward, e.g. to a backup).
local raw = exports.apex_mapbuilder:GetMapJson(id)

-- Slugs of every published resource folder, i.e. the names `ensure` takes.
local slugs = exports.apex_mapbuilder:ListPublished()

-- One published map: where it lives and whether it is running right now.
-- -> { slug, dest = 'resources' | 'exports', path, name, at, state } or nil
local pub = exports.apex_mapbuilder:GetPublished('my_map')

-- Does this player pass the editor's own access rule (ace / jobs / everyone)?
-- Gate your integration on the same answer instead of re-implementing it.
local ok = exports.apex_mapbuilder:IsPlayerAllowed(source)
```

### Server events

Plain same-side events (never networked), fired after the work is done:

```lua
AddEventHandler('apex_mapbuilder:mapSaved', function(e)
    -- e = { id, name, by, source, objects, lights, hides, bytes }
end)

AddEventHandler('apex_mapbuilder:mapPublished', function(e)
    -- e = { slug, dest, live, auto, folder, path, name, by, source,
    --       objects, lights, hides, ymap, nested, prefix, atRoot }
    -- e.dest == 'resources' → a real resource under resources/, e.live says
    -- whether it is running (e.auto: 'started' | 'needs_refresh_ace' |
    -- 'failed' | 'off'). e.dest == 'exports' → inside this resource, and
    -- e.slug is what `ensure` takes once the folder is in resources/.
end)
```

### Client exports

```lua
exports.apex_mapbuilder:IsOpen()      -- editor up right now?
exports.apex_mapbuilder:Open()        -- same server-side access check as /mapbuilder
exports.apex_mapbuilder:Close()
exports.apex_mapbuilder:Toggle()      -- the command, as a function
exports.apex_mapbuilder:IsFlying()    -- fly mode active?
exports.apex_mapbuilder:GetCounts()   -- { objects, lights, hides }
exports.apex_mapbuilder:GetLocale()   -- 'en', 'pt', ...
exports.apex_mapbuilder:Translate(s)  -- English in, the builder's language out
```

### Client events

```lua
AddEventHandler('apex_mapbuilder:opened', function(boot) end)
AddEventHandler('apex_mapbuilder:closed', function() end)
```

### Published resources

Every folder written by PUBLISH also exposes, on the client:

```lua
-- Entity handles of every prop the map spawned (e.g. to add target zones):
local props = exports['<slug>']:getObjects()
-- true once the first build finished
local ok = exports['<slug>']:isReady()
```

A published map also asks the editor's server, as it starts, whether it is
being edited (`apex_mapbuilder:liveQuery`) and listens for the
`apex_mapbuilder:liveEdit` net event: it steps aside (removes its own props
and lights) on every client while a builder has that map open, and rebuilds
when they are done.

---

## Changelog

### 3.2.1

**One copy of a map in the world, props exactly where you left them, and
published maps you can retire.**

* **No more doubled props.** Exactly one copy of a map exists in the world:
  a live publish is a hand-over (the working copy is stored in Maps and the
  editor clears its scene, the restarted resource being the only copy),
  loading a live map into the editor makes its live copy step aside on every
  client for as long as it is open (live editing, with a player joining
  meanwhile asking first), and closing the editor with a live map open
  stores it and clears it. See *Publishing a resource*.
* **Published props no longer float.** The generated `client.lua` now pins
  every object with `SetEntityCoordsNoOffset` after creation, exactly as the
  editor does. When `CreateObjectNoOffset` lost the streaming race during a
  join, the `CreateObject` fallback applied the model's bounding-box offset
  and the prop came up above where the editor had left it.
* **Published maps start at server boot only, and can be retired.** A
  restart of `apex_mapbuilder` mid-session no longer brings back a map you
  stopped by hand, and `mapbuilder_offline <slug>` / `mapbuilder_online
  <slug>` / `mapbuilder_maps` manage them from the console (or in game, with
  editor access). The Published panel shows the offline command.

### 3.2.0

**Publish is live the moment it finishes, on every host.**

* **"It doesn't publish / says it can't create the folder" is over.** Folders
  are now created through a Node.js bridge (`server/fs.js`, a plain
  `fs.mkdir` on the runtime txAdmin itself runs on): no CitizenFX VFS, no
  child process, no `os.createdir`. It works on Linux and Windows alike, on
  panel hosts that block child processes, and on artifacts whose
  `os.execute` does nothing — the three situations that kept producing loose
  `<slug>__*` files. Every folder and every file is still proven by reading
  the bytes back; the Lua fallbacks (Windows `os.createdir`, shell `mkdir`)
  remain behind the bridge.
* **The map is written straight into `resources/[apex_maps]/<slug>/` and
  started.** No copying, no `server.cfg` edit: the editor runs `refresh`,
  starts the resource with a native, and starts every published map again at
  each server boot. The Published panel now says "LIVE" with the path, and
  when a host needs the one `add_ace … command.refresh allow` line first, it
  shows that line ready to copy (the map then goes live at the next restart
  and every later publish is instant). `Config.publish.dest = 'exports'`
  keeps the old inside-the-resource layout; every fallback of 3.1.3 (flat
  files, `0_INSTALL.txt`, resource-root) is still there for hosts where even
  `resources/` cannot be written.
* **Interior props no longer vanish from published maps.** The generated
  `client.lua` — like the editor's own loaders since 3.1.4 — validates
  models with `IsModelValid` alone. `IsModelInCdimage` answers false for
  every archetype defined inside an interior `.ytyp` (the whole `v_med_*`,
  `v_ilev_*`, `v_res_*` families) although they spawn perfectly, so those
  props were being reported as "not in this game build" and skipped, taking
  their attached lights with them.
* **Placed props no longer disappear on their own.** Every object the editor
  places is now flagged as a mission entity, so the engine's ambient-object
  cleanup can no longer reclaim it silently (trees went first).
* **A one-shot amnesty** clears placement blacklist entries a pre-3.2.0 build
  wrote for those same interior props (the KVP verdicts survived every
  update); models that crashed the game keep their blacklist.
* Pressing the Place key right after re-entering the editor no longer flips
  the prop drawer instead of opening it (the UI's tool mirror is reset on
  close).
* Store writes and reads have one more route: when `SaveResourceFile` /
  `LoadResourceFile` refuse a file (a folder the VFS never indexed), the
  server writes and reads it through the real disk, `io` first and the Node
  bridge second, always proven by a read-back.
* New server export `GetPublished(slug)`; `apex_mapbuilder:mapPublished`
  carries `dest`, `live` and `auto`.

### 3.1.3

**The map store survives a broken install, the console stops lying, and the
drawer gains a CUSTOM tab for streamed addon props.**

* **"The server could not write the map file" is fixed at the root.** Many
  unzip tools skip dot-files, which silently deleted the empty `data/` and
  `exports/` folders (they only exist through a `.keep`), and
  `SaveResourceFile` cannot create a directory — so on such installs every
  save, autosave, prefab and publish failed with one red toast and no way
  forward. All stored files now fall back to flat `data__*` / `exports__*`
  names at the resource root when their folder is missing, reads check both
  homes, deletes blank both, and the boot banner probes both folders by
  actually writing so the problem is announced (with the fix, and the real
  paths) at the restart right after the install instead of in a ticket. When
  even the fallback fails, the toast now says the true cause: the resource
  folder itself is not writable.
* **The `[mb2] no answer from Lua callback "mb:cursor" after 20s` console
  flood is gone.** The give-up timer raced every NUI fetch but was never
  cancelled when the answer arrived, so EVERY send logged a bogus timeout 20
  seconds later — the cursor stream alone produced a wall of ~60 errors a
  second on perfectly healthy clients, drowned the F8 console, and got quoted
  in ticket after ticket about unrelated issues. Real timeouts still log,
  throttled to one line per callback per 5 seconds.
* **Placement feels immediate again on busy clients.** Cursor positions no
  longer stack unanswered fetches while Lua is momentarily busy (a load
  screen, a heavy export): only the newest position stays queued, so click
  events never sit behind a backlog of stale cursor updates — which is what
  "I click and the prop does not place" was.
* **An export that cannot cross the NUI bridge now answers with the reason**
  instead of leaving the Import/Export dialog on "WORKING…" forever.
* **New: CUSTOM tab in the prop library.** Register props your server streams
  (addon `.ydr`/`.yft` models) by pasting names or by scanning the resource
  that streams them; validated against the running game, shared by every
  builder, badged when their resource is stopped, and first-class citizens in
  search, categories, every tool, exports and publish (the published README
  lists the streamed models a map needs). See *Custom props* above.
* **Publish now delivers a READY folder, even on a first publish.** The
  publisher creates `exports/<slug>/` itself — `os.createdir` on Windows
  (safe there; the SIGSEGV is exclusive to the POSIX backend) chained with
  a shell `mkdir` in a child process (crash-safe everywhere) — and proves
  the folder with a real write before trusting it. Copy the folder,
  `ensure` it, done; no more flat-file shuffle on new map names. The same
  self-heal runs at boot and on the first failing save: a missing `data/`
  or `exports/` folder (dot-file-skipping unzips) is simply recreated.
  When a host defeats both mechanisms, the flat layout remains — and now
  ships a `<slug>__0_INSTALL.txt` next to the files with the exact
  finish-it-by-hand steps.
* **New: RESOURCE export format.** The Import/Export dialog can now hand back
  the complete ready-to-run resource (fxmanifest + client + map + README) as
  one copyable text bundle with FILE markers — for builders without access to
  the server's `exports/` folder. Same server-side builder as PUBLISH, so the
  two outputs can never drift apart. The SaveResourceFile hardening above
  also proves every publish write by reading the bytes back off the real
  disk (`io`), because the native's return value was caught lying in both
  directions on real artifacts — and some artifacts' VFS never sees files
  created after the resource mounted, so store READS fall back to the disk
  too (a map saved five minutes ago no longer needs a restart to load).

### 3.1.1

**PUBLISH still killed the server on Linux, and 3.1.0 fixed the wrong thing.**
3.0.0 blamed the `@resource/path` form it passed to `os.createdir`; 3.1.0
switched to a real absolute path, created one level at a time, wrapped in
`pcall`, and called it done. The path form was never the problem, and `pcall`
never had anything to do with it.

The fault is in FXServer itself and it is deterministic, not random.
`LuaOSCreateDir` probes the target with `FindFirst`, and when the directory
does **not** exist that returns `INVALID_DEVICE_HANDLE`. It then creates the
directory, and then calls `device->FindClose(handle)` with that invalid
handle. The POSIX backend implements `FindClose` as
`reinterpret_cast<DirFind*>(handle)` followed by `closedir(data->dir)` — so it
dereferences `(DirFind*)-1` and the process takes `SIGSEGV`, *after* `mkdir`
has already succeeded. The Windows backend hands the same value to
`::FindClose`, which fails harmlessly. That is the entire Windows/Linux split,
and a `pcall` cannot catch a native memory fault — it can only fail to notice
one.

It also explains why the crash looked intermittent. A slug whose folder was
already there takes the other branch and survives, so the retry after the
crash-restart always worked, and every `exports/` folder that looks healthy
today was written on such a retry. The first publish of a **new** map name
crashed every single time, and always left the new folder behind, empty.

* **Publishing never creates a directory now.** `exports/` ships with a
  `.keep` and exists from the moment the resource mounts, so a flat publish
  needs no directory at all, and `os.createdir` is not called.
* **Nested output is decided by a write, not by a native.** The publisher
  writes `fxmanifest.lua` into `exports/<slug>/` and reads it back; if that
  works the folder was already there and the rest of the build follows it in,
  otherwise everything lands flat as `<slug>__*`. It cannot fault either way,
  and it does not trust the write native's return value on its own.
* **Once you make the folder, it stays nested.** Move the flat files into
  `exports/<slug>/`, drop the prefix, and every publish of that map afterwards
  writes straight into it.
* **Flat output is no longer reported as a failure.** It used to print in red
  and claim the server had blocked the folder. It is the normal first-publish
  path, so it now prints as information with the real paths and the exact
  steps.
* `Config.publish.createFolder` (default `false`) opts back into
  `os.createdir` for Windows hosts or patched builds. On Linux it is a request
  to crash the server, and the console says so at every publish while it is on.
* Side effect of the same change: the handle that `LuaOSCreateDir` leaks on
  every "directory already exists" call is no longer leaked once per publish.

Matches the pattern `apex_vehicles` and `apex_clothing` already shipped.

### 3.1.0

**Languages are complete.** English, Portuguese, Spanish, French and German
now cover the whole interface, 1546 strings each, up from roughly a third in
Spanish, French and German. Three separate things had to be fixed for that to
be visible:

* Half the interface was never rebuilt when the language changed. The prop
  drawer, the tool panel, the scene outliner and the assistant are all built
  before the language arrives, and nothing rebuilt them afterwards, so they
  stayed in English no matter how complete the translation was.
* Anything built by joining text to a number, such as the prop counters, could
  never be translated at all: the interface looks a caption up whole, and no
  dictionary can hold every possible number. Those now translate a template
  and fill the values in afterwards.
* Several labels had never been listed for translation in any language.

**Language picking, fixed.** Choosing a language saves it against your machine
and, by design, overrides the server's `Config.locale`. There was no way back,
so a server owner who changed `Config.locale` saw nothing happen. The picker
now offers **Automatic**, which follows the server again, and
`/mapbuilder_lang [code|auto]` does the same from the console for anyone stuck
behind an interface they cannot read.

**Access control rebuilt around five independent switches** — see *Access
control*. `ace`, framework `groups`, `jobs`, a hand-picked `identifiers` list
and `everyone`, each with its own `enabled` flag, stacking rather than
competing, identical on ESX Legacy, QBCore, QBox and standalone. Only `ace` is
on out of the box, and configs written for 3.0.x keep working unchanged. New
`/mapbuilder_access` prints every check, its verdict and all of your
identifiers to the server console.

**Publishing now ends with instructions**, not a toast: a panel with the exact
folder written on the server, the `ensure <slug>` line ready to copy, and the
three steps that turn it into a running resource.

**Lighter when idle.** A published map's light rig now measures squared
distances, resolves an attached light's host only when it could actually draw,
and checks back in three bands instead of running at frame rate forever. The
editor's own scene-sync pump idled thirty-three times a second on every client
on the server; it now idles at half a second while the editor is closed.

### 3.0.1

Fixes for four issues reported after the 3.0.0 release.

* **Exporting produced nothing but JSON.** The FiveM *client* Lua runtime has
  no `os` library, and the exporter stamped every file with `os.date`. Every
  format (JSON, Lua, YMAP, Menyoo) failed silently in game and PUBLISH shipped
  without its `.ymap.xml`; only CSV survived, because it carries no timestamp.
  Timestamps now come from `GetLocalTime()` on the client.
* **Maps came back empty after a server restart.** The same missing `os`
  library broke `Scene.Serialize` for any map created in the session, and the
  save path fell back to an empty payload, so a map "saved" with a success
  message and was empty on disk. Serialize no longer touches `os`, and a
  failed serialize now refuses the save instead of writing an empty map.
* **PUBLISH closed the server process on Linux.** Publishing has to create
  `exports/<slug>/`, and it asked for that folder with a VFS-style
  `@resource/path`. That call is harmless on Windows and fatal on Linux, which
  is why saving (into the existing `data/`) always worked and publishing never
  did. Folders are now created one level at a time from a real absolute path,
  and if a server refuses to create one, the files are written flat into
  `exports/` with a `<slug>__` prefix and the console explains what to move.
* **A published map spawned nothing: `map ready - 0/2 object(s)`.** Two causes,
  both fixed. First, the generated `client.lua` started building the moment the
  resource started, which is while the player is still on the loading screen:
  there is no world to build into yet, so `CreateObject` answers 0 and
  `RequestModel` loses every race against the streamer. Second and more
  importantly, the editor tries **three** ways to create a prop and ends with
  the dynamic variant of `CreateObject`, while the generated client stopped at
  the static one, so any prop that could only be placed through that last
  fallback, interior doors and fittings above all, could never be reproduced by
  the published resource. The generated client now waits for the player to
  actually be standing somewhere, uses the same three-step chain the editor
  uses, retries anything that lost the streaming race, reports every model that
  still never appeared **with the reason** instead of a bare count, and keeps a
  watchdog that rebuilds props (and re-asserts prop removals) if something
  wipes them later.
* **The build reported two different versions.** The manifest said 3.0.0 while
  the UI, the file headers and every exported file still said 2.0.0. All of
  them now read the version from `fxmanifest.lua`.
* **Publishing now ends with instructions, not a toast.** A panel shows the
  exact folder that was written on the server, the `ensure <slug>` line ready
  to copy, and the three steps that turn it into a running resource.

* **Access control rebuilt around five independent switches.** `ace`, framework
  `groups`, `jobs`, a hand-picked `identifiers` list and `everyone`, each with
  its own `enabled` flag instead of one `mode` that could only be one thing at
  a time. They stack, they all work the same on ESX Legacy, QBCore, QBox and
  standalone, and only `ace` is on out of the box. New `/mapbuilder_access`
  command prints every check, its verdict and all of your identifiers to the
  server console. Configs written for 3.0.0 keep working unchanged.

Also: `Config.ai.apiKey` now ships empty. Set your own key in `config.lua` or
with `set apex_mapbuilder_ai_key "..."` in `server.cfg`.

### 2.0.0, "Forge"

Complete rewrite. The editor is now a tool-rail workstation instead of a floating
bar with dropdowns.

* New shell: 44 px top bar, tool rail with per-tool letters and digits, 344 px
  contextual right panel, status bar with a live world readout and a per-tool
  hint line.
* **SIMPLE and ADVANCED modes**, the right panel opens in SIMPLE with only the
  controls a build needs, and one switch in the top bar next to the map chip
  shows everything. The choice is saved with your settings (`uiMode`) and comes
  back next session. Nothing is deleted, only hidden.
* **Panel diet**, each tool is now explained once per screen instead of three
  times: the duplicate lessons inside the empty-state cards are gone, an empty
  selection is one short line, and the section indices are sequential in both
  modes.
* Command palette (`CTRL+K` / `SPACE`) over every command and the whole prop
  catalogue.
* **Array rebuilt**, works on the whole selection as a cluster, direct world
  drag handle, five modes (line, grid, radial, path, stair), auto-fit spacing
  from the selection bounds, per-step deltas, seeded jitter, ground snap and
  align-to-normal.
* **Scatter rebuilt** (was Area Fill), brush, rect, circle and poly areas, a
  weighted multi-prop palette, density in props/100 m² or exact spacing,
  blue-noise minimum distance, slope and water filters, four rotation modes and a
  deterministic seed.
* **Lights rebuilt**, point and spot with cone and hardness control, HSV / hex /
  kelvin colour, five animation styles, shadows, attach-to-object, duplicate,
  copy-to-all and a one-click night preview. Lights stay editable after
  placement.
* Layers, groups, an outliner tree with search, multi-select, rename, lock, hide
  and isolate.
* Numeric inspector with drag-scrub fields, world/local space, delta mode,
  texture variant and LOD distance.
* Batch operations: align, distribute, mirror, randomise rotation and position,
  drop to ground, align to normal, snap to grid.
* Gizmo: plane quads, screen-space ring, magnet face snapping and ALT clone-drag.
* Clipboard with copy, cut and paste-at-cursor that keeps the relative layout.
* Prefabs shared through the server, with ghost placement.
* Camera bookmarks, focus, top-down, waypoint and coordinate jumps, scrollable
  fly speed.
* History panel with labels and jump-to-state; autosave with a recovery offer on
  the next open.
* Importers for Apex JSON, Menyoo XML, CodeWalker YMAP XML and CSV, with
  auto-detection and an additive mode.
* Exporters for JSON, Lua, YMAP, Menyoo and CSV, plus one-click publish of a
  standalone resource with a readable, editable generated client.
* Object-pool guard with a live meter and a hard spawn cap.
* Prop library with favourites, recents, collections, category filters and an
  eyedropper. The catalogue is shipped data filtered by `IsModelValid`, nothing
  is spawn-tested to build it, and every card is a cell out of the sprite
  atlases that ship with the resource. Hovering a card paints that same cell
  large in a preview panel; a **WITH PICTURE** filter (on by default) keeps the
  grid to the props the atlas can actually show. The spawn-test sweep
  (`/mapbuilder_validate`) and the in-world 3D hover preview are both opt-in and
  off by default, browsing makes no engine calls.
* Settings with rebindable keys, editor preferences and a theme customiser
  (accent, surface tint, radius, panel opacity), persisted per machine.
* Interactive onboarding tour.
* All external dependencies removed: fonts, icons and prop pictures are shipped
  with the resource, the UI makes no network requests, and the prop browser
  makes no engine calls.
