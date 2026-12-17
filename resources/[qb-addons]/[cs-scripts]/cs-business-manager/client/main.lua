local tabletOpen = false

local function openTablet()
    if tabletOpen then return end
    tabletOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = "open" })
    TriggerServerEvent('cs-business-manager:server:getOverview')
end

local function closeTablet()
    if not tabletOpen then return end
    tabletOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = "close" })
end

RegisterNetEvent('cs-business-manager:client:openTablet', function()
    openTablet()
end)

RegisterNetEvent('cs-business-manager:client:overview', function(data)
    SendNUIMessage({ action = "overview", data = data })
end)

RegisterNUICallback('close', function(_, cb)
    closeTablet()
    cb({})
end)

RegisterNUICallback('hire', function(data, cb)
    TriggerServerEvent('cs-business-manager:server:hire', tonumber(data.serverId))
    cb({})
end)

RegisterNUICallback('fire', function(data, cb)
    TriggerServerEvent('cs-business-manager:server:fire', data.identifier)
    cb({})
end)

RegisterNUICallback('promote', function(data, cb)
    TriggerServerEvent('cs-business-manager:server:promote', data.identifier)
    cb({})
end)

RegisterNUICallback('demote', function(data, cb)
    TriggerServerEvent('cs-business-manager:server:demote', data.identifier)
    cb({})
end)

RegisterNUICallback('deposit', function(data, cb)
    TriggerServerEvent('cs-business-manager:server:deposit', tonumber(data.amount))
    cb({})
end)

RegisterNUICallback('withdraw', function(data, cb)
    TriggerServerEvent('cs-business-manager:server:withdraw', tonumber(data.amount))
    cb({})
end)

RegisterNUICallback('refresh', function(_, cb)
    TriggerServerEvent('cs-business-manager:server:getOverview')
    cb({})
end)

if Config.TabletCommand then
    RegisterCommand(Config.TabletCommand, function()
        TriggerServerEvent('cs-business-manager:server:openTablet')
    end, false)
end
