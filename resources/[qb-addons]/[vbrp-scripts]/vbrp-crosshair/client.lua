local settings = nil
local open = false
local previewUntil = 0
local shown = false
local hideWeapons = {}
for _, n in ipairs(Config.HideForWeapons) do hideWeapons[joaat(n)] = true end

local KVP = 'vbrp:crosshair'

local function merge(base, over)
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    if type(over) == 'table' then for k, v in pairs(over) do if base[k] ~= nil then out[k] = v end end end
    return out
end

local function load()
    local raw = GetResourceKvpString(KVP)
    local ok, dec = pcall(json.decode, raw or '')
    settings = merge(Config.Default, ok and dec or nil)
    settings.show = settings.show or Config.DefaultShow
end

local function save()
    SetResourceKvp(KVP, json.encode(settings))
end

local function push(visible)
    SendNUIMessage({ action = 'apply', settings = settings, visible = visible == true })
end

CreateThread(function()
    Wait(500)
    load()
end)

-- ---------------------------------------------------------------- editor
local function closeEditor()
    if not open then return end
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'editor', on = false })
end

local function openEditor()
    if open then return end
    open = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'editor', on = true, settings = settings, defaults = Config.Default })
end

RegisterCommand(Config.Command, function(_, args)
    local a = args[1] and args[1]:lower()
    if a == 'off' or a == 'on' then
        if not settings then load() end
        settings.enabled = (a == 'on'); save()
        previewUntil = GetGameTimer() + (settings.enabled and 3000 or 0)   -- show it for 3 s so you can see it came back
        shown = false
        if not settings.enabled then push(false) end
        TriggerEvent('QBCore:Notify', settings.enabled and 'Crosshair ON' or 'Crosshair OFF', settings.enabled and 'success' or 'primary')
        return
    end
    if open then closeEditor() else openEditor() end
end, false)
if Config.DefaultKey ~= '' then RegisterKeyMapping(Config.Command, 'Crosshair editor', 'keyboard', Config.DefaultKey) end

RegisterNUICallback('save', function(data, cb)
    if type(data) == 'table' then
        local s = merge(Config.Default, data)
        local function num(v, lo, hi, d) v = tonumber(v) or d; return math.max(lo, math.min(hi, v)) end
        s.size = num(s.size, 2, 60, 12); s.thickness = num(s.thickness, 1, 10, 2); s.gap = num(s.gap, 0, 40, 5)
        s.opacity = num(s.opacity, 10, 100, 100); s.outlineThickness = num(s.outlineThickness, 0, 4, 1)
        s.enabled = s.enabled ~= false; s.outline = s.outline == true; s.dot = s.dot == true
        if type(s.color) ~= 'string' or not s.color:match('^#%x%x%x%x%x%x$') then s.color = Config.Default.color end
        local styles = { cross = true, tee = true, dot = true, circle = true, circledot = true, chevron = true, x = true }
        if not styles[s.style] then s.style = 'cross' end
        if s.show ~= 'aim' and s.show ~= 'armed' and s.show ~= 'always' then s.show = 'aim' end
        settings = s
        save()
    end
    cb({ ok = true })
end)

RegisterNUICallback('close', function(_, cb) closeEditor(); cb({ ok = true }) end)

-- ---------------------------------------------------------------- showing it
CreateThread(function()
    while true do
        Wait(settings and 0 or 500)
        if not settings then goto continue end
        do
            local ped = PlayerPedId()
            local want = false
            if settings.enabled and not open and not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false) then
                local _, weapon = GetCurrentPedWeapon(ped, true)
                local group = GetWeapontypeGroup(weapon)
                local armed = weapon ~= `WEAPON_UNARMED` and not Config.HideForGroups[group] and not hideWeapons[weapon]
                if settings.show == 'always' then want = armed or true
                elseif settings.show == 'armed' then want = armed
                else want = armed and (IsPlayerFreeAiming(PlayerId()) or IsControlPressed(0, 25)) end
                if hideWeapons[weapon] or Config.HideForGroups[group] then want = false end
            end
            if settings.enabled and GetGameTimer() < previewUntil then want = true end
            if want then HideHudComponentThisFrame(14) end
            if want ~= shown then shown = want; push(want) end
            if not want then Wait(60) end
        end
        ::continue::
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)