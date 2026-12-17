# apex_carradio — Vaultline Drive

In-vehicle infotainment (a touchscreen head unit) for FiveM. Works on **ESX**, **QBCore** and **QBox** (auto-detected, falls back to standalone).

## ⚠ Upgrading from 2.1.1 or earlier: the resource was renamed

In 2.1.2 the resource, its events, its convars and its commands were all
renamed to `apex_carradio` / `carradio*`. An upgrade is therefore not a
drop-in replace:

1. **Delete the old folder.** Leaving both in place gives you two head units
   fighting over the same screen.
2. In `server.cfg`, the old `ensure` line becomes **`ensure apex_carradio`**.
3. If you set the assistant key, the convar is now **`carradio_api_key`**
   (or use `groq_api_key`, which is unchanged).
4. Your `config.lua` carries over unchanged. Copy it across before deleting.
5. Any script of your own that triggers an event of this one uses the new
   prefix: `apex_carradio:<name>`. The events are otherwise identical, so it is
   a find-and-replace of the prefix and nothing else.
6. Console commands and key mappings follow the same rule: the sound check is
   **`/carradiosound`**, and so on. Key bindings your players had set for the
   answer and decline keys are re-bound from the config defaults.

## Install
1. Drop the folder in your resources and add `ensure apex_carradio` to `server.cfg`.
2. That's it — no SQL, and no database of any kind is read. (The Garage app used to query `owned_vehicles` / `player_vehicles`; it has been removed — see below.)
3. **For the VERA voice assistant** add your free GROQ key (console.groq.com):
   ```
   set carradio_api_key "gsk_..."      # or reuse an existing: set groq_api_key "gsk_..."
   ```
   The neural voice itself needs no key (Edge TTS runs in-script). Without a key
   everything else still works; only VERA is disabled.

## VERA — the voice assistant
Where she appears depends on what you are doing:

- **Tablet shut** — a **corner island**, stacked with the drive HUD in whichever
  corner the driver picked: a now-playing pill whenever the stereo is on, which
  **grows** into the listening card the moment you talk to her and shrinks back
  when she is done. Nothing covers the middle of the windscreen.
- **Tablet open** — centred on the head unit and scaled with it, with the
  tablet behind her blurred and dimmed. (The *game* behind the page cannot be
  blurred from a NUI — nothing to sample — but the unit is ours.)
- **Out of the car** — both come down. The stereo keeps playing, because it
  belongs to the car and not to the screen, but the screen is not yours once
  you are out of the seat.

The card follows the tablet's theme and accent, in light and dark. While she is
listening a ring around the orb breathes with your voice — it is driven from
the same level the recorder gates on, so a ring that does not move is a take
that would have been rejected as silence. Set `Config.AI.Island = false` to pin
her centred always, `IslandMusic = false` to drop the music pill, `Dim = false`
to keep the tablet sharp.

Two ways to talk to her, and they run the same brain:

- **Click to talk** — the mic button in the sidebar, or the orb on her card.
  Click once and speak; the take ends **by itself** on the pause after your
  sentence (or click the orb again to send immediately). She stays up between
  questions, so a follow-up is one more click and not a re-open.
- **Hold to talk** — hold **Left Alt** (rebindable, `Config.AI.Key`) and speak,
  release when you are done.
- **`/vera`** opens her without holding anything.

Suggestion chips send typed questions through the same path. Speech → GROQ
Whisper → LLM → neural voice, exactly the pipeline used by `apex_ainpcs`
(in-script Edge TTS + binary-safe Whisper upload + 3-layer clip cache, so a
repeated sentence is synthesised once server-wide). Works with the tablet open
**or closed**, and her card follows the accent you picked in Settings.

