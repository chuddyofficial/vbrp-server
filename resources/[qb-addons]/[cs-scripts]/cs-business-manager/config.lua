Config = {}

-- ═══════════════════════════════════════════
--  FRAMEWORK
-- ═══════════════════════════════════════════
-- "auto" will detect QBCore, Qbox (qbx_core) or ESX automatically.
-- Force one explicitly if auto-detection ever picks the wrong one.
Config.Framework = "auto" -- "auto" | "qb" | "qbox" | "esx"

-- ═══════════════════════════════════════════
--  TARGET / INVENTORY
-- ═══════════════════════════════════════════
Config.Target = "ox_target" -- "auto" | "ox_target" | "none"
Config.Inventory = "auto" -- "auto" | "ox_inventory" | "qb-inventory" | "esx_inventory" | "none"

-- ═══════════════════════════════════════════
--  DATABASE
-- ═══════════════════════════════════════════
-- If false, all business/employee data is kept in memory only and resets on restart.
Config.UseDatabase = true

-- ═══════════════════════════════════════════
--  DISCORD LOGGING
-- ═══════════════════════════════════════════
Config.Discord = {
    Enabled = false,
    WebhookURL = "", -- set your webhook here, or use SetConvarReplicated in server.cfg
    BotName = "Business Manager",
    Logs = {
        hire = true,
        fire = true,
        promote = true,
        demote = true,
        withdraw = true,
        deposit = true,
        clockIn = true,
        clockOut = true,
    },
}

-- ═══════════════════════════════════════════
--  COMMANDS / KEYBINDS
-- ═══════════════════════════════════════════
Config.TabletItem = "business_tablet" -- item name used to open the tablet (set false to allow /businesstablet command instead)
Config.TabletCommand = "businesstablet"

-- ═══════════════════════════════════════════
--  GRADES TEMPLATE
-- ═══════════════════════════════════════════
-- Used for businesses that don't already have framework job grades set up.
Config.DefaultGrades = {
    [0] = { name = "employee", label = "Employee", salary = 50, permissions = {} },
    [1] = { name = "supervisor", label = "Supervisor", salary = 75, permissions = { "clockmanage" } },
    [2] = { name = "manager", label = "Manager", salary = 100, permissions = { "clockmanage", "hire", "fire", "promote" } },
    [3] = { name = "boss", label = "Owner", salary = 150, permissions = { "clockmanage", "hire", "fire", "promote", "withdraw", "deposit", "manage" }, isBoss = true },
}

-- ═══════════════════════════════════════════
--  BUSINESSES
-- ═══════════════════════════════════════════
-- Add as many businesses as you want. `job` must match a framework job name
-- (QB/Qbox job name or ESX job name) — it will be created if it doesn't exist
-- when Config.UseDatabase is true.
Config.Businesses = {
    {
        id = "mechanic_shop",
        label = "Los Santos Customs",
        job = "mechanic",
        blip = { sprite = 446, color = 2, scale = 0.8 },
        management = vector3(-347.29, -133.75, 39.0), -- boss menu / tablet access point
        clockIn = vector3(-347.29, -133.75, 39.0),
        stash = vector3(-343.0, -136.0, 39.0), -- society storage, optional
        grades = nil, -- nil = use Config.DefaultGrades
    },
    {
        id = "burgershot",
        label = "Burger Shot",
        job = "burgershot",
        blip = { sprite = 106, color = 1, scale = 0.8 },
        management = vector3(-1193.87, -891.06, 13.98),
        clockIn = vector3(-1193.87, -891.06, 13.98),
        stash = nil,
        grades = nil,
    },
}

-- ═══════════════════════════════════════════
--  LOCALE
-- ═══════════════════════════════════════════
Config.Locale = "en"
