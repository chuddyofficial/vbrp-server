local QBCore = exports['qb-core']:GetCoreObject()
local placementActive = false

---Raycasts from the camera and returns the hit coords, falling back to a
---fixed distance in front of the camera if nothing was hit.
local function getAimCoords()
    local camCoords = GetGameplayCamCoord()
    local camRot = GetGameplayCamRot(2)
    local direction = RotationToDirection(camRot)
    local destination = camCoords + direction * 10.0

    local rayHandle = StartShapeTestRay(camCoords.x, camCoords.y, camCoords.z, destination.x, destination.y, destination.z, -1, PlayerPedId(), 0)
    local _, hit, hitCoords = GetShapeTestResult(rayHandle)

    if hit == 1 then return hitCoords end
    return destination
end

function RotationToDirection(rotation)
    local adjustedRotation = {
        x = (math.pi / 180) * rotation.x,
        y = (math.pi / 180) * rotation.y,
        z = (math.pi / 180) * rotation.z,
    }
    local direction = {
        x = -math.sin(adjustedRotation.z) * math.abs(math.cos(adjustedRotation.x)),
        y = math.cos(adjustedRotation.z) * math.abs(math.cos(adjustedRotation.x)),
        z = math.sin(adjustedRotation.x),
    }
    return vector3(direction.x, direction.y, direction.z)
end

---Runs an interactive placement session. Calls onConfirm(coords) when the
---player confirms, or does nothing if they cancel. `propModel` is spawned
---as a preview that follows the aim point and can be rotated with Q/E.
---@param propModel string
---@param onConfirm fun(coords: vector4)
function StartPlacementMode(propModel, onConfirm)
    if placementActive then
        QBCore.Functions.Notify('Already placing something.', 'error')
        return
    end
    placementActive = true

    local heading = 0.0
    local hash = GetHashKey(propModel)
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(0) end

    if not HasModelLoaded(hash) then
        QBCore.Functions.Notify('Failed to load placement prop.', 'error')
        placementActive = false
        return
    end

    local previewCoords = getAimCoords()
    local prop = CreateObject(hash, previewCoords.x, previewCoords.y, previewCoords.z, false, false, false)
    SetEntityAlpha(prop, 180, false)
    SetEntityCollision(prop, false, false)

    QBCore.Functions.Notify('~g~Enter~s~: confirm | ~r~Backspace~s~: cancel | ~b~Q/E~s~: rotate', 'primary', 8000)

    CreateThread(function()
        while placementActive do
            Wait(0)
            local coords = getAimCoords()
            SetEntityCoordsNoOffset(prop, coords.x, coords.y, coords.z, false, false, false)
            SetEntityHeading(prop, heading)

            DrawMarker(28, coords.x, coords.y, coords.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3, 0.3, 0.3, 0, 200, 0, 100, false, true, 2, false, nil, nil, false)

            if IsControlPressed(0, 44) then -- Q
                heading = (heading - 2.0) % 360.0
            elseif IsControlPressed(0, 38) then -- E
                heading = (heading + 2.0) % 360.0
            end

            if IsControlJustPressed(0, 191) or IsControlJustPressed(0, 18) then -- Enter
                placementActive = false
                local finalCoords = getAimCoords()
                DeleteEntity(prop)
                onConfirm(vector4(finalCoords.x, finalCoords.y, finalCoords.z, heading))
            elseif IsControlJustPressed(0, 194) then -- Backspace
                placementActive = false
                DeleteEntity(prop)
                QBCore.Functions.Notify('Placement cancelled.', 'error')
            end
        end
        SetModelAsNoLongerNeeded(hash)
    end)
end
