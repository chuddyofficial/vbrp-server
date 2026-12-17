-- ============================================================================
--  vbrp-delivery  -  client: depot clerk menu, current stop marker/target, delivery progress bar, van keys
--  The client only shows what the server says (current stop) and sends intent.
-- ============================================================================
local RES = 'vbrp-delivery'
local QBCore = exports['qb-core']:GetCoreObject()
local D = Config.Depot

local busy, nonce, stamp = false, nil, nil
local clerk
local stopBlip, vanBlip, vanEntity
local zoneName = 'vbrp_delivery_stop'
local hasZone = false

local function toast(kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4000)
    else
        QBCore.Functions.Notify((title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 4000)
    end
end

local function idle() busy, nonce = false, nil end
RegisterNetEvent(RES .. ':client:idle', function() idle() end)

local function loadModel(model)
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

local function openMenu(m)
    if GetResourceState('qb-menu') == 'started' then exports['qb-menu']:openMenu(m) end
end

-- ---------------------------------------------------------------------------
--  Depot menu
-- ---------------------------------------------------------------------------
local function openClerk()
    QBCore.Functions.TriggerCallback(RES .. ':cb:depot', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = D.label, txt = ('Delivery level %d  -  up to %d parcels per route'):format(d.level or 0, d.stops or 3), isMenuHeader = true } }
        if d.route then
            m[#m + 1] = { header = 'Current route', txt = ('Stop %d of %d - earned $%d'):format(d.route.idx, d.route.total, d.route.earned), isMenuHeader = true }
            m[#m + 1] = { header = 'Abandon route', txt = 'Parcels are taken back', params = { event = RES .. ':client:depotDo', args = 'abandon' } }
        else
            m[#m + 1] = { header = 'Start a route', txt = d.hasVan and 'Uses your rented van' or ('Rents a van - $%d cash deposit'):format(d.deposit), params = { event = RES .. ':client:depotDo', args = 'start' } }
        end
        if d.hasVan and not d.route then
            m[#m + 1] = { header = 'Return the van', txt = 'Deposit refunded minus damage', params = { event = RES .. ':client:depotDo', args = 'return' } }
        end
        m[#m + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        openMenu(m)
    end)
end

RegisterNetEvent(RES .. ':client:depotDo', function(action)
    if type(action) ~= 'string' then return end
    TriggerServerEvent(RES .. ':server:depot', action)
end)

-- ---------------------------------------------------------------------------
--  Van (keys + blip)
-- ---------------------------------------------------------------------------
RegisterNetEvent(RES .. ':client:van', function(netId, plate)
    if vanBlip and DoesBlipExist(vanBlip) then RemoveBlip(vanBlip) end
    vanBlip, vanEntity = nil, nil
    if type(netId) ~= 'number' then return end
    CreateThread(function()
        local t = GetGameTimer()
        while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() - t < 8000 do Wait(100) end
        if not NetworkDoesEntityExistWithNetworkId(netId) then return end
        local veh = NetToVeh(netId)
        if not veh or veh == 0 then return end
        vanEntity = veh
        if type(plate) == 'string' then TriggerEvent('vehiclekeys:client:SetOwner', plate) end
        vanBlip = AddBlipForEntity(veh)
        SetBlipSprite(vanBlip, 477)
        SetBlipColour(vanBlip, 5)
        SetBlipScale(vanBlip, 0.8)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Delivery Van')
        EndTextCommandSetBlipName(vanBlip)
    end)
end)

-- ---------------------------------------------------------------------------
--  Current stop: blip + route + target zone
-- ---------------------------------------------------------------------------
local function clearStop()
    if stopBlip and DoesBlipExist(stopBlip) then RemoveBlip(stopBlip) end
    stopBlip = nil
    if hasZone then pcall(function() exports['ox_target']:RemoveZone(zoneName) end) hasZone = false end
end

local function requestDeliver()
    if busy then return end
    busy = true
    TriggerServerEvent(RES .. ':server:deliver')
    local s = GetGameTimer()
    stamp = s
    SetTimeout(6000, function() if stamp == s and busy and not nonce then idle() end end)
end

RegisterNetEvent(RES .. ':client:route', function(data)
    clearStop()
    if type(data) ~= 'table' or type(data.stop) ~= 'table' then return end
    local s = data.stop
    stopBlip = AddBlipForCoord(s.x, s.y, s.z)
    SetBlipSprite(stopBlip, 501)
    SetBlipColour(stopBlip, 5)
    SetBlipScale(stopBlip, 0.9)
    SetBlipRoute(stopBlip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(('Delivery %d/%d: %s'):format(data.idx or 1, data.total or 1, tostring(s.label)))
    EndTextCommandSetBlipName(stopBlip)
    exports['ox_target']:AddCircleZone(zoneName, vec3(s.x, s.y, s.z), s.radius or 7.0, {
        name = zoneName, debugPoly = false, useZ = true,
    }, {
        options = { {
            type = 'client', icon = 'fas fa-box', label = 'Deliver parcel', item = 'parcel_box',
            canInteract = function() return not busy end,
            action = function() requestDeliver() end,
        } },
        distance = (s.radius or 7.0) + 1.0,
    })
    hasZone = true
end)

RegisterNetEvent(RES .. ':client:deliverStart', function(n, durationMs)
    if not busy or nonce then
        if type(n) == 'string' then TriggerServerEvent(RES .. ':server:cancel', n) end
        return
    end
    if type(n) ~= 'string' or type(durationMs) ~= 'number' then return idle() end
    nonce = n
    exports['progressbar']:Progress({
        name = 'vbrp_delivery_drop',
        duration = durationMs,
        label = 'Handing over the parcel...',
        useWhileDead = false,
        canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        animation = { animDict = 'anim@heists@box_carry@', anim = 'idle', flags = 49 },
        prop = { model = 'prop_cs_cardbox_01', bone = 60309, coords = vec3(0.05, 0.05, -0.1), rotation = vec3(0.0, 0.0, 0.0) },
    }, function(cancelled)
        local cur = nonce
        if not cur then return end
        if cancelled then
            TriggerServerEvent(RES .. ':server:cancel', cur)
            idle()
        else
            TriggerServerEvent(RES .. ':server:finish', cur)
            SetTimeout(5000, function() if nonce == cur then idle() end end)
        end
    end)
end)

-- ---------------------------------------------------------------------------
--  Clerk ped (streamed by distance)
-- ---------------------------------------------------------------------------
local function spawnClerk()
    local hash = loadModel(D.model)
    if not hash then return end
    local ped = CreatePed(4, hash, D.coords.x, D.coords.y, D.coords.z - 1.0, D.coords.w, false, false)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(hash)
    clerk = ped
    exports['ox_target']:AddTargetEntity(ped, {
        options = { { type = 'client', icon = 'fas fa-box-open', label = 'Talk to the Dispatch Clerk', action = function() openClerk() end } },
        distance = D.interactDistance,
    })
end

local function removeClerk()
    if clerk and DoesEntityExist(clerk) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(clerk) end)
        DeleteEntity(clerk)
    end
    clerk = nil
end

CreateThread(function()
    local b = AddBlipForCoord(D.coords.x, D.coords.y, D.coords.z)
    SetBlipSprite(b, D.blip.sprite) SetBlipColour(b, D.blip.color) SetBlipScale(b, D.blip.scale) SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(D.blip.name) EndTextCommandSetBlipName(b)
    local lim = 90.0
    while true do
        local d = #(GetEntityCoords(PlayerPedId()) - vec3(D.coords.x, D.coords.y, D.coords.z))
        if d < lim and not (clerk and DoesEntityExist(clerk)) then clerk = nil spawnClerk()
        elseif d >= lim + 20.0 and clerk then removeClerk() end
        Wait(d < lim and 2000 or 4000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeClerk()
    clearStop()
    if vanBlip and DoesBlipExist(vanBlip) then RemoveBlip(vanBlip) end
end)
