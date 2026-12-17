-- Safety net: the escrowed client.lua normally closes the loading screen. If it never does (a resource errored during start,
-- character select was slow, etc.) this closes it anyway once the player is in a session, so nobody sits on it forever.
CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(250) end
    local waited = 0
    -- give the normal path 20s, then force it
    while waited < 20000 do
        if IsScreenFadedOut() == false and DoesEntityExist(PlayerPedId()) and GetEntityCoords(PlayerPedId()).z ~= 0.0 then break end
        Wait(500)
        waited = waited + 500
    end
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
end)