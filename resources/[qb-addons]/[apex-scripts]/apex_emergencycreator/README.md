# Apex Emergency Creator

Turn any vehicle into an emergency unit, in game, with a gizmo editor. 93 streamed pieces (lightbars, beacons, grille and surface lights, message boards, sirens, push bars, spotlights, antennas, recovery and fire gear) and a full livery editor (POLICE lettering, unit numbers, badges, Battenburg and Sillitoe checks, chevrons, your own images), saved by plate or for every vehicle of a model, and synced to every player. Lights, sirens and message boards flash in phase on every client.

Standalone: no ox_lib, no oxmysql, no SQL. Works on ESX Legacy, QBCore, QBox and without a framework (the framework is only consulted for the optional job and group rules).

## Install

1. Copy the `apex_emergencycreator` folder into your resources folder.
2. Add `ensure apex_emergencycreator` to your `server.cfg`.
3. Start the server (or run `refresh` then `ensure apex_emergencycreator` on a live server). The `refresh` matters: it registers the 504 streamed files (models, textures and archetypes).
4. Give yourself access (only `ace` is enabled out of the box):
   ```cfg
   add_ace group.admin apex.emergencycreator allow
   add_principal identifier.license:YOUR_LICENSE group.admin
   ```
   An `add_ace` written in `server.cfg` only takes effect when the server starts. To apply it right away, paste the two lines in the server console.
5. Join, stand next to a vehicle (or sit in it) and type `/emergencycreator`.

The resource needs OneSync and a server build of 5104 or newer.

## Your first build

1. Open `/emergencycreator` next to the vehicle. The camera orbits it and the catalogue opens on the left.
2. Click a piece in the catalogue. It lands on a sensible spot: lightbars on the roof, grille modules on the bumper, mirror caps on the mirrors. Sided pieces have `L` and `R` buttons on the card.
3. Drag the coloured arrows to move the piece. Press `E` for the rotation rings, `W` to go back to the arrows. `Q` switches between vehicle axes and the axes of the piece, `S` toggles snapping (1 cm, 5 degrees; off when the editor opens, `Config.editor.snap`). Nothing is ever pulled back or snapped on its own: what you place stays where you leave it.
   For fine work use the keyboard on the selected piece or sticker: the arrows move 1 cm, `PgUp` and `PgDn` raise and lower it (a sticker: its depth), `,` and `.` turn it 1 degree. Hold `Shift` for 5 times the step, `Alt` for a tenth. A burst of presses is one undo step. The X, Y and Z fields take exact values, and dragging a field label scrubs it.
4. Hold the left mouse button on the vehicle to orbit, the right button to pan, use the wheel to zoom. `F` frames the camera on the selected piece, `Home` resets it.
5. In the inspector on the right set the channel colours, the pattern, speed, intensity and projection range. Every warning light takes the six colours of the palette (blue, red, amber, white, green, purple); a beacon with lenses of its own takes the colours they come in, work lights are white and traffic arrows amber. `Config.anyLensColour = false` limits each piece to the colours of the real product it is modelled on. Work lights also have a beam width. Pieces with moving parts (rotors, hinged boards, aimable heads) have a Mechanism section, message boards have their text, colour and presentation.
   Every piece with lights has a bulb button in the Installed list (and a "Lights of this piece" switch in the inspector) that switches its lights off or on. A piece switched off stays dark in every stage, in the creator and in game, while the others keep flashing; it is saved with the build.
6. The dock at the bottom previews every light stage and lets you hear the siren tones.
7. `Ctrl+D` duplicates the selected piece, `Ctrl+M` mirrors it to the other side of the vehicle (left mirror caps become right mirror caps), `Del` removes it, `Ctrl+Z` and `Ctrl+Y` undo and redo.
8. Kits (`K`): eight built-in sets (patrol, unmarked, medical, fire, recovery, rescue, airport, coastal) that adapt to the size of any vehicle, plus your own. Save the current build as a kit and apply it to other vehicles; saved positions are scaled to the target vehicle when the toggle is on. A kit saved from a vehicle with a livery carries its stickers too.
9. Dress the vehicle in the Livery tab (see below).
10. Press Save (or `Ctrl+S`): a window asks where the build is saved, and every player sees the vehicle equipped at once. `Enter` picks the place the build already lives in (this plate for a new one), `Esc` cancels.
    - **This plate**: only this vehicle. It comes back every time a vehicle spawns with that plate.
    - **Every <MODEL>** (for example Every POLICE): every vehicle of that model on the server gets it now, and every one that spawns later comes with it, including vehicles spawned by other scripts or garages.
    A plate build always wins on its own vehicle, so one car of a model can carry its own equipment while the rest follow the model. "Saved here" on either choice shows that a build is already stored there. Saving by model from a car that has its own plate build removes that plate build (the window warns about it), so the car follows its model. Saving with everything removed deletes the build of the chosen place; a car whose plate build is deleted goes back to its model build.
