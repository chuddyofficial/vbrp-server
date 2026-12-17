local QBCore = exports['qb-core']:GetCoreObject()

-- Shared with client/admin.lua: who currently owns the NUI focus and the door list.
DoorUI = { keypad = nil, admin = false, picking = false, doors = {} }
local doors = DoorUI.doors      -- [id] = public door + client fields (hashes, points, center)
local nearby = {}               -- doors within Config.ScanRadius, rebuilt every second
local current = nil             -- door the prompt is showing for
local promptText = nil
local playerData = QBCore.Functions.GetPlayerData() or {}
local targetModels = nil        -- models registered with ox_target
local lastUse = 0

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function notify(message, kind)
    QBCore.Functions.Notify(message, kind or 'primary')
end

local function hasItem(name)
    for _, item in pairs(playerData.items or {}) do
        if item and item.name == name and (tonumber(item.amount) or tonumber(item.count) or 0) > 0 then return true end
    end
    return false
end

local function isAuthorised(door)
    return Doors.HasAccess(door, playerData, hasItem)
end

local function distanceTo(door, pos)
    local best = math.huge
    for _, point in ipairs(door.points) do
        local d = #(pos - point)
        if d < best then best = d end
    end
    return best
end

local function setPrompt(text)
    if text == promptText then return end
    promptText = text
    if text then
        exports['qb-core']:DrawText(text, 'left')
    else
        exports['qb-core']:HideText()
    end
end
DoorUI.SetPrompt = setPrompt

------------------------------------------------------------
-- Game door system
------------------------------------------------------------

local function applyState(door)
    for _, hash in ipairs(door.hashes) do
        -- 1 = locked, 0 = unlocked; not networked (every client applies the same state) and not forced,
        -- so an open door swings shut before it locks instead of snapping
        DoorSystemSetDoorState(hash, door.locked and 1 or 0, false, false)
    end
end

local function registerDoor(door)
    door.hashes, door.points = {}, {}
    local cx, cy, cz = 0.0, 0.0, 0.0
    for i, part in ipairs(door.parts) do
        local hash = GetHashKey(('vbrp_door_%d_%d'):format(door.id, i))
        if not IsDoorRegisteredWithSystem(hash) then
            -- JSON can hand back floats; natives want an integer hash and float coords
            AddDoorToSystem(hash, math.floor(part.model), part.x + 0.0, part.y + 0.0, part.z + 0.0, false, false, false)
        end
        if door.settings.garage or door.settings.slides then
            -- gates and garage doors open on their own for nearby players/vehicles while unlocked
            DoorSystemSetAutomaticDistance(hash, door.settings.garage and 20.0 or 10.0, false, false)
            DoorSystemSetAutomaticRate(hash, 1.0, false, false)
        end
        door.hashes[i] = hash
        door.points[i] = vector3(part.x, part.y, part.z)
        cx, cy, cz = cx + part.x, cy + part.y, cz + part.z
    end
    local n = #door.parts
    door.center = vector3(cx / n, cy / n, cz / n)
    applyState(door)
end

local function unregisterAll()
    for id, door in pairs(doors) do
        for _, hash in ipairs(door.hashes or {}) do
            if IsDoorRegisteredWithSystem(hash) then RemoveDoorFromSystem(hash) end
        end
        doors[id] = nil
    end
    nearby, current = {}, nil
end

------------------------------------------------------------
-- ox_target (optional)
------------------------------------------------------------

