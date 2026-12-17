-- ============================================================================
--  vbrp-trucking  -  client core: shared state and helpers. The client only sends intent and renders.
-- ============================================================================
QBCore = exports['qb-core']:GetCoreObject()

VTC = {
    busy = false,
    nonce = nil,
    stamp = nil,
}

function VTC.Toast(kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4000)
    else
        QBCore.Functions.Notify((title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 4000)
    end
end

function VTC.Idle()
    VTC.busy = false
    VTC.nonce = nil
end

function VTC.Watchdog(ms)
    local stamp = GetGameTimer()
    VTC.stamp = stamp
    SetTimeout(ms or 6000, function()
        if VTC.stamp == stamp and VTC.busy and not VTC.nonce then VTC.Idle() end
    end)
end

RegisterNetEvent('vbrp-trucking:client:idle', function() VTC.Idle() end)

function VTC.LoadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if HasModelLoaded(hash) then return hash end
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local t = GetGameTimer()
    while not HasModelLoaded(hash) do
        Wait(10)
        if GetGameTimer() - t > 5000 then return nil end
    end
    return hash
end

function VTC.AddBlip(coords, b)
    if not b then return nil end
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, b.sprite or 477)
    SetBlipColour(blip, b.color or 47)
    SetBlipScale(blip, b.scale or 0.8)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(b.name or 'Trucking')
    EndTextCommandSetBlipName(blip)
    return blip
end

--- wait for a networked entity to exist locally, returns the entity or nil
function VTC.WaitNet(netId, ms)
    local t = GetGameTimer()
    while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() - t < (ms or 8000) do Wait(100) end
    if not NetworkDoesEntityExistWithNetworkId(netId) then return nil end
    local e = NetToVeh(netId)
    if not e or e == 0 then return nil end
    return e
end

CreateThread(function()
    VTC.AddBlip(Config.Depot.dispatcher.coords, Config.Depot.dispatcher.blip)
end)
