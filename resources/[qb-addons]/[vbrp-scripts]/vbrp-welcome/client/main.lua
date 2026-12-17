local QBCore = exports['qb-core']:GetCoreObject()
local isOpen = false
local lastData = nil
local OPT_OUT_KEY = 'vbrp_welcome_off'

local function pagesFor(isNew)
    return isNew and Config.PagesNew or Config.PagesReturning
end

local function open(data)
    if isOpen or not data then return end
    isOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'open',
        data = data,
        pages = pagesFor(data.isNew),
        optOut = (not data.isNew) and Config.AllowOptOut or false,
        cfg = {
            serverName = Config.ServerName,
            tagline = Config.Tagline,
            discord = Config.Discord,
            seconds = Config.Seconds,
            startSteps = Config.StartSteps,
            controls = Config.Controls,
            rules = Config.Rules,
            updates = Config.Updates,
        },
    })
end

local function close()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

-- true when nothing else is on screen and the player can actually see the world
local function worldReady()
    if IsScreenFadedOut() or IsScreenFadingOut() or IsScreenFadingIn() then return false end
    if IsNuiFocused() or IsPauseMenuActive() then return false end
    if not (LocalPlayer.state and LocalPlayer.state.isLoggedIn) then return false end
    return true
end

-- Runs after a character was chosen AND has spawned: the spawn selector (or the first-character path) fires
-- QBCore:Client:OnPlayerLoaded once the player is really in the world.
AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    CreateThread(function()
        Wait(1500)
        local data
        local p = promise.new()
        QBCore.Functions.TriggerCallback('vbrp-welcome:server:get', function(d) p:resolve(d or false) end)
        data = Citizen.Await(p)
        if not data then print('^3[vbrp-welcome]^7 no welcome data for this login') return end
        lastData = data

        if (not data.isNew) and Config.AllowOptOut and GetResourceKvpInt(OPT_OUT_KEY) == 1 then return end

        -- a new character is sent to the clothing creator right after loading: wait it out
        if data.isNew then Wait((Config.NewCharacterDelay or 4) * 1000) end

        -- the spawn selector can still be fading in: wait until the world is clear for a full second
        local stable, waited = 0, 0
        while stable < 2 and waited < 600 do
            if worldReady() then stable = stable + 1 else stable = 0 end
            Wait(500)
            waited = waited + 1
        end
        if stable >= 2 then open(data) else print('^3[vbrp-welcome]^7 gave up waiting for a clear screen, type /welcome') end
    end)
end)

RegisterNUICallback('close', function(body, cb)
    cb('ok')
    if body and body.optOut and lastData and not lastData.isNew and Config.AllowOptOut then
        SetResourceKvpInt(OPT_OUT_KEY, 1)
    end
    close()
end)

-- /welcome opens it again (and turns the "do not show again" choice back off).
-- It asks the server for the data itself, so it also works when this resource was started after you logged in.
RegisterCommand('welcome', function()
    SetResourceKvpInt(OPT_OUT_KEY, 0)
    if isOpen then return end
    QBCore.Functions.TriggerCallback('vbrp-welcome:server:get', function(d)
        if not d then
            print('^1[vbrp-welcome]^7 /welcome: the server returned nothing (are you in a character?)')
            return
        end
        lastData = d
        open(d)
    end, true)
end, false)
AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end
end)
