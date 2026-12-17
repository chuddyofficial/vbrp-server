# tools/ - adding your cars to the studio

**Read this first, it answers the three questions everybody asks.**

> **Does my server need to run this?** No. This runs on **your own PC**. Your
> server never runs it, never needs Node.js, and does not care what hosting you
> use. RocketNode, ZAP, FiveM Hosting, a Linux VPS, a box under your desk: all
> the same.
>
> **Do I have to double-click this inside WinSCP?** No, and please do not.
> That is the single most common support ticket. See
> [Do not run it inside WinSCP](#do-not-run-it-inside-winscp).
>
> **My car's files are encrypted. Am I stuck?** No. See
> [Encrypted cars still work](#encrypted-cars-still-work).

---

## What this does, in one sentence

The studio shows your car in 3D, and a browser cannot read the game's `.yft`
model, so this tool reads it for you and writes a web `.glb` plus a `.png` for
each paintable surface.

It needs **Node.js** and nothing else. No internet, no account, no quota, no
OpenIV, no CodeWalker, no Blender. A car takes about a second.

---

## The short version

```
1. Download the apex_vehicles folder from your server to your PC
2. Put your car's folder inside   apex_vehicles\templates\
3. Double-click                   apex_vehicles\tools\convert.bat
4. Upload what it tells you back to the server
5. In the server console:         restart apex_vehicles
```

That is the whole loop. The rest of this file is detail for when something
does not go that way.

---

## Step by step, assuming nothing

### 1. Install Node.js (once, on your PC)

Go to <https://nodejs.org>, download the **LTS** installer, run it, click
*Next* until it finishes. You never touch it again.

If you skip this, `convert.bat` notices and offers to fetch a portable copy
on its own, so this step is a convenience, not a requirement.

### 2. Get the apex_vehicles folder onto your PC

In your FTP program (WinSCP, FileZilla) or your host's file manager, find
`apex_vehicles` on the server and **drag the whole folder to your Desktop**.

Not just one file. The whole folder.

If you have the original `.zip` you bought, extracting that works just as well,
and is faster.

### 3. Find your car's files

Every add-on vehicle has a `stream/` folder containing:

```
mycar.yft     the 3D model
mycar.ytd     the textures  (this is where a livery lives)
```

Keep them together. Accessory parts (`mycar_spoiler.yft`, `_bullbar`,
`_skirts`) are skipped automatically; they are not cars.

### 4. Copy the car into templates/

```
apex_vehicles\templates\MyCarPack\stream\mycar.yft
apex_vehicles\templates\MyCarPack\stream\mycar.ytd
apex_vehicles\templates\MyCarPack\data\vehicles.meta      (optional)
```

Any folder layout inside `templates\` works. Put in as many cars as you like.

**Prefer to keep your cars elsewhere?** Either run
`node convert.js --src "C:\Users\me\Desktop\My cars"`, or write that folder on
its own line in `tools\sources.txt`, which is read on every run so a plain
double-click picks it up. Your originals are only ever **read**, never changed.

### 5. Run it

- **Windows:** double-click `tools\convert.bat`
- **Linux / macOS:** `bash tools/convert.sh`

### 6. Read what it prints

One line per car:

```
CONVERT polcoach.yft (+ polcoach.ytd) ... OK (27 meshes, 38208 vertices, 11 textured surface(s))
     -> stream/models/vehicles/polcoach.glb  (11 surface(s): coach_sign_1, bus_interior_1024, ...)
```

`SKIP (exists)` means it was already converted. That is fine, not an error.

### 7. Upload two things

The tool prints these paths at the end. Copy them to the server's copy of
`apex_vehicles`, keeping the same folder layout:

```
apex_vehicles/templates.json
apex_vehicles/stream/models/vehicles/        (the .glb and .png it created)
```

**That is all you upload.** Not `templates\`, not `tools\`. Those stay on your
PC. If the server IS this machine, there is nothing to upload.

### 8. Restart and paint

In the server console (txAdmin, or F8 in game): `restart apex_vehicles`

Then open the studio in game (`/vehiclestudio` by default). Your cars are in
the **Templates** tab. Pick a **surface** (the `_sign_1` livery is selected
first because that is what people paint), design, then **Export**.

To add more cars later, drop them into `templates\` and double-click again.
Already-converted cars are skipped, so it takes a second.

---

## Do not run it inside WinSCP

This is the most common support ticket, and the error looks like a broken
script when it is not.

When you double-click a file on the **remote** side of WinSCP or FileZilla, the
program downloads **only that one file** into a temporary folder and runs it
there. Everything it needs is still on the server, so you get:

```
'"C:\Users\you\AppData\Local\Temp\scp34172\...\ensure_node.bat"' is not
recognized as an internal or external command
```

or

```
Error: Cannot find module 'C:\Users\you\AppData\Local\Temp\scp45577\...\convert.js'
```

**The giveaway is the folder in the message:** `AppData\Local\Temp\scp#####`.
That is not where the tool lives, it is a temporary copy.

**The fix:** drag the whole `apex_vehicles` folder to your Desktop, then run
`tools\convert.bat` from the Desktop copy.

Recent versions notice this and say so themselves. They will even look for a
complete copy on your PC and offer to continue from there, so if you have
downloaded the folder once, just press Enter.

---

## Encrypted cars still work

Some paid car packs are protected with FiveM asset escrow. Their files start
with `FXAP` instead of `RSC7`, and **only the game can decrypt them**. No tool
reads them outside the game, and that includes OpenIV.

You will see:

```
CONVERT carrionpd.yft (+ carrionpd.ytd) ... local reader failed (escrow-encrypted (FXAP) ...)
     -> no 3D model (its .yft is unreadable), but 18 paintable surface(s) from carrionpd.ytd
        The car IS in the Templates tab and fully paintable.
        Only the 3D preview panel is missing. Nothing else to do.
```

**Read that second line.** The car worked. Here is why:

- A **livery is a texture**, and lives in the `.ytd`.
- The `.yft` is only the **3D shape**, used for the preview panel.
- Pack authors often protect the model and leave the textures readable.

So the car appears in the Templates tab with a blue **TEXTURE ONLY** badge, the
real livery as its picture, and every surface selectable. Painting, live
preview on the real car, and every export mode work exactly as normal. The only
thing missing is the spinning car in the left panel.

### "But I can edit that car in OpenIV"

Yes, and that is consistent. OpenIV cannot read `FXAP` either, so the files you
open there are the **readable** ones. Those are exactly what this tool wants.
Point it at that folder:

```
node convert.js --src "C:\path\to\the folder OpenIV opens"
```

or put that path in `tools\sources.txt`. If those files include a readable
`.yft`, you get the 3D model back too.

### Accessory parts in the failure list

```
carrionpd_bullbar - escrow-encrypted (FXAP) ...; no readable .ytd next to it
```

That is normal and nothing is lost. A bullbar or a spoiler has no textures of
its own; it uses the car's. There is nothing to recover from it.

---

## Only want the flat texture, even on a car that has 3D?

In the studio, the **Texture only** button at the top of the 3D panel (the
picture icon) hides the car and shows just the flat sheet. Useful on a weak PC,
and for people who prefer working on the sheet directly. Your choice is
remembered. Painting and export are identical either way.

---

## Reading a failure

Each car prints its own reason. The summary at the end explains them.

| What you see | What it means | What to do |
|---|---|---|
| `SKIP (no paintable surface)` | an accessory part (spoiler, cage) with no `.ytd` and no textured surface | nothing, it is not a car body |
| `escrow-encrypted (FXAP)` **followed by a `no 3D model ... but N paintable surface(s)` line** | the model is protected but the textures are not | nothing, the car works, see above |
| `escrow-encrypted (FXAP)` with `no readable .ytd next to it` | an accessory part of a protected pack | nothing is lost |
| `not an RSC7 resource` / `bad pointer` / `runs past the payload` | the file is damaged, or is not a GTA V (legacy) resource | re-export it from OpenIV / CodeWalker |
| `local reader failed (...)` then `via hosted fallback ... OK` | the reader could not decode that `.yft`, so it was sent once to the hosted converter | nothing, it worked |
| `http 429 - drawable conversion quota exceeded` | the hosted fallback allows **3 conversions per IP per 24 h** | re-run tomorrow (only cars still missing a `.glb` are sent), or set a free key below |
| `http 422` / `http 400` | the hosted service could not process that file either | re-export the file |
| `http 000` | the connection dropped mid-upload | just re-run |
| `[STOP] You opened this from inside WinSCP` | exactly that | see the section above |
| `Node.js is not installed or not on PATH` | no Node | <https://nodejs.org>, LTS installer |

### The hosted fallback

Only a `.yft` the local reader cannot decode is ever uploaded, and only once.
The service (`gtax.dev`) meters conversions per day, so the tool never retries a
`429` and stops using the fallback for the rest of the run after one. For 10
conversions a day instead of 3, create a free key at
<https://gtax.dev/api-keys> and set it before running:

```
set V_DRAWABLE_TO_GLB_API_KEY=<your key>       (Windows)
export V_DRAWABLE_TO_GLB_API_KEY=<your key>    (Linux/macOS)
node convert.js
```

`--no-api` disables the fallback entirely for fully offline use.

---

## Options

| Flag | What it does |
|---|---|
| `--force` | reconvert even if a `.glb` already exists |
| `--src <folder>` | also scan this folder (repeatable) |
| `--no-api` | never contact the hosted fallback (fully offline) |
| `--api <url>` | a different or self-hosted fallback converter |

---

## What ends up in the studio

- **One entry per car.** The `_hi` twin is the same car and is skipped.
- **Every surface** the car's shaders sample becomes a selectable texture under
  its **real GTA name**, so `Export > Live` replaces the right one in game.
  Liveries (`..._sign_1`) are listed first.
- Parts whose shader has no texture (plain paint, glass, chrome) show as
  untextured in the viewer. There is nothing to paint there.
- For a car recovered from its `.ytd` alone, normal maps and specular maps are
  hidden from the list. They are not paintable surfaces and they drown the
  useful ones.

---

## Notes

- Verified against the hosted converter's own output on 10 real police vehicles
  (1500 meshes, 2.7 million vertices): identical geometry, both UV channels and
  every surface name, plus a few surfaces the hosted service left untextured.
- The `.glb` is only for the viewer. The car itself still has to be streamed by
  its own resource for `Export > Live` to have something to retexture.

Credit for the fallback: the **gtax.dev** drawable to glb service
(github.com/gtax-dev/v-drawable-to-glb).