She actually performs things, she doesn't just talk: routing to any configured
place or your saved favourites ("take me home", "save this as home"), nearest
fuel, cancel route, **music by name — anything on YouTube Music, not just what
you have saved** ("play Copines", "toca Nubes Negras", "play the Random Access
Memories album", "play my night drive playlist"), plus play/pause/next/prev,
"save this song" and "like this song", game radio on/off,
volume, doors/hood/trunk, lock, engine, lights, windows, convertible roof,
neon + paint, climate (temperature per zone, fan, A/C, defrost, recirculate,
seat heating), live cameras, auto park, emergency dispatch, share location,
calls, prepay fuel, opening any app, and a spoken vehicle status report.
She is given live car telemetry each request, so "how's the car doing?",
"what time is it?", "what song is this?", "where am I?", "how fast am I
going?", "turn it up", "set the volume to 40", "mute", "call Dana" and
"open the map" are all answered or acted on from real data — in **English and
Portuguese**, with or without an AI key.

Rename her in `Config.AI.Name`, change the voice in `Config.AI.Voice`
(e.g. `pt-PT-RaquelNeural`, `en-GB-SoniaNeural`).

### "AI error 404" / "no access to this model"
Both are the **model**, not the key. GROQ decommissions models on a schedule
(404) and gates others behind entitlement or accepted terms (403) — and
`GET /models` lists the second group happily, so "it is in the list" proves
nothing. The server no longer trusts any of it: on either status it marks that
model dead for the session and walks to the next candidate, and only the call
itself decides. It prints what it settled on:

```
[carradio] model "llama-3.3-70b-versatile" unusable (HTTP 403): ... — trying the next one
[carradio] assistant model: openai/gpt-oss-120b  (put this in Config.AI.Model to make it permanent)
```

Paste that name into `Config.AI.Model` to make it permanent. **`/carradioai`** in
the *server console* lists every chat model the key can use and what is in play
right now. A **real ping runs at start-up**, so the working model is settled in
the console before anyone asks her anything — and the driver never sees an HTTP
code: routing problems go to the console, and she just says she could not work
that one out.

## Usage
- `/carradio` or the **M** key (rebindable in FiveM Settings → Key Bindings) toggles the unit while inside a vehicle.
  Every way in is separately switchable in `Config.Binds` — `Key`, `Command`,
  `Assistant` (hold-to-talk) and `AiCommand` (`/vera`). `exports.apex_carradio:open()`
  works whatever you turn off. ⚠ A keybind cannot be un-registered once FiveM has
  seen it, so these are read at resource start; and a player who already bound the
  old **HOME** key keeps it — the default only applies to a fresh binding.
- **You can keep driving with the tablet open** (keep-input mode; typing in a text field pauses the wheel so W/A/S/D doesn't move the car). ESC closes; the pause menu is suppressed while the unit is open.
- `/carfuel [0-100]` — dev helper to set the current vehicle's fuel level.
- Exports: `exports.apex_carradio:open()` / `:close()`.

## What is real vs. cosmetic
| App | Behaviour |
|---|---|
| Navigation | Real waypoints; the drawn route bends toward the destination's **real bearing** and scales with real distance; turn hint (left/right/straight/U-turn) is computed live. **Spoken turn-by-turn, Google-Maps style**: whole sentences in the neural voice — *"In 200 metres, turn right onto Alta Street"*, *"You have arrived at Legion Square"* — with an advance warning before each junction and a prompt at the turn itself. Works with the tablet closed, ducks the music while it speaks, and switches to yards/miles for mph users. **Voice on/off button sits right on the map** (and in Settings → Audio); if the neural voice cannot be reached it falls back to the shipped clips in `html/voice/` instead of going quiet |
| Vehicle | Real doors/hood/trunk, engine, locks, lights (off/auto/high), **each window on its own**, underglow zones (front/left/right/rear/all/party), seatbelt, driver-seat slide, convertible roof |
| Music | A **full music app**, not a track list — see below |
| Cameras | **OPEN LIVE VIEW renders the real game camera** (front/rear/left/right/top) — press E/Backspace to return; live proximity sensors (raycasts) with **parking beeps that speed up as you get closer and go solid in the last 30 cm**; real steering-angle guidelines, coloured red/amber/green by true distance, plus a bar on the ground where the bumper sensors say the obstacle actually is |
| Auto Park | Scan finds **verified-clear spaces** (footprint tested for vehicles, people, level ground and props), or place the car yourself with the top-down ghost — the pad under it turns red when the footprint is occupied. **Auto Park v2** (`client/autopark.lua`) then treats the space as an **entry ray** and follows it with one continuous line-of-sight guidance law — no planned path, so nothing to re-plan or drift off. It picks one of five shapes up front (square up on the spot · nose in · straight reverse in · back off then drive in · pull past then reverse in) and **changes gear at most once**, which is what removed the old creep-reverse-crawl. Motion is exact bicycle kinematics about the rear axle, so the car goes where it is told; it then squares up and settles on the mark before reporting parked. Pedals take over instantly; obstructions hold rather than abort (Config.EnableAutopark) |
| Diagnostics | Real engine/body/tank health, tyres, dirt, **persistent odometer per plate**, trip meter; mechanic request notifies the mechanic job |
| Tuning | Real neons, custom paint, ride height + suspension stiffness (Config.EnableTuning) |
| Phone | **A real phone.** Every character gets a number (`Config.Phone.NumberFormat`), a contact list kept on the server, real calls between players with voice (pma-voice call channels, or the game's own voice channels), a call history, and the keypad's own sounds (DTMF keys, ringback, busy and end tones). Calls ring and connect with the tablet **shut** too: a card at screen level shows who it is and two keybinds answer or decline (`Config.Phone.AnswerKey` / `DeclineKey`). Anyone online can be called by name, by number, or from the **Nearby** list. If the server already runs a phone (apex_phone, lb-phone, qs-smartphone, qb-phone, npwd, gksphone, roadphone, yseries, high-phone), `Config.Phone.System` plugs the unit into it so the driver keeps one number and one inbox — see `shared/phone_bridge.lua`, the file to edit for any other phone |
| Messages | Real texts between players, delivered live and kept per character; unread badges; a new message is **read out by the assistant while you drive** (`Config.Phone.ReadAloud`). A text to an emergency number reaches every unit on duty |
| Emergency | `Config.Emergency`: numbers (911…) that **ring every on-duty player of the configured jobs at once** — the first to answer takes the call — plus a dispatch note and map blip when `dispatch = true`, so a call never disappears into the void. The SOS app, the keypad and the assistant all go through it |
| Wallet | Real bank balance; **prepay full tank** near a configured station charges the bank and refuels; toll button |
| Fuel & Charge | Stations sorted by real distance, one-tap routing, live range estimate |
| Vehicle | The car's name and live speed, four readings (fuel, condition, seats, colour), and **car controls that work like a key fob** over a top-down render of the car (`html/img/car_hero.png`, tinted with the real paint; beams and underglow follow the car): a top-down map of the car with a button on each door, window and light zone (Doors · Windows · Underglow tabs), and a six-toggle rail — engine, lock, lights, **seatbelt** (blocks F and windscreen ejection; `Config.EnableSeatbelt`, export `IsSeatbeltOn`, event `apex_carradio:seatbelt`), all windows, and **slide to the driver seat** for passengers. Every button flips the instant you tap it and the picture follows the real car on the next tick |
| Trip Computer | Distance, moving time, averages, top speed and a running consumption estimate. Store app |
| Compass | Heading rose, altitude, and a live pitch-and-roll bubble. Store app |
| Weather | Real in-game weather/zone; forecast is generated |
| Calendar | Runs on the **in-game date** (the client sends day/month/year on the telemetry tick), a full six-row grid so no month is ever clipped, real event dots, day selection, month paging, and entries you type yourself kept per character. `Config.Events` is treated as what it is — a **daily** agenda — and shown as a separate, dashed tier under whatever is actually dated |
| Notes / Calc / Arcade | RP toys — notes persist per character; the arcade locks while the car is moving |
| Settings | Theme (dark/light), accent, km/h / mph, volumes, **the sidebar** (which apps, in which order), **the drive HUD's corner**, and **the car alarm** — all persisted per character in KVP, so they follow the player to any PC |

## Music — the head unit's YouTube Music
Laid out like the thing it is imitating: a **navigation rail** on the left, a
content area that follows it, a **player bar pinned across the bottom** that
never goes away, and a **full-screen player** with up next and lyrics on the
right. Always dark, whatever theme the rest of the tablet is on.

It is not a search box with a play button. The server talks to the **same
private API the YouTube Music website talks to** (InnerTube, client
`WEB_REMIX`), so a search comes back as songs *with the artist, the album, the
length and real cover art*, plus albums, artists and playlists as things you
can open and play.

- **Search** — one query, results in shelves the way the site does it: top
  result, songs, videos, albums, playlists, artists. Filter pills narrow it.
  Anything YouTube Music does not carry (a mix, a rip, a livestream) is picked
  up by a second pass over plain youtube.com and appended.
- **Autocomplete** — the same suggestions the site drops under its own search
  field, with arrow keys and Enter.
- **Albums, playlists and artists open** — tap one and you get its real track
  list, in order, playable, with **Save as playlist** to keep a copy.
- **Playlists** — make as many as you like, **name, describe and recolour**
  them, add from the ⋮ on any row, reorder, remove, edit or delete later.
- **Liked songs** — an automatic playlist; ♥ on any row or on the player bar.
- **Queue** — *Play next* / *Add to queue*; the full player shows the real
  running order and lets you jump into it or clear it.
- **Start a radio from anything** — ⋮ → *Start a radio from this* builds a
  station from YouTube's own mix for that song. When a list runs out the car
  does this by itself rather than falling silent.
- **Lyrics** — in the full-screen player, when YouTube has them.
- **Shuffle and repeat** — shuffle deals a genuine running order keeping the
  playing song where it is; repeat does off / all / one.
- **Game radio** — hands the stereo back to the game's own stations.
- **Sound check** — a whole page for "why can I not hear anything", including
  the one answer nobody guesses (see below).

**Your library belongs to your character, not to your PC.** Likes, playlists
and history are kept **by the server** — `oxmysql` when it is running (table
`apex_carradio_music`, created automatically), otherwise
`data/music_library.json` inside this resource. Play from a second machine,
reinstall the game or clear the cache and your playlists are still there.
Set `Config.Music.Persist = false` to keep them in the browser instead.

Under the hood a **song is its source**: its key is the exact string the audio
engine is handed to play it (`yt:<videoId>`, or a URL / shipped file path). The
same song liked, queued, in three playlists and playing right now is one object
with one key, so nothing is matched by title and no index can drift.

Playback is **3D and shared**: everyone near the car hears the same track,
quieter with distance and muffled by closed doors and windows. What travels on
the wire is the source string and **how many seconds into the track the car
is** — never a timestamp, so a player whose PC clock is wrong still lands on
the right second, and never a resolved link, which would be useless on anyone
else's machine. Walk up to a car mid-song and you join it mid-song. A passenger
who has drifted more than a few seconds behind is quietly re-seeked.

> **Why not Spotify?** It cannot work here, and no amount of configuration
> changes that. The Web API returns metadata only; playback requires the Web
> Playback SDK, a Premium account **and** Widevine DRM, which the game's
> browser does not have. The 30-second `preview_url` that homemade players
> used to lean on was withdrawn in November 2024.

## How a YouTube track becomes sound
**Search runs on the server. Playback runs on each player's own machine.**
That split is the whole design.

- **Search** goes through the server: no CORS to fight, no key on the client,
  and one machine doing the lookup instead of four hundred at once. Responses
  are decoded and walked rather than pattern-matched, and every parser has a
  recursive fallback that hunts the whole tree — which is why a YouTube layout
  change degrades instead of breaking. Repeat queries are cached for ten
  minutes.
- **Playback** is a real, off-screen **YouTube player** inside the game's
  browser, with YouTube itself serving the video to it. There is no audio URL
  to resolve, no signature to break, no link that expires in six hours, and no
  third party that has to be up. It starts in about a second.

> ⚠ **Resolving videos to audio URLs on the server cannot work**, and this
> resource does not try. From the browser it is a cross-origin read YouTube
> sends no CORS header for, so the answer is discarded before the page sees it;
> from the server YouTube replies *“Sign in to confirm you're not a bot”* to
> data-centre addresses, and a URL it does hand over is signed for the address
> that asked — useless on a player's machine.

The player is watched rather than trusted. "Playing" and "audible" are
different things: a YouTube player will roll happily, clock advancing, while
muted or at volume 0, and nothing in the page can tell. So the volume is **read
back and compared** every quarter second; a player that will not take the
number is rebuilt, and a rebuilt one that still refuses is failed over rather
than left lying about.

The one thing the player cannot do is a video whose **owner has switched
embedding off** (a fair number of official music videos). Those — and only
those — fall through to a **mirror**: a Piped or Invidious instance from
`Config.Music` that proxies the audio as an ordinary HTTP stream. Mirrors are
third-party and most public ones are down at any given moment, so treat them as
the escape hatch they are; if your server is busy, run your own and put it
first. If the list is empty or all of it is down, the track says so and the
queue moves on.

Nothing is ever left playing into silence. A video that will not start says so
and the queue moves on, and after three failures in a row it stops and tells
you to run `/carradiosound`.

## ⚠ Read this before debugging any silence
**FiveM does not mix NUI audio into the game.** The engine's CEF audio sink is
disabled upstream (`NuiAudioSink.cpp` — the `SetAudioSink` call is commented
out), so every sound this tablet makes leaves through Chromium's own audio
service, to the **Windows default playback device**, in its own process audio
session. Two consequences, and between them they explain most reports of "the
game has sound but the radio doesn't":

- GTA is set to output to your headset while the Windows *default* device is
  the monitor or the speakers. Game audio is perfect; the tablet plays
  flawlessly into the wrong output. **Set your headset as the Windows default
  device**, not just as GTA's device, and restart FiveM — Chromium picks its
  endpoint at startup.
- The Windows **Volume Mixer** shows a separate row for the FiveM Chromium
  subprocess, which can be muted or at zero on its own. That row only exists
  *while something is playing*, so look while a track is up.

Nothing in this resource can detect or fix either of those, which is why
`/carradiosound` plays a shipped `.wav` **out loud for four seconds** and then
asks you, in the console, whether you heard it. That single answer splits the
whole problem in two.

**`/carradioaudio mirror | embed | auto`** is the escape hatch for the other
half. A YouTube video plays inside a cross-origin iframe, and no browser API
can tell the page whether those samples reached a speaker — the player can
report itself rolling, unmuted, at volume 68 and still be inaudible. If the
shipped `.wav` is audible and only YouTube is not, `mirror` takes the track off
the iframe and onto a plain `<audio>` element in the page itself, mid-song,
without losing your place. It needs a working Piped/Invidious instance in
`Config.Music`. The same three buttons are on the Music app's **Sound check**
page, along with a live read-out of the player, the 3D level and the log.

**Run `/carradiosound`** and read the F8 console. It tests each link separately,
so the answer is specific rather than "no sound":

| What it says | What it means |
|---|---|
| `shipped .wav played here: NO` | Not YouTube at all — the game is muted, on the wrong output device, or muted in the Windows volume mixer. Nothing else in the list can matter until this is `YES` |
| `can reach the internet: NO` | A firewall, VPN or DNS is blocking the game's browser specifically |
| `the embedded player runs: YES` | The whole chain works. A track that is still silent is *that video* — pick another upload of the same song |
| `the embedded player runs: NO` + `youtube error code: 101/150` | That upload forbids embedding; the mirrors are tried next |
| `the embedded player runs: NO` + `youtube error code: 153` | YouTube would not accept the page as an embedder — an old FiveM build still serving the NUI from `nui://`. Update the artifacts |
| `the embedded player runs: NO`, no code | Usually an ad-blocking DNS that allows `youtube.com` but blocks `googlevideo.com` / `ytimg.com` |
| `in a vehicle: NO` | The stereo only plays inside a car — that is deliberate |
| `vehicle is networked: NO` | The car is client-side only, so nothing can be broadcast from it |

If searching returns nothing at all for every query, the problem is the
**server's** internet rather than yours — the console prints the HTTP status
InnerTube answered with.

## Car alarm
The alarm arms itself when the vehicle is **locked with the engine off** and
nobody is in the driver's seat, and it sounds if somebody tries the doors or
starts damaging the bodywork while it is armed. Unlocking it, or starting the
engine, disarms it. The owner is told what happened, because on a roleplay
server they are usually not looking at the car when it goes off.

It watches **one vehicle** — the last one the player was sitting in — and only
polls at 250 ms when that car is armed and within `Config.Alarm.Range`;
otherwise it sleeps. Sweeping every vehicle entity in the world to find one
that might be theirs would cost real frame time and still get ownership wrong.

Tune it in `Config.Alarm` (`Enabled`, `Horn`, `Duration`, `Cooldown`, `Range`,
`DamageHit`). Each player can switch the whole thing, or just the horn, off in
**Settings → Vehicle**, and there is a **Test** button there that fires it once
on the car you are in so you can hear what the street hears.

## Startup sequence
The unit powers up — the mark and the chime — on the **first open of an engine
session**, and goes straight to the home screen on every open after it. A
session starts when you get into a different vehicle, or when the key is cycled
(engine off → on) on the one you are already in. Opening the unit with a dead
engine does not spend the boot: it plays on the open after the key actually
turns.

It is a **hand-off, not a loading screen**, and it takes about 700 ms. What used
to be here ran for 3.45 seconds and showed a progress bar and four status lines
("Powering on", "System check", "Vehicle link", "Loading profile") — none of
which was waiting for anything. Everything the unit draws is built
synchronously before the first frame of the sequence, so the whole thing was a
report on work that had already finished, sat through on every key cycle. The
mark now scales in, the veil opens, and the interface is there.

Tune it in `Config.Boot` (`Enabled`, `Sound`, `Duration`, `Logo`). The chime also
obeys each player's **Interface sounds** switch in Settings, so anyone who has
turned UI sound off does not get a fanfare either. `/carradioboot` arms the next
open for testing without cycling the key.

The mark is **drawn, not loaded** — SVG strokes in `html/index.html` that take
the player's accent colour with them, so there is no image to swap out for a
re-colour. There is deliberately **no wordmark**: the name of the software
belongs in Settings. To use your server's own logo instead, drop a square PNG in
`html/img/` and point `Config.Boot.Logo` at it (`'img/myserver.png'`);
`html/img/*.png` already ships in `fxmanifest.lua`, so there is nothing else to
add.

The chime is `html/sfx/startup.wav`, preloaded from a real `<audio>` element in
the page. If that file cannot be fetched — not in `files{}`, a stale CEF cache,
a build that will not take the codec — the NUI **synthesises the same motif** and
uses that instead, so the startup is never silent for want of an asset. Either
way it prints one line to the F8 console saying which of the three causes of
silence it hit (missing clip / autoplay gate / wrong Windows output device); the
third is what `/carradiosound` is for.

## Config highlights (`config.lua`)
- `Config.DispatchJobs` — which jobs receive Police/Ambulance/Fire/Mechanic calls.
- `Config.Places` / `Config.Favorites` — nav search list and the four saved places.
- `Config.FuelStations` — Fuel app list + where "prepay full tank" is allowed (`FuelPayRadius`).
- `Config.Tracks` — the tracks that ship in every player's library. `url` overrides `file` with any direct mp3/ogg stream; no extra resource is needed either way.
- `Config.Music` — everything the Music app needs. `Persist` (server-side libraries on/off), `Language` / `Country` (which decide whether searching “verão” gives Portuguese results or American ones), `Mode` (`auto` / `embed` / `mirror`), `Quality`, and the Piped / Invidious fallbacks used only for videos that forbid embedding.
- `Config.JobOffers` — Dispatch job board; accepting fires the `apex_carradio:jobAccepted` hook (client + server) for integration.
- `Config.FuelSync` — `statebag` also writes the `fuel` statebag for ox_fuel/LegacyFuel-style resources.
- `Config.Boot` — the startup sequence: `Enabled`, `Sound`, `Duration` (ms the mark is on screen, clamped to 350–2000 in the NUI), `Logo` (your own mark instead of the drawn one).
- `Config.Alarm` — the car alarm: `Enabled`, `Horn`, `Duration`, `Cooldown`, `Range`, `DamageHit`.
- `Config.HUDPosition` — which corner the drive HUD starts in (`tl` / `tr` / `bl` / `br`). Each player can move it in Settings → Display.

## Languages
The whole unit ships in **English, Português, Español, Français and Deutsch** — every
screen, every app, the notifications raised from Lua and the dispatch notes the
server sends to units on duty (each officer reads them in their own language).
The language is a per-driver setting (Settings → Display → Language) saved with
the rest of their profile; `Config.DefaultLocale` is only what a new profile
starts on. The spoken guidance and VERA's voice stay English on purpose (an
English neural voice), though VERA answers typed or spoken questions in the
driver's language when the AI model is reachable.

Files, per language `xx`:
- `html/locales/xx.js` — the interface. `html/locales.js` is English and the
  reference; its header explains the two kinds of key.
- `locales/xx.lua` — the notifications raised from Lua (`CPT()` in
  `client/locale.lua`).

**To add a language**: copy `html/locales/pt.js` → `html/locales/xx.js` and
`locales/pt.lua` → `locales/xx.lua`, translate the right-hand sides, then list
both files — a `<script>` line in `html/index.html`, one line in `files` and
one in `client_scripts` of `fxmanifest.lua`. A key you have not translated
shows English, never a blank. Keep the `{placeholders}` and `%s` / `%d` exactly
as they are.

## Phone, in one paragraph
Every character gets a number (`Config.Phone.NumberFormat`); contacts, calls, history and texts live on the server (oxmysql if it runs, else `data/phone.json`). Calls carry voice through pma-voice call channels (or the game's own voice channels) and ring with the tablet shut — a card at screen level, `Y` answers, `N` declines or hangs up. `Config.Emergency` numbers ring every on-duty player of their jobs at once and drop a dispatch note + blip. If the server already runs a phone, `Config.Phone.System` plugs the unit into it (`shared/phone_bridge.lua` is the file to edit for any other phone). **Showcase mode** (`Config.Phone.Showcase = true`) stages the other side of the line for videos: any number answers, texts get replies, and `/carradiodemo call` / `/carradiodemo text` ring or text you.

## What was removed, and why
- **Garage** duplicated whatever garage resource the server already runs, and read a `player_vehicles` / `owned_vehicles` table this resource has no business owning.
- **Dashcam** recorded nothing. It watched body health and wrote a fake "clip" with an invented duration and timestamp into a list, over a storage bar computed from the number of entries.

Both are gone end to end — registry entry, screen, renderer, NUI message, client callbacks, the collision-logging thread and the server-side SQL. Nothing is left dangling.

## Notifications
Everything the unit reports goes through **ox_lib** (`exports.ox_lib:notify`,
top-right, typed inform/success/warning/error) — the resource ships no toast of
its own. If `ox_lib` is not running it falls back to the game's own feed, so it
still works standalone.

## Notes
- The whole NUI avoids `backdrop-filter` (renders as black boxes in FiveM CEF).
- Fonts (Manrope, DM Mono) are self-hosted in `html/fonts` — no internet needed.