11. Close with `Esc`. Unsaved changes are discarded after a confirmation.

## Livery: lettering, numbers, badges, stripes and images

Open the Livery tab at the top of the left panel (or press `L`).

- **Quick sets**: Police, Sheriff, Medical, Fire, Highway patrol and Recovery. One click places a whole livery on this vehicle: lettering on both doors, badges on the front wings, the unit number on the roof, checks or chevrons where they belong. Every sticker stays editable.
- **Text**: any word, unit number or call sign up to 32 characters, nine fonts, fill and outline colours. Presets for POLICE, SHERIFF, AMBULANCE, FIRE RESCUE, K-9 UNIT, 911 and more.
- **Emblems**: police star, sheriff star, star of life, fire cross, shield, round badge, medical cross, K9 paw, bolt and wings. Two colours each; most take a short text in the centre (LSPD, 12, HP).
- **Patterns**: stripe, dual stripe, Battenburg, Sillitoe check, chevrons and hazard stripes, with their two colours and the number of rows of squares.
- **Custom image**: upload one from your PC (click the drop zone, drop a file on it, or paste an image with `Ctrl+V`), or paste a direct `https` link to a PNG or JPG. Transparent PNGs keep their shape.

An uploaded image is shrunk to the sticker texture (512 x 256 at most, same shape) and compressed to WEBP in the editor before it leaves, so even a 4 MB picture travels as a few dozen KB. The server keeps it once in its KVP store and every player who sees the sticker receives it from the server, so it never depends on an outside link. The sticker only carries its id. With an image sticker selected, `Ctrl+V` or "Replace with another image" swaps its picture and keeps its place and width. `Config.livery.maxUploadKB` caps the size (256 KB).

Pick one and click on the vehicle where it goes. The sticker lands on the panel under the cursor, faces out of it, stays level on the sides and reads from the front on the roof and bonnet. It takes the curve of the panel under it.

Select a sticker by clicking it on the vehicle or in the Installed list. The inspector edits its text, font, weight, italic, letter spacing, outline, colours, emblem, pattern, image, size (fields and bars, with or without keeping the proportions), opacity, whether it bends to the body and whether it is reflective (reflective vinyl stays bright at night).

- **Position and depth**: the gizmo moves and turns it like a piece, the X, Y and Z fields take exact values, and the Depth bar sets how far it stands out of the panel (from 3 cm into it to 25 cm out). Nothing pulls it back: pulled out or pushed in, it stays exactly there and only keeps the curve of the panel. "Stick to the body again" seats it back on the panel when you want it.
- **Layers**: where stickers overlap, "Bring to front" and "Send to back" set which one lies on top (they are kept a few millimetres apart so neither flickers).
- **Copies**: `Ctrl+D` copies it right next to itself, `Ctrl+M` copies it to the other side of the vehicle so it still reads the right way, `Del` removes it, `F` frames the camera on it.

Settings live in `Config.livery`: stickers per vehicle (16), draw distance, the distance past which stickers are drawn flat, the per frame triangle budget, the night brightness, whether images are allowed at all (uploads and links), an optional list of hosts image links may come from (`imageHosts = { 'imgur.com', 'fivemanage.com' }`, subdomains included; uploads are not links and are not affected) and the upload size cap (`maxUploadKB`).

## Driving an equipped vehicle

The siren sits on the horn of the game, like the emergency vehicles of GTA:

