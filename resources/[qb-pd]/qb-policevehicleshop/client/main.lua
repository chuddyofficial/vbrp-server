local QBCore = exports['qb-core']:GetCoreObject()

local ZOOM_MIN, ZOOM_MAX = 3.0, 12.0

local isShopOpen = false
local isOpening = false
local isPurchasing = false
local purchaseToken = 0

local shopPed = nil
local previewVehicle = nil
local previewCam = nil
local previewToken = 0 -- bumped on every spawn request and on close, so a model that finishes loading late is dropped

local rotationHeading = 0.0
local autoRotate = true
local zoomDistance = 6.0

local catalogByModel = {} -- [lowercase model] = vehicle entry from the server's catalog
local currentEntry = nil
local selectedLivery = 0
local selectedPreset = nil
local selectedExtras = {} -- extras the officer changed by hand on top of the preset, id string -> boolean
local baseExtras = {}     -- extras as the preview vehicle spawned, id -> boolean; what the 'factory' preset restores
local liveryCount = 0

------------------------------------------------------------
-- Vehicle helpers
------------------------------------------------------------

local function isExtraOn(veh, id)
    local on = IsVehicleExtraTurnedOn(veh, id)
    return on == true or on == 1
end

local function setExtra(veh, id, enabled)
    if DoesExtraExist(veh, id) then
        SetVehicleExtra(veh, id, enabled and 0 or 1)
    end
end

--- Applies an { ["id"] = boolean } table; ids the model does not have are skipped.
local function applyExtraTable(veh, extras)
    if type(extras) ~= 'table' then return end
    for id = 0, Config.MaxExtraId do
        local enabled = extras[tostring(id)]
        if enabled ~= nil then setExtra(veh, id, enabled == true) end
    end
end

