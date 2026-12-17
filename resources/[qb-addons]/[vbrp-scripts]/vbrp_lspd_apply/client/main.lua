local QBCore = exports['qb-core']:GetCoreObject()

local applyPed = nil
local uiOpen = false

-- Spawn a dedicated ped rather than targeting a random map ped/NPC, for
-- reliability (map peds despawn/wander and aren't guaranteed to be there).
local function spawnPed()
    local model = Config.Ped.model
    RequestModel(model)
    while not HasModelLoaded(model) do
        Wait(10)
    end

    local coords = Config.Ped.coords
    applyPed = CreatePed(4, model, coords.x, coords.y, coords.z - 1.0, coords.w, false, true)
    FreezeEntityPosition(applyPed, true)
    SetEntityInvincible(applyPed, true)
    SetBlockingOfNonTemporaryEvents(applyPed, true)
    SetModelAsNoLongerNeeded(model)

    exports['ox_target']:AddTargetEntity(applyPed, {
        options = {
            {
                type = 'client',
                event = 'vbrp_lspd_apply:client:openForm',
                icon = Config.Target.icon,
                label = Config.Target.label,
            },
        },
        distance = Config.Target.distance,
    })
end

local function closeForm()
    if not uiOpen then return end
    uiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

RegisterNetEvent('vbrp_lspd_apply:client:openForm', function()
    if uiOpen then return end

    local PlayerData = QBCore.Functions.GetPlayerData()
    local charinfo = PlayerData.charinfo or {}
    local fullName = (charinfo.firstname or '') .. ' ' .. (charinfo.lastname or '')
    local dob = charinfo.birthdate or ''

    -- Discord tag is left blank here; the server resolves and stores the
    -- real identifier itself (GetPlayerIdentifiers is server-only, so the
    -- client can't prefill it).
    local discordTag = ''

    -- Ask the server where this player stands (member / pending / cooldown / open) so the
    -- screen can show that instead of letting them fill in a form that will be refused.
    QBCore.Functions.TriggerCallback('vbrp_lspd_apply:server:status', function(status)
        if uiOpen then return end
        status = status or { state = 'error', message = 'Could not check your application status.' }

        uiOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({
            action = 'open',
            fullName = fullName,
            dob = dob,
            discord = discordTag,
            state = status.state,
            message = status.message or '',
            minAge = Config.MinAge,
            minAnswer = Config.MinAnswerLength,
            maxAnswer = Config.MaxAnswerLength,
            position = status.position,
        })
    end)
end)

RegisterNUICallback('closeForm', function(_, cb)
    closeForm()
    cb('ok')
end)

RegisterNUICallback('submitApplication', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp_lspd_apply:server:submit', function(result)
        SendNUIMessage({ action = 'result', success = result and result.success or false, field = result and result.field or nil, message = result and result.message or 'Something went wrong.' })
    end, data)
    cb('ok')
end)

-- ESC also closes and releases NUI focus
CreateThread(function()
    while true do
        Wait(0)
        if uiOpen then
            if IsDisabledControlJustReleased(0, 200) then -- INPUT_FRONTEND_PAUSE (ESC)
                closeForm()
            end
        else
            Wait(250)
        end
    end
end)

CreateThread(function()
    spawnPed()
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if applyPed and DoesEntityExist(applyPed) then
        DeleteEntity(applyPed)
    end
end)
