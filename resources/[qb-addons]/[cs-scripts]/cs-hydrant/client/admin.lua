local debugEnabled = Config.Debug

RegisterNetEvent('cs-hydrant:client:toggleDebug', function()
    debugEnabled = not debugEnabled
end)

CreateThread(function()
    while true do
        -- idle (debug off, the default): wake twice a second; draw loop only runs while debug is on
        if debugEnabled then
            Wait(0)
            local playerCoords = GetEntityCoords(PlayerPedId())

            for _, hydrant in pairs(Hydrants_Known or {}) do
                if #(playerCoords - hydrant.coords) <= 15.0 then
                    local onScreen, x, y = GetScreenCoordFromWorldCoord(hydrant.coords.x, hydrant.coords.y, hydrant.coords.z + 0.6)
                    if onScreen then
                        local text = ("%s\nP:%.0f Q:%.0f"):format(hydrant.state, hydrant.pressure or 0, hydrant.quality or 0)
                        SetTextScale(0.3, 0.3)
                        SetTextFont(4)
                        SetTextColour(255, 255, 255, 215)
                        SetTextOutline()
                        SetTextEntry("STRING")
                        AddTextComponentString(text)
                        DrawText(x, y)
                    end
                end
            end
        else
            Wait(500)
        end
    end
end)

RegisterNetEvent('cs-hydrant:client:openAdminMenu', function(hydrants, districts)
    if GetResourceState("ox_lib") ~= "started" or not lib then
        Notify.Send("Admin menu requires ox_lib", "error")
        return
    end

    local options = {
        {
            title = "Force-close all hydrants",
            description = "Resets every non-closed hydrant on the server",
            icon = "ban",
            onSelect = function()
                TriggerServerEvent('cs-hydrant:server:admin:forceCloseAll')
            end,
        },
        {
            title = "Toggle debug overlay",
            description = "3D text above every tracked hydrant",
            icon = "bug",
            onSelect = function()
                TriggerServerEvent('cs-hydrant:server:admin:toggleDebug')
            end,
        },
    }

    for _, district in ipairs(districts) do
        options[#options + 1] = {
            title = ("%s: %s"):format(district.label, district.outage and "Outage ACTIVE" or "Supply normal"),
            description = district.outage and "Click to end outage" or "Click to trigger outage",
            icon = "water",
            onSelect = function()
                TriggerServerEvent('cs-hydrant:server:admin:setOutage', district.id, not district.outage)
            end,
        }
    end

    if #hydrants > 0 then
        options[#options + 1] = { title = "— Active Hydrants —", disabled = true }

        for _, h in ipairs(hydrants) do
            options[#options + 1] = {
                title = ("%s — %.0f, %.0f"):format(h.state, h.coords.x, h.coords.y),
                description = ("Pressure %.0f · Quality %.0f · %s"):format(h.pressure, h.quality, h.districtId),
                icon = "location-dot",
                onSelect = function()
                    SetEntityCoords(PlayerPedId(), h.coords.x, h.coords.y, h.coords.z + 1.0, false, false, false, false)
                end,
            }
        end
    end

    lib.registerContext({ id = 'cs_hydrant_admin', title = 'Hydrant Admin', options = options })
    lib.showContext('cs_hydrant_admin')
end)