| Key | Action |
|---|---|
| `E` tap | Siren on, with the lights if they are off. While the siren sounds, a tap switches everything off. |
| `E` double tap | Siren on or off, lights untouched. From everything off it gives the lights alone (silent run). |
| `E` hold | Air horn while the siren is on, the normal horn otherwise. |
| `H` | Next light stage. Hold it to switch the lights off. |
| `J` | Next siren tone while the siren is on. |
| `K` | Opens the control head with the mouse (below). |

`E` follows whatever key the player has bound to the horn. `H`, `J` and `K` are rebindable by every player in Settings > Key Bindings > FiveM. Inside a vehicle with warning lights the `H` key stops toggling the headlights of the game so the two never fight; change `Config.keys.lights` if you prefer another key. `Config.keys.hornControls = false` gives the horn back to the game, `doubleTapMs` and `hornHoldMs` tune the timing, `Config.airhorn` picks the air horn sound. Who may use the controls is decided by `Config.operate`: the driver by default, optionally the front seats or anyone, optionally limited to jobs with a minimum grade.

### The control head

`K` opens the siren controller of the vehicle with the mouse, and you keep driving while it is open. `K` again, `Esc`, a right click or its close button give the mouse back. Everything on it is synced to every player.

- **Display**: the active stage, the siren tone, the auxiliary functions, and a small lightbar that flashes in the real pattern and colours of the vehicle.
- **Lights**: every stage of the vehicle as a key, Off, and All off (lights, siren, arrow, scene, spotlight and boards in one press).
- **Flash pattern**: Auto (the stage decides), Own (each piece its own pattern), Steady, Alternate, Double, Triple, Strobe. It changes how the warning lights flash, never whether they are on.
- **Siren**: every tone as a key, Off, and a Horn key that sounds the air horn while the mouse holds it.
- **Traffic**: the arrow board left, split, right, warn or off, even with the lights off; Auto follows the stage.
- **Scene**: scene lights and spotlights switched on or off on their own (their keys show what is really lit; switched on they stay on through every stage, switched off they stay off until the next stage), the aim of every aimable head on a pad (drag the dot), a sweep, and back to the aim of the build.
- **Board**: the message boards on, off or as built, raised or lowered, a set of messages (`Config.hud.boards`), your own two lines, the colour and fixed, flashing or scrolling.

Drag the top bar to move it (double click puts it back), and the pin keeps it on screen as a compact display when the mouse is released. Without the pin nothing stays on screen, unless `Config.hud.mode` says `'auto'` (a few seconds after every key) or `'always'`. `Config.hud.position` and `scale` place it until a player moves it.

Light stages are defined in `Config.lightStages`. Every piece follows what its hardware can do: a beacon keeps rotating, a floodlight only knows on and off, a traffic arrow keeps its arrow. Stages that would look identical on a given vehicle are skipped when cycling.

## Access to the creator

Five methods, each with its own switch in `Config.access`; they stack, and the first enabled method that says yes grants access:

1. `everyone` (development servers only, the console warns while it is on)
2. `ace` (default): `apex.emergencycreator`, plus the owner aces `command`, `txadmin.everything` and `group.admin` unless `acceptOwnerAces = false`
3. `groups`: framework groups (ESX `users.group`, QB and QBox `HasPermission`) and the aces `<name>`, `group.<name>`, `qbcore.<name>`, `qbx.<name>`
4. `jobs`: job name with a minimum grade
5. `identifiers`: a hand-picked list matched against every identifier of the player

Locked out? Run `/emergencycreator_access` in game: the server console prints the verdict of each method and all of your identifiers, ready to paste into `identifiers.list`. Every denied open prints the two exact lines that would fix it.

## Persistence, backups and console commands

Builds and player kits live in the server KVP store, keyed by plate or by vehicle model, so nothing is written into the resource folder (a Keymaster update rewrites that folder). `Config.persist = false` keeps builds only while the vehicle exists.

| Console command | Action |
|---|---|
| `emergencycreator_list` | Every plate with a stored build |
| `emergencycreator_clear <plate>` | Remove the build of a plate, live vehicles included (they go back to their model build, if any) |
| `emergencycreator_clearmodel <model>` | Remove the build of a vehicle model (`police`, or its hash), live vehicles included |
| `emergencycreator_images` | How many uploaded sticker images are stored and how many are used |
| `emergencycreator_images prune` | Remove the uploaded images no build, model build, kit or live vehicle uses (uploads of the last hour are always kept) |
| `emergencycreator_backup` | Write every build, kit and uploaded image to `data/backup.json` |
| `emergencycreator_restore` | Read `data/backup.json` back into the store |

