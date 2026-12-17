--[[
    Apex theme — lado cliente.
    Tema pessoal em KVP; tema global de admin via GlobalState (o global ganha
    até ser limpo). Comando /oxlibsettings (ou /oxlib) abre a janela de definições.
    A posição/som das notificações escrevem nas MESMAS chaves KVP do /ox_lib
    nativo (resource/settings.lua) — os dois caminhos ficam coerentes.
]]

local settings = require 'resource.settings'

---@type table?
local personalTheme

do
    local stored = GetResourceKvpString('ox_lib:apex_theme')

    if stored then
        local ok, decoded = pcall(json.decode, stored)
        personalTheme = ok and decoded or nil
    end
end

local function getForcedTheme()
    local forced = GlobalState['ox_lib:forcedTheme']
    if type(forced) == 'table' and next(forced) then return forced end
end

local function currentTheme()
    local theme = getForcedTheme() or personalTheme

    if type(theme) == 'table' then
        -- posição/som são preferência PESSOAL — nunca vêm do tema forçado
        theme = table.clone(theme)
        theme.notifyPosition = settings.notification_position
        theme.notifyAudio = settings.notification_audio
    end

    return theme
end

local function pushTheme()
    SendNUIMessage({
        action = 'apxTheme',
        data = currentTheme() or {
            notifyPosition = settings.notification_position,
            notifyAudio = settings.notification_audio,
        },
    })
end

-- O NUI pede o tema quando monta (reload-proof) e recebe updates por push
RegisterNUICallback('apxThemeReady', function(_, cb)
    cb(1)
    pushTheme()
end)

AddStateBagChangeHandler('ox_lib:forcedTheme', 'global', function()
    Wait(0)
    pushTheme()
end)

local function setKvp(key, value)
    settings[key] = value

    if type(value) == 'boolean' then
        SetResourceKvpInt(key, value and 1 or 0)
    else
        SetResourceKvp(key, value)
    end
end

RegisterNUICallback('apxThemeSave', function(data, cb)
    cb(1)
    SetNuiFocus(false, false)

    if type(data) ~= 'table' or type(data.settings) ~= 'table' then return end

    local theme = data.settings

    -- preferências nativas do ox_lib (mesmas KVPs do comando /ox_lib)
    if type(theme.notifyPosition) == 'string' then
        setKvp('notification_position', theme.notifyPosition)
    end

    setKvp('notification_audio', theme.notifyAudio == true)

    personalTheme = theme
    SetResourceKvp('ox_lib:apex_theme', json.encode(theme))

    if data.admin then
        TriggerServerEvent('ox_lib:apxSetForcedTheme', theme)
    elseif data.clearForced then
        TriggerServerEvent('ox_lib:apxSetForcedTheme', false)
    end

    pushTheme()
end)

RegisterNUICallback('apxThemeClose', function(_, cb)
    cb(1)
    SetNuiFocus(false, false)
    pushTheme()
end)

local function openSettings()
    if IsNuiFocused() then return end

    local isAdmin = lib.callback.await('ox_lib:apxIsThemeAdmin', 500) or false

    SetNuiFocus(true, true)

    SendNUIMessage({
        action = 'apxOpenSettings',
        data = {
            settings = currentTheme(),
            isAdmin = isAdmin,
            forcedActive = getForcedTheme() ~= nil,
        },
    })
end

RegisterCommand('oxlibsettings', openSettings, false)
-- Atalho: os compradores escrevem /oxlib e recebiam "comando desconhecido".
RegisterCommand('oxlib', openSettings, false)

TriggerEvent('chat:addSuggestion', '/oxlibsettings', 'Customize the ox_lib interface (theme, colors, notifications)')
TriggerEvent('chat:addSuggestion', '/oxlib', 'Customize the ox_lib interface (same as /oxlibsettings)')
