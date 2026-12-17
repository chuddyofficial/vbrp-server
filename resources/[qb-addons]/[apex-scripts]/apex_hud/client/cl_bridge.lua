--[[ ═══════════════════════════════════════════════════════════════════════
    APEX HUD — framework bridge (client)
    Everything framework-specific lives here. Escrow-ignored so server
    owners can adapt it to custom frameworks.
    Supports: ESX Legacy · QBCore · QBox (native + qb-core compat layer)
═══════════════════════════════════════════════════════════════════════ ]]

ESX, QBCore = nil, nil

CreateThread(function()
    if Config.Framework == 'esx' then
        while ESX == nil do
            local ok, core = pcall(function() return exports['es_extended']:getSharedObject() end)
            if ok and core then ESX = core break end
            Wait(500)
        end
    elseif Config.Framework == 'qb' or Config.Framework == 'qbx' then
        -- QBox ships a qb-core compatibility resource, so GetCoreObject works
        -- on both; keep retrying in case the HUD starts first
        while QBCore == nil do
            local ok, core = pcall(function() return exports['qb-core']:GetCoreObject() end)
            if ok and core then QBCore = core break end
            Wait(500)
        end
    end
end)

RegisterNetEvent('esx:playerLoaded', function()
    TriggerEvent('apex_hud:client:OnPlayerLoaded')
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    TriggerEvent('apex_hud:client:OnPlayerLoaded')
end)

-- QBox native event (fires alongside the qb-core compat one; BootHud is
-- idempotent so hearing both is harmless)
RegisterNetEvent('qbx_core:client:playerLoaded', function()
    TriggerEvent('apex_hud:client:OnPlayerLoaded')
end)

GetPlayerData = function()
    if (Config.Framework == 'qbx' or Config.Framework == 'qb') and QBCore then
        return QBCore.Functions.GetPlayerData()
    elseif Config.Framework == 'esx' and ESX then
        return ESX.GetPlayerData()
    end
    return nil
end

local function accountAmount(PlayerData, name)
    if not PlayerData or not PlayerData.accounts then return 0 end
    for _, account in pairs(PlayerData.accounts) do
        if account.name == name then return account.money end
    end
    return 0
end

GetMoney = function(PlayerData)
    if Config.Framework == 'qbx' or Config.Framework == 'qb' then
        return PlayerData and PlayerData.money and PlayerData.money.cash or 0
    elseif Config.Framework == 'esx' then
        return accountAmount(PlayerData, 'money')
    end
    return 0
end

GetBank = function(PlayerData)
    if Config.Framework == 'qbx' or Config.Framework == 'qb' then
        return PlayerData and PlayerData.money and PlayerData.money.bank or 0
    elseif Config.Framework == 'esx' then
        return accountAmount(PlayerData, 'bank')
    end
    return 0
end

GetJobLine = function()
    local playerData = GetPlayerData()
    if not playerData or not playerData.job then return '' end
    if Config.Framework == 'qbx' or Config.Framework == 'qb' then
        -- grade can be a table ({ name, level }) or, on some cores, a number
        local grade = playerData.job.grade
        local gradeName = type(grade) == 'table' and (grade.name or grade.level) or grade or ''
        return string.format('%s (%s)', playerData.job.label or '', tostring(gradeName))
    end
    return string.format('%s (%s)', playerData.job.label or '', playerData.job.grade_label or '')
end

-- Initial hunger/thirst on spawn (events keep them fresh afterwards)
GetInitialNeeds = function()
    local data = GetPlayerData()
    if not data then return nil, nil end
    if Config.Framework == 'qbx' or Config.Framework == 'qb' then
        local meta = data.metadata
        if meta then return meta.hunger, meta.thirst end
    elseif Config.Framework == 'esx' then
        -- esx_status broadcasts esx_status:onTick shortly after load
        return nil, nil
    end
    return nil, nil
end

GetVehicleFuel = function(vehicle)
    return GetVehicleFuelLevel(vehicle)
end

