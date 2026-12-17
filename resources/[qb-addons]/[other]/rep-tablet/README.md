# rep-tablet (VBRP Tablet 2.0)

The tablet item (`tablet`, `/tablet`, key K), rebuilt for Vice Beach Roleplay. The group system underneath is still the original Rep one (same events and exports), the whole interface and the apps are new.

## Apps

| App | What it does |
|-----|--------------|
| Job Center | Every job on the server with what it pays, how it works, where it starts (GPS button), and your level in that job's track. Filters and search. Hidden jobs need the VPN item. |
| My Jobs | Your saved jobs from `vbrp-multijob`: switch, clock in and out, slots. |
| Career | Your vbrp-economy progress: overall level, Beach Coins, every track with XP and reputation tier. |
| Crews | Group lobby, crew room and task list for crew jobs. Only shows when at least one job has `crew = true`. |
| Places | GPS shortcuts (hospital, police, bank, airport...). |
| Pulse | A small social feed. Posts, image links (https, allowed hosts only), likes, delete your own. |
| Civil Portal | Opens the civilian MDT (needs `ps-mdt`). |
| Settings | Wallpaper, accent colour, brightness, tablet size, 24 hour clock, sound. Saved on the player's computer. |

Home shows the in-game time and weather, your job with a clock in/out button, and your bank and cash.

## Configure (`config.lua`)

- `Config.JobCenter`: add or edit jobs (label, icon, category, pay, track, GPS coordinates, steps). The coordinates were taken from the job scripts' own configs.
- `Config.Places`: the GPS shortcuts.
- `Config.Feed.imageHosts`: which hosts Pulse accepts image links from.
- `Config.VpnItem`: the item that unlocks hidden jobs and hides your name in crews.

## Crew jobs

A job with `crew = true` lets players form crews of up to `mem`. A job script drives it with the group exports (`getGroup`, `setJobStatus`, `GroupEvent`, `NotifyGroup`, `resetJobStatus`) and starts when the leader presses "Start the job" (`rep-tablet:client:readyforjob`, plus the job's own `startEvent`). None of your current jobs use crews, so the app is hidden for now.

## Changed from the original

- New interface (no jQuery, no large images, nothing built from game text with innerHTML).
- Real in-game weather and time instead of "Ha Noi".
- The Job Center lists this server's jobs; the old Google and map-image apps are gone.
- No fake loading delays when creating or joining a crew.
- Feed: https links to an allow-list of image hosts only; staff (`admin`) can delete any post.
- `ps-ui` is no longer needed.
