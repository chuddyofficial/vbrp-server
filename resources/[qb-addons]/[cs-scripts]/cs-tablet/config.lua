Config = {}

-- ═══════════════════════════════════════════
--  FRAMEWORK
-- ═══════════════════════════════════════════
Config.Framework = "auto" -- "auto" | "qb" | "qbox" | "esx"
Config.Target = "ox_target" -- "auto" | "ox_target" | "none"

-- ═══════════════════════════════════════════
--  DATABASE
-- ═══════════════════════════════════════════
Config.UseDatabase = true -- required for notes, reports, warrants, BOLOs to persist

-- ═══════════════════════════════════════════
--  ACCESS
-- ═══════════════════════════════════════════
Config.TabletItem = "tablet_cs" -- item name used to open the tablet (set false to disable)
Config.TabletCommand = "tabletcs" -- command to open the tablet (set false to disable)

-- ═══════════════════════════════════════════
--  MODULES
-- ═══════════════════════════════════════════
-- Enable/disable individual tablet apps. `jobs = nil` means available to everyone;
-- otherwise only players whose current job is in the list can see/open the module.
Config.Modules = {
    profile = {
        enabled = true,
        label = "Profile",
        icon = "user",
        jobs = nil,
    },
    banking = {
        enabled = true,
        label = "Banking",
        icon = "wallet",
        jobs = nil,
    },
    businesses = {
        enabled = true,
        label = "Businesses",
        icon = "briefcase",
        jobs = nil, -- shown to anyone employed at a configured business
    },
    mdt = {
        enabled = true,
        label = "MDT",
        icon = "shield",
        jobs = { "police", "sheriff", "bcso", "sasp" },
    },
    dispatch = {
        enabled = true,
        label = "Dispatch",
        icon = "radio",
        jobs = { "police", "sheriff", "ambulance", "fire" },
    },
    citizens = {
        enabled = true,
        label = "Citizen Lookup",
        icon = "id-card",
        jobs = { "police", "sheriff", "ambulance" },
    },
    vehicles = {
        enabled = true,
        label = "Vehicle Lookup",
        icon = "car",
        jobs = { "police", "sheriff" },
    },
    warrants = {
        enabled = true,
        label = "Warrants",
        icon = "gavel",
        jobs = { "police", "sheriff" },
    },
    reports = {
        enabled = true,
        label = "Reports",
        icon = "file-text",
        jobs = nil,
    },
    notes = {
        enabled = true,
        label = "Notes",
        icon = "notebook",
        jobs = nil,
    },
    announcements = {
        enabled = true,
        label = "Announcements",
        icon = "megaphone",
        jobs = nil,
    },
}

-- ═══════════════════════════════════════════
--  BUSINESSES MODULE
-- ═══════════════════════════════════════════
-- Optional bridge into cs-business-manager (or any resource exporting the
-- same interface). If that resource isn't running, the businesses module
-- just shows nothing instead of erroring.
Config.BusinessResource = "cs-business-manager"

-- Maps a framework job name to the matching business id used by
-- cs-business-manager's Config.Businesses (see that resource's config.lua).
Config.BusinessJobMap = {
    mechanic = "mechanic_shop",
    burgershot = "burgershot",
}

-- ═══════════════════════════════════════════
--  DISPATCH
-- ═══════════════════════════════════════════
Config.Dispatch = {
    Jobs = { "police", "sheriff", "ambulance", "fire" }, -- which jobs receive dispatch alerts
    AlertRadius = nil, -- reserved for future use (map blip pulse radius)
}

-- ═══════════════════════════════════════════
--  DISCORD LOGGING
-- ═══════════════════════════════════════════
Config.Discord = {
    Enabled = false,
    WebhookURL = "",
    BotName = "Tablet System",
    Logs = {
        report = true,
        warrant = true,
        announcement = true,
    },
}

Config.Locale = "en"
