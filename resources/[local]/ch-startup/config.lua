Config = {}

------------------------------------------------------------
-- SERVER INFO
------------------------------------------------------------

Config.ServerName = "VICE BEACH RP"
Config.MonitorVersion = "5.0.0"

------------------------------------------------------------
-- BRANDING (used by the Discord embeds and the console banner)
------------------------------------------------------------

Config.Branding = {
    Name = "Vice Beach Roleplay",
    Short = "VBRP",
    Tagline = "Sun, speed and the city that never sleeps.",
    -- Public image links for the embed icon/thumbnail. Set them in server.cfg, not here:
    --   setr ch_startup_logo "https://.../vbrp_badge.png"      (square badge, shown top right and as the footer icon)
    -- Discord can only show images from public https links, so upload the badge somewhere and paste the link there.
    LogoConvar = "ch_startup_logo",
    -- brand colours as Discord embed colours (decimal): pink #ff4f9e, cyan #2fd8ee
    Pink = 16731038,
    Cyan = 3135726,
    Yellow = 16498468,
    Red = 16739962,
}

------------------------------------------------------------
-- TIMING
------------------------------------------------------------

Config.StartupDelay = 2000 -- ms to wait before running the first check, so late-loading resources settle
Config.StuckStateTimeout = 15000 -- ms a resource can sit in "starting"/"stopping" before it's flagged stuck
Config.StuckStateCheckInterval = 5000 -- ms between stuck-state sweeps

------------------------------------------------------------
-- EVENTS / LOGGING
------------------------------------------------------------

Config.ShowResourceEvents = true -- print onResourceStart/Stop to console

------------------------------------------------------------
-- DATABASE
------------------------------------------------------------

Config.DatabaseResource = "oxmysql"
Config.DatabaseTestQuery = "SELECT 1"

-- Tables (and columns) other resources depend on. Checked once at startup; anything missing is printed by name.
-- qb-core wipes every table in its `playertables` list in ONE transaction when a character is deleted, so a single
-- missing table stops the whole deletion.
Config.RequiredTables = {
    { table = "players",             usedBy = "qb-core" },
    { table = "apartments",          usedBy = "qb-core character deletion" },
    { table = "bank_accounts",       usedBy = "qb-core character deletion" },
    { table = "crypto_transactions", usedBy = "qb-core character deletion" },
    { table = "phone_invoices",      usedBy = "qb-core deletion, old qb-phone, qb-policejob",
      columns = { "id", "citizenid", "amount", "society", "sender", "sendercitizenid", "reason", "date" } },
    { table = "phone_messages",      usedBy = "qb-core character deletion" },
    { table = "playerskins",         usedBy = "qb-core character deletion, qb-clothing" },
    { table = "player_contacts",     usedBy = "qb-core character deletion" },
    { table = "player_houses",       usedBy = "qb-core character deletion, qb-houses" },
    { table = "player_mails",        usedBy = "qb-core character deletion" },
    { table = "player_outfits",      usedBy = "qb-core character deletion, qb-clothing" },
    { table = "player_vehicles",     usedBy = "qb-core character deletion, garages" },
    { table = "bank_statements",     usedBy = "old qb-phone banking" },
}

------------------------------------------------------------
-- DISCORD WEBHOOK
------------------------------------------------------------

-- Set in server.cfg, NOT here:
--   setr ch_startup_webhook "https://discord.com/api/webhooks/..."
-- Keeping it out of this file means the webhook never ends up committed
-- to git or shared if this resource is copied/shared with anyone else.
Config.Discord = {
    Enabled = true,
    BotName = "Vice Beach RP | Server Monitor",
    AvatarURL = nil, -- nil = use the ch_startup_logo convar (see Config.Branding)
    PostStartupSummary = true, -- always post once at boot, even if everything is fine
    PostRuntimeAlerts = true, -- post individual alerts for crashes/stuck states found after boot
    MentionRoleId = nil, -- e.g. "123456789012345678" to @mention a role on critical issues, or nil for none
}

------------------------------------------------------------
-- DEPENDENCIES
------------------------------------------------------------