local function doorForEntity(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    local model, pos = GetEntityModel(entity), GetEntityCoords(entity)
    for _, door in ipairs(nearby) do
        for i, part in ipairs(door.parts) do
            if (part.model == model or (part.model % 4294967296) == (model % 4294967296)) and #(pos - door.points[i]) < 0.6 then
                return door
            end
        end
    end
end

local useDoor -- defined below, the target option calls it

local function clearTarget()
    if targetModels then
        pcall(function() exports['ox_target']:removeModel(targetModels, 'vbrp_doorlock_use') end)
        targetModels = nil
    end
end

local function setupTarget()
    clearTarget()
    if not Config.UseTarget or GetResourceState('ox_target') ~= 'started' then return end
    local models, seen = {}, {}
    for _, door in pairs(doors) do
        for _, part in ipairs(door.parts) do
            if not seen[part.model] then
                seen[part.model] = true
                models[#models + 1] = part.model
            end
        end
    end
    if #models == 0 then return end
    targetModels = models
    pcall(function()
        exports['ox_target']:addModel(models, {
            {
                name = 'vbrp_doorlock_use',
                icon = 'fas fa-door-closed',
                label = 'Use door',
                distance = 2.5,
                canInteract = function(entity)
                    return not DoorUI.keypad and not DoorUI.admin and doorForEntity(entity) ~= nil
                end,
                onSelect = function(data)
                    local door = doorForEntity(data and data.entity)
                    if door then useDoor(door) end
                end,
            },
        })
    end)
end

------------------------------------------------------------
-- Sync from the server
------------------------------------------------------------

local function applyDoors(list)
    -- sent before registerDoor adds vector fields to these tables, which do not serialise to the NUI
    if DoorUI.admin and type(list) == 'table' then SendNUIMessage({ action = 'adminDoors', doors = list }) end
    unregisterAll()
    for _, door in ipairs(list or {}) do
        if type(door) == 'table' and type(door.parts) == 'table' and #door.parts > 0 then
            doors[door.id] = door
            registerDoor(door)
        end
    end
    setupTarget()
    setPrompt(nil)
    -- the keypad stays open only if its door still exists
    if DoorUI.keypad and not doors[DoorUI.keypad] and DoorUI.CloseKeypad then DoorUI.CloseKeypad() end
end

RegisterNetEvent('vbrp-doorlock:client:sync', applyDoors)

local function playLockSound(door, locked)
    if #(GetEntityCoords(PlayerPedId()) - door.center) > Config.SoundDistance then return end
    if GetResourceState('interact-sound') == 'started' then
        TriggerEvent('InteractSound_CL:PlayOnOne', locked and 'houses_door_lock' or 'houses_door_unlock', 0.25)
    else
        PlaySoundFrontend(-1, locked and 'BACK' or 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    end
end

RegisterNetEvent('vbrp-doorlock:client:setState', function(id, locked)
    local door = doors[id]
    if not door then return end
    door.locked = locked == true
    applyState(door)
    playLockSound(door, door.locked)
    if DoorUI.admin then SendNUIMessage({ action = 'adminState', id = id, locked = door.locked }) end
end)

local function requestDoors()
    QBCore.Functions.TriggerCallback('vbrp-doorlock:server:getDoors', applyDoors)
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    playerData = QBCore.Functions.GetPlayerData() or {}
    requestDoors()
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    playerData = {}
    setPrompt(nil)
    if DoorUI.CloseKeypad then DoorUI.CloseKeypad() end
end)

RegisterNetEvent('QBCore:Player:SetPlayerData', function(data)
    if type(data) == 'table' then playerData = data end
end)

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    -- restarted while already in game: there is no OnPlayerLoaded to wait for
    playerData = QBCore.Functions.GetPlayerData() or {}
    if playerData.citizenid then requestDoors() end
end)

-- ox_target restarted after us: its model options are gone
AddEventHandler('onClientResourceStart', function(resource)
    if resource == 'ox_target' and next(doors) then
        targetModels = nil
        setupTarget()
    end
end)

------------------------------------------------------------
-- Keypad NUI
------------------------------------------------------------

local function closeKeypad()
    if not DoorUI.keypad then return end
    DoorUI.keypad = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeKeypad' })
end
DoorUI.CloseKeypad = closeKeypad

local function openKeypad(door)
    if DoorUI.keypad or DoorUI.admin or DoorUI.picking then return end
    DoorUI.keypad = door.id
    setPrompt(nil)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'openKeypad', name = door.name })

    -- releases focus if the player dies, walks off or the door is deleted while the pad is up
    CreateThread(function()
        local id = door.id
        while DoorUI.keypad == id do
            Wait(200)
            local d = doors[id]
            local ped = PlayerPedId()
            if not d or IsEntityDead(ped) or distanceTo(d, GetEntityCoords(ped)) > d.settings.maxDistance + 1.5 then
                if DoorUI.keypad == id then closeKeypad() end
            end
        end
    end)
end

RegisterNUICallback('keypadSubmit', function(data, cb)
    local id = DoorUI.keypad
    local code = type(data) == 'table' and data.code
    if not id or type(code) ~= 'string' or not code:match('^%d+$') or #code > 8 then
        return cb({ ok = false, reason = 'invalid' })
    end
    QBCore.Functions.TriggerCallback('vbrp-doorlock:server:tryCode', function(result)
        result = type(result) == 'table' and result or { ok = false, reason = 'invalid' }
        cb(result)
        if result.ok then
            -- the pad shows the green light, then closes itself; this is the fallback if it does not
            SetTimeout(1500, function()
                if DoorUI.keypad == id then closeKeypad() end
            end)
        end
    end, id, code)
end)

RegisterNUICallback('keypadClose', function(_, cb)
    closeKeypad()
    cb({})
end)

------------------------------------------------------------
-- Using a door
------------------------------------------------------------

local function playUseAnim()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return end
    CreateThread(function()
        local dict = 'anim@heists@keycard@'
        RequestAnimDict(dict)
        local timeout = GetGameTimer() + 1000
        while not HasAnimDictLoaded(dict) and GetGameTimer() < timeout do Wait(10) end
        if not HasAnimDictLoaded(dict) then return end
        TaskPlayAnim(ped, dict, 'exit', 8.0, 1.0, -1, 48, 0, false, false, false)
        Wait(700)
        StopAnimTask(ped, dict, 'exit', 1.0)
        RemoveAnimDict(dict)
    end)
end

