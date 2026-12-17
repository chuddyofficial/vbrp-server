local isOpen = false
local lastBanner = nil -- { x, y, expires }

local RPC = {
    list = true, going = true, remind = true, save = true, cancel = true, lists = true,
    export = true, giveaway = true, snapshot = true, reward = true,
}

local function openUI()
    if isOpen then return end
    local data = lib.callback.await('vbrp-events:list', false)
    if not data then return end
    isOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ a = 'open', data = data })
end

local function closeUI()
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ a = 'close' })
end

RegisterCommand(Config.Command, openUI, false)

RegisterNUICallback('close', function(_, cb) closeUI() cb(1) end)

RegisterNUICallback('rpc', function(d, cb)
    if type(d) ~= 'table' or not RPC[d.name] then return cb({}) end
    local args = d.args or {}
    local a, b = lib.callback.await('vbrp-events:' .. d.name, false, table.unpack(args, 1, 5))
    cb({ ok = a, res = b, raw = a })
end)

RegisterNUICallback('here', function(_, cb)
    local c = GetEntityCoords(PlayerPedId())
    local s = GetStreetNameFromHashKey((GetStreetNameAtCoord(c.x, c.y, c.z)))
    cb({ x = c.x + 0.0, y = c.y + 0.0, z = c.z + 0.0, street = s or '' })
end)

RegisterNUICallback('fromWaypoint', function(_, cb)
    local blip = GetFirstBlipInfoId(8)
    if not DoesBlipExist(blip) then return cb({ ok = false }) end
    local c = GetBlipInfoIdCoord(blip)
    local found, z = GetGroundZFor_3dCoord(c.x, c.y, 1000.0, false)
    local s = GetStreetNameFromHashKey((GetStreetNameAtCoord(c.x, c.y, z or 30.0)))
    cb({ ok = true, x = c.x + 0.0, y = c.y + 0.0, z = (found and z or 30.0) + 0.0, street = s or '' })
end)

RegisterNUICallback('waypoint', function(d, cb)
    if d and tonumber(d.x) and tonumber(d.y) then
        SetNewWaypoint(tonumber(d.x) + 0.0, tonumber(d.y) + 0.0)
        lib.notify({ title = 'Events', description = 'Waypoint set.', type = 'success' })
    end
    cb(1)
end)

RegisterNetEvent('vbrp-events:banner', function(b)
    if type(b) ~= 'table' then return end
    if b.x and b.y then
        lastBanner = { x = b.x, y = b.y, expires = GetGameTimer() + 5 * 60000 }
    end
    SendNUIMessage({ a = 'banner', b = b, key = Config.WaypointKey, secs = Config.BannerSeconds })
end)

RegisterCommand('vbrp_events_wp', function()
    if lastBanner and GetGameTimer() < lastBanner.expires then
        SetNewWaypoint(lastBanner.x + 0.0, lastBanner.y + 0.0)
        lib.notify({ title = 'Events', description = 'Waypoint set to the event.', type = 'success' })
        SendNUIMessage({ a = 'bannerHide' })
    end
end, false)
RegisterKeyMapping('vbrp_events_wp', 'Events: set waypoint to announced event', 'keyboard', Config.WaypointKey)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end
end)