-- pma-voice state bags: proximity may be a number or a { distance = n } table
GetVoiceState = function()
    local prox = LocalPlayer.state.proximity
    local dist = type(prox) == 'table' and (prox.distance or prox.dist or 3.0) or (prox or 3.0)
    local level = (dist <= 2.0 and 1) or (dist <= 4.0 and 2) or 3
    local radio = LocalPlayer.state.radioChannel or 0
    local talking = NetworkIsPlayerTalking(PlayerId())
    return level, radio, talking
end

GetVehicleType = function(vehicle)
    local model = GetEntityModel(vehicle)
    local checks = {
        { IsThisModelABicycle, 'bicycle' },
        { IsThisModelACar, 'car' },
        { IsThisModelATrain, 'train' },
        { IsThisModelABike, 'bike' },
        { IsThisModelABoat, 'boat' },
        { IsThisModelAHeli, 'heli' },
        { IsThisModelAPlane, 'plane' },
        { IsThisModelAJetski, 'boat' },
        { IsThisModelAQuadbike, 'bike' },
        { IsThisModelAnAmphibiousCar, 'car' },
        { IsThisModelAnAmphibiousQuadbike, 'bike' },
    }
    for _, v in ipairs(checks) do
        if v[1](model) then return v[2] end
    end
    return 'car'
end

AwaitServerCallback = function(name, ...)
    local args = { ... }
    local p = promise.new()
    local resolved = false
    local function handle(...)
        if not resolved then
            resolved = true
            p:resolve({ ... })
        end
    end
    if Config.Framework == 'esx' and ESX then
        ESX.TriggerServerCallback(name, handle, table.unpack(args))
    elseif (Config.Framework == 'qb' or Config.Framework == 'qbx') and QBCore then
        QBCore.Functions.TriggerCallback(name, handle, table.unpack(args))
    else
        resolved = true
        p:resolve({ nil })
    end
    SetTimeout(5000, function()
        if not resolved then
            resolved = true
            p:resolve({ nil })
        end
    end)
    local result = Citizen.Await(p)
    return table.unpack(result or { nil })
end


-- ═══════════════════════════════════════════════════════════════════════════
-- VBRP additions (this file is escrow-ignored, so these survive protection)
-- ═══════════════════════════════════════════════════════════════════════════

-- 1. PEEK: hold the key and every "When needed" widget shows (web/js/vbrp.js).
--    Talks to the NUI with one extra message ({ action = 'peek', data = { on, ms } });
--    nothing in the encrypted scripts is touched.
if Config.Peek and Config.Peek.enable then
    local cmd = Config.Peek.command or 'hudpeek'

    RegisterCommand('+' .. cmd, function()
        SendNUIMessage({ action = 'peek', data = { on = true } })
    end, false)
    RegisterCommand('-' .. cmd, function()
        SendNUIMessage({ action = 'peek', data = { on = false } })
    end, false)
    -- /hudpeek without a key: reveal for 6 seconds
    RegisterCommand(cmd, function()
        SendNUIMessage({ action = 'peek', data = { on = true, ms = 6000 } })
    end, false)

    if Config.Peek.keyBind then
        RegisterKeyMapping('+' .. cmd, 'HUD: peek (hold to show everything)', 'keyboard', Config.Peek.keyBind)
    end

end

-- the Creator's Visibility tab prints the peek key's name; the NUI also learns
-- the HUD skin here (it asks once on init)
RegisterNUICallback('vbrpInfo', function(_, cb)
    local peekKey
    if Config.Peek and Config.Peek.enable then
        peekKey = Config.Peek.keyBind or ('/' .. (Config.Peek.command or 'hudpeek'))
    end
    SendNUIMessage({ action = 'hudStyle', data = { style = Config.HudStyle or 'vbrp' } })
    cb({ peekKey = peekKey })
end)

-- 2. Stress compatibility: other resources on this server (cs-hydrant) send
--    the old cc-hud client event. The server side of hud:server:GainStress /
--    RelieveStress is bridged in server/sv_customize.lua.
if Config.Stress and Config.Stress.Enabled then
    AddEventHandler('hud:client:StressLevel', function(amount)
        amount = tonumber(amount) or 0
        if amount > 0 then
            TriggerServerEvent('apex_hud:server:GainStress', math.floor(amount))
        end
    end)
end