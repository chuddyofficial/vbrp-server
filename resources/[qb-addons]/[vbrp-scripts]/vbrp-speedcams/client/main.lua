local QBCore = exports['qb-core']:GetCoreObject()

local Cams = {}
local Unit = Config.Unit
local MULT = (Config.Unit == 'kph') and 3.6 or 2.236936
local localCd = {}   -- [camId] = GetGameTimer()
local flashUntil, flashStart = 0, 0

RegisterNetEvent('vbrp-speedcams:client:sync', function(cams, unit)
    Cams = cams or {}
    Unit = unit or Unit
end)

CreateThread(function()
    Wait(3000)
    TriggerServerEvent('vbrp-speedcams:server:requestCams')
end)

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    TriggerServerEvent('vbrp-speedcams:server:requestCams')
end)

-- detection loop: cheap when no camera is near
CreateThread(function()
    while true do
        local wait = 1000
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            local c = GetEntityCoords(veh)
            local nearest = 99999.0
            for id, cam in pairs(Cams) do
                local dx, dy = c.x - cam.x, c.y - cam.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d < nearest then nearest = d end
                if d <= Config.TriggerRadius and math.abs(c.z - cam.z) < 25.0 then
                    local speed = GetEntitySpeed(veh) * MULT
                    local now = GetGameTimer()
                    if speed > cam.limit + Config.Tolerance and (not localCd[id] or now - localCd[id] > 20000) then
                        localCd[id] = now
                        TriggerServerEvent('vbrp-speedcams:server:sample', id, GetVehicleClass(veh), IsVehicleSirenOn(veh))
                    end
                end
            end
            if nearest < 150.0 then wait = 120 elseif nearest < 400.0 then wait = 400 end
        end
        Wait(wait)
    end
end)

-- flash + sound + notification when the server confirmed a fine
RegisterNetEvent('vbrp-speedcams:client:flash', function(speed, limit, unit)
    flashStart = GetGameTimer()
    flashUntil = flashStart + 450
    PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_SoundSet_Michael', true)
    QBCore.Functions.Notify(('Speed camera: %d in a %d'):format(speed, limit), 'error', 6000)
    CreateThread(function()
        while GetGameTimer() < flashUntil do
            local a = math.floor(255 * (1.0 - (GetGameTimer() - flashStart) / 450.0))
            DrawRect(0.5, 0.5, 1.0, 1.0, 255, 255, 255, math.max(0, math.min(255, a)))
            Wait(0)
        end
    end)
end)

-- ---------------------------------------------------------------- police tool
local function openDetail(h, canWaive, unit)
    local opts = {
        { title = ('Plate %s'):format(h.plate), description = ('%s | %d in a %d %s'):format(h.cam_label or '?', h.speed, h.speed_limit, unit), readOnly = true },
        { title = 'Charged', description = h.charged_name or '?', readOnly = true },
        { title = 'Driver', description = h.driver_name or '?', readOnly = true },
        { title = ('Fine $%d'):format(h.fine), description = 'Status: ' .. h.status .. ' | ' .. h.ts, readOnly = true },
    }
    if canWaive and h.status ~= 'waived' then
        opts[#opts + 1] = {
            title = 'Waive fine', description = 'Refunds / cancels this fine (logged)', icon = 'rotate-left',
            onSelect = function()
                local ok = lib.alertDialog({ header = 'Waive fine', content = ('Waive $%d for %s?'):format(h.fine, h.plate), centered = true, cancel = true })
                if ok ~= 'confirm' then return end
                local done, msg = lib.callback.await('vbrp-speedcams:server:waive', false, h.id)
                QBCore.Functions.Notify(done and 'Fine waived' or (msg or 'Failed'), done and 'success' or 'error')
            end,
        }
    end
    lib.registerContext({ id = 'vbrp_speedcam_detail', title = 'Speed camera hit #' .. h.id, menu = 'vbrp_speedcam_hits', options = opts })
    lib.showContext('vbrp_speedcam_detail')
end

RegisterNetEvent('vbrp-speedcams:client:openHits', function()
    local res = lib.callback.await('vbrp-speedcams:server:getHits', false)
    if not res then return QBCore.Functions.Notify('On-duty police only', 'error') end
    local opts = {}
    for _, h in ipairs(res.hits) do
        opts[#opts + 1] = {
            title = ('%s  -  %d in %d'):format(h.plate, h.speed, h.speed_limit),
            description = ('%s | $%d | %s | %s'):format(h.cam_label or '?', h.fine, h.status, h.ts),
            icon = 'camera',
            onSelect = function() openDetail(h, res.canWaive, res.unit) end,
        }
    end
    if #opts == 0 then opts[1] = { title = 'No recent hits nearby', readOnly = true } end
    lib.registerContext({ id = 'vbrp_speedcam_hits', title = 'Speed camera hits (nearby)', options = opts })
    lib.showContext('vbrp_speedcam_hits')
end)

-- ---------------------------------------------------------------- staff list
RegisterNetEvent('vbrp-speedcams:client:adminList', function(list)
    local opts = {}
    for _, c in ipairs(list) do
        opts[#opts + 1] = {
            title = ('#%d  %s (%d)'):format(c.id, c.label, c.limit),
            description = 'Click to set waypoint, or remove',
            icon = 'camera',
            onSelect = function()
                lib.registerContext({
                    id = 'vbrp_speedcam_adm', title = c.label, menu = 'vbrp_speedcam_list',
                    options = {
                        { title = 'Set waypoint', icon = 'location-dot', onSelect = function() SetNewWaypoint(c.x, c.y) end },
                        { title = 'Remove camera', icon = 'trash', onSelect = function()
                            TriggerServerEvent('vbrp-speedcams:server:adminRemove', c.id)
                        end },
                    },
                })
                lib.showContext('vbrp_speedcam_adm')
            end,
        }
    end
    if #opts == 0 then opts[1] = { title = 'No cameras', readOnly = true } end
    lib.registerContext({ id = 'vbrp_speedcam_list', title = 'Speed cameras', options = opts })
    lib.showContext('vbrp_speedcam_list')
end)
