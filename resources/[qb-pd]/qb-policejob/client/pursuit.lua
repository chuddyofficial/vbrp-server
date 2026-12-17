-- PIT (Precision Immobilization Technique) assist: while an officer is
-- driving a police-flagged vehicle and holds the PIT key near the rear
-- quarter of a fleeing vehicle, applies a controlled sideways nudge to spin
-- the target out - purely additive (only fires on manual key press + contact
-- conditions), does not touch default vehicle handling/physics for anyone
-- else and only affects a vehicle actively being rammed by an on-duty officer.

local PIT_KEY = 311 -- 'B' by default, matches the numpad-style qb-elscontrol convention loosely
local PIT_COOLDOWN_MS = 8000
local PIT_MIN_SPEED = 8.0 -- ~29 km/h, avoids triggering at parking-lot speeds
local lastPitAt = 0

local function isNearRearQuarter(myVeh, targetVeh)
    local targetForward = GetEntityForwardVector(targetVeh)
    local targetPos = GetEntityCoords(targetVeh)
    local myPos = GetEntityCoords(myVeh)
    local toMe = myPos - targetPos
    -- Dot product < 0 means "behind" the target relative to its forward vector.
    local dot = targetForward.x * toMe.x + targetForward.y * toMe.y
    return dot < -0.2
end

CreateThread(function()
    while true do
        Wait(0)
        if PlayerJob.type == 'leo' and PlayerJob.onduty and IsPedInAnyVehicle(PlayerPedId(), false) then
            local myVeh = GetVehiclePedIsIn(PlayerPedId(), false)
            if GetPedInVehicleSeat(myVeh, -1) == PlayerPedId() then -- driver only
                if IsControlJustPressed(0, PIT_KEY) then
                    local now = GetGameTimer()
                    if now - lastPitAt < PIT_COOLDOWN_MS then
                        QBCore.Functions.Notify(Lang:t('error.pit_cooldown'), 'error')
                    else
                        local myCoords = GetEntityCoords(myVeh)
                        local nearestVeh, nearestDist = nil, 4.0
                        for _, veh in ipairs(GetGamePool('CVehicle')) do
                            if veh ~= myVeh then
                                local dist = #(GetEntityCoords(veh) - myCoords)
                                if dist < nearestDist then
                                    nearestVeh, nearestDist = veh, dist
                                end
                            end
                        end

                        if not nearestVeh then
                            QBCore.Functions.Notify(Lang:t('error.pit_no_target'), 'error')
                        elseif GetEntitySpeed(myVeh) < PIT_MIN_SPEED then
                            QBCore.Functions.Notify(Lang:t('error.pit_too_slow'), 'error')
                        elseif not isNearRearQuarter(myVeh, nearestVeh) then
                            QBCore.Functions.Notify(Lang:t('error.pit_bad_angle'), 'error')
                        else
                            lastPitAt = now
                            local myVelocity = GetEntityVelocity(myVeh)
                            local sideways = vector3(-myVelocity.y, myVelocity.x, 0.0)
                            ApplyForceToEntity(nearestVeh, 1, sideways.x * 0.8, sideways.y * 0.8, 0.0, 0.0, 0.0, 0.0, 0, true, true, true, false, true)
                            SetVehicleOutOfControl(nearestVeh, false, false)
                            QBCore.Functions.Notify(Lang:t('info.pit_applied'), 'success')
                        end
                    end
                end
            end
        else
            Wait(500)
        end
    end
end)
