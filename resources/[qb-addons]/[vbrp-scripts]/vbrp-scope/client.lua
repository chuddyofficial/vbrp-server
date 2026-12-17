local custom = {}
for name, cfg in pairs(Config.Custom) do custom[joaat(name)] = cfg end
local vanilla = {}
for name, comp in pairs(Config.VanillaScopes) do vanilla[joaat(name)] = joaat(comp) end

local cam, scoped, zoomIdx, curCfg = nil, false, 1, nil
local breath, lastTick, idle = 1.0, 0, 0.0

local function nui(data) SendNUIMessage(data) end

local function stopScope()
    if not scoped then return end
    scoped = false
    if cam then
        RenderScriptCams(false, false, 0, true, false)
        DestroyCam(cam, false)
        cam = nil
    end
    nui({ action = 'hide' })
end

local function startScope(cfg)
    scoped, curCfg, zoomIdx, breath = true, cfg, cfg.start or 1, 1.0
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, false)
    nui({ action = 'show', label = cfg.label or 'SCOPE' })
    lastTick = GetGameTimer()
end

local function currentCustom(ped)
    local _, w = GetCurrentPedWeapon(ped, true)
    return custom[w], w
end

-- scope loop: only runs while aiming with a custom-scope weapon
local function scopeFrame(ped)
    local now = GetGameTimer()
    local dt = (now - lastTick) / 1000.0
    lastTick = now
    local zooms = curCfg.zooms
    local zoom = zooms[zoomIdx] or 4.0

    -- scroll changes zoom; the weapon wheel is blocked while scoped
    DisableControlAction(0, 14, true); DisableControlAction(0, 15, true)
    DisableControlAction(0, 99, true); DisableControlAction(0, 100, true)
    if IsDisabledControlJustPressed(0, 241) or IsControlJustPressed(0, 241) then zoomIdx = math.min(#zooms, zoomIdx + 1) end
    if IsDisabledControlJustPressed(0, 242) or IsControlJustPressed(0, 242) then zoomIdx = math.max(1, zoomIdx - 1) end
    zoom = zooms[zoomIdx] or zoom

    -- steadier turning the more you zoom
    DisableControlAction(0, 1, true); DisableControlAction(0, 2, true)
    local dx, dy = GetDisabledControlNormal(0, 1), GetDisabledControlNormal(0, 2)
    SetGameplayCamRelativeHeading(GetGameplayCamRelativeHeading() - dx * Config.LookSens * (8.0 / zoom) * 0.5)
    SetGameplayCamRelativePitch(GetGameplayCamRelativePitch() - dy * Config.LookSens * (8.0 / zoom) * 0.5, 1.0)

    -- breath hold with SHIFT
    local holding = IsControlPressed(0, 21) and breath > 0.02
    if holding then breath = math.max(0.0, breath - dt / Config.BreathSeconds)
    else breath = math.min(1.0, breath + dt / Config.BreathRecharge) end
    -- drift: small by default, fades while you stay still, less when crouched, none while holding breath (SHIFT)
    if math.abs(dx) + math.abs(dy) > 0.02 then idle = 0.0 else idle = idle + dt end
    local settle = 1.0 - Config.SettleAmount * math.min(1.0, idle / Config.SettleSeconds)
    local stance = IsPedDucking(ped) and Config.CrouchFactor or ((GetEntitySpeed(ped) > 0.5) and Config.MoveFactor or 1.0)
    local swayAmp = holding and Config.HoldSway or (Config.Sway * settle * stance * (zoom / 4.0))
    local t = now / 1000.0
    local sx = math.sin(t * 1.7) * swayAmp * 0.5 + math.sin(t * 0.63) * swayAmp * 0.5
    local sz = math.cos(t * 1.3) * swayAmp * 0.5 + math.sin(t * 0.81) * swayAmp * 0.4

    -- camera at the eyes, looking where the gameplay camera looks
    local rot = GetGameplayCamRot(2)
    local head = GetPedBoneCoords(ped, Config.HeadBone, 0.0, 0.0, 0.0)
    local fwd = vector3(-math.sin(math.rad(rot.z)) * math.cos(math.rad(rot.x)), math.cos(math.rad(rot.z)) * math.cos(math.rad(rot.x)), math.sin(math.rad(rot.x)))
    local pos = head + fwd * 0.18
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamRot(cam, rot.x + sx, rot.y, rot.z + sz, 2)
    SetCamFov(cam, Config.BaseFov / zoom)

    HideHudComponentThisFrame(14)  -- the normal reticle
    HideHudComponentThisFrame(2)
    nui({ action = 'update', zoom = zoom, breath = breath, holding = holding })
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local cfg = currentCustom(ped)
        if cfg and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) and IsControlPressed(0, 25) then
            if not scoped then startScope(cfg) end
            scopeFrame(ped)
            Wait(0)
        else
            if scoped then stopScope() end
            Wait(cfg and 80 or 300)
        end
    end
end)

-- vanilla snipers: keep their default scope on
CreateThread(function()
    if not Config.EnsureVanillaScopes then return end
    local lastWeapon = 0
    while true do
        Wait(1000)
        local ped = PlayerPedId()
        local _, w = GetCurrentPedWeapon(ped, true)
        if w ~= lastWeapon then
            lastWeapon = w
            local comp = vanilla[w]
            if comp and not HasPedGotWeaponComponent(ped, w, comp) then
                pcall(GiveWeaponComponentToPed, ped, w, comp)
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then stopScope() end
end)