## Languages

English is built in. Shipped locales: `pt`, `es`, `fr`, `de`. `Config.locale` is the server default; a player picks their own with `/emergencycreator_lang pt` and goes back to the server default with `/emergencycreator_lang auto` (also from the globe button in the editor). Adding a language is one file in `locales/` plus one line in `fxmanifest.lua` (`shared_scripts` and `escrow_ignore`, one by one).

## Exports

Server:

```lua
exports.apex_emergencycreator:GetBuild(plate)                  -- stored build or nil
exports.apex_emergencycreator:SetBuild(plate, build)           -- validated, stored and applied to live vehicles
exports.apex_emergencycreator:ClearBuild(plate)
exports.apex_emergencycreator:GetModelBuild(model)            -- model name ('police') or hash
exports.apex_emergencycreator:SetModelBuild(model, build)     -- every vehicle of the model, now and on every spawn
exports.apex_emergencycreator:ClearModelBuild(model)
exports.apex_emergencycreator:ApplyToVehicle(netId, build, persist)
exports.apex_emergencycreator:SetStage(netId, index)           -- 0 = off
exports.apex_emergencycreator:SetSiren(netId, index)           -- 0 = off
exports.apex_emergencycreator:SetControls(netId, patch)        -- the control head: { pattern, traffic, work, spot, aim, board, raise, reset }
exports.apex_emergencycreator:OpenFor(src)                     -- opens the creator, skipping the access rules for 15 minutes
exports.apex_emergencycreator:IsPlayerAllowed(src)
exports.apex_emergencycreator:GetPlates()
```

Client:

```lua
exports.apex_emergencycreator:OpenEditor()
exports.apex_emergencycreator:GetVehicleBuild(vehicle)         -- { items, decals, stage, siren } or nil
exports.apex_emergencycreator:SetStage(vehicle, index)
exports.apex_emergencycreator:SetSiren(vehicle, index)
exports.apex_emergencycreator:IsEquipped(vehicle)              -- pieces or stickers
```

A build is `{ items = { item, ... }, decals = { sticker, ... } }` where an item is:

```lua
{ asset = 'lightbar_slim', pos = { x, y, z }, rot = { x, y, z },       -- vehicle space, metres and degrees
  primary = 'blue', secondary = 'red', mode = 'alternate',
  speed = 1.0, intensity = 1.0, range = 3.5, cone = 18,
  motion = { enabled = true, open = 0, yaw = 0, pitch = 0, scan = false },
  board = { enabled = true, line1 = 'SLOW DOWN', line2 = 'POLICE AHEAD', color = 'amber', mode = 'flash', speed = 1 } }
```

and a sticker is:

```lua
{ kind = 'text',                                   -- 'text' | 'emblem' | 'pattern' | 'image'
  pos = { x, y, z }, rot = { x, y, z },            -- vehicle space; the face looks along -forward of that frame
  w = 1.8, h = 0.45,                               -- metres
  color = '#FFFFFF', color2 = '#0B1B3F',           -- fill and outline (or main and detail, or A and B)
  opacity = 1.0, lift = 0.012, reflective = false, conform = true,
  text = 'POLICE', font = 'bahnschrift', stroke = 0.06, spacing = 0.05, italic = false, weight = 900,
  -- emblem = 'star7', text = 'LSPD'               (emblem stickers)
  -- pattern = 'battenburg', rows = 2              (pattern stickers)
  -- url = 'https://i.imgur.com/abc.png'           (image stickers; an uploaded image is 'apxec:<id>')
}
```

Piece ids are the file names in `html/img/pieces/`. Fonts, emblems and patterns are listed in `shared/livery.lua`. Everything is validated and clamped on the server. A build may carry stickers only.

## How it works

