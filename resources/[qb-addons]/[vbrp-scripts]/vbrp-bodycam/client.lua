local worn, on = false, false

local function snd(kind)
    local s = Config.Sounds[kind]
    if s then PlaySoundFrontend(-1, s.name, s.set, true) end
end

local function clickAnim()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return end
    local a = Config.Anim
    RequestAnimDict(a.dict)
    local t = GetGameTimer() + 1000
    while not HasAnimDictLoaded(a.dict) and GetGameTimer() < t do Wait(10) end
    if HasAnimDictLoaded(a.dict) then
        TaskPlayAnim(ped, a.dict, a.clip, 6.0, -6.0, a.ms, 48, 0.0, false, false, false)
    end
end

RegisterNetEvent('vbrp-bodycam:client:state', function(w, o, changed)
    worn, on = w, o
    if changed then
        clickAnim()
        snd(changed)
        local msg = ({ wear = 'Body camera put on (off).', remove = 'Body camera taken off.', on = 'Body camera ON, recording.', off = 'Body camera OFF.' })[changed]
        if msg then lib.notify({ type = (changed == 'on' or changed == 'wear') and 'success' or 'inform', description = msg }) end
    end
end)

RegisterNetEvent('vbrp-bodycam:client:menu', function(w, o)
    worn, on = w, o
    local options = {}
    if not worn then
        options[#options + 1] = { title = 'Put on', icon = 'shirt', description = 'Clip it to your uniform', onSelect = function() TriggerServerEvent('vbrp-bodycam:server:set', 'wear') end }
    else
        if not on then
            options[#options + 1] = { title = 'Turn on', icon = 'circle-dot', description = 'Start recording; the MDT can see you', onSelect = function() TriggerServerEvent('vbrp-bodycam:server:set', 'on') end }
        else
            options[#options + 1] = { title = 'Turn off', icon = 'power-off', description = 'Stop recording', onSelect = function() TriggerServerEvent('vbrp-bodycam:server:set', 'off') end }
        end
        options[#options + 1] = { title = 'Take off', icon = 'hand', description = 'Remove it from your uniform', onSelect = function() TriggerServerEvent('vbrp-bodycam:server:set', 'remove') end }
    end
    lib.registerContext({
        id = 'vbrp_bodycam_menu',
        title = ('Body camera  -  %s'):format(not worn and 'not worn' or (on and 'ON' or 'worn, off')),
        options = options,
    })
    lib.showContext('vbrp_bodycam_menu')
end)

-- small REC light while the camera is on
CreateThread(function()
    if not Config.ShowIndicator then return end
    while true do
        if on and worn then
            SetTextFont(4); SetTextScale(0.0, 0.34); SetTextColour(255, 59, 79, 230); SetTextOutline()
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName('~r~●~s~ REC')
            EndTextCommandDisplayText(0.012, 0.012)
            Wait(0)
        else
            Wait(500)
        end
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() worn, on = false, false end)
