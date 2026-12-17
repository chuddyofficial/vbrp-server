local QBCore = exports['qb-core']:GetCoreObject()
local PlayerData = {}
local loggedIn = false
local hudOn = true
local lastJson = ''
local shown = false

local function refreshData()
    PlayerData = QBCore.Functions.GetPlayerData() or {}
    loggedIn = PlayerData.citizenid ~= nil
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() refreshData() end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() loggedIn = false; PlayerData = {} end)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(data) PlayerData = data or {}; loggedIn = PlayerData.citizenid ~= nil end)
AddEventHandler('onResourceStart', function(res) if res == GetCurrentResourceName() then Wait(500) refreshData() end end)
CreateThread(function() Wait(1000) refreshData() end)

RegisterCommand(Config.ToggleCommand, function()
    hudOn = not hudOn
    if not hudOn then SendNUIMessage({ action = 'hide' }) shown = false end
end, false)

local function clamp(v) v = tonumber(v) or 0 if v < 0 then return 0 elseif v > 100 then return 100 end return math.floor(v + 0.5) end

local function getFuel(veh)
    local ok, f = pcall(function() return exports['cdn-fuel']:GetFuel(veh) end)
    if ok and type(f) == 'number' then return f end
    return GetVehicleFuelLevel(veh)
end

local function hasBelt()
    local ok, v = pcall(function() return exports['qb-smallresources']:HasSeatbeltOn() end)
    return ok and v == true
end

local function talkingRange()
    local p = LocalPlayer.state.proximity
    if type(p) == 'table' and p.mode then return p.mode end
    return nil
end

CreateThread(function()
    while true do
        local wait = Config.UpdateMs
        if loggedIn and hudOn and not IsPauseMenuActive() then
            local ped = PlayerPedId()
            local meta = PlayerData.metadata or {}
            local veh = GetVehiclePedIsIn(ped, false)
            local inVeh = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped or (veh ~= 0)
            local data = {
                action = 'update',
                health = clamp(GetEntityHealth(ped) - 100),
                armor = clamp(GetPedArmour(ped)),
                hunger = clamp(meta.hunger),
                thirst = clamp(meta.thirst),
                stress = Config.ShowStress and meta.stress ~= nil and clamp(meta.stress) or -1,
                dead = IsEntityDead(ped) or (meta.inlaststand == true) or (meta.isdead == true),
                talking = NetworkIsPlayerTalking(PlayerId()),
                range = talkingRange(),
                hideLow = Config.HideLowStatus,
            }
            if inVeh then
                local ms = GetEntitySpeed(veh)
                data.veh = {
                    speed = math.floor(ms * (Config.UseMph and 2.236936 or 3.6) + 0.5),
                    unit = Config.UseMph and 'MPH' or 'KM/H',
                    fuel = clamp(getFuel(veh)),
                    belt = hasBelt(),
                    engine = clamp(GetVehicleEngineHealth(veh) / 10),
                    gear = GetVehicleCurrentGear(veh),
                    air = IsThisModelAHeli(GetEntityModel(veh)) or IsThisModelAPlane(GetEntityModel(veh)),
                }
            end
            local j = json.encode(data)
            if j ~= lastJson or not shown then
                lastJson = j
                shown = true
                SendNUIMessage(data)
            end
        elseif shown then
            shown = false
            lastJson = ''
            SendNUIMessage({ action = 'hide' })
            wait = 500
        else
            wait = 500
        end
        Wait(wait)
    end
end)
