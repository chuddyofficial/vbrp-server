if Config.Settings['Framework'] == "esx" then
    ESX = exports["es_extended"]:getSharedObject()
elseif Config.Settings['Framework'] == "oldesx" then
    ESX = nil
    TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)
elseif Config.Settings['Framework'] == "qb" then
    QBCore = exports['qb-core']:GetCoreObject()
elseif Config.Settings['Framework'] == "oldqb" then
    QBCore = nil
    Citizen.CreateThread(function()
        while QBCore == nil do
            TriggerEvent('QBCore:GetObject', function(obj) QBCore = obj end)
            Citizen.Wait(200)
        end
    end)
elseif Config.Settings['Framework'] == "qbx" then
    if GetResourceState("qbx_core") == "started" then
        QBCore = exports['qbx-core']:GetCoreObject()
    elseif GetResourceState("qbx-core") == "started" then
        QBCore = exports['qbx_core']:GetCoreObject()
    end
elseif Config.Settings['Framework'] == "custom" then
end

-- VBRP: the pack's own settings call the framework 'qb', but these helpers only matched "qbcore".
-- Accept every QBCore spelling so the last location / dead check / OnPlayerLoaded always run.
local function IsQB(Framework)
    return Framework == "qbcore" or Framework == "qb" or Framework == "oldqb"
end

Is_Player_Death = function(Framework)
    local Death = false
    if IsQB(Framework) then
        local PlayerData = QBCore.Functions.GetPlayerData()
        if PlayerData and PlayerData.metadata and PlayerData.metadata['isdead'] == true then
            Death = true
        end
    elseif Framework == "esx" then
        ESX.TriggerServerCallback('n-spawn-selector:server:isdead', function(isdead)
            if isdead == true then
                Death = true
            end
        end)
        -- ESX için callback sonucunu beklemek için kısa bir bekleme
        local attempts = 0
        while Death == false and attempts < 10 do
            Wait(100)
            attempts = attempts + 1
        end
    elseif Framework == "custom" then
    end
    return Death
end

Get_Last_Location = function(Framework)
    local Coords = nil
    if IsQB(Framework) then
        local PlayerData = QBCore.Functions.GetPlayerData()
        if PlayerData and PlayerData.position then
            Coords = PlayerData.position
        end
    elseif Framework == "esx" then
        ESX.TriggerServerCallback('n-spawn-selector:server:getlastlocation', function(lastlocation)
            if lastlocation then
                Coords = lastlocation
            end
        end)
        -- ESX için callback sonucunu beklemek için kısa bir bekleme
        local attempts = 0
        while Coords == nil and attempts < 10 do
            Wait(100)
            attempts = attempts + 1
        end
    elseif Framework == "custom" then
    end
    return Coords
end

After_Spawn = function(Framework)
    if IsQB(Framework) then
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        TriggerServerEvent('qb-houses:server:SetInsideMeta', 0, false)
        TriggerServerEvent('qb-apartments:server:SetInsideMeta', 0, 0, false)
    elseif Framework == "esx" then
    elseif Framework == "custom" then
    end
end
-- VBRP diagnostics: shows in F8 whether the selector was asked to open and whether it took control.
AddEventHandler('qb-spawn:client:setupSpawns', function()
    print('^3[qb-spawn] setupSpawns received, opening selector^0')
    CreateThread(function()
        Wait(10000)
        if not IsNuiFocused() and not (LocalPlayer.state and LocalPlayer.state.isLoggedIn) then
            print('^1[qb-spawn] 10s after setupSpawns the selector has NOT taken focus. Send this line and the red errors above it.^0')
        end
    end)
end)