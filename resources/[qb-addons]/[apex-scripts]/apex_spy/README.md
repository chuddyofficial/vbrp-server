# apex_spy · v1.0.0 "Blacksite"

A surveillance kit for FiveM that works for both sides of the law: a
placeable listening post with a full laptop interface, GPS trackers, hidden
microphones, body wires, spy cameras, signal repeaters, an earpiece and a
bug detector.
ESX Legacy, QBCore, QBox and standalone. Installation is in `INSTALL.md`.

## What it does

- **Listening post.** Use the station item, aim with the camera, turn with the
  wheel, ENTER. Laptop, cable and antenna go down as one assembly and the
  antenna head spins (faster while someone is on the laptop). E opens the
  laptop, G packs it up.
- **Laptop OS.** Tactical map of the whole state (restyled game map, pan and
  zoom), device rail with filters, inspector with battery ring, uplink bars,
  power modes and per device tools, live audio scope, event feed, coverage
  map, deploy overview with your inventory, network and crew management,
  personal settings. Keyboard 1..7 switches views, ESC closes.
- **GPS trackers.** Planted on the nearest vehicle. The SERVER reads the
  vehicle's position and speed, so a tracked car reports itself even with
  nobody from your network nearby. Breadcrumb trail, perimeter (geofence)
  alerts, speed alerts, GPS follow (a blip on your map that keeps moving
  after you close the laptop). Survives restarts: the tracker finds its
  vehicle again by plate.
- **Room microphones and body wires.** One way audio over pma-voice: the
  listener hears everyone inside the mic's range, quieter the further from
  the mic, and nothing goes back. Voice activity is real: bugged clients
  report when they talk, only while inside a live mic's range.
- **Spy cameras.** Fitted to any surface, then watched live from the laptop.
  The feed is not a picture of the world, it IS the world: a scripted camera
  renders from the device with the game's own security camera grade, and the
  laptop's workspace turns transparent so the feed shows through the window
  the interface leaves open, with the device list and readouts still around
  it. Drag to pan and tilt inside the limits it was fitted with, wheel to
  zoom, night vision, recentre. Where it points is kept on the server, so it
  stays put for the whole network and across restarts. It raises an alert
  when something moves into its cone, and it can also be pointed by hand at
  the camera itself, through its own view.
- **Earpiece.** Keeps the audio feed and alerts with you when the laptop is
  closed.
- **Detector.** Handheld sweep with a radar overlay, signal meter and geiger
  clicks that speed up as you close in. Devices in STEALTH mode are found
  from half the distance. Next to a device, E pulls it into your pockets
  and the owning network is told it went dark.
- **Smart batteries.** Every device drains in real time by type. LIVE, ECO
  (half the drain) and STEALTH (harder to detect, more drain) modes, alerts
  at 20% and 5%, offline at 0%. A spare battery item swaps it back to 100%.
- **Networks.** Jobs listed in the config share one network automatically.
  Everyone else has a private network and can create a pairing code at
  their laptop to build a crew.

## Files

```
config.lua                 everything a server owner changes
locales/_engine.lua        translation engine (English is the key)
locales/pt.lua             Portuguese
client/bridge.lua          framework, notifications, prompts (open on escrow)
client/props.lua           models, station assembly, worn props
client/world.lua           draws every device, prompts at devices
client/placement.lua       ghost placement, tracker and wire planting, battery swap
client/audio.lua           the listening end, voice activity reporting
client/target.lua          ox_target options (zones for fixed devices, entities for moving ones)
client/detector.lua        the sweep
client/camera.lua          the live camera feed
client/laptop.lua          NUI bridge, GPS follow, language
client/main.lua            item entry points, earpiece, exports
server/framework.lua       framework + inventory bridge (open on escrow)
server/access.lua          admin access, /spy_access (open on escrow)
server/db.lua              MySQL or data/spy.json
server/devices.lua         the registry, ticks, batteries, presence
server/audio.lua           listener sessions
server/main.lua            callbacks, actions, commands
html/                      the laptop and the HUD overlays
inventory_images/          item icons
install/                   item definitions for each inventory
stream/                    the eleven props
```

## Exports

Client:

```lua
exports.apex_spy:OpenLaptop()        -- nearest station within 3 m
exports.apex_spy:OpenLaptop(id)
exports.apex_spy:IsLaptopOpen()
```

Server:

```lua
exports.apex_spy:IsPlayerAdmin(src)
```

## Notes for server owners

- Positions, batteries, presence and audio routing are all computed on the
  server. Clients receive only what their network may see.
- The map raster in `html/img/map.jpg` is calibrated to the atlas bounds
  (`-4137.4, 8397.6, 4860.5, -5099.4`). Replace it with any 2:3 render of
  the same bounds and nothing else changes.
- `Config.laptop.theme.brand` re-tints the whole laptop. Players may pick
  their own accent in System; it is stored in their browser only.
