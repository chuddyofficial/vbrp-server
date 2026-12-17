-- vbrp-mechanic client: stations (ox_target zones + blips), the tablet window, quotes for customers.
-- The client only renders and forwards intent. Every price, part and rule is decided by the server.
local QBCore = exports['qb-core']:GetCoreObject()

VM = { open = false, ctx = nil, vehicle = nil, stations = {}, snapshot = nil }

local zones, blips = {}, {}

local function playerJob()
    local pd = QBCore.Functions.GetPlayerData()
    return pd and pd.job or nil
end

function VM.isMechanic() return IsMechanicJob(playerJob()) end

local function notify(msg, kind) QBCore.Functions.Notify(msg, kind or 'primary') end
VM.notify = notify

local function trigger(name, ...)
    local p = promise.new()
    QBCore.Functions.TriggerCallback(name, function(res) p:resolve(res) end, ...)
    return Citizen.Await(p)
end
VM.trigger = trigger

-- ---------------------------------------------------------------------------
--  stations
-- ---------------------------------------------------------------------------
local function clearStations()
    for _, id in ipairs(zones) do pcall(function() exports.ox_target:removeZone(id) end) end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    zones, blips = {}, {}
end

local function stationCoords(s) return vec3(s.x, s.y, s.z + 0.9) end

local function applyStations(list)
    clearStations()
    VM.stations = list or {}
    if not VM.isMechanic() then return end
    for _, s in ipairs(VM.stations) do
        local def = Config.StationTypes[s.type]
        if def then
            local options
            if s.type == 'bay' then
                options = {{ name = 'vbrp_mech_bay_' .. s.id, icon = 'fa-solid fa-screwdriver-wrench', label = 'Open mechanic tablet', distance = s.radius + 2.0,
                    canInteract = function() return VM.isMechanic() end, onSelect = function() VM.openTablet('bay', s) end }}
            elseif s.type == 'parts' then
                options = {{ name = 'vbrp_mech_parts_' .. s.id, icon = 'fa-solid fa-boxes-stacked', label = 'Parts counter', distance = s.radius + 1.5,
                    canInteract = function() return VM.isMechanic() end, onSelect = function() VM.openTablet('parts', s) end }}
            else
                options = {{ name = 'vbrp_mech_stash_' .. s.id, icon = 'fa-solid fa-warehouse', label = 'Shop stash', distance = s.radius + 1.5,
                    canInteract = function() return VM.isMechanic() end, onSelect = function() TriggerServerEvent('vbrp-mechanic:server:openStash', s.id) end }}
            end
            local ok, id = pcall(function()
                return exports.ox_target:addSphereZone({ coords = stationCoords(s), radius = math.max(1.0, s.radius), debug = Config.Debug, options = options })
            end)
            if ok and id then zones[#zones + 1] = id end
            if def.blip then
                local b = AddBlipForCoord(s.x, s.y, s.z)
                SetBlipSprite(b, def.blip.sprite); SetBlipColour(b, def.blip.color); SetBlipScale(b, 0.7); SetBlipAsShortRange(b, true)
                BeginTextCommandSetBlipName('STRING'); AddTextComponentSubstringPlayerName(s.label or def.label); EndTextCommandSetBlipName(b)
                blips[#blips + 1] = b
            end
        end
    end
end

RegisterNetEvent('vbrp-mechanic:client:stations', applyStations)

local function loadStations()
    if VM.isMechanic() then applyStations(trigger('vbrp-mechanic:cb:stations') or {}) else applyStations({}) end
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(2500, loadStations) end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function() SetTimeout(500, loadStations) end)
AddEventHandler('onClientResourceStart', function(res)
    if res == GetCurrentResourceName() then SetTimeout(3000, loadStations) end
end)
AddEventHandler('onClientResourceStop', function(res)
    if res == GetCurrentResourceName() then clearStations() if VM.open then SetNuiFocus(false, false) end end
end)

-- ---------------------------------------------------------------------------
--  finding the vehicle a mechanic is working on
-- ---------------------------------------------------------------------------
local function labelOf(veh)
    local name = GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(veh)))
    if name == 'NULL' then name = GetDisplayNameFromVehicleModel(GetEntityModel(veh)) end
    return name
end

