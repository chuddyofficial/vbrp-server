------------------------------------------------------------
-- DISCORD REPORTING (Vice Beach Roleplay branded embeds)
------------------------------------------------------------
-- Webhook URL comes from server.cfg (setr ch_startup_webhook "...") so it never lives in a committed file.
-- Optional badge image for the embed icon / thumbnail / footer: setr ch_startup_logo "https://.../badge.png"
-- (Discord can only load public https links). See Config.Branding in config.lua for names and colours.

Discord = {}

local Brand = Config.Branding or {}
local COLOR_OK = Brand.Pink or 16731038       -- brand pink: everything is fine
local COLOR_INFO = Brand.Cyan or 3135726      -- brand cyan: recoveries / information
local COLOR_WARN = Brand.Yellow or 16498468   -- yellow: warnings
local COLOR_CRITICAL = Brand.Red or 16739962  -- red: critical

local function getWebhookURL()
    local url = GetConvar("ch_startup_webhook", "")
    if url == "" then return nil end
    return url
end

local function getLogoURL()
    local url = Config.Discord.AvatarURL or GetConvar(Brand.LogoConvar or "ch_startup_logo", "")
    if url == nil or url == "" then return nil end
    return url
end

local queue = {}
local sending = false

local function processQueue()
    if sending then return end
    if #queue == 0 then return end

    local url = getWebhookURL()
    if not url then
        queue = {}
        return
    end

    sending = true
    local payload = table.remove(queue, 1)

    PerformHttpRequest(url, function(statusCode)
        sending = false
        if statusCode == 429 then
            -- Rate limited: put it back and retry shortly.
            table.insert(queue, 1, payload)
            SetTimeout(2000, processQueue)
            return
        end
        SetTimeout(300, processQueue) -- small gap between posts to stay well under Discord's rate limit
    end, 'POST', json.encode(payload), { ['Content-Type'] = 'application/json' })
end

--- Puts the Vice Beach branding on an embed (author line, badge, footer, timestamp) and queues it.
local function send(embed, mentionCritical)
    if not Config.Discord.Enabled then return end
    if not getWebhookURL() then
        print("^3[VBRP MONITOR] Discord webhook not set. Add to server.cfg: setr ch_startup_webhook \"your-url\"^0")
        return
    end

    local logo = getLogoURL()
    local name = Brand.Name or Config.ServerName

    embed.author = embed.author or { name = (name .. "  |  SERVER MONITOR"):upper(), icon_url = logo }
    if logo and not embed.thumbnail then embed.thumbnail = { url = logo } end
    embed.footer = embed.footer or {
        text = ("%s  |  Startup Monitor v%s"):format(name, Config.MonitorVersion),
        icon_url = logo,
    }
    embed.timestamp = embed.timestamp or os.date("!%Y-%m-%dT%H:%M:%S")

    local content = nil
    if mentionCritical and Config.Discord.MentionRoleId then
        content = ("<@&%s>"):format(Config.Discord.MentionRoleId)
    end

    queue[#queue + 1] = {
        username = Config.Discord.BotName,
        avatar_url = logo,
        content = content,
        embeds = { embed },
    }

    processQueue()
end

------------------------------------------------------------
-- FORMATTING HELPERS
------------------------------------------------------------

-- 12-block health bar, e.g. ▰▰▰▰▰▰▰▰▱▱▱▱ 67%
local function healthBar(running, total)
    if total <= 0 then return "`▱▱▱▱▱▱▱▱▱▱▱▱` n/a" end
    local pct = running / total
    local filled = math.floor(pct * 12 + 0.5)
    if filled > 12 then filled = 12 end
    if filled < 0 then filled = 0 end
    return ("%s%s **%d%%**"):format(string.rep("▰", filled), string.rep("▱", 12 - filled), math.floor(pct * 100 + 0.5))
end

local function statusIcon(ok)
    return ok and "🟢" or "🔴"
end

