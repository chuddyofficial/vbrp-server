SteamApiKey = ''     -- https://steamcommunity.com/dev/apikey (required for steam profile pictures)
DiscordBotToken = '' -- https://discord.com/developers/applications (required for discord profile pictures)

local function tryGetCore()
    if Config.Framework == 'qbx' or Config.Framework == 'qb' then
        local ok, core = pcall(function() return exports['qb-core']:GetCoreObject() end)
        QBCore = ok and core or nil
        return QBCore ~= nil
    elseif Config.Framework == 'esx' then
        local ok, core = pcall(function() return exports['es_extended']:getSharedObject() end)
        ESX = ok and core or nil
        return ESX ~= nil
    end
    return false
end

-- callbacks registered before the core is up are queued and flushed once it
-- arrives — apex_hud starting BEFORE es_extended/qb-core must never silently
-- lose GetPerms/GetProfilePicture
local pendingCallbacks = {}

RegisterServerCallback = function(name, cb)
    if (Config.Framework == 'qb' or Config.Framework == 'qbx') and QBCore then
        QBCore.Functions.CreateCallback(name, cb)
    elseif Config.Framework == 'esx' and ESX then
        ESX.RegisterServerCallback(name, cb)
    else
        pendingCallbacks[#pendingCallbacks + 1] = { name, cb }
    end
end

if not tryGetCore() then
    CreateThread(function()
        for _ = 1, 120 do                  -- keep retrying for 60s
            Wait(500)
            if tryGetCore() then
                for _, entry in ipairs(pendingCallbacks) do
                    RegisterServerCallback(entry[1], entry[2])
                end
                pendingCallbacks = {}
                print('^2[apex_hud] framework core acquired — callbacks registered^0')
                return
            end
        end
        print('^1[apex_hud] could not get the framework core object — check Config.Framework and the start order^0')
    end)
end


-- ═══════════════════════════════════════════════════════════════════════════
-- VBRP: the classic qb-hud / cc-hud stress events.
-- qb-vehiclekeys, qb-ambulancejob and qb-smallresources still fire
-- hud:server:GainStress / hud:server:RelieveStress; with cc-hud gone nothing
-- listened. Forward them to this pack's own server exports. Amounts are
-- clamped, exactly like the original qb-hud did.
-- ═══════════════════════════════════════════════════════════════════════════
local function clampStress(amount)
    amount = tonumber(amount)
    if not amount or amount <= 0 then return nil end
    return math.floor(math.min(amount, 100))
end

RegisterNetEvent('hud:server:GainStress', function(amount)
    local src, n = source, clampStress(amount)
    if not n or not (Config.Stress and Config.Stress.Enabled) then return end
    local ok, err = pcall(function() exports['apex_hud']:AddPlayerStress(src, n) end)
    if not ok and Config.Debug then print(('^1[apex_hud] GainStress bridge failed: %s^0'):format(tostring(err))) end
end)

RegisterNetEvent('hud:server:RelieveStress', function(amount)
    local src, n = source, clampStress(amount)
    if not n or not (Config.Stress and Config.Stress.Enabled) then return end
    local ok, err = pcall(function() exports['apex_hud']:RemovePlayerStress(src, n) end)
    if not ok and Config.Debug then print(('^1[apex_hud] RelieveStress bridge failed: %s^0'):format(tostring(err))) end
end)