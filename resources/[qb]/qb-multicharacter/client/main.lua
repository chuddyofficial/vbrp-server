local cam = nil
local charPed = nil
local previewToken = 0
local QBCore = exports['qb-core']:GetCoreObject()
isTrainMoving = false

-- Main Thread

Citizen.CreateThread(function()
    while true do
        Citizen.Wait(0)
        if NetworkIsSessionStarted() then
            TriggerEvent('qb-multicharacter:client:chooseChar')
            return
        end
    end
end)

-- Functions

local function skyCam(bool)
    TriggerEvent('qb-weathersync:client:DisableSync')
    if bool then
        DoScreenFadeIn(1000)
        -- no screen blur: the scene stays clear behind the transparent panels
        ClearTimecycleModifier()
        FreezeEntityPosition(PlayerPedId(), false)
        cam = CreateCamWithParams("DEFAULT_SCRIPTED_CAMERA", Config.CamCoords.x, Config.CamCoords.y, Config.CamCoords.z, 0.0 ,0.0, Config.CamCoords.w, 60.00, false, 0)
        SetCamActive(cam, true)
        RenderScriptCams(true, false, 1, true, true)
    else
        SetTimecycleModifier('default')
        SetCamActive(cam, false)
        DestroyCam(cam, true)
        RenderScriptCams(false, false, 1, true, true)
        FreezeEntityPosition(PlayerPedId(), false)
        deleteTrain()
    end
end

local function openCharMenu(bool)
    SetNuiFocus(bool, bool)
    SendNUIMessage({
        action = "ui",
        toggle = bool,
        config = bool and {
            serverName = Config.ServerName,
            discord = Config.DiscordUrl,
            slots = Config.Slots,
            minAge = Config.MinAge,
            maxAge = Config.MaxAge,
            backstoryMax = Config.BackstoryMax,
        } or nil,
    })
    skyCam(bool)
end

local dropAllFaces
local function clearPed()
    previewToken = previewToken + 1
    if charPed and DoesEntityExist(charPed) then
        SetEntityAsMissionEntity(charPed, true, true)
        DeleteEntity(charPed)
    end
    charPed = nil
end

local IDLE_SCENARIOS = {
    "WORLD_HUMAN_HANG_OUT_STREET",
    "WORLD_HUMAN_STAND_IMPATIENT",
    "WORLD_HUMAN_STAND_MOBILE",
    "WORLD_HUMAN_SMOKING_POT",
    "WORLD_HUMAN_LEANING",
    "WORLD_HUMAN_DRUG_DEALER_HARD",
}

-- Face pictures: once a saved character's ped is dressed, its GTA headshot is sent to the screen for the slot icon
-- and the details panel. The game only keeps a few headshots alive at once, so the oldest is released first.
local MAX_FACES = 3
local faces, faceOrder = {}, {}

local function dropFace(cid)
    local h = faces[cid]
    if h then
        UnregisterPedheadshot(h)
        faces[cid] = nil
        SendNUIMessage({ action = 'headshotGone', citizenid = cid })
    end
    for i = #faceOrder, 1, -1 do
        if faceOrder[i] == cid then table.remove(faceOrder, i) end
    end
end

dropAllFaces = function()
    for _, cid in ipairs({ table.unpack(faceOrder) }) do dropFace(cid) end
end