- Every piece is a set of local objects attached to the vehicle with `AttachEntityToEntity`: the body, the moving parts and one pre-scaled lens object per LED. Nothing is moved by hand each frame, so nothing lags behind at speed.
- The server owns the state bags on the vehicle: `apxec` (the build), `apxec_stage`, `apxec_siren`, `apxec_horn` and `apxec_ctl` (the control head). Clients build their own props from the bag, stream them in and out with the vehicle, and run the flash patterns on the network clock, so every player sees the same flash at the same instant.
- Projected light is budgeted (`Config.limits`): 32 point lights and 16 beams per frame across all vehicles, nearest vehicles first, message boards up to 35 m. The glowing lenses stay visible beyond that budget.
- Message boards draw their letters from a shared texture atlas, with no DUI browser.
- Stickers are not props and not a texture swap of the car. One hidden page (`html/livery.html`) paints every sticker in view into a single 2048 x 2048 texture, and each sticker is drawn on the body as a small grid of triangles that follows the panel it sits on (the bend is measured once, when the sticker is placed, and saved with the build). The same drawing code paints the previews in the editor, so what you see there is what goes on the car. Nearest vehicles are drawn first inside a fixed budget per frame; far stickers are drawn flat.
- Uploaded images travel as latent events (they never choke the normal network traffic): the editor sends the compressed image to the server once, the server proves the KVP write and answers with an id (`apxec:<id>`, the same image is stored once), and each client asks for an id the first time a sticker needs it and keeps it for the session. The sticker texture page receives the image on its own, never inside the layout it gets every few seconds.

## Limits

Up to 16 pieces and 16 stickers per vehicle (`Config.limits.maxItems`, `Config.livery.maxPerVehicle`). The gizmo works within 8 m of the vehicle origin. Props have no collision. The editor holds the vehicle still while it is open and refuses to open on a vehicle another player is editing. Stickers stick to the body of the vehicle, not to the pieces on it. Image links are loaded by every player from the link, so a link that dies takes the image with it; uploaded images live on the server and do not have that problem. Uploads are limited to one every 1.5 s per player and `maxUploadKB` each.

## Files

- `config.lua`: keys, access, operate rules, stages, tones, palette, limits, livery, theme
- `data/catalog.json`: the 93 pieces (models, emitters, mechanisms, bounds)
- `data/kits.json`: the built-in kits
- `locales/`: translation engine and languages
- `shared/`: the catalogue rules and the livery rules (fonts, emblems, patterns, sticker validation)
- `shared/control.lua`: the rules of the control head (what a patch may change)
- `client/`: rig (props and lights), livery (sticker texture and drawing), sync (state bags), controller (horn and keys), panel (the control head), editor (camera, gizmo, NUI), bridge (notifications and framework)
- `server/`: access rules, framework bridge, store, main
- `stream/`: 132 native piece models, 366 lens models, two texture dictionaries and four archetype dictionaries
- `html/`: the interface and the sticker texture page (plain HTML, CSS and JS, self-hosted fonts)

## Troubleshooting

- "The game does not know the model" or invisible pieces: run `refresh` on the server console and restart the resource, then reconnect. The four `.ytyp` files must be registered, which the manifest does with `data_file`.
- A piece shows "Could not load" in game while the files are fine: the game could not save the model it downloaded, almost always a full disk on the PC of the player (the FiveM log `CitizenFX_log` says `CURL error code 23`). Free space and reconnect.
- Nothing happens on `H` or `E`: sit in the vehicle and type `/emergencycreator_diag`. The F8 console lists every condition the keys need (a saved build, warning lights, the seat, the job, another NUI holding the keyboard, the creator closed) with OK or FAIL.
- No siren: the siren sounds from the vehicle as soon as it carries warning lights. With `Config.sirenNeedsSpeaker = true` it also needs a piece from the Sirens and audio category.
- A custom image sticker stays empty: the link must point at the image itself (it ends in `.png` or `.jpg` and opens as a bare picture in a browser), use `https`, and the host must allow other sites to show it. Discord attachment links expire after a while; use an image host.
- "That link is not an image the game can load" or the image is refused on save: check `Config.livery.allowImages` and `Config.livery.imageHosts`. Or upload the image instead of linking it.
- "The image could not be stored" on an upload: the server could not write its KVP store, almost always a full disk on the server machine. Free space and upload again.
- A vehicle lost its build after a garage respawn: a plate build follows the plate, so a garage script that changes the plate on spawn breaks the link. Save the build for the model instead (every vehicle of that model gets it, whatever its plate). The server also re-applies builds when `VehicleProperties` is set by ESX or QB.

