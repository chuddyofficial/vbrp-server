-- ============================================================================
--  vbrp-careers  -  client / base: helpers and the /careers panel
-- ============================================================================
QBCore = exports['qb-core']:GetCoreObject()

local panelOpen = false

function CareerNotify(msg, nType, ms)
    QBCore.Functions.Notify(msg, nType or 'primary', ms or 5000)
end

function CareerProgressBusy()
    local ok, result = pcall(function() return exports['progressbar']:isDoingSomething() end)
    return ok and result == true
end

function CareerLoadAnim(dict, timeoutMs)
    if not dict or not DoesAnimDictExist(dict) then return false end
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local deadline = GetGameTimer() + (timeoutMs or 3000)
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > deadline then return false end
        Wait(10)
    end
    return true
end

-- ---------------------------------------------------------------------------
--  /careers
-- ---------------------------------------------------------------------------
local function closePanel()
    panelOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'panelClose' })
end

RegisterCommand('careers', function()
    if panelOpen then return closePanel() end
    QBCore.Functions.TriggerCallback('vbrp-careers:cb:progress', function(list)
        if not list then return end
        panelOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'panel', data = list })
    end)
end, false)

RegisterNUICallback('close', function(_, cb)
    panelOpen = false
    SetNuiFocus(false, false)
    cb('ok')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if panelOpen then SetNuiFocus(false, false) end
end)

TriggerEvent('chat:addSuggestion', '/careers', 'Show your career levels and pay multipliers')
