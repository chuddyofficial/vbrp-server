-- Ravn Logs (C) 2026 Ravn (Ravn-Dev)
-- Licensed under GNU GPLv3 (see LICENSE file)

-- ==============================
-- Script Error / Crash Logging
-- ==============================
-- FXServer has no dedicated event for "a resource threw a script error" --
-- the Lua runtime only prints "SCRIPT ERROR: ..." (plus traceback lines) to
-- console. RegisterConsoleListener is the one in-process hook that sees every
-- console line (from every resource), so we watch for that pattern here and
-- forward it to Discord + the NDJSON log, reusing WriteLog/LogToDiscord from
-- main.lua / discord.lua.

if not Config.CrashLogs or not Config.CrashLogs.enabled then return end

local RESOURCE = GetCurrentResourceName()

-- A script error is followed by 0+ "> function (@resource/file.lua:N)" traceback
-- lines printed as separate console messages immediately after. We buffer the
-- error + its traceback for a short window so one Discord embed covers the
-- whole stack instead of firing once per line.
local pending = nil -- { resource, message, trace = {}, timer = os.clock() }
local FLUSH_DELAY_MS = 150

-- Local copy of the baseLog helper (events.lua's is file-local, not exported)
local function baseLogCrash(logType, data)
    return {
        timestamp = os.time(),
        type = logType,
        data = data
    }
end

local function flushPending()
    if not pending then return end
    local entry = pending
    pending = nil

    local traceText = #entry.trace > 0 and table.concat(entry.trace, "\n") or "No traceback captured"
    -- Discord embed field values are capped at 1024 chars
    if #traceText > 1000 then
        traceText = traceText:sub(1, 1000) .. "\n...(truncated)"
    end

    local message = entry.message
    if #message > 1000 then
        message = message:sub(1, 1000) .. "...(truncated)"
    end

    WriteLog(baseLogCrash('script_error', {
        resource = entry.resource,
        message = entry.message,
        trace = entry.trace
    }))

    if Config.DiscordLogs and Config.DiscordLogs.crash then
        LogToDiscord('crash', nil, {
            title = "Script Error: " .. entry.resource,
            color = 15158332, -- red
            fields = {
                {
                    name = "Resource",
                    value = entry.resource,
                    inline = true
                },
                {
                    name = "Error",
                    value = ("```%s```"):format(message),
                    inline = false
                },
                {
                    name = "Traceback",
                    value = ("```%s```"):format(traceText),
                    inline = false
                }
            }
        })
    end
end

-- Matches: "SCRIPT ERROR: server/core.lua:206: attempt to index a nil value (field 'Commands')"
local function parseScriptError(msg)
    return msg:match("^SCRIPT ERROR:%s*(.+)$")
end

-- Matches: "> upsertProfileSession (@ps-mdt/server/auth.lua:98)"
local function parseTraceLine(msg)
    return msg:match("^>%s*.+%(@.-%)%s*$")
end

RegisterConsoleListener(function(channel, message)
    if not message or message == '' then return end

    -- channel looks like "script:qb-banking" for resource console output
    local resourceFromChannel = channel and channel:match("^script:(.+)$")

    -- Strip Discord-breaking ANSI color codes some resources print with
    local clean = message:gsub("\27%[[%d;]*m", ""):gsub("[\r\n]+$", "")

    local errMsg = parseScriptError(clean)
    if errMsg then
        -- A new error flushes whatever was pending before it (its traceback window is over)
        flushPending()

        pending = {
            resource = resourceFromChannel or "unknown",
            message = errMsg,
            trace = {}
        }

        SetTimeout(FLUSH_DELAY_MS, flushPending)
        return
    end

    if pending and parseTraceLine(clean) then
        pending.trace[#pending.trace + 1] = clean
        return
    end
end)

-- ==============================
-- Resource Stop Tracking
-- ==============================
-- onResourceStop doesn't distinguish a crash from a normal /restart or stop,
-- so this is informational only -- logged to NDJSON, not sent to Discord, to
-- avoid spamming the channel on every routine restart.
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == RESOURCE then return end
    if not Config.CrashLogs.logResourceStops then return end

    WriteLog(baseLogCrash('resource_stopped', {
        resource = resourceName
    }))
end)
