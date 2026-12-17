local QBCore = exports['qb-core']:GetCoreObject()
local open = false

local function close()
    if not open then return end
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({action='close'})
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
        SendNUIMessage({action='open', shop=Config.Shop, items=items})
    end)
end

CreateThread(function()
    local model = joaat(Config.Ped.model)
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(25) end
    local c = Config.Ped.coords
    local ped = CreatePed(0, model, c.x, c.y, c.z-1.0, c.w, false, false)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    TaskStartScenarioInPlace(ped, Config.Ped.scenario, 0, true)

    exports['ox_target']:AddTargetEntity(ped, {
        options = {{
            type='client',
            event='vbrp-pawnshop:client:open',
            icon=Config.Target.icon,
            label=Config.Target.label
        }},
        distance=Config.Target.distance
    })
end)

RegisterNetEvent('vbrp-pawnshop:client:open', openShop)

RegisterNUICallback('close', function(_, cb) close(); cb({ok=true}) end)

RegisterNUICallback('refresh', function(_, cb)
    QBCore.Functions.TriggerCallback('vbrp-pawnshop:server:getInventory', function(items)
        cb({ok=true, items=items or {}})
    end)
end)

RegisterNUICallback('sell', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-pawnshop:server:sellItem',
        function(result) cb(result or {ok=false,message='Transaction failed.'}) end,
        tostring(data.item or ''), tonumber(data.amount) or 0)
end)

RegisterNUICallback('sellAll', function(_, cb)
    QBCore.Functions.TriggerCallback('vbrp-pawnshop:server:sellAll',
        function(result) cb(result or {ok=false,message='Transaction failed.'}) end)
end)

RegisterNUICallback('escape', function(_, cb) close(); cb({ok=true}) end)

CreateThread(function()
    while true do
        if open then
            DisableControlAction(0, 322, true)
            if IsDisabledControlJustPressed(0, 322) then close() end
            Wait(0)
        else Wait(500) end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then SetNuiFocus(false, false) end
end)
