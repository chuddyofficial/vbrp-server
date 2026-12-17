-- Staff panel and the in-world door picker. Every action goes through the server, which re-checks permission.
local QBCore = exports['qb-core']:GetCoreObject()

local function setAdmin(open)
    DoorUI.admin = open
    SetNuiFocus(open, open)
    if not open then SendNUIMessage({ action = 'closeAdmin' }) end
end

RegisterNetEvent('vbrp-doorlock:client:openAdmin', function(data)
    if DoorUI.picking or type(data) ~= 'table' then return end
    if DoorUI.keypad then DoorUI.CloseKeypad() end
    DoorUI.SetPrompt(nil)
    local wasOpen = DoorUI.admin
    setAdmin(true)
    SendNUIMessage({ action = 'openAdmin', data = data })
    if wasOpen then return end

    -- dying with the panel up must not leave the cursor stuck
    CreateThread(function()
        while DoorUI.admin do
            Wait(500)
            if DoorUI.admin and not DoorUI.picking and IsEntityDead(PlayerPedId()) then setAdmin(false) end
        end
    end)
end)

RegisterNUICallback('adminClose', function(_, cb)
    setAdmin(false)
    cb({})
end)

local function teleportTo(c)
    local ped = PlayerPedId()
    local h = math.rad(c.w or 0.0)
    -- stand in front of the door's middle, not inside its hinge
    local x = c.x + math.cos(h) * 0.5 - math.sin(h) * 1.2
    local y = c.y + math.sin(h) * 0.5 + math.cos(h) * 1.2
    SetEntityCoords(ped, x + 0.0, y + 0.0, c.z + 0.0, false, false, false, false)
    SetEntityHeading(ped, ((c.w or 0.0) + 180.0) % 360.0)
end

RegisterNUICallback('adminAction', function(data, cb)
    if not DoorUI.admin or type(data) ~= 'table' or type(data.action) ~= 'string' then
        return cb({ ok = false, error = 'Bad request.' })
    end
    QBCore.Functions.TriggerCallback('vbrp-doorlock:server:admin', function(result)
        result = type(result) == 'table' and result or { ok = false, error = 'No response from the server.' }
        if data.action == 'teleport' and result.ok and type(result.coords) == 'table' then teleportTo(result.coords) end
        cb(result)
    end, data.action, type(data.payload) == 'table' and data.payload or {})
end)

------------------------------------------------------------
-- Door picker: aim at a door, E adds it, Enter finishes, Backspace/Esc cancels
------------------------------------------------------------

local function rotationToDirection(rot)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local cx = math.abs(math.cos(rx))
    return vector3(-math.sin(rz) * cx, math.cos(rz) * cx, math.sin(rx))
end

--- The object under the crosshair, if any. Flags 1 + 16 = world + objects, so walls still block the ray.
local function aimedObject()
    local from = GetGameplayCamCoord()
    local to = from + rotationToDirection(GetGameplayCamRot(2)) * 12.0
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 17, PlayerPedId(), 4)
    local _, hit, endCoords, _, entity = GetShapeTestResult(ray)
    local didHit = hit == true or hit == 1 -- builds differ on bool vs int here
    if didHit and entity and entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) == 3 then
        return entity, endCoords
    end
    return nil, didHit and endCoords or to
end

local function helpText(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function setOutline(entity, on)
    if entity and DoesEntityExist(entity) then SetEntityDrawOutline(entity, on) end
end

local function pickDoors()
    local parts, picked = {}, {}
    local hovered = nil
    SetEntityDrawOutlineColor(255, 79, 158, 255)
    SetEntityDrawOutlineShader(1)

    local finished = false
    while DoorUI.picking do
        Wait(0)
        -- keep the gun and menus out of the way while aiming
        DisableControlAction(0, 24, true)   -- attack
        DisableControlAction(0, 25, true)   -- aim
        DisableControlAction(0, 140, true)  -- melee
        DisableControlAction(0, 141, true)
        DisableControlAction(0, 142, true)
        DisableControlAction(0, 37, true)   -- weapon wheel
        DisableControlAction(0, 200, true)  -- pause menu (Esc cancels instead)

        local entity, hitPos = aimedObject()
        if entity ~= hovered then
            if hovered and not picked[hovered] then setOutline(hovered, false) end
            hovered = entity
            if hovered then setOutline(hovered, true) end
        end

        local from = GetEntityCoords(PlayerPedId())
        DrawLine(from.x, from.y, from.z + 0.5, hitPos.x, hitPos.y, hitPos.z, 47, 216, 238, 200)
        if entity then
            local c = GetEntityCoords(entity)
            DrawMarker(28, c.x, c.y, c.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.12, 0.12, 0.12, 255, 79, 158, 200, false, false, 2, false, nil, nil, false)
        end

        helpText(('~INPUT_CONTEXT~ Add door part (%d/2)~n~~INPUT_FRONTEND_ACCEPT~ Done~n~~INPUT_CELL_PHONE_CANCEL~ Cancel'):format(#parts))

        if IsControlJustPressed(0, 38) then  -- E
            if entity and not picked[entity] then
                local c = GetEntityCoords(entity)
                picked[entity] = true
                parts[#parts + 1] = { model = GetEntityModel(entity), x = c.x, y = c.y, z = c.z, heading = GetEntityHeading(entity) }
                PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                if #parts >= 2 then finished = true break end
            else
                PlaySoundFrontend(-1, 'ERROR', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
            end
        elseif IsControlJustPressed(0, 201) or IsDisabledControlJustPressed(0, 201) then  -- Enter
            if #parts > 0 then finished = true break end
            PlaySoundFrontend(-1, 'ERROR', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
        elseif IsControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) or IsEntityDead(PlayerPedId()) then
            break
        end
    end

    if hovered then setOutline(hovered, false) end
    for entity in pairs(picked) do setOutline(entity, false) end
    return finished and parts or nil
end

RegisterNUICallback('adminPick', function(_, cb)
    cb({})
    if not DoorUI.admin or DoorUI.picking then return end
    DoorUI.picking = true
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hideAdmin' })

    CreateThread(function()
        local parts = pickDoors()
        -- stopped from outside (resource stop) or the panel was closed meanwhile
        if not DoorUI.picking then return end
        DoorUI.picking = false
        -- a short wait so the Enter/Esc that ended picking does not reach the NUI
        Wait(150)
        if DoorUI.admin then
            SetNuiFocus(true, true)
            SendNUIMessage({ action = 'picked', parts = parts })
        end
    end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    DoorUI.picking = false
    DoorUI.admin = false
end)
