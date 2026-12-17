--[[
    Apex Scriptz — apex_pausemenu — Shared Config
    ────────────────────────────────────────────────────────────
    Single source of truth for every user-facing setting. These keys
    are referenced BY NAME from the client, the server, and the NUI
    (they ride in the `bootstrap` message), so renaming a key breaks
    the build — change the VALUES, not the KEYS.

    No database is used. Anything that must persist (rules, pages,
    keybinds, announcements after an admin edits them) is written to
    JSON under data/ on the server. The tables in Config.defaults are
    the seed values used until an admin saves over them.
]]

Config = Config or {}

-- ═══════════════════════════════════════════════════════════
-- GENERAL
-- ═══════════════════════════════════════════════════════════
-- Verbose console logging for development. Leave false in production.
Config.debug   = false

-- Default UI language. The NUI ships a localStorage override per player,
-- but this is the server-wide default + the fallback locale key.
-- Supported out of the box: 'en' | 'pt' | 'es' | 'fr' | 'de'
Config.locale  = 'en'

-- Framework selection. 'auto' lets shared/framework.lua detect the
-- running framework (qbx_core → qb-core → es_extended). Force a value
-- only if you run more than one framework at once.
-- Supported: 'auto' | 'esx' | 'qb' | 'qbx'
-- VBRP: this server runs qb-core (Kakarot fork) only, so it is forced instead of auto-detected.
Config.framework = 'qb'

