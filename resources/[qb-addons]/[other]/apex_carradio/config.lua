Config = {}

-- ─── General ────────────────────────────────────────────────────────────────
Config.Command        = 'carradio'   -- /carradio toggles the head unit
Config.DefaultKey     = 'F5'        -- default key mapping (players can rebind in FiveM settings)
Config.AllowPassenger = true        -- passengers can open the unit (vehicle controls stay driver-only)
Config.MinimumClass   = nil         -- set to a table like {[13]=true,[14]=true,[15]=true,[16]=true} to BLOCK classes (cycles/boats/heli/planes). nil = block 13/14/15/16 by default

-- ⚠ EVERY WAY IN IS SEPARATELY SWITCHABLE. A server that already binds M, or
-- that opens the unit from its own inventory/phone via the exports, should be
-- able to turn OFF the parts it does not want without editing client code —
-- and a keybind you cannot remove is a keybind that fights the other script.
--   · a keymapping cannot be unregistered once FiveM has seen it, so this is
--     read at resource start and never again;
--   · `exports.apex_carradio:open()` always works, whatever is switched off.
Config.Binds = {
    Key       = true,   -- register the keybind (FiveM Settings › Key Bindings › FiveM)
    Command   = true,   -- register /carradio (and make it usable from chat)
    Assistant = true,   -- register the hold-to-talk key for VERA
    AiCommand = true,   -- register /vera — opens the assistant, click-to-talk
}

-- The drive HUD: the turn-by-turn card and now-playing pill that stay on
-- screen while the tablet is CLOSED. It is read-only and never takes focus,
-- so it cannot swallow a click. Set false if your server already has a HUD
-- in that corner.
Config.HUD = true
-- Which corner it starts in. Each player can move it in Settings › Display,
-- and their choice is saved against the character.
--   'tl' top left · 'tr' top right · 'bl' bottom left · 'br' bottom right
Config.HUDPosition = 'tl'

-- ─── Car alarm ──────────────────────────────────────────────────────────────
-- The alarm arms itself when the car is LOCKED and the ENGINE IS OFF, and goes
-- off if somebody tries the doors or damages the bodywork while it is armed.
-- Unlocking it, or starting the engine, disarms it. Each player can turn the
-- whole thing (and the horn separately) off in Settings › Vehicle.
--
-- It only ever watches vehicles the player OWNS THE KEYS TO in the sense that
-- matters here: the last vehicle they were sitting in. Watching every car on
-- the street would be a per-frame entity sweep for no gain.
Config.Alarm = {
    Enabled   = true,
    Horn      = true,     -- false = hazards and the notification only, no noise
    Duration  = 12000,    -- ms the alarm runs before it gives up
    Cooldown  = 20000,    -- ms before the same car can sound again
    Range     = 45.0,     -- m from the car within which the owner gets notified
    -- How much body damage (0-1000 scale) counts as "somebody is hitting it".
    -- Low enough to catch a crowbar, high enough to ignore a passing scrape.
    DamageHit = 12.0,
}

