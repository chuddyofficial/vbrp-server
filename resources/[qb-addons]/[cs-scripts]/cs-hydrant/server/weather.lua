-- ═══════════════════════════════════════════
--  WEATHER / FREEZING
-- ═══════════════════════════════════════════
local QBCore = exports['qb-core']:GetCoreObject()

-- The server has no weather natives (the old GetWeatherTypeTransition check never existed here, so
-- hydrants could never freeze). qb-weathersync exposes the current weather name instead.
local function currentWeather()
    if GetResourceState('qb-weathersync') ~= 'started' then return nil end
    local ok, weather = pcall(function() return exports['qb-weathersync']:getWeatherState() end)
    if ok and type(weather) == 'string' then return weather:upper() end
    return nil
end

local function isFreezingWeather()
    local weather = currentWeather()
    if not weather then return false end
    for _, w in ipairs(Config.FreezingWeathers) do
        if w == weather then return true end
    end
    return false
end

-- Low, infrequent roll so hydrants don't all freeze instantly when it snows.
CreateThread(function()
    while true do
        Wait(math.max(1, Config.FreezeCheckMinutes) * 60 * 1000)

        if Hydrants_Ready and isFreezingWeather() then
            for _, hydrant in pairs(State_GetAll()) do
                if hydrant.state == HydrantState.Closed and math.random() <= Config.FreezeChance then
                    State_Patch(hydrant, { state = HydrantState.Frozen })
                end
            end
        end
    end
end)

RegisterNetEvent('cs-hydrant:server:requestThaw', function(coords)
    local src = source
    if not Validation_CheckRateLimit(src) then return end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Jobs_IsIncapacitated(Player) then return end

    if not Validation_IsNearHydrant(src, coords, Config.MaxDistance + 1.0) then return end

    local hydrant = State_Get(coords)
    if not hydrant or hydrant.state ~= HydrantState.Frozen then return end

    local nonce = Validation_IssueNonce(src, "thaw", hydrant.coords, Config.ThawTime)
    TriggerClientEvent('cs-hydrant:client:startThaw', src, hydrant.coords, nonce)
end)

RegisterNetEvent('cs-hydrant:server:completeThaw', function(coords, nonce)
    local src = source
    if not Validation_CheckRateLimit(src) then return end

    local ok, entry = Validation_RedeemNonce(src, nonce, "thaw")
    if not ok then return end

    local hydrant = State_Get(entry.coords)
    if not hydrant or hydrant.state ~= HydrantState.Frozen then return end
    if not Validation_IsNearHydrant(src, hydrant.coords, Config.MaxDistance + 3.0) then return end

    State_Patch(hydrant, { state = HydrantState.Closed })
    TriggerClientEvent('cs-hydrant:client:notify', src, Loc('thawed'), "success")
end)