local function plateOf(veh)
    return (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
end
VM.plateOf = plateOf

local function nearestVehicle(coords, radius)
    local best, bestD = nil, radius + 0.01
    local pool = GetGamePool('CVehicle')
    for _, v in ipairs(pool) do
        local d = #(GetEntityCoords(v) - coords)
        if d < bestD then best, bestD = v, d end
    end
    return best
end

local function describe(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    return { plate = plateOf(veh), label = labelOf(veh), netId = NetworkGetNetworkIdFromEntity(veh), entity = veh }
end

-- ---------------------------------------------------------------------------
--  the tablet window
-- ---------------------------------------------------------------------------
local function setFocus(state)
    VM.open = state
    SetNuiFocus(state, state)
    if not state then SendNUIMessage({ type = 'close' }) end
end

function VM.closeTablet()
    if not VM.open then return end
    if VM.snapshot and VM.vehicle and DoesEntityExist(VM.vehicle.entity) then
        pcall(function() lib.setVehicleProperties(VM.vehicle.entity, VM.snapshot) end)
    end
    VM.snapshot = nil
    VM.ctx, VM.vehicle = nil, nil
    setFocus(false)
end

--- kind: 'auto' | 'bay' | 'parts' | 'scan'
function VM.openTablet(kind, station)
    if VM.open then return end
    if not VM.isMechanic() then return notify('Only mechanics can use the tablet.', 'error') end
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local ctx, veh = 'home', nil

    if kind == 'auto' then
        for _, s in ipairs(VM.stations) do
            if #(pos - vec3(s.x, s.y, s.z)) <= s.radius + 1.5 then
                if s.type == 'bay' then ctx, station = 'bay', s break end
                if s.type == 'parts' then ctx, station = 'parts', s break end
            end
        end
        if ctx == 'home' then
            local near = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nearestVehicle(pos, Config.FieldDistance)
            if near then ctx, veh = 'field', near end
        end
    else
        ctx = kind
    end

    if ctx == 'bay' and station then
        veh = nearestVehicle(vec3(station.x, station.y, station.z), station.radius + 1.0)
        if not veh and IsPedInAnyVehicle(ped, false) then veh = GetVehiclePedIsIn(ped, false) end
    elseif ctx == 'scan' then
        veh = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nearestVehicle(pos, 5.0)
        if not veh then return notify('Stand next to a vehicle or sit in it to scan it.', 'error') end
    end

    VM.ctx = ctx
    VM.vehicle = describe(veh)
    if VM.vehicle then
        local ok, props = pcall(function() return lib.getVehicleProperties(veh) end)
        VM.snapshot = ok and props or nil
    end
    setFocus(true)
    SendNUIMessage({ type = 'open', data = { ctx = ctx, vehicle = VM.vehicle and { plate = VM.vehicle.plate, label = VM.vehicle.label, netId = VM.vehicle.netId } or nil } })
end

RegisterNetEvent('vbrp-mechanic:client:openTablet', function(kind) VM.openTablet(kind or 'auto') end)
RegisterCommand(Config.Command, function() VM.openTablet('auto') end, false)

RegisterNUICallback('close', function(_, cb) VM.closeTablet() cb({}) end)

RegisterNUICallback('call', function(data, cb)
    if not VM.open or type(data) ~= 'table' or type(data.action) ~= 'string' then return cb({ ok = false, error = 'bad_request' }) end
    local payload = type(data.payload) == 'table' and data.payload or {}
    -- the vehicle and the place come from the game, not from the page
    if VM.vehicle then payload.plate = VM.vehicle.plate payload.netId = VM.vehicle.netId payload.label = payload.label or VM.vehicle.label end
    payload.ctx = payload.ctx or VM.ctx
    cb(trigger('vbrp-mechanic:cb:call', data.action, payload) or { ok = false, error = 'no_response' })
end)

RegisterNUICallback('relink', function(_, cb)
    -- re-pick the vehicle (after it was moved) without closing the tablet
    if not VM.open then return cb({ ok = false }) end
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local veh
    for _, s in ipairs(VM.stations) do
        if s.type == 'bay' and #(pos - vec3(s.x, s.y, s.z)) <= s.radius + 1.5 then
            veh = nearestVehicle(vec3(s.x, s.y, s.z), s.radius + 1.0)
        end
    end
    if not veh then veh = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nearestVehicle(pos, Config.FieldDistance) end
    VM.vehicle = describe(veh)
    if VM.vehicle then
        local ok, props = pcall(function() return lib.getVehicleProperties(veh) end)
        VM.snapshot = ok and props or nil
    end
    cb({ ok = true, vehicle = VM.vehicle and { plate = VM.vehicle.plate, label = VM.vehicle.label, netId = VM.vehicle.netId } or nil })
end)

CreateThread(function()
    while true do
        Wait(VM.open and 400 or 2500)
        if VM.open and (IsEntityDead(PlayerPedId()) or (not VM.working and not IsNuiFocused())) then VM.working = false VM.closeTablet() end
    end
end)

RegisterNetEvent('vbrp-mechanic:client:orderUpdate', function(order)
    if VM.open then SendNUIMessage({ type = 'order', data = order }) end
end)

-- ---------------------------------------------------------------------------
--  customer side: a quote arrives
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-mechanic:client:quote', function(q)
    local md = ('**%s**  \nMechanic: %s  \nVehicle: %s (%s)  \n\n'):format(q.shopLabel or 'Mechanic', q.mechanic or '?', q.model ~= '' and q.model or 'vehicle', q.plate)
    for _, l in ipairs(q.lines or {}) do md = md .. ('- %s: **$%d**  \n'):format(l.label, l.price) end
    md = md .. ('  \n**Total: $%d**  \nThis quote expires in %d seconds.'):format(q.total, q.expires or 120)
    local choice = lib.alertDialog({ header = 'Repair quote', content = md, centered = true, cancel = true, labels = { confirm = 'Accept', cancel = 'Decline' } })
    if choice ~= 'confirm' then
        TriggerServerEvent('vbrp-mechanic:server:respond', q.id, false)
        return
    end
    local input = lib.inputDialog('Pay for the work', {
        { type = 'select', label = 'Pay with', required = true, default = 'bank', options = { { value = 'bank', label = 'Bank' }, { value = 'cash', label = 'Cash' } } },
    })
    if not input then
        TriggerServerEvent('vbrp-mechanic:server:respond', q.id, false)
        return
    end
    TriggerServerEvent('vbrp-mechanic:server:respond', q.id, true, input[1])
end)
