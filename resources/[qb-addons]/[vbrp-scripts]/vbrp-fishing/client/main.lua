-- ============================================================================
--  vbrp-fishing  -  client core: shared state, helpers, blips
--  The client NEVER decides catches, rewards, prices or timing. It sends intent and renders what the server says.
-- ============================================================================
QBCore = exports['qb-core']:GetCoreObject()

VFC = {
    busy = false,      -- an action request / action is in flight
    nonce = nil,       -- nonce of the running action (server issued)
    boatNet = nil,
    boatPlate = nil,
}

function VFC.Toast(kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4000)
    else
        QBCore.Functions.Notify((title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 4000)
    end
end

function VFC.Dbg(...)
    if Config.Debug then print('^3[vbrp-fishing]^0', ...) end
end

function VFC.Idle()
    VFC.busy = false
    VFC.nonce = nil
end

function VFC.Watchdog(ms)
    local stamp = GetGameTimer()
    VFC.stamp = stamp
    SetTimeout(ms or 6000, function()
        if VFC.stamp == stamp and VFC.busy and not VFC.nonce then VFC.Idle() end
    end)
end

RegisterNetEvent('vbrp-fishing:client:idle', function()
    VFC.Idle()
end)

function VFC.LoadDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local t = GetGameTimer()
    while not HasAnimDictLoaded(dict) do
        Wait(10)
        if GetGameTimer() - t > 5000 then return false end
    end
    return true
end

function VFC.LoadModel(model)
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

function VFC.AddBlip(coords, b)
    if not b or b.hidden then return nil end
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, b.sprite or 68)
    SetBlipColour(blip, b.color or 3)
    SetBlipScale(blip, b.scale or 0.8)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(b.name or 'Fishing')
    EndTextCommandSetBlipName(blip)
    return blip
end

CreateThread(function()
    local m = Config.Job.master
    VFC.AddBlip(m.coords, m.blip)
    local mk = Config.Job.market
    VFC.AddBlip(mk.coords, mk.blip)
    for _, z in ipairs(Config.Zones) do
        if z.kind == 'shore' then
            VFC.AddBlip(z.center, z.blip)
        elseif z.blip and z.blip.radiusBlip then
            -- deep sea zones: a faint radius blip so skippers can see the area on the map
            local r = AddBlipForRadius(z.center.x, z.center.y, z.center.z, z.radius)
            SetBlipColour(r, 38)
            SetBlipAlpha(r, 70)
            VFC.AddBlip(z.center, z.blip)
        end
    end
end)

--- Is `point` water? (cosmetic helper only; the server is the authority via zone radius)
function VFC.WaterNear(coords)
    local ok, h = TestProbeAgainstWater(coords.x, coords.y, coords.z + 4.0, coords.x, coords.y, coords.z - 6.0)
    if ok then return true end
    local f, wz = GetWaterHeight(coords.x, coords.y, coords.z)
    return f == true
end

TriggerEvent('chat:addSuggestion', '/fishing', 'Show your fishing level and stats')
