-- vbrp-picker: a transparent card menu. Another resource opens it with
--   exports['vbrp-picker']:Open({
--       title = 'Choose your apartment', subtitle = 'optional line',
--       canCancel = true,                       -- false = they must pick (Esc does nothing)
--       event = 'my-resource:client:picked',    -- local client event fired with (optionId, args)
--       cancelEvent = 'my-resource:client:cancelled',   -- optional
--       args = { anything = 'passed back' },
--       options = { { id = 'a', label = 'Name', desc = 'Short text', tag = 'small chip', icon = 'building' }, ... },
--   })
-- icon is one of: building, bike, key, home, star (anything else falls back to a Font Awesome class such as "fas fa-car").

local isOpen = false
local current = nil

local function close()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function open(cfg)
    if isOpen or type(cfg) ~= 'table' or type(cfg.options) ~= 'table' or #cfg.options == 0 then return false end
    current = cfg
    isOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'open',
        data = {
            title = cfg.title or 'Choose',
            subtitle = cfg.subtitle,
            canCancel = cfg.canCancel ~= false,
            options = cfg.options,
        },
    })
    return true
end

RegisterNUICallback('select', function(data, cb)
    cb('ok')
    local cfg = current
    local id = data and data.id
    close()
    current = nil
    if cfg and cfg.event and id ~= nil then TriggerEvent(cfg.event, id, cfg.args) end
end)

RegisterNUICallback('cancel', function(_, cb)
    cb('ok')
    local cfg = current
    if cfg and cfg.canCancel == false then return end
    close()
    current = nil
    if cfg and cfg.cancelEvent then TriggerEvent(cfg.cancelEvent, cfg.args) end
end)

exports('Open', open)
exports('Close', function() close() current = nil end)
exports('IsOpen', function() return isOpen end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end
end)
