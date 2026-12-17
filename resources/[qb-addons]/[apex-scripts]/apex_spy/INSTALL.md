# apex_spy · installation

Drop the folder in `resources`, add `ensure apex_spy` to `server.cfg` after
`ox_lib` (and `oxmysql` if you use it), then register the eight items for
your inventory. No SQL to import: the tables are created on first start.

Requirements: **ox_lib**. Optional: **oxmysql** (otherwise devices live in
`data/spy.json`), **pma-voice** or **mumble-voip** for live one way audio.

## 1 · Items

| Item | What it is |
|---|---|
| `spy_station` | the listening post (laptop + cable + antenna), the only way into the laptop UI |
| `spy_tracker` | GPS tracker, planted on the nearest vehicle |
| `spy_mic` | hidden room microphone, stuck to any surface |
| `spy_wire` | chest wire, planted on the nearest person (or worn by yourself) |
| `spy_camera` | spy camera, fitted to a surface and watched live from the laptop |
| `spy_repeater` | signal repeater, stood on the ground to extend the coverage circle |
| `spy_earpiece` | keeps the audio feed and alerts with you after closing the laptop |
| `spy_detector` | handheld bug detector, finds and pulls devices |
| `spy_battery` | spare battery, swapped into a device in the field |

### ox_inventory
Paste `install/items_ox_inventory.lua` into `ox_inventory/data/items.lua`.
Images are served from `nui://apex_spy/inventory_images/`, nothing to copy.

### QBCore / QBox
Paste `install/items_qb.lua` into `qb-core/shared/items.lua` and copy the
PNGs from `inventory_images/` into your inventory's image folder.

### ESX without ox_inventory
Run `install/items_esx.sql`.

## 2 · Admins

Admins may open any station, run `/spykit [id]` (gives a full kit) and
`/spy_devices` (lists every device in the console). Grant it with:

```
add_ace group.admin apex.spy allow
```

`add_ace` in server.cfg only takes effect when the server STARTS. Stuck? Run
`/spy_access` in game: the console prints every check and why it said no.

## 3 · Networks

- Jobs listed in `Config.networks.jobNetworks` (police, sheriff by default)
  share ONE network: every officer sees every device the department placed.
- Everyone else has a private network, and can create a **pairing code** at
  their laptop. Someone who enters it at their own laptop joins the crew and
  their devices merge in.

## 4 · Live audio

Live audio rides on the voice resource's Mumble channels: the listener is
added as a LISTENER of the channels of everyone inside a mic's range and
never as a speaker, so the people being listened to hear nothing and see
nothing. This needs **pma-voice** (or mumble-voip). Without one, the
console says so at start, the laptop says so in the Audio view, and
everything else still works: voice ACTIVITY (who is talking, the scope, the
recorder log) comes from the bugged players' own clients.

`Config.audio.voiceResource` is `'auto'` (pma-voice first, then mumble-voip),
or force `'pma-voice'` / `'mumble-voip'` / `'none'`. The Record Server ships
with **pma-voice** installed and `ensure`d in server.cfg.

NUI sounds (geiger clicks, chimes) leave through the Windows default output
device, like every NUI sound in FiveM.

### Two way operator comms
On top of the one way mic feed, everyone on the same network shares a private
voice channel while their laptop is open (or, with an earpiece in, after they
close it), so an operator can TALK to you and you can reply. You speak on your
normal pma-voice radio key. The COMMS light in the laptop status bar shows the
channel is live. This needs **pma-voice** (mumble-voip uses a different radio
model, so with it comms stays off and the surveillance audio is unaffected).
Configure it in `Config.audio.comms`: `enabled`, `requireEarpiece` (only
operators with an earpiece get comms) and `channelBase` (the radio channels
this script uses, kept clear of your own radio script's numbering).

## 5 · Language

`Config.locale = 'en'` or `'pt'`, set once for the whole server. English is
the key: a missing translation shows the English text, never a blank.

## 6 · Commands and keys

| Where | Key / command |
|---|---|
| With ox_target | eye on the laptop or device: Open, Pack up / Pick up, Swap the battery (needs a battery) |
| Without ox_target, at the laptop | **E** opens, **G** packs up (own network) |
| Without ox_target, at a device you own | **G** picks it up, the battery item swaps the nearest device |
| Placing | mouse aims, **scroll** turns, **ENTER** places, **BACKSPACE** cancels |
| Detector on, next to a device | **E** pulls it |
| Detector on | **H** switches between other people's devices only and all devices (rebindable in GTA Settings, Key Bindings, FiveM) |
| Camera feed, in the laptop | drag to pan and tilt, wheel to zoom, buttons for night vision and centre |
| At a camera, with ox_target | Point the camera: mouse aims, wheel zooms, **ENTER** saves |
| `/spycamera` | fit a camera, same as using the item |
| `/spywire` | take off a wire you are wearing yourself |
| `/spyantena` | place a signal repeater (needs the item); `/spyantena remover` picks up the nearest one |
| `/spydetector` | admin: tune how the detector sits in the hand, saved for everyone in `data/detector_fit.json` |
| Laptop | **1..7** switch views, **ESC** closes |
| `/spykit [id]` | admin: give a full kit |
| `/spy_devices` | admin: list devices in the console |
| `/spy_access` | why you do or do not have admin access |
