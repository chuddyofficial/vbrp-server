local QBCore = exports['qb-core']:GetCoreObject()
local open = false
local pedEntity = nil

local function close()
    if not open then return end
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openShop()
    if open then return end

    QBCore.Functions.TriggerCallback('vbrp-pawnshop:server:getInventory', function(items)
        if not items then
            QBCore.Functions.Notify('Unable to load pawn shop.', 'error')
            return
        end

        open = true
        SetNuiFocus(true, true)
        SendNUIMessage({
            action = 'open',
            shop   = Config.Shop,
            items  = items,
        })
    end)
end

-- ----------------------------------------------------------------------------
--  Ped + target
-- ----------------------------------------------------------------------------
CreateThread(function()
    local model = joaat(Config.Ped.model)
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(25) end

    local c = Config.Ped.coords
    pedEntity = CreatePed(0, model, c.x, c.y, c.z - 1.0, c.w, false, false)
    SetEntityInvincible(pedEntity, true)
    FreezeEntityPosition(pedEntity, true)
    SetBlockingOfNonTemporaryEvents(pedEntity, true)
    TaskStartScenarioInPlace(pedEntity, Config.Ped.scenario, 0, true)
    SetModelAsNoLongerNeeded(model)

    exports['ox_target']:AddTargetEntity(pedEntity, {
        options = {{
            type  = 'client',
            event = 'vbrp-pawnshop:client:open',
            icon  = Config.Target.icon,
            label = Config.Target.label,
        }},
        distance = Config.Target.distance,
    })
end)

RegisterNetEvent('vbrp-pawnshop:client:open', openShop)

-- ----------------------------------------------------------------------------
--  NUI callbacks (must match app.js fetch paths)
-- ----------------------------------------------------------------------------
RegisterNUICallback('close', function(_, cb)
    close()
    cb({ ok = true })
end)

RegisterNUICallback('refresh', function(_, cb)
    QBCore.Functions.TriggerCallback('vbrp-pawnshop:server:getInventory', function(items)
        cb({ ok = true, items = items or {} })
    end)
end)

RegisterNUICallback('sell', function(data, cb)
    local item   = tostring(data.item or '')
    local amount = math.floor(tonumber(data.amount) or 0)

    QBCore.Functions.TriggerCallback('vbrp-pawnshop:server:sellItem', function(result)
        cb(result or { ok = false, message = 'Transaction failed.' })
    end, item, amount)
end)

RegisterNUICallback('sellAll', function(_, cb)
    QBCore.Functions.TriggerCallback('vbrp-pawnshop:server:sellAll', function(result)
        cb(result or { ok = false, message = 'Transaction failed.' })
    end)
end)

-- ----------------------------------------------------------------------------
--  ESC while open
-- ----------------------------------------------------------------------------
CreateThread(function()
    while true do
        if open then
            DisableControlAction(0, 322, true) -- ESC
            if IsDisabledControlJustPressed(0, 322) then
                close()
            end
            Wait(0)
        else
            Wait(400)
        end
    end
end)

-- ----------------------------------------------------------------------------
--  Cleanup
-- ----------------------------------------------------------------------------
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if open then
        SetNuiFocus(false, false)
    end
    if pedEntity and DoesEntityExist(pedEntity) then
        DeleteEntity(pedEntity)
    end
end)