local function snapFace(ped, cid, token)
    if not cid or faces[cid] then return end
    Citizen.Wait(1600) -- the clothing is applied by qb-clothing a moment after the ped appears
    if token ~= previewToken or not DoesEntityExist(ped) then return end
    while #faceOrder >= MAX_FACES do dropFace(faceOrder[1]) end
    local h = RegisterPedheadshotTransparent(ped)
    local waited = 0
    while h ~= 0 and (not IsPedheadshotValid(h) or not IsPedheadshotReady(h)) do
        Citizen.Wait(50)
        waited = waited + 50
        if waited > 4000 then UnregisterPedheadshot(h) return end
    end
    if h == 0 then return end
    local txd = GetPedheadshotTxdString(h)
    faces[cid] = h
    faceOrder[#faceOrder + 1] = cid
    SendNUIMessage({ action = 'headshot', citizenid = cid, url = ('https://nui-img/%s/%s'):format(txd, txd) })
end

-- Spawns the preview ped. `model` is a hash; `skin` is the saved clothing json (or nil for a blank freemode ped).
-- `citizenid` (saved characters only) lets the screen show the character's face.
local function spawnPreview(model, skin, citizenid)
    clearPed()
    local token = previewToken
    Citizen.CreateThread(function()
        RequestModel(model)
        local waited = 0
        while not HasModelLoaded(model) do
            Citizen.Wait(0)
            waited = waited + 1
            if waited > 600 or token ~= previewToken then return end
        end
        if token ~= previewToken then return end
        local ped = CreatePed(2, model, Config.PedCoords.x, Config.PedCoords.y, Config.PedCoords.z - 0.98, Config.PedCoords.w, false, true)
        if token ~= previewToken then DeleteEntity(ped) return end
        charPed = ped
        SetPedComponentVariation(ped, 0, 0, 0, 2)
        FreezeEntityPosition(ped, false)
        SetEntityInvincible(ped, true)
        PlaceObjectOnGroundProperly(ped)
        SetBlockingOfNonTemporaryEvents(ped, true)
        if skin then
            SetPedCanPlayAmbientAnims(ped, true)
            TaskStartScenarioInPlace(ped, IDLE_SCENARIOS[math.random(#IDLE_SCENARIOS)], 0, true)
            local ok, decoded = pcall(json.decode, skin)
            if ok and decoded then
                TriggerEvent('qb-clothing:client:loadPlayerClothing', decoded, ped)
                if citizenid then Citizen.CreateThread(function() snapFace(ped, citizenid, token) end) end
            end
        end
    end)
end

local function freemodeHash(gender)
    return GetHashKey(gender == 1 and "mp_f_freemode_01" or "mp_m_freemode_01")
end

-- Events

-- Apartment picker for brand new characters (qb-menu keeps it in the VBRP style)
local picking, pickedApartment = false, nil

local function apartmentMenu()
    -- preferred: the transparent card picker (vbrp-picker); qb-menu below is only a fallback if it is not running
    if GetResourceState('vbrp-picker') == 'started' then
        local options = {}
        for i, apt in ipairs(Config.Apartments) do
            options[#options + 1] = { id = tostring(i), label = apt.label, desc = apt.desc, tag = 'Home ' .. i, icon = 'building' }
        end
        exports['vbrp-picker']:Open({
            title = 'Choose your apartment',
            subtitle = 'Your first home in Vice Beach. You can move to another apartment door later.',
            canCancel = false,
            event = 'qb-multicharacter:client:apartmentPicked',
            options = options,
        })
        return
    end
    local menu = {
        { header = 'Choose your starting apartment', txt = 'Your first home. You can move to another apartment door later.', isMenuHeader = true },
    }
    for i, apt in ipairs(Config.Apartments) do
        menu[#menu + 1] = {
            header = apt.label,
            txt = apt.desc,
            icon = 'fas fa-building',
            params = { event = 'qb-multicharacter:client:apartmentPicked', args = i },
        }
    end
    exports['qb-menu']:openMenu(menu)
end

RegisterNetEvent('qb-multicharacter:client:apartmentPicked', function(i)
    local apt = Config.Apartments[tonumber(i) or 0]
    if not apt or pickedApartment then return end
    pickedApartment = apt
    TriggerServerEvent('apartments:server:CreateApartment', apt.type, apt.label, false)
end)

-- the menu was closed without a choice: bring it back until they pick (then falls back to a random flat)
AddEventHandler('qb-menu:client:menuClosed', function()
    if picking and not pickedApartment then SetTimeout(300, function() if picking and not pickedApartment then apartmentMenu() end end) end
end)

local function pickApartment()
    picking, pickedApartment = true, nil
    apartmentMenu()
    local waited = 0
    while not pickedApartment and waited < 120000 do
        Citizen.Wait(250)
        waited = waited + 250
    end
    if not pickedApartment then
        exports['qb-menu']:closeMenu()
        if GetResourceState('vbrp-picker') == 'started' then exports['vbrp-picker']:Close() end
        TriggerEvent('qb-multicharacter:client:apartmentPicked', math.random(#Config.Apartments))
    end
    picking = false
    -- appear at the front door of the chosen apartment
    local apt = pickedApartment
    DoScreenFadeOut(500)
    Citizen.Wait(600)
    local ped = PlayerPedId()
    SetEntityCoords(ped, apt.coords.x, apt.coords.y, apt.coords.z)
    SetEntityHeading(ped, apt.coords.w)
    TriggerEvent('apartments:client:SetHomeBlip', apt.type)
    Citizen.Wait(400)
    DoScreenFadeIn(500)
end

RegisterNetEvent('qb-multicharacter:client:closeNUIdefault', function() -- new characters (and anyone when StartingApartment is off)
    SetNuiFocus(false, false)
    DoScreenFadeOut(500)
    Citizen.Wait(2000)
    clearPed()
    dropAllFaces()
    SetEntityCoords(PlayerPedId(), Config.DefaultSpawn.x, Config.DefaultSpawn.y, Config.DefaultSpawn.z)
    TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
    TriggerEvent('QBCore:Client:OnPlayerLoaded')
    TriggerServerEvent('qb-houses:server:SetInsideMeta', 0, false)
    TriggerServerEvent('qb-apartments:server:SetInsideMeta', 0, 0, false)
    Citizen.Wait(500)
    openCharMenu()
    SetEntityVisible(PlayerPedId(), true)
    Citizen.Wait(500)
    DoScreenFadeIn(250)
    TriggerEvent('qb-weathersync:client:EnableSync')
    if Config.ApartmentPicker and Config.Apartments and #Config.Apartments > 0 then pickApartment() end
    TriggerEvent('qb-clothes:client:CreateFirstCharacter')
end)

RegisterNetEvent('qb-multicharacter:client:closeNUI', function()
    SetNuiFocus(false, false)
    clearPed()
end)

-- the server refused a registration (bad name, age, slot...): bring the form back with the reason
RegisterNetEvent('qb-multicharacter:client:createRejected', function(reason)
    DoScreenFadeIn(150)
    SendNUIMessage({ action = 'createRejected', reason = reason })
end)

local function DisableHudIcons()
    TriggerEvent('qb-hud:client:ToggleBugMode', false)
    TriggerEvent('qb-hud:client:ToggleDevMode', false)
    TriggerEvent('qb-hud:client:ToggleWeaponMode', false)
    TriggerEvent('qb-hud:client:ToggleDrunkMode', false)
end

RegisterNetEvent('qb-multicharacter:client:chooseChar', function()
    DisableHudIcons()
    SetNuiFocus(false, false)
    DoScreenFadeOut(10)
    Citizen.Wait(1000)
    local interior = GetInteriorAtCoords(Config.Interior.x, Config.Interior.y, Config.Interior.z - 18.9)
    LoadInterior(interior)
    while not IsInteriorReady(interior) do
        Citizen.Wait(1000)
    end
    FreezeEntityPosition(PlayerPedId(), true)
    SetEntityCoords(PlayerPedId(), Config.HiddenCoords.x, Config.HiddenCoords.y, Config.HiddenCoords.z)
    Citizen.Wait(1500)
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    spawnTrain()
    openCharMenu(true)
end)

-- NUI Callbacks

RegisterNUICallback('closeUI', function(_, cb)
    dropAllFaces()
    openCharMenu(false)
    cb('ok')
end)

RegisterNUICallback('disconnectButton', function(_, cb)
    clearPed()
    deleteTrain()
    TriggerServerEvent('qb-multicharacter:server:disconnect')
    cb('ok')
end)

RegisterNUICallback('selectCharacter', function(data, cb)
    cb('ok')
    dropAllFaces()
    local cData = data.cData
    DoScreenFadeOut(10)
    TriggerServerEvent('qb-multicharacter:server:loadUserData', cData)
    openCharMenu(false)
    clearPed()
end)

-- show a saved character (cData) or a blank ped of the chosen gender (data.gender 0/1) for a new character
RegisterNUICallback('cDataPed', function(data, cb)
    cb('ok')
    local cData = data.cData
    if cData ~= nil and cData.citizenid then
        QBCore.Functions.TriggerCallback('qb-multicharacter:server:getSkin', function(model, skin)
            model = model ~= nil and tonumber(model) or nil
            if model then
                spawnPreview(model, skin, cData.citizenid)
            else
                spawnPreview(freemodeHash(cData.charinfo and cData.charinfo.gender == 1 and 1 or 0), nil)
            end
        end, cData.citizenid)
    else
        spawnPreview(freemodeHash(tonumber(data.gender) == 1 and 1 or 0), nil)
    end
end)

-- turn the preview ped (drag on the scene or the rotate buttons)
RegisterNUICallback('rotatePed', function(data, cb)
    cb('ok')
    if charPed and DoesEntityExist(charPed) then
        SetEntityHeading(charPed, (GetEntityHeading(charPed) + (tonumber(data.delta) or 0.0)) % 360.0)
    end
end)

RegisterNUICallback('setupCharacters', function(_, cb)
    cb('ok')
    QBCore.Functions.TriggerCallback("qb-multicharacter:server:setupCharacters", function(result)
        SendNUIMessage({
            action = "setupCharacters",
            characters = result
        })
    end)
end)

RegisterNUICallback('removeBlur', function(_, cb)
    ClearTimecycleModifier()
    cb('ok')
end)

RegisterNUICallback('createNewCharacter', function(data, cb)
    cb('ok')
    local cData = data
    cData.gender = tonumber(cData.gender) == 1 and 1 or 0
    DoScreenFadeOut(150)
    TriggerServerEvent('qb-multicharacter:server:createCharacter', cData)
    Citizen.Wait(500)
end)

RegisterNUICallback('removeCharacter', function(data, cb)
    cb('ok')
    TriggerServerEvent('qb-multicharacter:server:deleteCharacter', data.citizenid)
    clearPed()
end)

function spawnTrain()
    local tempmodel = GetHashKey("metrotrain")
    RequestModel(tempmodel)
    while not HasModelLoaded(tempmodel) do
        RequestModel(tempmodel)
        Citizen.Wait(0)
    end
    local coords = vector3(-3948.49,2036.35,499.1)
    vehicle = CreateVehicle(tempmodel, coords, 160.0, false, false)
    FreezeEntityPosition(vehicle, true)
    local coords = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, -11.0, 0.0)
    vehicleBack = CreateVehicle(tempmodel, coords, 158.0, false, false)
    FreezeEntityPosition(vehicleBack, true)
    AttachEntityToEntity(vehicleBack , vehicle , 51 , 0.0, -11.0, 0.0, 180.0, 180.0, 0.0, false, false, false, false, 0, true)
    Citizen.CreateThread(function()
        isTrainMoving = true
        for i=1,100 do
            local setpos = VecLerp(-3948.49,2036.35,499.1, -3957.58,2008.75, 499.1, i/100, true)
            SetEntityCoords(vehicle,setpos)
            Wait(15)
        end
        isTrainMoving = false
    end)
end

function deleteTrain()
    if vehicle ~= nil then
        DeleteEntity(vehicle)
        DeleteEntity(vehicleBack)
    end
end

function VecLerp(x1, y1, z1, x2, y2, z2, l, clamp)
    if clamp then
        if l < 0.0 then l = 0.0 end
        if l > 1.0 then l = 1.0 end
    end
    local x = Lerp(x1, x2, l)
    local y = Lerp(y1, y2, l)
    local z = Lerp(z1, z2, l)
    return vector3(x, y, z)
end

function Lerp(a, b, t)
    return a + (b - a) * t
end
