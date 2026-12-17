-- Fingerprint Scanner item: aim at a nearby person, hold left mouse to scan.
-- Releasing early cancels; holding for the full duration reveals their
-- fingerprint ID (matches qb-core's metadata.fingerprint used by forensics).

local SCAN_DISTANCE = 2.5
local SCAN_HOLD_MS = 3000

local scanning = false
local holding = false
local targetPlayerId = nil

local function getClosestPlayerInFront()
    local closestPlayer, closestDistance = -1, -1
    local myCoords = GetEntityCoords(PlayerPedId())
    for _, playerId in ipairs(GetActivePlayers()) do
        if playerId ~= PlayerId() then
            local targetPed = GetPlayerPed(playerId)
            local pos = GetEntityCoords(targetPed)
            local distance = #(pos - myCoords)
            if distance < SCAN_DISTANCE and (closestDistance == -1 or distance < closestDistance) then
                closestPlayer, closestDistance = playerId, distance
            end
        end
    end
    return closestPlayer
end

local function stopScanUI()
    SendNUIMessage({ type = 'scannerClose' })
    SetNuiFocus(false, false)
end

local function beginScan()
    if scanning then return end
    scanning = true
    holding = false
    targetPlayerId = nil

    CreateThread(function()
        while scanning do
            Wait(0)
            local nearest = getClosestPlayerInFront()
            targetPlayerId = nearest ~= -1 and nearest or nil

            if targetPlayerId then
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName(Lang:t('info.scanner_hold_prompt'))
                EndTextCommandDisplayHelp(0, false, false, -1)
            end

            if IsControlJustReleased(0, 194) then -- Backspace cancels
                scanning = false
            end
        end
        stopScanUI()
    end)
end

RegisterCommand('cancelscan', function()
    scanning = false
end, false)

RegisterNetEvent('qb-policejob:client:useFingerprintScanner', function()
    if not (PlayerJob.type == 'leo' and PlayerJob.onduty) then
        QBCore.Functions.Notify(Lang:t('error.on_duty_police_only'), 'error')
        return
    end
    if scanning then return end

    SetNuiFocus(true, true) -- cursor must be visible/focused for the NUI to receive mousedown/mouseup
    SendNUIMessage({ type = 'scannerOpen' })
    beginScan()
end)

local holdStartedAt = nil
RegisterNUICallback('scanHoldStart', function(_, cb)
    if not scanning or not targetPlayerId then cb('ok') return end
    holding = true
    holdStartedAt = GetGameTimer()

    CreateThread(function()
        local myHoldToken = holdStartedAt
        while holding and scanning and holdStartedAt == myHoldToken do
            Wait(0)
            local elapsed = GetGameTimer() - holdStartedAt
            local progress = elapsed / SCAN_HOLD_MS
            SendNUIMessage({ type = 'scannerProgress', value = progress })

            -- Cancel if the target moved out of range or turned invalid mid-hold.
            local targetPed = targetPlayerId and GetPlayerPed(targetPlayerId) or 0
            if targetPed == 0 or not DoesEntityExist(targetPed) or #(GetEntityCoords(targetPed) - GetEntityCoords(PlayerPedId())) > SCAN_DISTANCE + 0.5 then
                holding = false
                QBCore.Functions.Notify(Lang:t('error.scan_target_moved'), 'error')
                break
            end

            if progress >= 1.0 then
                holding = false
                scanning = false
                local targetServerId = GetPlayerServerId(targetPlayerId)
                TriggerServerEvent('qb-policejob:server:completeFingerprintScan', targetServerId)
                stopScanUI()
                break
            end
        end
    end)
    cb('ok')
end)

RegisterNUICallback('scanHoldEnd', function(_, cb)
    if holding and scanning then
        holding = false
        holdStartedAt = nil
        SendNUIMessage({ type = 'scannerProgress', value = 0 })
        QBCore.Functions.Notify(Lang:t('error.scan_canceled'), 'error')
    end
    cb('ok')
end)

RegisterNetEvent('qb-policejob:client:fingerprintScanResult', function(fingerprintId)
    QBCore.Functions.Notify(Lang:t('info.fingerprint_scanned', { value = fingerprintId }), 'success', 6000)
end)