-- One line per category: "🟢 **Core System** `8/8`" (with a warn/missing suffix when needed)
local function groupSummaryLines(groupSummaries)
    if not groupSummaries or #groupSummaries == 0 then return nil end

    local lines = {}
    for _, g in ipairs(groupSummaries) do
        local icon = "🟢"
        if g.missing > 0 then
            icon = "🔴"
        elseif g.warnings > 0 then
            icon = "🟡"
        end

        local suffix = ""
        if g.missing > 0 or g.warnings > 0 then
            local parts = {}
            if g.warnings > 0 then parts[#parts + 1] = g.warnings .. " warn" end
            if g.missing > 0 then parts[#parts + 1] = g.missing .. " missing" end
            suffix = " _(" .. table.concat(parts, ", ") .. ")_"
        end

        local label = g.name:sub(1, 1) .. g.name:sub(2):lower()
        lines[#lines + 1] = ("%s **%s** `%d/%d`%s"):format(icon, label, g.running, g.total, suffix)
    end

    -- fields are limited to 1024 characters
    local text = table.concat(lines, "\n")
    if #text > 1000 then text = text:sub(1, 997) .. "..." end
    return text
end

local function truncateList(list, formatter, maxLines)
    maxLines = maxLines or 10
    local lines = {}
    for i, item in ipairs(list) do
        if i > maxLines then
            lines[#lines + 1] = ("... +%d more"):format(#list - maxLines)
            break
        end
        lines[#lines + 1] = formatter(item)
    end
    return table.concat(lines, "\n")
end

local function formatMs(ms)
    if ms < 1000 then return ms .. " ms" end
    return string.format("%.2fs", ms / 1000)
end

------------------------------------------------------------
-- STARTUP SUMMARY EMBED
------------------------------------------------------------

function Discord.PostStartupSummary(report)
    if not Config.Discord.PostStartupSummary then return end

    local hasCritical = report.missing > 0 or #report.dependencyIssues > 0 or not report.databaseOk
    local color, title, label = COLOR_OK, "🌴  Vice Beach RP is online", "ALL SYSTEMS GO"
    if hasCritical then
        color, title, label = COLOR_CRITICAL, "🚨  Vice Beach RP is online with problems", "CRITICAL ISSUES DETECTED"
    elseif report.warnings > 0 then
        color, title, label = COLOR_WARN, "🌴  Vice Beach RP is online", "ONLINE, CHECK THE WARNINGS BELOW"
    end

    local info = report.serverInfo or {}
    local tagline = Brand.Tagline and Brand.Tagline ~= "" and ("\n*" .. Brand.Tagline .. "*") or ""

    local fields = {
        {
            name = "⚡  Fleet health",
            value = healthBar(report.running, report.total) .. ("\n`%d` of `%d` resources running"):format(report.running, report.total),
            inline = false,
        },
        { name = "👥  Players", value = ("`%s / %s`"):format(tostring(info.playerCount or "?"), tostring(info.maxPlayers or "?")), inline = true },
        { name = "🗄️  Database", value = statusIcon(report.databaseOk) .. (report.databaseOk and " Connected" or " Unreachable"), inline = true },
        { name = "⏱️  Boot time", value = "`" .. formatMs(report.startupTime) .. "`", inline = true },
        { name = "🟡  Warnings", value = "`" .. tostring(report.warnings) .. "`", inline = true },
        { name = "🔴  Missing", value = "`" .. tostring(report.missing) .. "`", inline = true },
        { name = "🔗  Dependencies", value = "`" .. tostring(#report.dependencyIssues) .. "` issues", inline = true },
    }

    local groupText = groupSummaryLines(report.groupSummaries)
    if groupText then
        fields[#fields + 1] = { name = "📦  Categories", value = groupText, inline = false }
    end

    if report.missingList and #report.missingList > 0 then
        fields[#fields + 1] = {
            name = "🔴  Missing resources",
            value = "```\n" .. truncateList(report.missingList, function(r) return r end) .. "\n```",
            inline = false,
        }
    end

    if report.warningList and #report.warningList > 0 then
        fields[#fields + 1] = {
            name = "🟡  Needs attention",
            value = "```\n" .. truncateList(report.warningList, function(w) return ("%-28s %s"):format(w.resource, w.state) end) .. "\n```",
            inline = false,
        }
    end

    if #report.dependencyIssues > 0 then
        fields[#fields + 1] = {
            name = "🔗  Dependency issues",
            value = "```\n" .. truncateList(report.dependencyIssues, function(i) return i end) .. "\n```",
            inline = false,
        }
    end

    send({
        title = title,
        description = ("**%s**%s\n\nBuild `%s`  |  OneSync `%s`  |  Host `%s`"):format(
            label, tagline, tostring(info.build or "?"), tostring(info.oneSync or "?"), tostring(info.hostname or Config.ServerName)),
        color = color,
        fields = fields,
    }, hasCritical)
end

------------------------------------------------------------
-- RUNTIME ALERT EMBEDS
------------------------------------------------------------

function Discord.PostResourceCrash(resourceName)
    if not Config.Discord.PostRuntimeAlerts then return end
    send({
        title = "💥  Resource crashed",
        description = ("**%s** stopped outside of a normal restart."):format(resourceName),
        color = COLOR_CRITICAL,
        fields = {
            { name = "Resource", value = ("`%s`"):format(resourceName), inline = true },
            { name = "Detected at", value = os.date("%H:%M:%S"), inline = true },
        },
    }, true)
end

function Discord.PostStuckResource(resourceName, state, seconds)
    if not Config.Discord.PostRuntimeAlerts then return end
    send({
        title = "⏳  Resource stuck",
        description = ("**%s** has not left `%s` in over %d seconds."):format(resourceName, state, seconds),
        color = COLOR_WARN,
        fields = {
            { name = "Resource", value = ("`%s`"):format(resourceName), inline = true },
            { name = "State", value = state, inline = true },
            { name = "Stuck for", value = (">%ds"):format(seconds), inline = true },
        },
    }, false)
end

function Discord.PostDatabaseDown()
    if not Config.Discord.PostRuntimeAlerts then return end
    send({
        title = "🛑  Database unreachable",
        description = ("**%s** lost its database connection, or the test query failed."):format(Config.DatabaseResource),
        color = COLOR_CRITICAL,
        fields = {
            { name = "Resource", value = ("`%s`"):format(Config.DatabaseResource), inline = true },
            { name = "Test query", value = ("`%s`"):format(Config.DatabaseTestQuery), inline = true },
        },
    }, true)
end

function Discord.PostDatabaseRestored()
    if not Config.Discord.PostRuntimeAlerts then return end
    send({
        title = "✅  Database back online",
        description = ("**%s** is reachable again."):format(Config.DatabaseResource),
        color = COLOR_INFO,
    }, false)
end

------------------------------------------------------------
-- CONSOLE COMMAND: preview the report
------------------------------------------------------------
-- Type `startupreport` in the server console to run the checks again and post a fresh embed (handy while tweaking the design).
RegisterCommand("startupreport", function(source)
    if source ~= 0 then return end -- console only
    CreateThread(function() Monitor.RunStartupCheck() end)
end, true)
