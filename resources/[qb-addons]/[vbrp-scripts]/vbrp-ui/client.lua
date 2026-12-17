-- vbrp-ui: always-on, non-focus toast notifications.
local VALID = { success = true, error = true, info = true, level = true, reward = true }

local function Toast(kind, title, msg, ms)
    if type(kind) ~= 'string' or not VALID[kind] then kind = 'info' end
    if type(title) ~= 'string' then title = tostring(title or '') end
    if msg ~= nil and type(msg) ~= 'string' then msg = tostring(msg) end
    if type(ms) ~= 'number' or ms ~= ms or ms <= 0 then ms = nil end
    SendNUIMessage({ type = 'toast', data = { kind = kind, title = title:sub(1, 120), msg = msg and msg:sub(1, 300) or '', ms = ms } })
end

RegisterNetEvent('vbrp:client:toast', function(kind, title, msg, ms)
    Toast(kind, title, msg, ms)
end)

exports('Toast', Toast)

-- toast page never takes focus; make sure on (re)start
CreateThread(function()
    SetNuiFocus(false, false)
end)
