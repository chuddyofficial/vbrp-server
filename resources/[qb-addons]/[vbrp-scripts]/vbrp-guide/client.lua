local QBCore = exports['qb-core']:GetCoreObject()
local open = false
local popupOpen = false

local function kvpKey()
    local pd = QBCore.Functions.GetPlayerData()
    return 'vbrp:guide:checks:' .. tostring(pd and pd.citizenid or 'x')
end

local function loadManual()
    local ok, dec = pcall(json.decode, GetResourceKvpString(kvpKey()) or '')
    return (ok and type(dec) == 'table') and dec or {}
end

local function content()
    return {
        server = Config.ServerName, tagline = Config.Tagline, tabs = Config.Tabs,
        welcome = Config.Welcome, checklist = Config.Checklist, jobGroups = Config.JobGroups,
        controlsNote = Config.ControlsNote, controls = Config.Controls, commands = Config.Commands,
        rulesIntro = Config.RulesIntro, rules = Config.Rules, support = Config.Support,
        helpKey = Config.Key, helpCommand = Config.Command,
    }
end

local function openGuide(tab)
    if open then return end
    open = true
    QBCore.Functions.TriggerCallback('vbrp-guide:server:status', function(status)
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', content = content(), status = status or {}, manual = loadManual(), tab = tab or 'welcome' })
    end)
end

local function closeAll()
    open = false
    popupOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

if Config.Command ~= '' then
    RegisterCommand(Config.Command, function() if open then closeAll() else openGuide() end end, false)
    if Config.Key ~= '' then RegisterKeyMapping(Config.Command, 'Open the help guide', 'keyboard', Config.Key) end
end
if Config.AliasCommand ~= '' then
    RegisterCommand(Config.AliasCommand, function() if open then closeAll() else openGuide() end end, false)
end

RegisterNUICallback('close', function(_, cb)
    closeAll()
    cb('ok')
end)

RegisterNUICallback('saveChecks', function(data, cb)
    if type(data) == 'table' and type(data.checks) == 'table' then
        local out = {}
        for k, v in pairs(data.checks) do
            if type(k) == 'string' and #k <= 40 and v == true then out[k] = true end
        end
        SetResourceKvp(kvpKey(), json.encode(out))
    end
    cb('ok')
end)

-- popup buttons
RegisterNUICallback('popupOpen', function(_, cb)
    popupOpen = false
    open = false
    SendNUIMessage({ action = 'close' })
    cb('ok')
    openGuide('start')
end)

RegisterNUICallback('popupLater', function(_, cb)
    closeAll()
    cb('ok')
end)

-- first-join popup: once per character, decided by the server
local function maybePopup()
    if not Config.Popup.enabled then return end
    Wait((Config.Popup.delay or 30) * 1000)
    QBCore.Functions.TriggerCallback('vbrp-guide:server:shouldWelcome', function(show)
        if not show or open then return end
        open = true
        popupOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'popup', popup = Config.Popup, key = Config.Key })
    end)
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    CreateThread(maybePopup)
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)

-- restarted while a character is already in the world: no popup, the flag is already stored
