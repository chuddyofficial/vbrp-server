local QBCore = exports['qb-core']:GetCoreObject()

local menuOpen = false

local function closeMenu()
    if not menuOpen then return end
    menuOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openMenu()
    if menuOpen then return end
    if IsPauseMenuActive() then return end

    QBCore.Functions.TriggerCallback('vbrp-multijob:server:getData', function(data)
        if not data or menuOpen then return end
        menuOpen = true
        SetNuiFocus(true, true)
        data.action = 'open'
        SendNUIMessage(data)
    end)
end

RegisterCommand(Config.Command or 'jobs', openMenu, false)
RegisterKeyMapping(Config.Command or 'jobs', 'Open the job menu', 'keyboard', Config.Key or '')

RegisterNetEvent('vbrp-multijob:client:open', openMenu)
RegisterNetEvent('vbrp-multijob:client:duty', function() TriggerServerEvent('vbrp-multijob:server:toggleDuty') end)

RegisterNetEvent('vbrp-multijob:client:refresh', function(data)
    if not menuOpen or type(data) ~= 'table' then return end
    data.action = 'update'
    SendNUIMessage(data)
end)

-- Other resources can open the menu with exports['vbrp-multijob']:Open()
exports('Open', openMenu)

RegisterNUICallback('close', function(_, cb)
    closeMenu()
    cb('ok')
end)

RegisterNUICallback('switchJob', function(data, cb)
    if type(data) == 'table' and type(data.job) == 'string' then
        TriggerServerEvent('vbrp-multijob:server:switch', data.job, data.duty == true)
    end
    cb('ok')
end)

RegisterNUICallback('removeJob', function(data, cb)
    if type(data) == 'table' and type(data.job) == 'string' then
        TriggerServerEvent('vbrp-multijob:server:remove', data.job)
    end
    cb('ok')
end)

RegisterNUICallback('pinJob', function(data, cb)
    if type(data) == 'table' and type(data.job) == 'string' then
        TriggerServerEvent('vbrp-multijob:server:pin', data.job)
    end
    cb('ok')
end)

RegisterNUICallback('toggleDuty', function(_, cb)
    TriggerServerEvent('vbrp-multijob:server:toggleDuty')
    cb('ok')
end)

-- Never leave the cursor stuck if the resource restarts while the menu is open.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if menuOpen then SetNuiFocus(false, false) end
end)

-- The menu closes itself when the player dies or is cuffed while it is open.
CreateThread(function()
    while true do
        Wait(menuOpen and 500 or 3000)
        if menuOpen and IsEntityDead(PlayerPedId()) then closeMenu() end
    end
end)