-- ═══════════════════════════════════════════════════════════
-- BRANDING — the wordmark shown top-left in the menu.
-- The LAST word of `name` is rendered in the brand accent colour
-- (matching apex_banking's ".wm-accent" treatment), so a name like
-- "XYZ RP" highlights "RP". Keep it short.
-- ═══════════════════════════════════════════════════════════
Config.brand = {
    name    = 'Vice Beach Roleplay',                     -- wordmark text (last word accented)
    tagline = 'Serious economy. Real stories.',          -- small blurb under the profile name

    -- Brand logo shown in the header (left of the wordmark). Accepts:
    --   • a full URL              → 'https://i.imgur.com/xxxx.png'
    --   • a file served by this resource (place it in html/) → 'logo.png'
    --     (any html/*.png is served — see fxmanifest `files`)
    --   • a path under another resource → 'nui://other_resource/web/logo.png'
    --   • '' (empty)              → fall back to the default pause icon
    logo    = 'vbrp_logo.png',   -- VBRP badge, served from html/vbrp_logo.png (the pack's own logo.png is still in html/)
}

-- ═══════════════════════════════════════════════════════════
-- THEME — the design tokens forwarded to the NUI on bootstrap.
-- These mirror the apex_banking :root palette so the pause menu
-- matches the rest of the Apex suite. `brand` is the accent the
-- NUI uses to recompute its colour scale (hex→hsl) and is also the
-- default swatch in the UI Settings accent picker.
-- ═══════════════════════════════════════════════════════════
Config.theme = {
    -- VBRP palette (same tokens as the vbrp-ui kit): pink accent, cyan secondary, dark canvas
    brand     = '#ff4f9e',   -- primary accent (VBRP pink)
    brandDark = '#e0357f',   -- pressed/darker brand
    bg        = '#0c0e14',   -- app background (dark canvas)
    bgCard    = '#161a24',   -- card surface
    bgRaised  = '#1d2230',   -- raised surface (rows, chips)
    border    = '#2a3042',   -- hairline dividers
    text      = '#eef1f8',   -- primary text
    info      = '#2fd8ee',   -- info (VBRP secondary cyan)
    success   = '#4ade80',   -- positive / money green
    warning   = '#fbbf24',   -- caution / yellow
    error     = '#ff5d6c',   -- danger / red
}

-- ═══════════════════════════════════════════════════════════
-- CURRENCY — how cash/bank values are formatted in the NUI.
-- position 'before' → "$1,250" | position 'after' → "1,250$"
-- ═══════════════════════════════════════════════════════════
Config.currency = {
    symbol   = '$',
    position = 'before',     -- 'before' | 'after'
}

-- ═══════════════════════════════════════════════════════════
-- NOTIFY — defaults for the built-in NUI toast fallback used when
-- no external notify resource is wired up. `duration` is in ms.
-- ═══════════════════════════════════════════════════════════
Config.notify = {
    title    = 'Vice Beach RP',   -- shown as the apex_notify title (client/apex_lib.lua routes to apex_notify first)
    duration = 4000,
    position = 'top-right',  -- top-right | top-left | bottom-right | bottom-left
}

-- ═══════════════════════════════════════════════════════════
-- UI SOUNDS — native GTA frontend sounds (no audio files needed)
-- played on open/close/navigate/hover for that premium, tactile feel.
-- Each is { name = '<sound>', set = '<soundset>' }. The default
-- HUD_FRONTEND_DEFAULT_SOUNDSET is always loaded, so these are safe.
-- Set enabled = false to silence the menu entirely.
-- ═══════════════════════════════════════════════════════════
Config.sounds = {
    enabled = true,
    open  = { name = 'SELECT',      set = 'HUD_FRONTEND_DEFAULT_SOUNDSET' },
    close = { name = 'BACK',        set = 'HUD_FRONTEND_DEFAULT_SOUNDSET' },
    nav   = { name = 'NAV_UP_DOWN', set = 'HUD_FRONTEND_DEFAULT_SOUNDSET' },
    hover = { name = 'NAV_UP_DOWN', set = 'HUD_FRONTEND_DEFAULT_SOUNDSET' },
    click = { name = 'SELECT',      set = 'HUD_FRONTEND_DEFAULT_SOUNDSET' },
}

-- ═══════════════════════════════════════════════════════════
-- CAPACITY — the "CURRENT PLAYERS" online/max readout.
-- 0 = auto-detect from the sv_maxClients convar at runtime; set a
-- positive number to hard-override the displayed maximum.
-- ═══════════════════════════════════════════════════════════
Config.maxPlayers = 0

-- ═══════════════════════════════════════════════════════════
-- PERMISSIONS — who may flip the menu into ADMIN MODE and save the
-- rules / pages / keybinds / announcements.
--   • adminAce    : an ACE permission checked with IsPlayerAceAllowed.
--                   Grant it in server.cfg, e.g.
--                   add_ace group.admin apex_pausemenu.admin allow
--   • adminGroups : framework groups that ALSO count as admin even
--                   without the ACE (ESX xPlayer.getGroup() /
--                   QB-QBX PlayerData.group).
--   • adminJobs   : framework JOBS whose holders count as staff/admin
--                   (e.g. a dedicated 'staff' job), matched case-
--                   insensitively against the player's current job name.
-- A player is admin if ANY of these checks passes. ONLY admins see the
-- ADMIN MODE button and can save rules/pages/keybinds/announcements.
-- ═══════════════════════════════════════════════════════════
-- VBRP: qb-core permission levels are god / admin / mod (QBCore.Config.Server.Permissions), resolved from the
-- staff ACE groups in server.cfg. Moderators are deliberately NOT here: they cannot edit rules/pages/news.
-- No job grants admin (the pack's default 'staff' job was removed so a job can never become an editor).
Config.adminAce    = 'apex_pausemenu.admin'
Config.adminGroups = { 'god', 'admin' }
Config.adminJobs   = {}

-- ═══════════════════════════════════════════════════════════
-- OPEN COMMAND — the RegisterKeyMapping command name used to bind
-- the pause-menu open key. The default '+esc' maps to the ESCAPE /
-- pause key so the menu transparently replaces the native one.
-- (A leading '+' makes it a press/release mapping in client/main.lua.)
-- ═══════════════════════════════════════════════════════════
Config.openCommand = '+esc'

-- ═══════════════════════════════════════════════════════════
-- ESC GUARD — ESC opens this menu only when no other menu wants it.
--
-- THE PROBLEM IT SOLVES: the player presses ESC to close something
-- else (inventory, phone, emote menu, job menu, a camera) and the
-- pause menu pops up on the same press.
--
--   • letGameDecide : true (recommended) = ESC opens this menu exactly
--                     when it would have opened GTA's own pause menu.
--                     Every script that uses ESC for its own menu blocks
--                     GTA's pause key while that menu is open (NativeUI,
--                     RageUI, vMenu, rpemotes, phones, inventories,
--                     cameras…), and we respect that, so this works with
--                     menus we have never heard of. false = old behaviour:
--                     ESC opens this menu even over those menus. Only
--                     set false if a script on your server blocks the
--                     pause key ALL the time (with Config.debug = true the
--                     console then says "another script blocked GTA's
--                     pause key" on every ESC).
--   • graceMs       : after ANY blocking state ends (another NUI closing,
--                     the native map closing, this menu closing…) the
--                     pause key is ignored for this long AND must be
--                     fully released before it counts again. 250–500 is
--                     the sweet spot; raise it if a heavy inventory still
--                     leaks through, lower it if reopening feels sluggish.
--   • blockStates   : LocalPlayer.state keys that, while truthy, block the
--                     menu. For resources that neither take NUI focus nor
--                     block the pause key. ox_inventory sets `invOpen`;
--                     add your own (LocalPlayer.state:set(...) from any
--                     resource).
--   • blockNative   : block while the native GTA frontend (the map/settings
--                     we hand the player to) is up, so ESC there returns to
--                     the game instead of bouncing into this menu.
--   • blockEsxMenus : ESC does nothing while an ESX menu (esx_menu_default
--                     / esx_menu_list) is open. Those close with BACKSPACE
--                     and don't block the pause key themselves.
-- ═══════════════════════════════════════════════════════════
Config.escGuard = {
    letGameDecide = true,
    graceMs       = 350,
    -- VBRP notes (checked against the installed resources):
    --   qb-inventory (APCode rework), qb-radialmenu, qb-menu, qb-input, ox_target (menu), qb-clothing, qb-garages,
    --   qb-vehiclekeys and z-phone (qb-phone) ALL take NUI focus while open, so "another NUI has focus" already
    --   keeps ESC from opening this menu; z-phone also blocks the pause key (controls 200/202/322) while open.
    --   None of them sets an `invOpen`/`phoneOpen` state; 'invOpen' is kept as a harmless generic key.
    --   Do NOT add 'inv_busy' here: qb-smallresources/qb-houses set it during progress bars and a cancelled
    --   harness bar can leave it stuck true, which would block this menu for that player until relog.
    blockStates   = { 'invOpen' },   -- e.g. { 'invOpen', 'phoneOpen' } — unknown keys are simply ignored
    blockNative   = true,
    blockEsxMenus = true,    -- no ESX on this server; harmless
}

-- ═══════════════════════════════════════════════════════════
-- FEATURE TOGGLES — every flag is honoured by BOTH the NUI render
-- (an element hides when its flag is false) AND the server (it will
-- not ship data the client cannot display). Flip anything off to
-- tailor the menu to your server without touching code.
-- ═══════════════════════════════════════════════════════════
Config.features = {
    -- Profile / info rows in the left sidebar
    playerInfo    = true,    -- the whole profile card
    playerFace    = true,    -- STEAM profile avatar in the player card (keyless, no camera/zoom; falls back to icon)
    charId        = true,    -- "ID #<srv id>" + "CID <identifier>"
    job           = true,    -- JOB row
    gang          = true,    -- GANG row
    cash          = true,    -- CASH row (money green)
    bank          = true,    -- BANK row
    playtime      = true,    -- PLAYTIME row (HH:MM)
    onlinePlayers = true,    -- CURRENT PLAYERS row (online/max)
    socials       = true,    -- SOCIALS block (Config.socials)

    -- Main column
    projectNews   = true,    -- PROJECT NEWS / announcements panel
    mapCard       = true,    -- MAP launcher card
    settingsCard  = true,    -- GAME SETTINGS launcher card

    -- Nav panels
    rules         = true,    -- RULES panel
    pages         = true,    -- PAGES panel
    keybinds      = true,    -- KEYBINDS panel
    uiSettings    = true,    -- UI SETTINGS panel

    -- Behaviour / chrome
    mapAnimation  = false,   -- play the map-holding emote on the player while the menu is open (off = no player animation)
    adminMode     = true,    -- expose the ADMIN MODE toggle (still permission-gated)
    quitButton    = true,    -- QUIT GAME button (top-right)
    notifications = true,    -- toasts the menu shows (saved / dup-key / waypoint / copied…). VBRP: on, routed to apex_notify
    themeToggle   = true,    -- dark/light moon-sun toggle in the top bar
    lightMode     = true,    -- allow the light palette at all
    accentPicker  = true,    -- accent colour picker in UI Settings
}

-- ═══════════════════════════════════════════════════════════
-- SOCIALS — buttons in the sidebar SOCIALS block. Each opens its
-- url via the open_url callback. icon = a Font Awesome 6.5.1 class.
-- Use realistic placeholder URLs and swap them for your own.
--
-- ADD / REMOVE is trivial — this is just an array of tables. To add a
-- social, copy a line and edit { id, label, icon, url }. To remove one,
-- delete (or comment out, with `--`) its line. The sidebar rail wraps
-- cleanly to multiple rows no matter how many you list, so there's no
-- hard limit. Browse icons at https://fontawesome.com/icons (free set).
--   • fa-brands fa-<name>  → brand glyphs (discord, youtube, x-twitter…)
--   • fa-solid  fa-<name>  → generic glyphs (globe for a website, etc.)
-- ═══════════════════════════════════════════════════════════
Config.socials = {
    -- ── Active examples (edit the urls to your own, delete any you don't use) ──
    -- Discord + store URLs are the ones already configured in Nexo_RPC (Config.DiscordUrl / Config.StoreUrl).
    { id = 'discord',   label = 'Discord',   icon = 'fa-brands fa-discord',      url = 'https://discord.gg/vicebeachrp' },
    -- STORE PLACEHOLDER: points at the current web store. When the in-game /shop is ready, either change this url
    -- or replace it with the navExtra command button shown in Config.navExtra below.
    { id = 'tebex',     label = 'Store',     icon = 'fa-solid fa-cart-shopping', url = 'https://store.vicebeachrp.xyz' },

    -- ── Not set up yet (the pack's xyzrp placeholder accounts were removed) — add real URLs and uncomment ──
    { id = 'tiktok',    label = 'TikTok',    icon = 'fa-brands fa-tiktok',    url = 'https://tiktok.com/@vicebeachrp' },
    { id = 'youtube',   label = 'YouTube',   icon = 'fa-brands fa-youtube',   url = 'https://youtube.com/@vicebeachrp' },
    -- { id = 'instagram', label = 'Instagram', icon = 'fa-brands fa-instagram', url = 'https://instagram.com/YOUR_HANDLE' },
    -- { id = 'twitter', label = 'X / Twitter', icon = 'fa-brands fa-x-twitter', url = 'https://x.com/YOUR_HANDLE' },
    { id = 'website', label = 'Website',     icon = 'fa-solid fa-globe',      url = 'https://vicebeachrp.xyz' },
}

-- ═══════════════════════════════════════════════════════════
-- NAV EXTRA — optional custom buttons appended to the top nav bar.
-- Each runs a configured action (a chat command or an external url)
-- through the nav_action callback. Leave empty for none.
-- action.type: 'command' (runs ExecuteCommand) | 'url' (open_url)
--              | builtins handled natively: 'map' | 'settings'
-- ═══════════════════════════════════════════════════════════
Config.navExtra = {
    -- Uncomment when the in-game store command exists (documented placeholder; the command name 'shop' is an assumption):
    { id = 'shop', label = 'Shop', icon = 'fa-solid fa-bag-shopping', action = { type = 'command', value = 'shop' } },
}

-- ═══════════════════════════════════════════════════════════
-- MAP ANIMATION — the "holding a map" emote played while the menu
-- is open (when Config.features.mapAnimation is on AND the player
-- has not toggled it off in UI Settings). Tweak the dict/name to
-- use a different scenario animation; flag 49 = looped + upper-body.
-- ═══════════════════════════════════════════════════════════
Config.mapAnim = {
    dict = 'amb@world_human_tourist_map@male@base',
    name = 'base',
    flag = 49,
}

-- ═══════════════════════════════════════════════════════════
-- DEFAULTS — the seed content for the four editable data sets.
-- The server loads these into memory on start, then prefers the
-- JSON files under data/ once an admin saves. Shapes (per contract):
--   rule         = { id, title, body(html), subpoints={ {id,title,body} } }
--   page         = { id, title, icon(fa), body(html), waypoint={x,y}|nil }
--   keybind      = { id, label, key, category }
--   announcement = { id, title, date(YYYY-MM-DD), body(html), image|nil, waypoint|nil }
-- Rich `body` strings are sanitised on render (safe tag whitelist).
-- ═══════════════════════════════════════════════════════════
-- VBRP: the pack's demo content (xyzrp Discord, fake "Season 3" news, fake job-center waypoint) was replaced with
-- neutral Vice Beach Roleplay starter content. The rules below are a generic RP baseline: the owner should review
-- and edit them in ADMIN MODE (ESC > ADMIN MODE) before launch. The first admin save writes the database row
-- (apex_pausemenu_data) and these seeds are no longer used; to re-seed a collection, delete its row and restart.
Config.defaults = {
    -- ─── Server rules ───────────────────────────────────────
    rules = {
        {
            id    = 'r1',
            title = 'Respect all players',
            body  = '<p>Treat everyone with respect. <b>Harassment, hate speech, racism and toxic behaviour</b> are not tolerated and lead to removal from the server.</p>',
            subpoints = {
                { id = 'r1s1', title = 'No discrimination', body = '<p>Zero tolerance for slurs or discrimination of any kind.</p>' },
                { id = 'r1s2', title = 'Keep it civil',     body = '<p>Disagreements happen. Handle them maturely, never with insults.</p>' },
            },
        },
        {
            id    = 'r2',
            title = 'Stay in character',
            body  = '<p>Keep roleplay immersive at all times. Use out-of-character chat only when strictly necessary.</p>',
            subpoints = {
                { id = 'r2s1', title = 'No metagaming',   body = '<p>Do not use information your character could not realistically know.</p>' },
                { id = 'r2s2', title = 'No powergaming',  body = '<p>Do not force actions on others without giving them a fair chance to respond.</p>' },
                { id = 'r2s3', title = 'Value your life', body = '<p>Act as a real person would when your life is in danger (NVL is punishable).</p>' },
            },
        },
        {
            id    = 'r3',
            title = 'Roleplay before robbery',
            body  = '<ul><li>Initiate proper roleplay before any hostile action.</li><li>No random deathmatch (RDM) or vehicle deathmatch (VDM).</li><li>Crimes need a clear in-character reason.</li></ul>',
            subpoints = {},
        },
        {
            id    = 'r4',
            title = 'Fair play and the economy',
            body  = '<p>Cheats, exploits, duplication, macros and third-party tools are not allowed. This is a <b>serious-economy</b> server: report bugs and money/item glitches to staff instead of abusing them.</p>',
            subpoints = {},
        },
        {
            id    = 'r5',
            title = 'New Life Rule (NLR)',
            body  = '<p>If your character is downed and respawns, you <b>forget</b> the events that led to it and cannot return to the scene for 15 minutes.</p>',
            subpoints = {},
        },
        {
            id    = 'r6',
            title = 'Support and appeals',
            body  = '<p>Open a ticket in our <a href="https://discord.gg/vicebeachrp">Discord</a> for help, reports or appeals.</p>',
            subpoints = {},
        },
    },

    -- ─── Custom info pages ──────────────────────────────────
    pages = {
        {
            id    = 'p1',
            title = 'Welcome',
            icon  = 'fa-solid fa-hand-sparkles',
            body  = '<h3>Welcome to Vice Beach Roleplay</h3><p>A serious roleplay city on a neon 80s coast. Build a character, build a career, and make your own story. Here is everything you need to get started.</p><h3>Your first steps</h3><ul><li><b>1. Read the Rules</b> tab. Staying in character and respecting others keeps the city fun for everyone.</li><li><b>2. Check your Keybinds</b> tab. Inventory is <b>TAB</b>, phone is <b>M</b>, radial menu is <b>F1</b>, and you hold <b>ALT</b> for the third eye.</li><li><b>3. Find a job.</b> Start with a civilian job (mining, fishing, lumber, recycling, delivery and more) to earn cash and experience.</li><li><b>4. Join our Discord</b> for support, announcements and applications.</li><li><b>5. Visit the Shop</b> (button above or <b>/shop</b>) and track your levels with <b>/progress</b>.</li></ul><h3>What you can do in Vice Beach</h3><ul><li><b>Work a civilian job</b> and level up your skills.</li><li><b>Join a department</b>: LSPD, EMS and Fire, or the DOJ (applications run through Discord).</li><li><b>Start a business</b> or work for one.</li><li><b>Drive</b>: buy a vehicle from the dealership, fuel it, and keep your keys safe.</li><li><b>Walk the other side</b>: crime and heists exist, but always with real roleplay and real consequences.</li></ul><h3>Good to know</h3><ul><li>Cash is an item in your inventory and can be lost or stolen. Your bank is separate.</li><li>Plain chat only reaches players near you. Use <b>/looc</b> for a quick out-of-character word, <b>/me</b> and <b>/do</b> for actions.</li><li>Found a bug or an exploit? Report it in a Discord ticket. Abusing it is a ban.</li><li>You can change the look of this menu under UI Settings.</li></ul><h3>Need help?</h3><p>Open a ticket in our <a href="https://discord.gg/vicebeachrp">Discord</a> or visit <a href="https://vicebeachrp.xyz">vicebeachrp.xyz</a>. Welcome to the family, and have fun.</p>',
            waypoint = nil,
        },
        {
            id    = 'p2',
            title = 'The basics',
            icon  = 'fa-solid fa-flag-checkered',
            body  = '<h3>Controls</h3><ul><li><b>TAB</b> inventory, <b>Z</b> hotbar, number keys use hotbar slots.</li><li><b>M</b> phone.</li><li><b>F1</b> radial menu.</li><li><b>ALT</b> (hold) third-eye interaction.</li></ul><p>Every key can be rebound under Settings, Key Bindings, FiveM.</p>',
            waypoint = nil,
        },
        {
            id    = 'p3',
            title = 'Money and economy',
            icon  = 'fa-solid fa-sack-dollar',
            body  = '<h3>Cash and bank</h3><p>Cash is an <b>item in your inventory</b>: it takes a slot and can be handed over or lost. Your bank balance is separate. Earn through jobs and legal or illegal business; prices and payouts are balanced for a serious economy, so expect to work for it.</p><h3>Beach Coins and the shop</h3><p><b>Beach Coins</b> are earned by working jobs. Spend them in the in-game <b>Shop</b> (button above or <b>/shop</b>). Check your levels, titles and rewards with <b>/progress</b> and invite friends with <b>/referral</b>.</p>',
            waypoint = nil,
        },
        {
            id    = 'p4',
            title = 'Help and FAQ',
            icon  = 'fa-solid fa-circle-question',
            body  = '<h3>Frequently asked</h3><p><b>How do I open the inventory?</b> Press TAB.<br><b>How do I report a player or a bug?</b> Open a ticket on our Discord.<br><b>Lost a vehicle?</b> Check your garage.</p>',
            waypoint = nil,
        },
        {
            id    = 'p5',
            title = 'Jobs',
            icon  = 'fa-solid fa-briefcase',
            body  = '<h3>Civilian jobs</h3><p>Every job earns pay, experience and levels in <b>/progress</b>.</p><ul><li><b>Mining and refining</b>: dig ore, refine it, sell it.</li><li><b>Recycling</b> and <b>lumberjack</b>: collect, process and sell materials.</li><li><b>Fishing</b>: rod fishing, or net fishing from a rental boat.</li><li><b>Construction</b>: site work with pay grades.</li><li><b>Delivery</b> and <b>trucking</b>: rent a vehicle and haul parcels or freight.</li><li><b>Scrapyard</b>, <b>salvage</b> and <b>landscaping</b>: open to everyone, no job needed.</li></ul><p>Ask in Discord if you cannot find a job location.</p>',
            waypoint = nil,
        },
        {
            id    = 'p6',
            title = 'Chat commands',
            icon  = 'fa-solid fa-comments',
            body  = '<h3>Chat</h3><p>Plain text goes to <b>nearby players only</b>.</p><ul><li><b>/me</b>, <b>/do</b>, <b>/try</b>: roleplay actions.</li><li><b>/looc</b>: out-of-character, nearby.</li><li><b>/ooc</b> and <b>/global</b>: out-of-character.</li><li><b>/pm</b>: private message.</li><li><b>/ad</b>: advertisement.</li><li><b>/police</b> and <b>/ems</b>: department channels.</li></ul><p>Other useful commands: <b>/shop</b>, <b>/progress</b>, <b>/referral</b>, <b>/fishing</b>.</p>',
            waypoint = nil,
        },
    },

    -- ─── Keybinds reference ─────────────────────────────────
    -- Defaults taken from the installed resources (qb-inventory, qb-phone/z-phone, qb-radialmenu, ox_target,
    -- qb-vehiclekeys, qb-smallresources). Players can rebind any of these in the FiveM key bindings.
    keybinds = {
        -- General
        { id = 'k1',  label = 'Open Inventory',     key = 'TAB',    category = 'General' },
        { id = 'k2',  label = 'Hotbar',             key = 'Z',      category = 'General' },
        { id = 'k3',  label = 'Open Phone',         key = 'M',      category = 'General' },
        { id = 'k4',  label = 'Radial Menu',        key = 'F1',     category = 'General' },
        { id = 'k5',  label = 'Pause Menu',         key = 'ESC',    category = 'General' },
        -- Vehicle
        { id = 'k6',  label = 'Toggle Engine',      key = 'G',      category = 'Vehicle' },
        { id = 'k7',  label = 'Lock / Unlock',      key = 'L',      category = 'Vehicle' },
        { id = 'k8',  label = 'Remote Lock',        key = 'U',      category = 'Vehicle' },
        { id = 'k9',  label = 'Seatbelt',           key = 'B',      category = 'Vehicle' },
        { id = 'k10', label = 'Cruise Control',     key = 'CAPS LOCK', category = 'Vehicle' },
        { id = 'k15', label = 'Car Radio',          key = 'F5',     category = 'Vehicle' },
        -- Interaction
        { id = 'k11', label = 'Third Eye (hold)',   key = 'ALT',    category = 'Interaction' },
        { id = 'k12', label = 'Hands Up',           key = 'X',      category = 'Interaction' },
        { id = 'k13', label = 'Crouch',             key = 'CTRL',   category = 'Interaction' },
        { id = 'k14', label = 'Drop Held Bag',      key = 'J',      category = 'Interaction' },
        { id = 'k16', label = 'HUD Creator',        key = 'Y',      category = 'General' },
        { id = 'k17', label = 'Peek Full HUD (hold)', key = 'F9',   category = 'General' },
    },

    -- ─── Announcements / project news ───────────────────────
    announcements = {
        {
            id    = 'a2',
            title = 'City update v1.5.4',
            date  = '2026-10-05',
            body  = '<p>New jobs: recycling, lumberjack, fishing, construction, scrapyard, salvage, landscaping, delivery and trucking. New chat, heists and a car radio. Open the <b>Shop</b> with /shop and track your levels in /progress.</p>',
            image = nil,
            waypoint = nil,
        },
        {
            id    = 'a1',
            title = 'Welcome to Vice Beach Roleplay',
            date  = '2026-10-04',
            body  = '<p>The city is open. Read the rules, set your keybinds, and join our Discord for support and updates.</p>',
            image = nil,
            waypoint = nil,
        },
    },
}