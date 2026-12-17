------------------------------------------------------------
-- MONITOR CORE
------------------------------------------------------------

Monitor = {}

------------------------------------------------------------
-- COLORS
------------------------------------------------------------

local RESET  = "^0"
local RED    = "^1"
local GREEN  = "^2"
local YELLOW = "^3"
local BLUE   = "^4"
local PURPLE = "^5"
local CYAN   = "^6"
local WHITE  = "^7"

------------------------------------------------------------
-- UTILITY
------------------------------------------------------------

local function divider(char, length)
    return string.rep(char or "-", length or 70)
end

local function timestamp()
    return os.date("%H:%M:%S")
end

local function dateStr()
    return os.date("%Y-%m-%d")
end

------------------------------------------------------------
-- BANNER / SERVER INFO
------------------------------------------------------------

local function printBanner()
    local b = Config.Branding or {}
    print("")
    print(PURPLE .. divider("=", 68) .. RESET)
    print(PURPLE .. "   __     __ ___  ____  _____    ____   _____    _     ____  _   _" .. RESET)
    print(PURPLE .. "   \\ \\   / /|_ _|/ ___|| ____|  | __ ) | ____|  / \\   / ___|| | | |" .. RESET)
    print(CYAN   .. "    \\ \\ / /  | || |    |  _|    |  _ \\ |  _|   / _ \\ | |    | |_| |" .. RESET)
    print(CYAN   .. "     \\ V /   | || |___ | |___   | |_) || |___ / ___ \\| |___ |  _  |" .. RESET)
    print(PURPLE .. "      \\_/   |___|\\____||_____|  |____/ |_____/_/   \\_\\\\____||_| |_|" .. RESET)
    print("")    print(WHITE .. "                     " .. (b.Name or Config.ServerName):upper() .. RESET)
    print(CYAN  .. "                     SERVER MONITOR  /  CH SERVICES" .. RESET)
    if b.Tagline and b.Tagline ~= "" then print(PURPLE .. "                     " .. b.Tagline .. RESET) end
    print(PURPLE .. divider("=", 68) .. RESET)
    print(
        WHITE .. "  VERSION  " .. CYAN .. Config.MonitorVersion .. RESET ..
        "        " .. WHITE .. "DATE  " .. CYAN .. dateStr() .. RESET ..
        "        " .. WHITE .. "TIME  " .. CYAN .. timestamp() .. RESET
    )
    print(PURPLE .. divider("=", 68) .. RESET)
    print("")
end
local function gatherServerInfo()
    return {
        hostname = GetConvar("sv_hostname", Config.ServerName),
        build = GetConvar("sv_enforceGameBuild", "default"),
        maxPlayers = GetConvar("sv_maxclients", "unknown"),
        oneSync = GetConvar("onesync", "unknown"),
        playerCount = #GetPlayers(),
    }
end

local function printServerInformation(info)
    print(PURPLE .. divider("-", 68) .. RESET)
    print(PURPLE .. "  SERVER INFORMATION" .. RESET)
    print(PURPLE .. divider("-", 68) .. RESET)

    print(WHITE .. "  Hostname       : " .. CYAN .. info.hostname .. RESET)
    print(WHITE .. "  Game Build     : " .. CYAN .. info.build .. RESET)
    print(WHITE .. "  Players        : " .. CYAN .. info.playerCount .. "/" .. info.maxPlayers .. RESET)
    print(WHITE .. "  OneSync        : " .. CYAN .. info.oneSync .. RESET)
    print(WHITE .. "  Monitor        : " .. CYAN .. GetCurrentResourceName() .. RESET)
    print("")
end

------------------------------------------------------------
-- RESOURCE CHECK
------------------------------------------------------------

local function printResourceLine(icon, color, resource, label)
    print(color .. "    [ " .. icon .. " ] " .. WHITE .. string.format("%-28s", resource) .. color .. label .. RESET)
end

