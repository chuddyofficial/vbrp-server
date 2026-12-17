--[[ VBRP custom functions (client side). Paired with server.lua in this folder.

Privileged logic lives on the server (server.lua re-checks permission and duty). The quick actions below only touch the staff member's
own vehicle or waypoint, so they are safe to run on the client.
]]

local function show(title, text)
    if not text or text == '' then return end
    lib.alertDialog({ header = title, content = text, centered = true, size = 'md' })
end

RegisterAddons({
    -- Buttons on a selected player (the server decides)
    {
        type = "button", name = "vbrp_saved_jobs", label = "Saved jobs", icon = "mdi:briefcase-account", color = "#3fa6ff", permission = "player.update_job",
        handler = function(target, callServer) show('Saved jobs', callServer()) end,
    },
    {
        type = "button", name = "vbrp_job_slot_up", label = "Job slot +1", icon = "mdi:briefcase-plus", color = "#22c55e", permission = "player.update_job",
        handler = function(target, callServer) show('Job slots', callServer()) end,
    },
    {
        type = "button", name = "vbrp_job_slot_down", label = "Job slot -1", icon = "mdi:briefcase-minus", color = "#f59e0b", permission = "player.update_job",
        handler = function(target, callServer) show('Job slots', callServer()) end,
    },
    {
        type = "button", name = "vbrp_career", label = "Career profile", icon = "mdi:chart-line", color = "#8b5cf6", permission = "player.view_money_accounts",
        handler = function(target, callServer) show('Career', callServer()) end,
    },
    {
        type = "button", name = "vbrp_gang_info", label = "Gang info", icon = "mdi:account-group", color = "#ef4444", permission = "player.update_job",
        handler = function(target, callServer) show('Gang', callServer()) end,
    },

    {
        type = "button", name = "vbrp_death_lock", label = "Death lock", icon = "mdi:skull-crossbones", color = "#f43f5e", permission = "player.revive",
        handler = function(target, callServer) show('Death lock', callServer()) end,
    },
    {
        type = "button", name = "vbrp_death_lock_lift", label = "Lift death lock", icon = "mdi:lock-open-variant", color = "#22c55e", permission = "player.revive",
        handler = function(target, callServer) show('Death lock', callServer()) end,
    },
    {
        type = "button", name = "vbrp_police_kit", label = "Police kit", icon = "mdi:police-badge", color = "#3b82f6", permission = "player.update_job",
        handler = function(target, callServer) show('Police duty kit', callServer()) end,
    },

    -- Offline player dialog
    {
        type = "offline_button", name = "vbrp_off_saved_jobs", label = "Saved jobs", icon = "mdi:briefcase-account", color = "#3fa6ff", permission = "offline_player.change_job",
        handler = function(target, callServer) show('Saved jobs', callServer()) end,
    },

    -- Quick Menu: your own vehicle and waypoint
    {
        type = "quick_action", name = "vbrp_fix_vehicle", label = "Fix my vehicle", icon = "mdi:car-wrench", color = "#22c55e",
        handler = function()
            local veh = GetVehiclePedIsIn(PlayerPedId(), false)
            if veh == 0 then return lib.notify({ type = 'error', description = 'Sit in a vehicle first.' }) end
            SetVehicleFixed(veh); SetVehicleDeformationFixed(veh); SetVehicleEngineHealth(veh, 1000.0)
            lib.notify({ type = 'success', description = 'Vehicle repaired.' })
        end,
    },
    {
        type = "quick_action", name = "vbrp_clean_vehicle", label = "Clean my vehicle", icon = "mdi:car-wash", color = "#38bdf8",
        handler = function()
            local veh = GetVehiclePedIsIn(PlayerPedId(), false)
            if veh == 0 then return lib.notify({ type = 'error', description = 'Sit in a vehicle first.' }) end
            SetVehicleDirtLevel(veh, 0.0); WashDecalsFromVehicle(veh, 1.0)
            lib.notify({ type = 'success', description = 'Vehicle cleaned.' })
        end,
    },
    {
        type = "quick_action", name = "vbrp_flip_vehicle", label = "Flip my vehicle", icon = "mdi:car-flip", color = "#f59e0b",
        handler = function()
            local veh = GetVehiclePedIsIn(PlayerPedId(), false)
            if veh == 0 then veh = GetClosestVehicle(GetEntityCoords(PlayerPedId()), 6.0, 0, 71) end
            if not veh or veh == 0 then return lib.notify({ type = 'error', description = 'No vehicle close by.' }) end
            SetVehicleOnGroundProperly(veh)
            lib.notify({ type = 'success', description = 'Vehicle put back on its wheels.' })
        end,
    },
    {
        -- the police positions are saved with /placer, so these always follow the new station
        type = "quick_action", name = "vbrp_goto_pd", label = "Go to police station", icon = "mdi:police-badge", color = "#3b82f6",
        handler = function()
            local all = GlobalState['vbrp:placements']
            local p = all and (all['pj_duty'] or all['pg_menu'])
            if not p or p.x == nil then return lib.notify({ type = 'error', description = 'The police station position is not saved yet (use /placer).' }) end
            local ped = PlayerPedId()
            SetEntityCoordsNoOffset(ped, p.x + 0.0, p.y + 0.0, p.z + 0.0, false, false, false)
            lib.notify({ type = 'success', description = 'Teleported to the police station.' })
        end,
    },
    {
        type = "quick_action", name = "vbrp_goto_pd_garage", label = "Go to police garage", icon = "mdi:car-emergency", color = "#60a5fa",
        handler = function()
            local all = GlobalState['vbrp:placements']
            local p = all and all['pg_menu']
            if not p or p.x == nil then return lib.notify({ type = 'error', description = 'The police garage position is not saved yet (use /placer).' }) end
            SetEntityCoordsNoOffset(PlayerPedId(), p.x + 0.0, p.y + 0.0, p.z + 0.0, false, false, false)
            lib.notify({ type = 'success', description = 'Teleported to the police garage.' })
        end,
    },
    {
        type = "quick_action", name = "vbrp_clear_waypoint", label = "Clear waypoint", icon = "mdi:map-marker-off", color = "#94a3b8",
        handler = function() SetWaypointOff(); lib.notify({ type = 'inform', description = 'Waypoint cleared.' }) end,
    },
})

--- Statistics page (server side providers are in server.lua)
RegisterAddonStatisticBlocks({
    "vbrp_stat_duty",
    "vbrp_stat_gangs",
    "vbrp_stat_shops",
    "vbrp_stat_orders",
    "vbrp_stat_coins",
    "vbrp_stat_multijob",
    "vbrp_stat_locked",
})

exports("isStaff", function()
    return Luxu.callbackSync("staff:isStaff")
end)