-- ─── Startup sequence ───────────────────────────────────────────────────────
-- The head unit powers up — the mark and the chime — on the FIRST open of an
-- engine session, and goes straight to the home screen on every open after it.
-- A session starts when you get into a different vehicle, or when the key is
-- cycled (engine off → on) on the one you are already in.
--
-- It is a HAND-OFF, not a loading screen: the progress bar and the four fake
-- status lines are gone, because nothing was ever waiting on them. The mark
-- scales in, the veil opens, the interface is there.
--
-- ⚠ OFF BY DEFAULT. The unit opens straight onto the home screen: no mark, no
-- veil, no chime. It is the right default for a control you press while
-- driving — the sequence sat between the keypress and the screen every time
-- you got into a car, and the sound plays through the WINDOWS default output
-- device rather than the game's (see the note by mxDiag in client/music.lua),
-- so on a lot of setups it also came out of the wrong speakers at the wrong
-- volume. Set Enabled = true to have it back; nothing else needs changing.
Config.Boot = {
    Enabled  = false,
    Sound    = false,   -- the startup chime (also obeys the player's Interface sounds switch)
    Duration = 700,     -- ms the mark is on screen; clamped to 350–2000 in the NUI
    -- nil draws the built-in Vaultline mark, which takes the player's accent
    -- colour with it. To use your server's own instead, drop a square PNG in
    -- html/img/ and name it here — html/img/*.png already ships, so there is
    -- nothing to add to fxmanifest.
    Logo     = nil,     -- e.g. 'img/myserver.png'
}

-- ─── Appearance defaults (each player can change them in Settings) ─────────
Config.DefaultTheme  = 'dark'       -- 'dark' | 'light'
Config.DefaultAccent = '#0088FF'
Config.DefaultUnits  = 'km/h'       -- 'km/h' | 'mph'
-- Interface language. Ships with 'en', 'pt', 'es', 'fr', 'de' — one file per
-- language in html/locales/ (the screens) and locales/ (the notifications from
-- Lua); adding a sixth is a copy-paste job with no code change, see the header
-- of html/locales.js and the README.
--
-- ⚠ THIS IS ONLY THE DEFAULT. The language is a per-DRIVER setting (Settings ›
-- Display › Language) saved to KVP like the theme and the sidebar, so changing
-- this does NOT re-language players who have already picked one for themselves.
Config.DefaultLocale = 'en'
-- How large the head unit sits over the game, 0.75 … 1.25 (1.0 = fills ~80% of
-- the shorter screen axis). Each player can change it in Settings › Display ›
-- Screen size; this is only the value a NEW profile starts on.
Config.DefaultScale  = 1.0

-- ─── Feature switches ───────────────────────────────────────────────────────
Config.EnableTuning   = true        -- underglow / paint / ride height from the Tuning app
Config.EnableAutopark = true        -- automatic parking maneuver
Config.EnablePayments = true        -- wallet fuel payments (bank money via framework)
-- The Belt toggle on the Vehicle screen's control rail. Fastened = the driver
-- cannot leave the car (F does nothing and says why) and cannot be thrown
-- through the windscreen. Turn it off if the server already runs a seatbelt
-- script; other resources can read it with exports.apex_carradio:IsSeatbeltOn()
-- or listen for the client event 'apex_carradio:seatbelt' (true/false).
Config.EnableSeatbelt = false -- VBRP: apex_hud already provides the seatbelt (B)
Config.FuelPricePerLiter = 1.6      -- $ per fuel unit when prepaying a full tank
Config.TollPrice         = 12.0     -- generic toll payment button

-- Optional fuel resource integration. 'statebag' works with ox_fuel/LegacyFuel-style
-- resources that read the vehicle "fuel" statebag; the native fuel level is always set too.
Config.FuelSync = 'statebag'        -- 'statebag' | 'native'

-- ─── VERA · the in-car voice assistant ──────────────────────────────────────
-- Same engine as apex_ainpcs: Edge neural TTS (free, no key) + GROQ Whisper
-- speech-to-text + a GROQ LLM brain. Put your GROQ key in server.cfg:
--     set carradio_api_key "gsk_..."      (or reuse: set groq_api_key "gsk_...")
Config.AI = {
    Enabled  = true,
    Name     = 'Vera',                     -- wake word / assistant name
    Key      = 'LMENU',                    -- hold to talk (Left Alt) — rebindable in FiveM settings
    Command  = 'vera',                     -- /vera — opens her, click-to-talk (Config.Binds.AiCommand)
    -- ⚠ LEAVE THIS EMPTY HERE. This file is shared with every client; the key
    -- goes in server/ai_key.lua, which sets this same field server-side only.
    ApiKey   = '',
    -- Requests a player may make per minute (voice or typed). Every one costs
    -- a Whisper and a model call on YOUR key; a real driver asks a few times a
    -- trip, a script asks constantly. 10 is generous.
    PerMinute = 10,
    Language = 'auto',                     -- 'auto' | 'en' | 'pt' …  (Whisper hint)
    -- ⚠ MODELS GET RETIRED, AND A RETIRED MODEL IS A **404** — which reads in
    -- game as "AI error 404" and looks like a broken key. The server does NOT
    -- trust this name: on a model_not_found it asks GROQ which models the key
    -- can actually use, switches to the best one and prints the name to the
    -- console so you can paste it back in here. `/carradioai` lists them on
    -- demand. Leave the defaults alone unless you want a specific model.
    -- ⚠ ALSO: a GROQ project can have models BLOCKED ("blocked at the project
    -- level", HTTP 403). Nothing here can fix that — open
    -- console.groq.com/settings/project/limits and enable the chat models
    -- for the project the key belongs to. Until then only the built-in rules
    -- answer (commands, the car, the phone, jokes), not free conversation.
    Model         = 'openai/gpt-oss-120b',
    ModelFallback = 'openai/gpt-oss-20b',
    -- Ordered preference used when the configured model is gone. First one the
    -- key can reach wins. Anything not on this list still works: the picker
    -- falls back to whatever chat model the API reports.
    ModelPrefer = {
        'openai/gpt-oss-120b',
        'qwen/qwen3.8-27b',
        'qwen/qwen3.6-27b',
        'moonshotai/kimi-k2-instruct',
        'llama-3.3-70b-versatile',
        'meta-llama/llama-4-maverick-17b-128e-instruct',
        'meta-llama/llama-4-scout-17b-16e-instruct',
        'openai/gpt-oss-20b',
        'qwen/qwen3-32b',
        'llama-3.1-8b-instant',
    },
    SttModel  = 'whisper-large-v3-turbo',  -- speech-to-text model (also switchable if retired)
    Voice     = 'en-US-JennyNeural',       -- try pt-PT-RaquelNeural, en-GB-SoniaNeural…
    -- The turn-by-turn guidance voice. Unset, it follows Voice above, so the
    -- assistant and the GPS sound like the same person. Set it to give the
    -- navigation a voice of its own:
    -- NavVoice = 'en-GB-SoniaNeural',
    VoiceRate = '+6%',
    CacheMax  = 120,                       -- server-side synthesised clips kept

    -- ─── how she appears on screen ──────────────────────────────────────────
    -- She is a CORNER ISLAND, not a modal in the middle of the road: a small
    -- pill that sits with the drive HUD while music plays, and grows into the
    -- listening card when you talk to her. Set Island = false for the old
    -- centred card.
    Island      = true,
    -- Show the now-playing pill in that corner whenever the stereo is on,
    -- even with no route and the tablet shut.
    IslandMusic = true,
    -- Blur the head unit behind her while she is listening. Real CSS blur on
    -- the tablet itself (the game underneath cannot be blurred from a NUI).
    Dim         = true,
}

-- ─── Phone · calls and messages ─────────────────────────────────────────────
-- The head unit has a phone of its own: a number per character, a contact
-- list, real calls between players (voice through pma-voice / mumble) and
-- text messages, all kept on the server and delivered live. Nothing else is
-- needed for it to work.
--
-- If the server already runs a phone, the unit plugs into it so the driver
-- keeps ONE number, ONE inbox and ONE contact list between the phone in
-- their pocket and the screen in the dash. Set System to that phone, or leave
-- 'auto' and the first one running is used. Anything a given phone does not
-- expose (see server/phone_bridge.lua) falls back to the unit's own engine,
-- so calls and texts between two head units always work whatever is
-- installed. The console prints what was picked at start.
Config.Phone = {
    Enabled = true,
    -- 'auto' | 'standalone' | 'apex_phone' | 'lb-phone' | 'qb-phone' | 'qs-smartphone'
    -- | 'qs-smartphone-pro' | 'npwd' | 'gksphone' | 'roadphone' | 'yseries'
    -- | 'high-phone' | 'okokphone'
    System = 'auto',
    -- with 'auto', the first of these that is RUNNING wins; none → standalone
    AutoOrder = { 'apex_phone', 'lb-phone', 'qs-smartphone-pro', 'qs-smartphone', 'qb-phone',
                  'npwd', 'gksphone', 'roadphone', 'yseries', 'high-phone', 'okokphone' },
    -- Standalone numbers. Every '#' becomes a digit; the rest is kept as
    -- written. Keep the prefix clear of the Emergency numbers below.
    NumberFormat = '555-####',
    -- What the other side sees when you call or text them and they do not
    -- have you saved: 'name' (the character's name) or 'number'.
    CallerId = 'name',
    -- Voice for standalone calls: 'auto' | 'pma-voice' | 'mumble' | 'none'
    -- ('auto' = pma-voice when it is running, else the game's mumble channels)
    Voice = 'auto',
    VoiceChannelBase = 4000,  -- call channels count up from here; keep clear of your radio channels
    RingSeconds = 25,         -- unanswered after this → missed call
    MaxCallMinutes = 0,       -- 0 = no limit
    HistoryKeep = 60,         -- calls kept in Recents, per character
    MessagesKeep = 200,       -- messages kept per conversation, per character
    -- A text that arrives while you are DRIVING is read out by the assistant
    -- (the same neural voice), so nobody has to look down at the screen.
    ReadAloud = true,
    -- Answer / decline an incoming call with the tablet SHUT (FiveM keybinds;
    -- players can rebind them in Settings › Key Bindings). The decline key also
    -- hangs up a call in progress.
    AnswerKey  = 'Y',
    DeclineKey = 'N',
    -- The unit only opens from a seat, so calls are PLACED from a car; they
    -- can be RECEIVED anywhere. Set true to let exports/other scripts place a
    -- call for a player on foot.
    AllowOnFoot = false,
    -- Keep numbers, contacts, history and messages across restarts: oxmysql
    -- when it is running (table apex_carradio_phone, created on start), else
    -- data/phone.json inside this resource.
    Persist = true,
    -- SHOWCASE / DEMO MODE. For recording videos or trying the unit alone on
    -- a server: a call to ANY number or name is answered by the other side
    -- after a few seconds (no real voice, the call card, timer and history
    -- behave exactly as with a real player), a text to an unknown number gets
    -- a reply, and two chat commands stage incoming traffic:
    --     /carradiodemo call [name]     someone rings you (answer with Y)
    --     /carradiodemo text [name]     someone texts you
    -- Leave it OFF on a live server: calls to numbers nobody holds would look
    -- connected.
    Showcase = false,
}

-- ─── Emergency numbers ──────────────────────────────────────────────────────
-- Dialled on the keypad, tapped in the SOS app, or said to the assistant
-- ("call the police", "liga para a ambulância"). A call to one of these RINGS
-- EVERY ON-DUTY PLAYER of the jobs at once: the first to answer takes it and
-- the others see "answered elsewhere". With `dispatch = true` a dispatch note
-- and a map blip also go to those jobs — straight away, so the call still
-- lands even when nobody picks up. A text sent to one of these numbers is
-- delivered to every unit on duty as a dispatch message.
Config.Emergency = {
    { number = '911', label = 'Police',    jobs = { 'police', 'sheriff' },  color = '#0088FF', dispatch = true,  blip = { sprite = 280, colour = 1 } },
    { number = '912', label = 'Ambulance', jobs = { 'ambulance', 'ems' },   color = '#ff4245', dispatch = true,  blip = { sprite = 153, colour = 1 } },
    { number = '913', label = 'Fire',      jobs = { 'fire', 'ambulance' },  color = '#ff9230', dispatch = true,  blip = { sprite = 436, colour = 47 } },
    { number = '914', label = 'Mechanic',  jobs = { 'mechanic', 'bennys' }, color = '#ff9230', dispatch = false, blip = { sprite = 446, colour = 5 } },
    { number = '915', label = 'Taxi',      jobs = { 'taxi' },               color = '#ffd600', dispatch = false, blip = { sprite = 198, colour = 5 } },
}
-- The words the assistant understands for each service, both languages.
-- Add your own ("cops", "bófia"…) — the label itself always works.
Config.EmergencyWords = {
    Police    = { 'police', 'cops', 'the law', 'sheriff', 'lspd', 'policia', 'bofia' },
    Ambulance = { 'ambulance', 'ems', 'medic', 'medics', 'paramedic', 'paramedics', 'ambulancia', 'medico', 'medicos', 'hospital' },
    Fire      = { 'fire', 'fire brigade', 'firefighters', 'fire department', 'bombeiros', 'incendio' },
    Mechanic  = { 'mechanic', 'a mechanic', 'tow', 'tow truck', 'roadside', 'mecanico', 'reboque', 'oficina' },
    Taxi      = { 'taxi', 'a taxi', 'a cab', 'cab' },
}

-- ─── Dispatch / SOS ─────────────────────────────────────────────────────────
-- Which framework jobs receive the SOS app's services. Services that match an
-- Emergency label above use ITS jobs; this table only covers the rest.
Config.DispatchJobs = {
    ['Police']         = { 'police', 'sheriff' },
    ['Ambulance']      = { 'ambulance', 'ems' },
    ['Fire']           = { 'fire', 'ambulance' },
    ['Mechanic']       = { 'mechanic', 'bennys' },
    ['Location share'] = { 'police', 'sheriff', 'ambulance', 'ems' },
}

-- ─── Fixed contacts ─────────────────────────────────────────────────────────
-- Shown to EVERY driver on top of their own saved contacts: dispatch desks,
-- the garage, a taxi rank. `phone` can be an Emergency number (the call rings
-- that service) or any other number; `job` set means the call also drops a
-- "X is calling you" note to everyone on that job.
Config.Contacts = {
    { name = 'Dana Kovac',   role = 'Dispatch', phone = '911',      color = '#0088FF', job = 'police'   },
    { name = 'Miles Okafor', role = 'Mechanic', phone = '914',      color = '#ff9230', job = 'mechanic' },
    { name = 'Priya Raman',  role = 'Partner',  phone = '555-0188', color = '#ff375f' },
    { name = 'Toma Silva',   role = 'Garage',   phone = '555-0203', color = '#34c759' },
    { name = 'Unit 4-12',    role = 'Squad',    phone = '555-0044', color = '#ff4245', job = 'police'   },
    { name = 'Nora Vance',   role = 'Client',   phone = '555-0311', color = '#6d7cff' },
}

-- ─── Navigation: searchable places + default favorites ─────────────────────
Config.Places = {
    { name = 'Legion Square',        addr = 'Downtown LS',        tag = 'City',    coords = vector3(195.2, -934.0, 30.7) },
    { name = 'LS International',     addr = 'Airport Blvd',       tag = 'Airport', coords = vector3(-1037.7, -2737.8, 20.2) },
    { name = 'Pillbox Hospital',     addr = 'Elgin Ave',          tag = 'Medical', coords = vector3(298.6, -584.4, 43.3) },
    { name = 'Mission Row PD',       addr = 'Sinner St',          tag = 'Police',  coords = vector3(428.4, -981.7, 30.7) },
    { name = 'Diamond Casino',       addr = 'Vinewood Park Dr',   tag = 'Leisure', coords = vector3(925.3, 46.5, 81.1) },
    { name = 'Del Perro Pier',       addr = 'Del Perro Beach',    tag = 'Leisure', coords = vector3(-1850.1, -1231.8, 13.0) },
    { name = 'Sandy Shores',         addr = 'Alhambra Dr',        tag = 'County',  coords = vector3(1961.2, 3740.5, 32.3) },
    { name = 'Paleto Bay',           addr = 'Great Ocean Hwy',    tag = 'County',  coords = vector3(-275.5, 6228.4, 31.5) },
    { name = 'Elysian Docks',        addr = 'Signal St',          tag = 'Work',    coords = vector3(129.5, -3072.5, 6.0) },
    { name = 'Benny\'s Garage',      addr = 'Alta St',            tag = 'Garage',  coords = vector3(-205.6, -1310.3, 31.3) },
    { name = 'Vespucci Beach',       addr = 'Vespucci Blvd',      tag = 'Leisure', coords = vector3(-1238.7, -1491.1, 4.4) },
    { name = 'Mirror Park',          addr = 'Mirror Park Blvd',   tag = 'City',    coords = vector3(1046.0, -740.5, 57.3) },
}
-- Indexes of Config.Places used as the four "Saved places" in the Nav app
Config.Favorites = { 9, 10, 1, 3 }

-- ─── Fuel & charge stations (Fuel app + wallet prepay proximity check) ─────
Config.FuelStations = {
    { name = 'Loop North Fuel',     info = 'Petrol · Diesel',        price = '$1.62/L', color = '#00dac3', coords = vector3(-70.2, -1761.8, 29.5) },
    { name = 'Grove St Gas',        info = 'Petrol · LPG',           price = '$1.58/L', color = '#ff9230', coords = vector3(-2096.2, -320.3, 13.2) },
    { name = 'Davis Ave Service',   info = 'Petrol · Repairs',       price = '$1.60/L', color = '#00c3d0', coords = vector3(179.9, -1562.1, 29.3) },
    { name = 'Little Seoul Pumps',  info = 'Petrol · 24h',           price = '$1.64/L', color = '#0088FF', coords = vector3(-724.6, -935.2, 19.2) },
    { name = 'Sandy Shores Fuel',   info = 'Petrol · Diesel',        price = '$1.49/L', color = '#ff4245', coords = vector3(1701.3, 6416.0, 32.8) },
    { name = 'Paleto Bay Depot',    info = 'Diesel only · fleet',    price = '$1.45/L', color = '#8e8e93', coords = vector3(161.1, 6641.2, 31.6) },
    { name = 'Airport Charge Hub',  info = 'DC 150 kW · 6 bays',     price = '$0.41/kWh', color = '#db34f2', coords = vector3(-320.1, -1471.5, 30.5) },
    { name = 'Ottos Autos Pumps',   info = 'Petrol · LPG · Repairs', price = '$1.55/L', color = '#34c759', coords = vector3(818.7, -1028.8, 26.4) },
}
Config.FuelPayRadius = 25.0        -- meters from a station to allow "Prepay full tank"

-- ─── Game radio stations shown in Music → Game radio ───────────────────────
Config.RadioStations = {
    { label = 'Los Santos Rock',   name = 'RADIO_01_CLASS_ROCK' },
    { label = 'Non-Stop-Pop',      name = 'RADIO_02_POP' },
    { label = 'Radio Los Santos',  name = 'RADIO_03_HIPHOP_NEW' },
    { label = 'Channel X',         name = 'RADIO_04_PUNK' },
    { label = 'Rebel Radio',       name = 'RADIO_06_COUNTRY' },
    { label = 'Soulwax FM',        name = 'RADIO_07_DANCE_01' },
    { label = 'West Coast Classics', name = 'RADIO_09_HIPHOP_OLD' },
    { label = 'Blue Ark',          name = 'RADIO_12_REGGAE' },
    { label = 'WorldWide FM',      name = 'RADIO_13_JAZZ' },
    { label = 'FlyLo FM',          name = 'RADIO_14_DANCE_02' },
    { label = 'The Lowdown',       name = 'RADIO_15_MOTOWN' },
    { label = 'Radio Mirror Park', name = 'RADIO_16_SILVERLAKE' },
}

-- ─── Music library ──────────────────────────────────────────────────────────
-- The tracks every player starts with. `file` points to a local file in html/
-- (4 original synth loops ship with the resource); set `url` to any direct
-- mp3/ogg stream URL to override (played by the NUI, no extra resource).
-- Players build the rest themselves from YouTube, and a track a player throws
-- out of their library stays out — removing one here removes it for everyone.
Config.Tracks = {
    { title = 'Neon Arterial', artist = 'Kasha Vell',   len = 16,  art = 'linear-gradient(135deg,#ff375f,#6155f5)', file = 'music/neon_arterial.wav', url = nil },
    { title = 'Vector Lights', artist = 'HALO/DRIFT',   len = 19,  art = 'linear-gradient(135deg,#00c0e8,#00c3d0)', file = 'music/vector_lights.wav', url = nil },
    { title = 'Late Exit',     artist = 'Mona Reyes',   len = 21,  art = 'linear-gradient(135deg,#ff9230,#ff4245)', file = 'music/late_exit.wav',     url = nil },
    { title = 'Underpass',     artist = 'Court & Vine', len = 15,  art = 'linear-gradient(135deg,#34c759,#0088FF)', file = 'music/underpass.wav',     url = nil },
}

-- ─── The Music app ─────────────────────────────────────────────────────────
-- It is YouTube. Not "a YouTube search box" — the app talks to the same private
-- API the YouTube Music website talks to, so searching gives you songs with the
-- artist, the album, the length and real cover art, plus albums, playlists and
-- artists as things you can open. Radios, autoplay and lyrics come from there
-- too. Nothing below needs a key, an account or a registration: it all works
-- the moment you start the resource.
--
-- HOW A TRACK IS ACTUALLY PLAYED
--   A real, off-screen YouTube player runs inside the game's browser, on the
--   PLAYER'S OWN machine, and YouTube serves the video straight to it. That is
--   the whole mechanism. There is no audio URL to resolve, no signature to
--   break, no link that expires in six hours and no third party that has to be
--   up. The server only ever searches and remembers who is playing what.
--
--   Resolving videos to audio URLs on the server cannot work and is not
--   attempted: YouTube answers a data-centre address with "Sign in to confirm
--   you're not a bot", and a URL it does hand over is signed for the address
--   that asked, so it plays nowhere else.
--
-- (Spotify is deliberately absent and cannot be added: its API serves metadata
--  only, playback needs a Premium account plus Widevine DRM, and FiveM's
--  browser has no Widevine — you would get a pretty list and total silence.)
Config.Music = {
    -- Where a player's likes, playlists and history are kept. `true` stores
    -- them against the CHARACTER on the server — oxmysql when it is running
    -- (table apex_carradio_music, created automatically), otherwise
    -- data/music_library.json inside this resource. `false` keeps them in the
    -- browser's own storage, which means they live on one PC and are gone the
    -- day the cache is cleared.
    Persist = true,

    -- Search language and country. This is what decides whether a driver
    -- searching "verão" gets Portuguese results or American ones.
    Language = 'en',
    Country  = 'US',

    -- 'auto'   — the embedded player, with the mirrors below as the fallback
    -- 'embed'  — the player only; a blocked video simply says so
    -- 'mirror' — skip the player entirely (only useful if you host your own)
    Mode = 'auto',

    -- Playback quality asked of the YouTube player. 'small' costs the least
    -- bandwidth on a busy server and sounds identical — the video is never
    -- shown, only heard. 'medium' is a safe middle. YouTube treats this as a
    -- hint and may ignore it.
    Quality = 'small',

    -- ⚠ BE REALISTIC ABOUT THESE. They are listed because they cost nothing to
    -- try, not because they can be relied on: at the time of writing most of
    -- the public instances below answered 500 or 502. Treat the list as a place
    -- to put YOUR OWN instance. If it is empty, or all of it is down, a video
    -- that forbids embedding simply says so and the queue moves on — which is
    -- the honest outcome.
    --
    -- They only ever matter for a video whose owner has switched embedding off
    -- (a fair number of official music videos). Everything else plays on the
    -- real player and never touches a mirror.
    Piped = {
        'https://pipedapi.kavin.rocks',
        'https://api.piped.private.coffee',
        'https://pipedapi.adminforge.de',
        'https://pipedapi.reallyaweso.me',
    },
    Invidious = {
        'https://inv.nadeko.net',
        'https://invidious.nerdvpn.de',
        'https://invidious.jing.rocks',
        'https://yewtu.be',
    },
}

-- ─── Dispatch job board (Jobs app). accept fires 'apex_carradio:jobAccepted' ─
Config.JobOffers = {
    { name = 'Cargo run — Pier 4',     pay = '$3,400', info = '12.4 km · 2 crates',      area = 'Elysian Island', color = '#00c0e8', coords = vector3(129.5, -3072.5, 6.0) },
    { name = 'Tow request — Davis',    pay = '$860',   info = '3.1 km · flatbed needed', area = 'Davis',          color = '#ff9230', coords = vector3(179.9, -1562.1, 29.3) },
    { name = 'Escort contract',        pay = '$1,950', info = '18.0 km · armed',         area = 'Paleto Bay',     color = '#6d7cff', coords = vector3(-275.5, 6228.4, 31.5) },
}

-- ─── Calendar events (cosmetic RP agenda) ───────────────────────────────────
Config.Events = {
    { time = '09:00', name = 'Vehicle inspection', where = 'Benny\'s Garage', color = '#ff9230' },
    { time = '12:30', name = 'Cargo pickup',       where = 'Elysian Docks',   color = '#0088FF' },
    { time = '16:00', name = 'Client meeting',     where = 'Diamond Casino',  color = '#6d7cff' },
    { time = '21:00', name = 'Street meet',        where = 'Del Perro Pier',  color = '#34c759' },
}
