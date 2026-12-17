local QBCore = exports['qb-core']:GetCoreObject()

local menuOpen = false

local function notify(msg, kind)
    QBCore.Functions.Notify(msg, kind or 'error')
end

local function closeMenu()
    if not menuOpen then return end
    menuOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openMenu()
    if menuOpen then return end
    if IsPauseMenuActive() then return end
    QBCore.Functions.TriggerCallback('vbrp-drugmenu:server:call', function(res)
        if menuOpen then return end
        if not res or not res.ok then
            notify(res and res.error or 'You cannot use the drug menu.')
            return
        end
        menuOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', data = res.data, imageBase = Config.ImageBase })
    end, 'open', {})
end

RegisterCommand(Config.Command, openMenu, false)
if Config.Key and Config.Key ~= '' then
    RegisterKeyMapping(Config.Command, 'Open the drug menu', 'keyboard', Config.Key)
end

exports('Open', openMenu)

-- The NUI only forwards an action name and plain parameters. Everything is
-- re-checked on the server (rank, position, quantity, price).
RegisterNUICallback('call', function(data, cb)
    if not menuOpen or type(data) ~= 'table' or type(data.action) ~= 'string' then
        cb({ ok = false, error = 'Menu is closed' })
        return
    end
    QBCore.Functions.TriggerCallback('vbrp-drugmenu:server:call', function(res)
        cb(res or { ok = false, error = 'No response from the server' })
    end, data.action, type(data.payload) == 'table' and data.payload or {})
end)

RegisterNUICallback('close', function(_, cb)
    closeMenu()
    cb('ok')
end)

RegisterNUICallback('waypoint', function(data, cb)
    if type(data) == 'table' and type(data.x) == 'number' and type(data.y) == 'number' then
        SetNewWaypoint(data.x + 0.0, data.y + 0.0)
        notify('Waypoint set.', 'success')
    end
    cb('ok')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if menuOpen then SetNuiFocus(false, false) end
end)

CreateThread(function()
    if #Config.TargetSpots == 0 then return end
    if GetResourceState('ox_target') ~= 'started' then return end
    for i, spot in ipairs(Config.TargetSpots) do
        local size = spot.size or vector3(1.0, 1.0, 2.0)
        exports['ox_target']:AddBoxZone('VbrpDrugMenu_' .. i, spot.coords, size.x, size.y, {
            name = 'VbrpDrugMenu_' .. i,
            debugPoly = false,
            minZ = spot.coords.z - size.z / 2,
            maxZ = spot.coords.z + size.z / 2,
        }, {
            options = {
                {
                    type = 'client',
                    event = 'vbrp-drugmenu:client:open',
                    icon = 'fas fa-clipboard-list',
                    label = spot.label or 'Drug ledger',
                },
            },
            distance = 2.0,
        })
    end
end)

RegisterNetEvent('vbrp-drugmenu:client:open', function()
    openMenu()
end)

-- Same alert qb-gangs uses for street sales (ps-dispatch client export).
RegisterNetEvent('vbrp-drugmenu:client:dispatch', function()
    if GetResourceState('ps-dispatch') ~= 'started' then return end
    pcall(function() exports['ps-dispatch']:DrugSale() end)
end)