local function checkResources()
    local total, running, warnings, missing = 0, 0, 0, 0
    local missingList = {}
    local warningList = {} -- { resource = name, state = state }
    local groupSummaries = {} -- ordered list of { name, total, running, warnings, missing }

    print(CYAN .. divider("=", 68) .. RESET)
    print(WHITE .. "  RESOURCE HEALTH CHECK" .. RESET)
    print(CYAN .. divider("=", 68) .. RESET)
    print("")

    for _, group in ipairs(Config.ResourceGroups) do
        print(BLUE .. "  [" .. group.name .. "]" .. RESET)
        print(BLUE .. "  " .. divider("-", 60) .. RESET)

        local groupTotal, groupRunning, groupWarnings, groupMissing = 0, 0, 0, 0

        for _, resource in ipairs(group.resources) do
            total = total + 1
            groupTotal = groupTotal + 1
            local state = GetResourceState(resource)

            if state == "started" then
                running = running + 1
                groupRunning = groupRunning + 1
                printResourceLine("OK", GREEN, resource, "RUNNING")
            elseif state == "starting" then
                warnings = warnings + 1
                groupWarnings = groupWarnings + 1
                warningList[#warningList + 1] = { resource = resource, state = "starting" }
                printResourceLine("..", YELLOW, resource, "STARTING")
            elseif state == "stopping" then
                warnings = warnings + 1
                groupWarnings = groupWarnings + 1
                warningList[#warningList + 1] = { resource = resource, state = "stopping" }
                printResourceLine("..", YELLOW, resource, "STOPPING")
            elseif state == "missing" then
                missing = missing + 1
                groupMissing = groupMissing + 1
                missingList[#missingList + 1] = resource
                printResourceLine("!!", RED, resource, "MISSING")
            else
                warnings = warnings + 1
                groupWarnings = groupWarnings + 1
                warningList[#warningList + 1] = { resource = resource, state = state }
                printResourceLine("!!", RED, resource, string.upper(state))
            end
        end

        groupSummaries[#groupSummaries + 1] = {
            name = group.name,
            total = groupTotal,
            running = groupRunning,
            warnings = groupWarnings,
            missing = groupMissing,
        }

        print("")
    end

    -- bulk asset packs (cars, maps, clothing...) are counted by folder instead of being listed one by one
    local listed, ignored = {}, {}
    for _, group in ipairs(Config.ResourceGroups) do
        for _, resource in ipairs(group.resources) do listed[resource] = true end
    end
    for _, resource in ipairs(Config.IgnoreResources or {}) do ignored[resource:lower()] = true end

    local buckets = {}
    for _, g in ipairs(Config.AutoGroups or {}) do
        buckets[#buckets + 1] = { name = g.name, path = g.path:lower(), total = 0, running = 0, bad = {} }
    end

    if #buckets > 0 then
        for i = 0, GetNumResources() - 1 do
            local name = GetResourceByFindIndex(i)
            if name and not listed[name] and not ignored[name:lower()] and name ~= GetCurrentResourceName() then
                local path = (GetResourcePath(name) or ""):gsub("\\", "/"):lower()
                for _, bucket in ipairs(buckets) do
                    if path:find(bucket.path, 1, true) then
                        bucket.total = bucket.total + 1
                        local state = GetResourceState(name)
                        if state == "started" then
                            bucket.running = bucket.running + 1
                        else
                            bucket.bad[#bucket.bad + 1] = { resource = name, state = state }
                        end
                        break
                    end
                end
            end
        end

        for _, bucket in ipairs(buckets) do
            if bucket.total > 0 then
                local bad = #bucket.bad
                local color = bad == 0 and GREEN or YELLOW
                print(BLUE .. "  [" .. bucket.name .. "]" .. RESET)
                print(BLUE .. "  " .. divider("-", 60) .. RESET)
                print(color .. "    [ " .. (bad == 0 and "OK" or "!!") .. " ] " .. WHITE .. string.format("%-28s", bucket.running .. " of " .. bucket.total .. " packs") .. color .. (bad == 0 and "RUNNING" or (bad .. " NOT RUNNING")) .. RESET)

                local groupWarnings, groupMissing = 0, 0
                for index, item in ipairs(bucket.bad) do
                    if item.state == "missing" then
                        missing = missing + 1
                        groupMissing = groupMissing + 1
                        missingList[#missingList + 1] = item.resource
                    else
                        warnings = warnings + 1
                        groupWarnings = groupWarnings + 1
                        warningList[#warningList + 1] = { resource = item.resource, state = item.state }
                    end
                    if index <= 12 then
                        printResourceLine("!!", RED, item.resource, string.upper(item.state))
                    elseif index == 13 then
                        print(YELLOW .. "    ... and " .. (bad - 12) .. " more" .. RESET)
                    end
                end

                total = total + bucket.total
                running = running + bucket.running
                groupSummaries[#groupSummaries + 1] = {
                    name = bucket.name, total = bucket.total, running = bucket.running,
                    warnings = groupWarnings, missing = groupMissing, bulk = true,
                }
                print("")
            end
        end
    end

    return total, running, warnings, missing, missingList, warningList, groupSummaries
end

------------------------------------------------------------
-- DEPENDENCY CHECK
------------------------------------------------------------

local function checkDependencies()
    print(PURPLE .. divider("-", 68) .. RESET)
    print(PURPLE .. "  DEPENDENCY CHECK" .. RESET)
    print(PURPLE .. divider("-", 68) .. RESET)

    local issues = {}

    for resource, deps in pairs(Config.Dependencies) do
        local resourceState = GetResourceState(resource)
        if resourceState == "started" or resourceState == "starting" then
            for _, dep in ipairs(deps) do
                local depState = GetResourceState(dep)
                if depState ~= "started" then
                    local msg = ("%s requires %s, but %s is %s"):format(resource, dep, dep, depState)
                    issues[#issues + 1] = msg
                    print(RED .. "    [ !! ] " .. WHITE .. msg .. RESET)
                end
            end
        end
    end

    if #issues == 0 then
        print(GREEN .. "    [ OK ] No dependency issues found" .. RESET)
    end

    print("")
    return issues
end

------------------------------------------------------------
-- DATABASE CHECK
------------------------------------------------------------

local function checkDatabase()
    print(PURPLE .. divider("-", 68) .. RESET)
    print(PURPLE .. "  DATABASE" .. RESET)
    print(PURPLE .. divider("-", 68) .. RESET)

    local dbState = GetResourceState(Config.DatabaseResource)

    if dbState ~= "started" then
        print(RED .. "    [ !! ] " .. WHITE .. Config.DatabaseResource .. RED .. " is not running" .. RESET)
        print("")
        return false
    end

    if not MySQL then
        print(YELLOW .. "    [ .. ] " .. WHITE .. Config.DatabaseResource .. YELLOW .. " running, but @oxmysql/lib/MySQL.lua isn't loaded — can't test a live query" .. RESET)
        print("")
        return true
    end

    -- Actually exercise the connection, not just check the resource state.
    -- MySQL.scalar.await must run in a yieldable context (this is called from
    -- inside CreateThread, so that's satisfied).
    local ok, result = pcall(MySQL.scalar.await, Config.DatabaseTestQuery)

    if ok and result ~= nil then
        print(GREEN .. "    [ OK ] " .. WHITE .. Config.DatabaseResource .. GREEN .. " is running and reachable" .. RESET)

        -- Tables other resources rely on (see Config.RequiredTables). A missing one is reported by name here instead of
        -- first showing up later as a SQL error, e.g. qb-core's character deletion needs every table it wipes.
        for _, required in ipairs(Config.RequiredTables or {}) do
            local okTable, exists = pcall(MySQL.scalar.await,
                "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?", { required.table })
            if okTable and tonumber(exists) == 0 then
                print(RED .. "    [ !! ] " .. WHITE .. "table " .. required.table .. RED .. " is missing" .. WHITE .. " (" .. (required.usedBy or "needed by a resource") .. ")" .. RESET)
            elseif okTable then
                for _, column in ipairs(required.columns or {}) do
                    local okColumn, found = pcall(MySQL.scalar.await,
                        "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?",
                        { required.table, column })
                    if okColumn and tonumber(found) == 0 then
                        print(RED .. "    [ !! ] " .. WHITE .. "table " .. required.table .. RED .. " has no column " .. WHITE .. column .. " (" .. (required.usedBy or "needed by a resource") .. ")" .. RESET)
                    end
                end
            end
        end

        print("")
        return true
    end

    print(RED .. "    [ !! ] " .. WHITE .. Config.DatabaseResource .. RED .. " is running but the test query failed" .. RESET)
    print("")
    return false
end

------------------------------------------------------------
-- FINAL STATUS
------------------------------------------------------------

local function printFinalStatus(report)
    print("")
    print(CYAN .. divider("=", 68) .. RESET)
    print("")
    print(WHITE .. "                         STARTUP REPORT" .. RESET)
    print("")

    print(WHITE .. "    Resources Checked   : " .. CYAN .. report.total .. RESET)
    print(WHITE .. "    Resources Running   : " .. GREEN .. report.running .. RESET)
    print(WHITE .. "    Warnings            : " .. (report.warnings > 0 and YELLOW or GREEN) .. report.warnings .. RESET)
    print(WHITE .. "    Missing             : " .. (report.missing > 0 and RED or GREEN) .. report.missing .. RESET)
    print(WHITE .. "    Dependency Issues   : " .. (#report.dependencyIssues > 0 and RED or GREEN) .. #report.dependencyIssues .. RESET)
    print(WHITE .. "    Database            : " .. (report.databaseOk and GREEN .. "OK" or RED .. "UNREACHABLE") .. RESET)
    print(WHITE .. "    Startup Time        : " .. CYAN .. report.startupTime .. " ms" .. RESET)
    print("")

    local hasCritical = report.missing > 0 or #report.dependencyIssues > 0 or not report.databaseOk

    if not hasCritical and report.warnings == 0 then
        print(GREEN .. "    +----------------------------------------------------------+" .. RESET)
        print(GREEN .. "    |                    SERVER READY                         |" .. RESET)
        print(GREEN .. "    |                  ALL SYSTEMS GO                         |" .. RESET)
        print(GREEN .. "    +----------------------------------------------------------+" .. RESET)
    elseif not hasCritical then
        print(YELLOW .. "    +----------------------------------------------------------+" .. RESET)
        print(YELLOW .. "    |                   SERVER ONLINE                        |" .. RESET)
        print(YELLOW .. "    |                 CHECK WARNINGS                          |" .. RESET)
        print(YELLOW .. "    +----------------------------------------------------------+" .. RESET)
    else
        print(RED .. "    +----------------------------------------------------------+" .. RESET)
        print(RED .. "    |                   SERVER ONLINE                        |" .. RESET)
        print(RED .. "    |                 CRITICAL ISSUES                         |" .. RESET)
        print(RED .. "    +----------------------------------------------------------+" .. RESET)
    end

    print("")
    print(CYAN .. "    CH SERVICES" .. WHITE .. " | " .. Config.ServerName .. GREEN .. " | MONITOR ACTIVE" .. RESET)
    print("")
    print(CYAN .. divider("=", 68) .. RESET)
    print("")
end

------------------------------------------------------------
-- FULL STARTUP RUN
------------------------------------------------------------

function Monitor.RunStartupCheck()
    local startTime = GetGameTimer()

    local serverInfo = gatherServerInfo()

    printBanner()
    printServerInformation(serverInfo)

    local total, running, warnings, missing, missingList, warningList, groupSummaries = checkResources()
    local dependencyIssues = checkDependencies()
    local databaseOk = checkDatabase()

    local report = {
        total = total,
        running = running,
        warnings = warnings,
        missing = missing,
        missingList = missingList,
        warningList = warningList,
        groupSummaries = groupSummaries,
        dependencyIssues = dependencyIssues,
        databaseOk = databaseOk,
        startupTime = GetGameTimer() - startTime,
        serverInfo = serverInfo,
    }

    printFinalStatus(report)

    Discord.PostStartupSummary(report)

    return report
end

------------------------------------------------------------
-- STUCK-STATE MONITOR (runtime)
------------------------------------------------------------
-- Tracks how long each resource has been sitting in "starting"/"stopping"
-- and reports it once if it crosses Config.StuckStateTimeout.

local stateSince = {}
local alreadyAlerted = {}

local function allTrackedResources()
    local list = {}
    for _, group in ipairs(Config.ResourceGroups) do
        for _, resource in ipairs(group.resources) do
            list[#list + 1] = resource
        end
    end
    return list
end

function Monitor.StartStuckStateWatcher()
    local tracked = allTrackedResources()

    CreateThread(function()
        while true do
            Wait(Config.StuckStateCheckInterval)

            local now = GetGameTimer()

            for _, resource in ipairs(tracked) do
                local state = GetResourceState(resource)

                if state == "starting" or state == "stopping" then
                    if not stateSince[resource] then
                        stateSince[resource] = now
                    elseif (now - stateSince[resource]) >= Config.StuckStateTimeout and not alreadyAlerted[resource] then
                        alreadyAlerted[resource] = true
                        print(RED .. "[CH SERVICES] " .. WHITE .. resource .. RED .. (" appears stuck in '%s'"):format(state) .. RESET)
                        Discord.PostStuckResource(resource, state, math.floor(Config.StuckStateTimeout / 1000))
                    end
                else
                    stateSince[resource] = nil
                    alreadyAlerted[resource] = nil
                end
            end
        end
    end)
end

------------------------------------------------------------
-- RUNTIME EVENT MONITOR (crashes / unexpected stops)
------------------------------------------------------------

local intentionalStops = {}

function Monitor.MarkIntentionalStop(resourceName)
    intentionalStops[resourceName] = true
end

function Monitor.StartEventWatcher()
    AddEventHandler("onResourceStart", function(resourceName)
        if not Config.ShowResourceEvents then return end
        if resourceName == GetCurrentResourceName() then return end
        print(GREEN .. "[CH SERVICES] " .. WHITE .. timestamp() .. " | Resource started: " .. CYAN .. resourceName .. RESET)
    end)

    AddEventHandler("onResourceStop", function(resourceName)
        if resourceName == GetCurrentResourceName() then return end

        if Config.ShowResourceEvents then
            print(RED .. "[CH SERVICES] " .. WHITE .. timestamp() .. " | Resource stopped: " .. RED .. resourceName .. RESET)
        end

        -- A stop triggered by `restart`/`stop` via txAdmin or an admin command
        -- goes through the same event as a crash, so this can't perfectly
        -- distinguish "admin stopped it" from "it crashed". Only alert when
        -- the stuck-state watcher had already flagged this resource as stuck
        -- (i.e. it sat in "starting"/"stopping" past the timeout) — a plain,
        -- fast start/stop is normal and shouldn't be reported as a crash.
        if alreadyAlerted[resourceName] and not intentionalStops[resourceName] then
            Discord.PostResourceCrash(resourceName)
        end

        intentionalStops[resourceName] = nil
        stateSince[resourceName] = nil
        alreadyAlerted[resourceName] = nil
    end)
end

------------------------------------------------------------
-- DATABASE WATCHDOG (runtime)
------------------------------------------------------------

function Monitor.StartDatabaseWatcher(intervalMs)
    CreateThread(function()
        local wasOk = true
        while true do
            Wait(intervalMs)

            local dbState = GetResourceState(Config.DatabaseResource)
            local ok = false

            if dbState == "started" and MySQL then
                local success, result = pcall(MySQL.scalar.await, Config.DatabaseTestQuery)
                ok = success and result ~= nil
            end

            if not ok and wasOk then
                print(RED .. "[CH SERVICES] " .. WHITE .. Config.DatabaseResource .. RED .. " connectivity lost" .. RESET)
                Discord.PostDatabaseDown()
            elseif ok and not wasOk then
                print(GREEN .. "[CH SERVICES] " .. WHITE .. Config.DatabaseResource .. GREEN .. " connectivity restored" .. RESET)
                Discord.PostDatabaseRestored()
            end

            wasOk = ok
        end
    end)
end
