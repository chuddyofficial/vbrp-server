-- ═══════════════════════════════════════════
--  BURST EVENTS
-- ═══════════════════════════════════════════
local QBCore = exports['qb-core']:GetCoreObject()

local impactCooldown = {} -- [hydrantKey] = GetGameTimer ms until which impact reports are ignored

-- Server-side only (AddEventHandler, not RegisterNetEvent): a client can never trigger this directly.
-- Other server resources may TriggerEvent('cs-hydrant:server:triggerBurst', coords, causedBySrc).
AddEventHandler('cs-hydrant:server:triggerBurst', function(coords, causedBySrc)
    if not Hydrant_ValidCoords(coords) then return end

    local hydrant = State_Get(coords)
    if not hydrant or hydrant.state == HydrantState.Burst then return end

    local causedBy
    if causedBySrc then
        local Player = QBCore.Functions.GetPlayer(causedBySrc)
        if Player then
            causedBy = Player.PlayerData.citizenid
            Persistence_BumpStat(causedBy, "bursts_caused", 1)
        end
    end

    State_Patch(hydrant, { state = HydrantState.Burst, openedBy = false, openedAt = false, brokenBy = causedBy })
    TriggerClientEvent('cs-hydrant:client:hydrantBurst', -1, hydrant.coords)

    if causedBySrc then
        Log_PlayerAction('burst', "Hydrant Burst", causedBySrc, hydrant.coords)
    end

    if Config.Burst.DispatchOnBurst then
        Dispatch.Alert({
            title = "Hydrant Burst",
            message = Loc('burstDispatchMessage', ("%.0f, %.0f"):format(hydrant.coords.x, hydrant.coords.y)),
            coords = hydrant.coords,
            jobs = Config.Jobs.Fire,
        })
    end
end)

-- Vehicle impacts are detected client-side (the server has no entity-collision
-- events) and reported here. The server re-checks everything it can see itself
-- (the reporter's vehicle, its speed, its distance to the hydrant), rolls the
-- chance and owns the resulting state change, so a client can't force a burst.
RegisterNetEvent('cs-hydrant:server:reportVehicleImpact', function(coords, speed)
    local src = source
    if not Validation_CheckRateLimit(src) then return end
    if not Hydrant_ValidCoords(coords) or type(speed) ~= "number" then return end
    if speed < Config.Burst.VehicleImpactMinSpeed then return end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local vehicle = GetVehiclePedIsIn(ped, false)
    if not vehicle or vehicle == 0 then return end

    -- the server's own reading of the vehicle (allow slack: the client reports the speed at impact, the server
    -- sees it a moment later, usually after the crash has already scrubbed some of it)
    local serverSpeed = GetEntitySpeed(vehicle)
    if serverSpeed < Config.Burst.VehicleImpactMinSpeed * 0.4 then return end
    if #(GetEntityCoords(vehicle) - coords) > Config.MaxDistance + 4.0 then return end

    local hydrant = State_Get(coords)
    if not hydrant then return end
    if hydrant.state == HydrantState.Burst or hydrant.state == HydrantState.Locked then return end

    local nowMs = GetGameTimer()
    if impactCooldown[hydrant.key] and nowMs < impactCooldown[hydrant.key] then return end
    impactCooldown[hydrant.key] = nowMs + Config.Burst.VehicleImpactCooldown

    if math.random() <= Config.Burst.VehicleImpactChance then
        TriggerEvent('cs-hydrant:server:triggerBurst', hydrant.coords, src)
    end
end)

-- drop cooldown entries that expired (keeps the table from growing for the whole uptime)
CreateThread(function()
    while true do
        Wait(120000)
        local nowMs = GetGameTimer()
        for key, untilMs in pairs(impactCooldown) do
            if nowMs >= untilMs then impactCooldown[key] = nil end
        end
    end
end)
