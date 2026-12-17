-- vbrp-news / client/menu.lua  (NEWS-MENU worker)
-- Opens and drives the media team control center NUI.
-- Command: /newsmenu   Key: F10 (rebindable in Settings > Key Bindings > FiveM)
-- NUI -> Lua callbacks:  menu_close, menu_call {name, args}
-- Lua -> NUI messages:   menu:open {data}, menu:close, menu:force (server says access lost)

local menuOpen = false

local function closeMenu()
    if not menuOpen then
        SetNuiFocus(false, false)
        return
    end
    menuOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'menu:close' })
end

local function openMenu()
    if menuOpen then return end
    if IsNuiFocused and IsNuiFocused() then return end
    local res = lib.callback.await('vbrp-news:menu:open', false)
    if not res or not res.ok then
        lib.notify({ title = 'News', description = (res and res.err) or 'Media team only.', type = 'error' })
        return
    end
    menuOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'menu:open', data = res.data })

    -- watchdog: close on death, losing access, or being cuffed/ragdolled out of it
    CreateThread(function()
        local tick = 0
        while menuOpen do
            Wait(500)
            if IsEntityDead(PlayerPedId()) then closeMenu() break end
            tick = tick + 1
            if tick % 6 == 0 then
                local ok = lib.callback.await('vbrp-news:menu:access', false)
                if not ok then closeMenu() break end
            end
        end
    end)
end

RegisterCommand('newsmenu', function() openMenu() end, false)
RegisterKeyMapping('newsmenu', 'News: open media team menu', 'keyboard', 'F10')

RegisterNUICallback('menu_close', function(_, cb)
    closeMenu()
    cb('ok')
end)

RegisterNUICallback('menu_call', function(data, cb)
    if not menuOpen or type(data) ~= 'table' or type(data.name) ~= 'string' then
        cb({ ok = false, err = 'Menu closed.' })
        return
    end
    local res = lib.callback.await('vbrp-news:menu:call', false, data.name, data.args or {})
    if res and res.denied then
        closeMenu()
    end
    cb(res or { ok = false, err = 'No response from server.' })
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function()
    if not menuOpen then return end
    SetTimeout(500, function()
        if menuOpen and not lib.callback.await('vbrp-news:menu:access', false) then closeMenu() end
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then
        SetNuiFocus(false, false)
    end
end)