-- resource -> list of resources it requires to be running.
-- Used to flag "X is running but its dependency Y is not" problems that
-- plain resource-state checks can't catch on their own.
Config.Dependencies = {
    ["qb-menu"] = { "qb-core" },
    ["qb-input"] = { "qb-core" },
    ["ox_target"] = { "ox_lib" },
    ["qb-inventory"] = { "qb-core", "oxmysql" },
    ["qb-clothing"] = { "qb-core" },
    ["qb-management"] = { "qb-core", "oxmysql" },
    ["qb-houses"] = { "qb-core", "oxmysql" },
    ["qb-garages"] = { "qb-core", "oxmysql" },
    ["qb-apartments"] = { "qb-core", "oxmysql"},
    ["qb-doorlocknui"] = { "qb-core" },
    ["qb-policejob"] = { "qb-core" },
    ["qb-ambulancejob"] = { "qb-core" },
    ["qb-prison"] = { "qb-core" },
    ["qb-gangs"] = { "qb-core", "oxmysql" },
    ["ps-dispatch"] = { "qb-core", "ox_lib" },
    ["ps-mdt"] = { "qb-core", "ox_lib", "oxmysql" },
    ["qb-taxijob"] = { "qb-core" },
    ["qb-towjob"] = { "qb-core" },
    ["omes_banking"] = { "qb-core", "oxmysql" },
    ["cs-business-manager"] = { "oxmysql" },
    ["vbrp-multijob"] = { "qb-core", "oxmysql" },
    ["vbrp-dealership"] = { "qb-core", "oxmysql", "ox_target", "qb-garages" },
    ["vbrp-lockers"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory" },
    ["vbrp-casino"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory" },
    ["vbrp-ai"] = { "qb-core", "oxmysql" },
    ["vbrp-scavenge"] = { "qb-core", "ox_target", "qb-inventory", "progressbar" },
    ["vbrp-drugmenu"] = { "qb-core", "oxmysql", "qb-inventory" },
    ["vbrp-careers"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "qb-menu", "progressbar" },
    ["vbrp-economy"] = { "qb-core", "oxmysql" },
    ["vbrp-farming"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "qb-menu", "qb-input", "progressbar" },
    ["vbrp-gangmenu"] = { "qb-core", "oxmysql", "qb-inventory", "qb-management", "qb-gangs" },
    ["vbrp-gangadmin"] = { "qb-core", "oxmysql", "vbrp-ui", "vbrp-gangmenu", "qb-gangs", "qb-management" },
    ["cs-hydrant"] = { "qb-core", "oxmysql", "ox_lib", "qb-inventory" },
    ["luxu_admin"] = { "qb-core", "oxmysql" },
    ["vbrp-mechanic"] = { "qb-core", "oxmysql", "ox_lib", "ox_target", "qb-inventory", "qb-management", "vbrp-ui" },
    ["rep-tablet"] = { "qb-core" },
    ["vbrp_lspd_apply"] = { "qb-core", "oxmysql" },
    ["cs-tablet"] = { "qb-core", "oxmysql" },
    ["qb-policegarage"] = { "qb-core", "oxmysql", "PolyZone" },
    ["qb-policevehicleshop"] = { "qb-core", "oxmysql" },
    ["qb-blackmarket"] = { "oxmysql", "PolyZone" },
    ["qb-shootout"] = { "qb-core" },
    ["qb-weathersync"] = { "qb-core" },
    ["vbrp-recycling"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-lumber"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-fishing"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-construction"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-scrapyard"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-delivery"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-trucking"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-salvage"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-landscaping"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-mining"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-minerefinery"] = { "qb-core", "oxmysql", "ox_target", "qb-inventory", "vbrp-economy" },
    ["vbrp-econadmin"] = { "qb-core", "oxmysql", "vbrp-economy" },
    ["vbrp-progression"] = { "qb-core", "oxmysql", "vbrp-economy" },
    ["vbrp-shop"] = { "qb-core", "oxmysql", "qb-inventory", "vbrp-economy" },
    -- added with the 2026-10 batch
    ["vbrp-bikerental"] = { "qb-core", "ox_target" },
    ["vbrp-welcome"] = { "qb-core", "oxmysql" },
    ["vbrp-pawnshop"] = { "qb-core", "ox_target" },
    ["vbrp-drugcreator"] = { "oxmysql" },
    ["qb-spawn"] = { "qb-core" },
    ["qb-weapons"] = { "qb-core" },
    ["qb-shops"] = { "qb-core", "qb-inventory" },
    ["mhacking"] = {},
    ["qb-carboost"] = { "qb-core", "oxmysql" },
    ["realistic-combat"] = {},
}

------------------------------------------------------------
-- RESOURCES
------------------------------------------------------------

Config.ResourceGroups = {

    {
        name = "CORE SYSTEM",
        resources = {
            "qb-core",
            "oxmysql",
            "ox_lib",
            "RageUI",
            "PolyZone",
            "progressbar",
            "menuv",
            "interact-sound"
        }
    },

    {
        name = "QBCORE ESSENTIALS",
        resources = {
            "qb-menu",
            "qb-input",
            "ox_target",
            "qb-inventory",
            "qb-smallresources",
            "qb-weapons",
            "qb-clothing",
            "qb-radialmenu",
            "qb-scoreboard",
            "qb-multicharacter",
            "qb-interior",
            "qb-houses",
            "qb-garages",
            "qb-apartments",
            "qb-doorlocknui",
            "qb-vehiclekeys",
            "qb-carboost",
            "qb-crashlog"
        }
    },

    {
        name = "LAW ENFORCEMENT / PUBLIC SAFETY",
        resources = {
            "qb-policejob",
            "qb-ambulancejob",
            "qb-prison",
            "qb-radio",
            "ps-dispatch",
            "ps-mdt",
            "pd-duty-terminal",
            "ps-ui",
            "ps_lib",
            "pma-voice",
            "pma-sirensync",
            "rep-tablet",
            "vbrp_lspd_apply",
            "cs-tablet",
            "qb-policegarage",
            "qb-policevehicleshop"
        }
    },

    {
        name = "JOBS / ECONOMY",
        resources = {
            "qb-taxijob",
            "qb-towjob",
            "omes_banking",
            "qb-management",
            "qb-shops",
            "cs-business-manager",
            "vbrp-multijob",
            "vbrp-mining",
            "vbrp-minerefinery",
            "vbrp-recycling",
            "vbrp-lumber",
            "vbrp-fishing",
            "vbrp-construction",
            "vbrp-scrapyard",
            "vbrp-salvage",
            "vbrp-landscaping",
            "vbrp-delivery",
            "vbrp-trucking",
            "vbrp-progression",
            "vbrp-shop",
            "vbrp-econadmin",
            "qb-blackmarket"
        }
    },

    {
        name = "ADMIN / LOGGING",
        resources = {
            "luxu_admin",
            "discord-logs",
            "vbrp_discordapi",
            "vbrp_discordaceperms"
        }
    },

    {
        name = "VEHICLE / GAMEPLAY",
        resources = {
            "wk_wars2x",
            "realistic-weapons",
            "realistic-combat",
            "custom_weapons",
            "cdn-fuel-stream",
            "cdn-fuel",
            "vbrp-mechanic",
            "karma-interaction",
            "mhacking",
            "Nexo_RPC",
            "qb-gangs",
            "qb-shootout",
            "qb-weathersync"
        }
    },

    {
        name = "VBRP SYSTEMS",
        resources = {
            "vbrp_watermark",
            "vbrp-dealership",
            "vbrp-lockers",
            "vbrp-casino",
            "vbrp-ai",
            "vbrp-scavenge",
            "vbrp-drugmenu",
            "vbrp-gangmenu",
            "vbrp-gangadmin",
            "vbrp-careers",
            "vbrp-farming",
            "vbrp-economy",
            "vbrp-ui",
            "vbrp-welcome",
            "vbrp-bikerental",
            "vbrp-picker",
            "vbrp-drugcreator",
            "vbrp-fivem-link"
        }
    },

    {
        name = "UI / VISUAL",
        resources = {
            "screenshot-basic"
        }
    }

}

------------------------------------------------------------
-- BULK ASSET PACKS
------------------------------------------------------------

-- Cars, maps and clothing packs are far too many to list by name. Every resource whose folder path contains `path`
-- is counted automatically, so a new pack dropped into one of these folders is checked without touching this file.
-- Only packs that are NOT running are listed by name.
Config.AutoGroups = {
    { name = "ADDON CARS",        path = "[autos]" },
    { name = "POLICE VEHICLES",   path = "[lspd]" },
    { name = "PERSONAL VEHICLES", path = "[personals]" },
    { name = "MAPS / MLOS",       path = "[qb-maps]" },
    { name = "EUP / CLOTHING",    path = "[eup]" },
}

-- Resources that are stopped on purpose (server.cfg "stop" lines, replaced scripts) so the bulk-pack check does not
-- report them as problems every boot. Names are matched without regard to upper/lower case.
Config.IgnoreResources = {
    "BrodLegionClean", "fx-legion-square", "chs-mechanic", "vbrp-chat", "qb-phone",
    "basic-gamemode", "fivem-map-hipster", "fivem-map-skater", "example-loadscreen", "fivem",
}