--- The extras this model really has, with their current state, for the UI.
local function readExtras(veh)
    local list = {}
    for id = 0, Config.MaxExtraId do
        if DoesExtraExist(veh, id) then
            list[#list + 1] = { id = id, on = isExtraOn(veh, id) }
        end
    end
    return list
end

local function countLiveries(veh)
    SetVehicleModKit(veh, 0)
    return math.max(GetVehicleLiveryCount(veh), GetNumVehicleMods(veh, 48), 0)
end

--- Liveries are either the old-style livery or mod slot 48 depending on the model, so both are set where they exist.
local function applyLivery(veh, index)
    SetVehicleModKit(veh, 0)
    if GetVehicleLiveryCount(veh) > 0 then SetVehicleLivery(veh, index) end
    if GetNumVehicleMods(veh, 48) > 0 then SetVehicleMod(veh, 48, index, false) end
end

--- Exactly what the server will store for this preset (see Config.ResolvePresetExtras); 'factory' restores the model's own extras.
local function applyPreset(veh, key)
    local resolved = Config.ResolvePresetExtras(key)
    if resolved and next(resolved) ~= nil then
        applyExtraTable(veh, resolved)
    else
        for id, enabled in pairs(baseExtras) do
            setExtra(veh, id, enabled)
        end
    end
end

local function offersPreset(entry, key)
    if type(key) ~= 'string' then return false end
    for _, offered in ipairs(entry.presets or {}) do
        if offered == key then return true end
    end
    return false
end

local function resetSelection()
    currentEntry = nil
    selectedLivery = 0
    selectedPreset = nil
    selectedExtras = {}
    baseExtras = {}
    liveryCount = 0
end

------------------------------------------------------------
-- Preview vehicle and camera
------------------------------------------------------------

local function deletePreviewVehicle()
    if previewVehicle and DoesEntityExist(previewVehicle) then
        DeleteEntity(previewVehicle)
    end
    previewVehicle = nil
end

--- Spawns the preview of a catalog entry and returns what the UI needs to know about it. Returns nil when the model
--- cannot be loaded and false when this request was replaced by a newer one while the model was loading.
local function spawnPreviewVehicle(entry)
    deletePreviewVehicle()
    previewToken = previewToken + 1
    local token = previewToken

    local hash = joaat(entry.model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return nil end

    RequestModel(hash)
    local waited = 0
    while not HasModelLoaded(hash) and waited < 5000 do
        Wait(10)
        waited = waited + 10
    end

    if token ~= previewToken or not isShopOpen then
        SetModelAsNoLongerNeeded(hash)
        return false
    end
    if not HasModelLoaded(hash) then
        SetModelAsNoLongerNeeded(hash)
        return nil
    end

    local coords = Config.PreviewCoords
    local veh = CreateVehicle(hash, coords.x, coords.y, coords.z - 1.0, coords.w, false, false)
    local seats = GetVehicleModelNumberOfSeats(hash)
    SetModelAsNoLongerNeeded(hash)
    if not veh or veh == 0 then return nil end

    previewVehicle = veh
    SetEntityCollision(veh, false, false)
    FreezeEntityPosition(veh, true)
    SetVehicleOnGroundProperly(veh)
    SetVehicleDoorsLocked(veh, 2)
    SetEntityInvincible(veh, true)

    baseExtras = {}
    for id = 0, Config.MaxExtraId do
        if DoesExtraExist(veh, id) then baseExtras[id] = isExtraOn(veh, id) end
    end

    liveryCount = countLiveries(veh)
    selectedLivery = 0
    selectedExtras = {}

    -- Seed with the preset this vehicle opens on so the preview shows the loadout an officer will actually get, and
    -- buying without touching the extras panel still issues a correctly-lit vehicle.
    selectedPreset = entry.defaultPreset
    if not offersPreset(entry, selectedPreset) then selectedPreset = (entry.presets or {})[1] or 'factory' end
    applyPreset(veh, selectedPreset)

    return {
        ok = true,
        liveries = liveryCount,
        seats = seats,
        extras = readExtras(veh),
        preset = selectedPreset,
    }
end

local function startFreeCam()
    if previewCam then
        DestroyCam(previewCam, true)
        previewCam = nil
    end

    local coords = Config.PreviewCoords
    previewCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(previewCam, coords.x, coords.y - zoomDistance, coords.z + 1.5)
    PointCamAtCoord(previewCam, coords.x, coords.y, coords.z)
    SetCamActive(previewCam, true)
    RenderScriptCams(true, true, 500, true, true)
    DisplayRadar(false)
end

local function stopFreeCam(instant)
    if previewCam then
        RenderScriptCams(false, not instant, instant and 0 or 500, true, true)
        DestroyCam(previewCam, true)
        previewCam = nil
    end
    DisplayRadar(true)
end

local function updateCamOrbit(heading, zoomDist)
    if not previewCam then return end
    local coords = Config.PreviewCoords
    local rad = math.rad(heading)
    local x = coords.x + zoomDist * math.sin(rad)
    local y = coords.y - zoomDist * math.cos(rad)
    SetCamCoord(previewCam, x, y, coords.z + 1.5)
    PointCamAtCoord(previewCam, coords.x, coords.y, coords.z)
end

CreateThread(function()
    while true do
        if isShopOpen and previewCam then
            Wait(0)
            if autoRotate then
                rotationHeading = (rotationHeading + 0.4) % 360
                updateCamOrbit(rotationHeading, zoomDistance)
            end
        else
            Wait(250)
        end
    end
end)

------------------------------------------------------------
-- Opening and closing
------------------------------------------------------------

--- Idempotent and safe to call from anywhere: always leaves focus, camera, radar and preview vehicle cleaned up.
local function closeShop()
    isShopOpen = false
    previewToken = previewToken + 1 -- drops a preview that is still loading
    SetNuiFocus(false, false)
    stopFreeCam(false)
    deletePreviewVehicle()
    resetSelection()
    SendNUIMessage({ action = 'close' })
end

local function openShop()
    if isShopOpen or isOpening then return end
    isOpening = true
    SetTimeout(8000, function() isOpening = false end) -- never stay locked if the server does not answer

    QBCore.Functions.TriggerCallback('qb-policevehicleshop:server:getCatalog', function(catalog)
        isOpening = false
        if isShopOpen then return end

        if type(catalog) ~= 'table' or not catalog.success then
            QBCore.Functions.Notify((type(catalog) == 'table' and catalog.message) or Lang:t('error.access'), 'error')
            return
        end

        catalogByModel = {}
        for _, entry in ipairs(catalog.vehicles) do
            catalogByModel[entry.model:lower()] = entry
        end

        resetSelection()
        rotationHeading = 0.0
        zoomDistance = 6.0
        autoRotate = true

        isShopOpen = true
        SetNuiFocus(true, true)
        startFreeCam()

        SendNUIMessage({
            action = 'open',
            categories = catalog.categories,
            vehicles = catalog.vehicles,
            presets = catalog.presets,
            spawnLocations = catalog.spawnLocations,
            player = catalog.player,
            limits = catalog.limits,
            autoRotate = autoRotate,
        })
    end)
end

-- Close the shop whenever the officer can no longer use it: death, last stand, off duty, logout, or being moved away.
CreateThread(function()
    local desk = Config.Ped.coords
    while true do
        Wait(250)
        if isShopOpen then
            local ped = PlayerPedId()
            local data = QBCore.Functions.GetPlayerData()
            local job = data and data.job
            local metadata = data and data.metadata

            local down = IsEntityDead(ped) or IsPedDeadOrDying(ped, true)
                or (metadata and (metadata['isdead'] or metadata['inlaststand'])) and true or false
            local away = #(GetEntityCoords(ped) - vector3(desk.x, desk.y, desk.z)) > Config.MaxDistance * 2
            local invalidJob = not job or job.type ~= 'leo' or not job.onduty

            if down or away or invalidJob then closeShop() end
        end
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    if isShopOpen then closeShop() end
end)

------------------------------------------------------------
-- Delivery of the issued vehicle
------------------------------------------------------------

local function deliverIssuedVehicle(plate)
    QBCore.Functions.TriggerCallback('qb-policevehicleshop:server:spawnPurchased', function(netId, mods)
        if not netId then
            QBCore.Functions.Notify(type(mods) == 'string' and mods or Lang:t('error.spawn_failed'), 'error')
            return
        end

        local veh = 0
        local waited = 0
        while waited < 5000 do
            if NetworkDoesEntityExistWithNetworkId(netId) then
                veh = NetToVeh(netId)
                if veh ~= 0 and DoesEntityExist(veh) then break end
            end
            Wait(50)
            waited = waited + 50
        end
        if veh == 0 or not DoesEntityExist(veh) then
            QBCore.Functions.Notify(Lang:t('error.spawn_failed'), 'error')
            return
        end

        waited = 0
        while not NetworkHasControlOfEntity(veh) and waited < 1000 do
            NetworkRequestControlOfEntity(veh)
            Wait(50)
            waited = waited + 50
        end

        -- what the server stored is what the vehicle gets
        if type(mods) == 'table' then
            applyExtraTable(veh, mods.extras)
            applyLivery(veh, tonumber(mods.modLivery) or 0)
        end

        if GetResourceState(Config.FuelResource) == 'started' then
            pcall(function() exports[Config.FuelResource]:SetFuel(veh, 100.0) end)
        else
            SetVehicleFuelLevel(veh, 100.0)
        end

        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
        TriggerEvent('vehiclekeys:client:SetOwner', plate)
        SetVehicleEngineOn(veh, true, true, true)
    end, plate)
end

------------------------------------------------------------
-- NUI callbacks. The UI is not trusted: every value is checked against the catalog the server sent, and the server
-- repeats every check when the vehicle is actually issued.
------------------------------------------------------------

RegisterNUICallback('close', function(_, cb)
    closeShop()
    cb('ok')
end)

RegisterNUICallback('previewVehicle', function(data, cb)
    if not isShopOpen or type(data) ~= 'table' or type(data.model) ~= 'string' then return cb({ ok = false }) end

    local entry = catalogByModel[data.model:lower()]
    if not entry or not entry.allowed then return cb({ ok = false }) end

    currentEntry = entry
    local info = spawnPreviewVehicle(entry)
    if info == false then return cb({ ok = false, stale = true }) end
    if not info then
        if currentEntry == entry then currentEntry = nil end
        return cb({ ok = false, message = Lang:t('error.preview_failed') })
    end
    cb(info)
end)

RegisterNUICallback('setPreset', function(data, cb)
    if not isShopOpen or not currentEntry or not previewVehicle or not DoesEntityExist(previewVehicle) then
        return cb({ ok = false })
    end
    if type(data) ~= 'table' or not offersPreset(currentEntry, data.preset) then return cb({ ok = false }) end

    selectedPreset = data.preset
    selectedExtras = {}
    applyPreset(previewVehicle, selectedPreset)
    cb({ ok = true, preset = selectedPreset, extras = readExtras(previewVehicle) })
end)

RegisterNUICallback('setLivery', function(data, cb)
    if not isShopOpen or not previewVehicle or not DoesEntityExist(previewVehicle) or type(data) ~= 'table' then
        return cb({ ok = false })
    end

    local index = tonumber(data.index)
    if not index or index % 1 ~= 0 or index < 0 or index >= liveryCount then return cb({ ok = false }) end

    selectedLivery = math.floor(index)
    applyLivery(previewVehicle, selectedLivery)
    cb({ ok = true })
end)

RegisterNUICallback('toggleExtra', function(data, cb)
    if not isShopOpen or not previewVehicle or not DoesEntityExist(previewVehicle) or type(data) ~= 'table' then
        return cb({ ok = false })
    end

    local id = tonumber(data.index)
    if not id or id % 1 ~= 0 or id < 0 or id > Config.MaxExtraId or type(data.enabled) ~= 'boolean' then
        return cb({ ok = false })
    end
    id = math.floor(id)
    if not DoesExtraExist(previewVehicle, id) then return cb({ ok = false }) end

    selectedExtras[tostring(id)] = data.enabled
    setExtra(previewVehicle, id, data.enabled)
    cb({ ok = true })
end)

RegisterNUICallback('rotateCam', function(data, cb)
    autoRotate = false
    local delta = tonumber(type(data) == 'table' and data.delta) or 0.0
    rotationHeading = (rotationHeading + math.max(-90.0, math.min(90.0, delta))) % 360
    updateCamOrbit(rotationHeading, zoomDistance)
    cb({ autoRotate = false })
end)

RegisterNUICallback('toggleAutoRotate', function(data, cb)
    autoRotate = type(data) == 'table' and data.enabled == true
    cb({ autoRotate = autoRotate })
end)

RegisterNUICallback('zoomCam', function(data, cb)
    local delta = tonumber(type(data) == 'table' and data.delta) or 0.0
    zoomDistance = math.max(ZOOM_MIN, math.min(ZOOM_MAX, zoomDistance + math.max(-3.0, math.min(3.0, delta))))
    updateCamOrbit(rotationHeading, zoomDistance)
    cb('ok')
end)

RegisterNUICallback('purchase', function(data, cb)
    if not isShopOpen or isPurchasing or not currentEntry or type(data) ~= 'table' then
        return cb({ ok = false })
    end

    isPurchasing = true
    purchaseToken = purchaseToken + 1
    local token = purchaseToken
    SetTimeout(15000, function()
        if purchaseToken == token then isPurchasing = false end
    end)

    QBCore.Functions.TriggerCallback('qb-policevehicleshop:server:purchase', function(result)
        if purchaseToken == token then isPurchasing = false end

        if type(result) ~= 'table' or not result.success then
            local message = (type(result) == 'table' and result.message) or Lang:t('error.generic')
            -- if the officer already closed the shop there is no toast to show it in
            if not isShopOpen then QBCore.Functions.Notify(message, 'error') end
            return cb({ ok = false, message = message })
        end

        cb({ ok = true, message = result.message })
        closeShop()
        QBCore.Functions.Notify(result.message, 'success')
        deliverIssuedVehicle(result.plate)
    end, {
        model = currentEntry.model,
        spawnIndex = tonumber(data.spawnIndex),
        livery = selectedLivery,
        preset = selectedPreset,
        extras = selectedExtras,
    })
end)

------------------------------------------------------------
-- Fleet desk ped
------------------------------------------------------------

CreateThread(function()
    local model = joaat(Config.Ped.model)
    if not IsModelInCdimage(model) then
        print(('[qb-policevehicleshop] ped model %s is not available'):format(Config.Ped.model))
        return
    end

    RequestModel(model)
    local waited = 0
    while not HasModelLoaded(model) and waited < 10000 do
        Wait(10)
        waited = waited + 10
    end
    if not HasModelLoaded(model) then return end

    local coords = Config.Ped.coords
    shopPed = CreatePed(4, model, coords.x, coords.y, coords.z - 1.0, coords.w, false, true)
    SetModelAsNoLongerNeeded(model)
    FreezeEntityPosition(shopPed, true)
    SetEntityInvincible(shopPed, true)
    SetBlockingOfNonTemporaryEvents(shopPed, true)

    waited = 0
    while GetResourceState('ox_target') ~= 'started' and waited < 30000 do
        Wait(500)
        waited = waited + 500
    end

    exports['ox_target']:AddTargetEntity(shopPed, {
        options = {
            {
                type = 'client',
                event = 'qb-policevehicleshop:client:open',
                icon = 'fas fa-car',
                label = Lang:t('info.browse_vehicles'),
                jobType = 'leo',
            },
        },
        distance = 2.5
    })
end)

RegisterNetEvent('qb-policevehicleshop:client:open', function()
    local playerJob = QBCore.Functions.GetPlayerData().job
    if playerJob and playerJob.type == 'leo' and playerJob.onduty then
        openShop()
    else
        QBCore.Functions.Notify(Lang:t('error.access'), 'error')
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end

    isShopOpen = false
    previewToken = previewToken + 1
    SetNuiFocus(false, false)
    stopFreeCam(true)
    deletePreviewVehicle()

    if shopPed and DoesEntityExist(shopPed) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(shopPed) end)
        DeleteEntity(shopPed)
    end
    shopPed = nil
end)