useDoor = function(door)
    if DoorUI.keypad or DoorUI.admin or DoorUI.picking or not door or not doors[door.id] then return end
    local now = GetGameTimer()
    if now - lastUse < Config.ActionCooldownMs then return end
    lastUse = now

    local authorised = isAuthorised(door)
    if door.lockType == 'keypad' then
        if door.locked and not (authorised and door.access.bypass == true) then
            return openKeypad(door)
        end
    elseif not authorised then
        return notify(door.locked and 'This door is locked.' or 'You do not have the keys to this door.', 'error')
    end

    playUseAnim()
    TriggerServerEvent('vbrp-doorlock:server:toggle', door.id)
end

RegisterCommand('vbrp_doorlock_use', function()
    if current and not IsEntityDead(PlayerPedId()) then useDoor(current) end
end, false)
RegisterKeyMapping('vbrp_doorlock_use', 'Use door / keypad', 'keyboard', Config.UseKey)

local function promptFor(door)
    local authorised = isAuthorised(door)
    if door.lockType == 'keypad' then
        if not door.locked then return '[E] Lock door' end
        if authorised and door.access.bypass == true then return '[E] Unlock door' end
        return '[E] Enter code'
    end
    if authorised then return door.locked and '[E] Unlock door' or '[E] Lock door' end
    -- no key: the door still answers the key press ("this door is locked"), so the prompt always shows
    return door.locked and '[E] Try door' or 'Unlocked'
end

------------------------------------------------------------
-- In-world prompt: a small key-cap card floating at the door, drawn only for the door in reach.
-- It does not depend on the qb-core text box, so the prompt always shows when you are at a door.
------------------------------------------------------------

local function drawWorldPrompt(door, text)
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local best, bestDist = door.points[1], math.huge
    for _, p in ipairs(door.points) do
        local d = #(pos - p)
        if d < bestDist then best, bestDist = p, d end
    end
    -- chest height at the door, whatever the model's pivot is
    local x, y, z = best.x, best.y, pos.z + 0.45
    SetDrawOrigin(x, y, z, 0)

    local key, label = text:match('^%[(%w+)%]%s*(.+)$')
    local accent = door.locked and { 255, 79, 158 } or { 47, 216, 238 }
    local w = 0.052 + 0.0042 * #(label or text)
    DrawRect(0.0, 0.0, w, 0.034, 10, 12, 20, 205)
    DrawRect(0.0, -0.0165, w, 0.002, accent[1], accent[2], accent[3], 255)

    SetTextFont(4); SetTextScale(0.0, 0.3); SetTextColour(235, 240, 248, 255); SetTextCentre(true); SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(label or text)
    EndTextCommandDisplayText(key and 0.012 or 0.0, -0.0125)

    if key then
        DrawRect(-w / 2 + 0.0145, 0.0, 0.0165, 0.024, accent[1], accent[2], accent[3], 255)
        SetTextFont(4); SetTextScale(0.0, 0.32); SetTextColour(10, 12, 20, 255); SetTextCentre(true)
        BeginTextCommandDisplayText('STRING')
        AddTextComponentSubstringPlayerName(key)
        EndTextCommandDisplayText(-w / 2 + 0.0145, -0.0125)
    end
    ClearDrawOrigin()
end

CreateThread(function()
    if not Config.WorldPrompt then return end
    while true do
        local door = current
        if door and doors[door.id] == door and not (DoorUI.keypad or DoorUI.admin or DoorUI.picking) then
            drawWorldPrompt(door, promptFor(door))
            Wait(0)
        else
            Wait(150)
        end
    end
end)

-- Cheap proximity check: a 1 s pass narrows all doors to the ones within ScanRadius,
-- a 250 ms pass picks the closest one in reach. Nothing runs per frame.
CreateThread(function()
    local tick = 0
    while true do
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)

        -- with nothing nearby this loop already runs once a second, so rebuild every pass then
        if tick % 4 == 0 or #nearby == 0 then
            local list = {}
            for _, door in pairs(doors) do
                if door.center and #(pos - door.center) < Config.ScanRadius then list[#list + 1] = door end
            end
            nearby = list
        end
        tick = tick + 1

        local best, bestDist = nil, nil
        if not (DoorUI.keypad or DoorUI.admin or DoorUI.picking) and not IsEntityDead(ped) and playerData.citizenid then
            for _, door in ipairs(nearby) do
                if doors[door.id] == door then
                    local d = distanceTo(door, pos)
                    if d <= door.settings.maxDistance and (not bestDist or d < bestDist) then best, bestDist = door, d end
                end
            end
        end

        current = best
        if DoorUI.keypad or DoorUI.admin or DoorUI.picking then
            -- the NUI owns the screen; leave the prompt alone so admin.lua/keypad can hide it
        elseif best then
            -- the in-world card replaces the qb-core text box, so the prompt is never shown twice
            setPrompt(not Config.WorldPrompt and promptFor(best) or nil)
        else
            setPrompt(nil)
        end

        Wait(#nearby > 0 and 250 or 1000)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
    if promptText then exports['qb-core']:HideText() end
    clearTarget()
    unregisterAll()
end)
