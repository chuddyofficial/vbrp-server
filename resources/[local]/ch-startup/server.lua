------------------------------------------------------------
-- CH SERVICES — VICE BEACH RP — SERVER STARTUP MONITOR
------------------------------------------------------------
-- Entry point only. Actual logic lives in server/monitor.lua and
-- server/discord.lua (loaded first via fxmanifest.lua).

-- Registered immediately (not after the startup delay) so resources that
-- start/stop during the first couple of seconds of boot are still tracked.
Monitor.StartEventWatcher()

CreateThread(function()
    Wait(Config.StartupDelay)
    Monitor.RunStartupCheck()
    Monitor.StartStuckStateWatcher()
    Monitor.StartDatabaseWatcher(30000)
end)

print(("^6[CH SERVICES] ^2Startup Monitor v%s^7 loaded successfully.^0"):format(Config.MonitorVersion))
