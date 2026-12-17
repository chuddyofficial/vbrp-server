local open = false

local function setOpen(state)
    open = state
    SetNuiFocus(state, state)
    SendNUIMessage({ action = state and 'show' or 'hide' })
end

RegisterNetEvent('vbrp-rewards:client:open', function()
    if open then return end
    TriggerServerEvent('vbrp-rewards:server:request')
    setOpen(true)
end)

RegisterNetEvent('vbrp-rewards:client:state', function(data)
    SendNUIMessage({ action = 'state', data = data })
end)

RegisterNetEvent('vbrp-rewards:client:popup', function()
    TriggerEvent('QBCore:Notify', 'A daily reward is waiting. Type /rewards to claim it.', 'primary', 8000)
end)

RegisterNUICallback('close', function(_, cb) setOpen(false) cb('ok') end)
RegisterNUICallback('claimDaily', function(_, cb) TriggerServerEvent('vbrp-rewards:server:claimDaily') cb('ok') end)
RegisterNUICallback('claimMilestone', function(d, cb)
    TriggerServerEvent('vbrp-rewards:server:claimMilestone', d and d.hours)
    cb('ok')
end)

-- coarse activity ping: any control input in the last window -> tell the server (rate limited server side)
CreateThread(function()
    local interval = (Config.InputReportSeconds or 120) * 1000
    while true do
        Wait(1000)
        local t = GetGameTimer()
        local input = false
        local deadline = t + interval
        while GetGameTimer() < deadline do
            Wait(250)
            if IsControlPressed(0, 32) or IsControlPressed(0, 33) or IsControlPressed(0, 34) or IsControlPressed(0, 35)
                or IsControlPressed(0, 24) or IsControlPressed(0, 25) or GetEntitySpeed(PlayerPedId()) > 0.5 then
                input = true
            end
        end
        if input then TriggerServerEvent('vbrp-rewards:server:input') end
    end
end)
