-- Doing the work: cosmetic catalogue and live preview, performing a paid order line by line.
local QBCore = exports['qb-core']:GetCoreObject()

local WHEEL_TYPES = {
    { 0, 'Sport' }, { 1, 'Muscle' }, { 2, 'Lowrider' }, { 3, 'SUV' }, { 4, 'Off-road' }, { 5, 'Tuner' }, { 6, 'Motorcycle' },
    { 7, 'High end' }, { 8, "Benny's original" }, { 9, "Benny's bespoke" }, { 10, 'Open wheel' }, { 11, 'Street' }, { 12, 'Track' },
}
local TINTS = { { 0, 'None' }, { 1, 'Pure black' }, { 2, 'Dark smoke' }, { 3, 'Light smoke' }, { 4, 'Stock' }, { 5, 'Limo' }, { 6, 'Green' } }
local PLATES = { { 0, 'Blue on white 1' }, { 1, 'Yellow on black' }, { 2, 'Yellow on blue' }, { 3, 'Blue on white 2' }, { 4, 'Blue on white 3' }, { 5, 'Yankton' } }
local XENON = { { -1, 'Default' }, { 0, 'White' }, { 1, 'Blue' }, { 2, 'Electric blue' }, { 3, 'Mint green' }, { 4, 'Lime green' }, { 5, 'Yellow' }, { 6, 'Golden shower' },
    { 7, 'Orange' }, { 8, 'Red' }, { 9, 'Pony pink' }, { 10, 'Hot pink' }, { 11, 'Purple' }, { 12, 'Blacklight' } }
local COLORS = {
    { 0, 'Metallic black' }, { 1, 'Graphite' }, { 4, 'Silver' }, { 5, 'Blue silver' }, { 6, 'Steel grey' }, { 27, 'Red' }, { 28, 'Torino red' }, { 29, 'Formula red' },
    { 30, 'Lava red' }, { 35, 'Candy red' }, { 38, 'Orange' }, { 36, 'Sunrise orange' }, { 88, 'Taxi yellow' }, { 89, 'Race yellow' }, { 49, 'Dark green' },
    { 50, 'Racing green' }, { 53, 'Lime green' }, { 54, 'Sea green' }, { 62, 'Dark blue' }, { 64, 'Midnight blue' }, { 70, 'Bright blue' }, { 73, 'Racing blue' },
    { 74, 'Light blue' }, { 135, 'Hot pink' }, { 137, 'Pink' }, { 145, 'Purple' }, { 142, 'Midnight purple' }, { 111, 'White' }, { 112, 'Frost white' },
    { 120, 'Chrome' }, { 12, 'Matte black' }, { 13, 'Matte grey' }, { 15, 'Matte light grey' }, { 39, 'Matte red' }, { 83, 'Matte blue' }, { 128, 'Matte green' },
    { 131, 'Matte white' }, { 158, 'Pure gold' }, { 159, 'Brushed gold' },
}
local SLOT_NAMES = {
    [0] = 'Spoiler', [1] = 'Front bumper', [2] = 'Rear bumper', [3] = 'Side skirt', [4] = 'Exhaust', [5] = 'Roll cage', [6] = 'Grille', [7] = 'Hood', [8] = 'Left fender',
    [9] = 'Right fender', [10] = 'Roof', [14] = 'Horn', [23] = 'Front wheels', [24] = 'Rear wheels', [25] = 'Plate holder', [26] = 'Vanity plate', [27] = 'Trim',
    [28] = 'Ornaments', [29] = 'Dashboard', [30] = 'Dial', [31] = 'Door speaker', [32] = 'Seats', [33] = 'Steering wheel', [34] = 'Shifter', [35] = 'Plaque',
    [36] = 'Speakers', [37] = 'Trunk', [38] = 'Hydraulics', [39] = 'Engine block', [40] = 'Air filter', [41] = 'Struts', [42] = 'Arch cover', [43] = 'Aerials',
    [44] = 'Trim 2', [45] = 'Tank', [46] = 'Window', [48] = 'Livery',
}
local SKIP = { [11] = true, [12] = true, [13] = true, [15] = true, [16] = true, [17] = true, [18] = true, [19] = true, [20] = true, [21] = true, [22] = true, [47] = true, [49] = true }

local function label(txt, fallback)
    if not txt or txt == '' then return fallback end
    local l = GetLabelText(txt)
    if not l or l == 'NULL' then return fallback end
    return l
end

-- ---------------------------------------------------------------------------
--  applying one cosmetic change to a vehicle (used by preview and by the real work)
-- ---------------------------------------------------------------------------
local function applyCosmetic(veh, kind, v)
    SetVehicleModKit(veh, 0)
    if kind == 'mod' then
        if v.type == 14 then SetVehicleMod(veh, 14, v.index, false) return end
        SetVehicleMod(veh, v.type, v.index, false)
        if v.type == 48 then SetVehicleLivery(veh, v.index) end
    elseif kind == 'color1' then
        local _, sec = GetVehicleColours(veh)
        ClearVehicleCustomPrimaryColour(veh)
        SetVehicleColours(veh, v, sec)
    elseif kind == 'color2' then
        local pri = GetVehicleColours(veh)
        ClearVehicleCustomSecondaryColour(veh)
        SetVehicleColours(veh, pri, v)
    elseif kind == 'pearl' then
        local _, wheel = GetVehicleExtraColours(veh)
        SetVehicleExtraColours(veh, v, wheel)
    elseif kind == 'wheelcolor' then
        local pearl = GetVehicleExtraColours(veh)
        SetVehicleExtraColours(veh, pearl, v)
    elseif kind == 'wheeltype' then
        local f, r = GetVehicleMod(veh, 23), GetVehicleMod(veh, 24)
        SetVehicleWheelType(veh, v)
        SetVehicleMod(veh, 23, f, false)
        if GetNumVehicleMods(veh, 24) > 0 then SetVehicleMod(veh, 24, r, false) end
    elseif kind == 'tint' then
        SetVehicleWindowTint(veh, v)
    elseif kind == 'plate' then
        SetVehicleNumberPlateTextIndex(veh, v)
    elseif kind == 'livery' then
        SetVehicleMod(veh, 48, v, false)
        SetVehicleLivery(veh, v)
    elseif kind == 'extra' then
        if DoesExtraExist(veh, v.id) then SetVehicleExtra(veh, v.id, not v.on) end
    elseif kind == 'neon' then
        for i = 0, 3 do SetVehicleNeonLightEnabled(veh, i, v.on == true) end
        if v.on then SetVehicleNeonLightsColour(veh, v.r, v.g, v.b) end
    elseif kind == 'xenon' then
        ToggleVehicleMod(veh, 22, v.on == true)
        SetVehicleXenonLightsColor(veh, v.color)
    end
end

-- ---------------------------------------------------------------------------
--  catalogue of what the vehicle can take
-- ---------------------------------------------------------------------------
RegisterNUICallback('catalog', function(_, cb)
    local veh = VM.vehicle and VM.vehicle.entity
    if not veh or not DoesEntityExist(veh) then return cb({ ok = false }) end
    SetVehicleModKit(veh, 0)
    local mods = {}
    for t = 0, 48 do
        if not SKIP[t] then
            local n = GetNumVehicleMods(veh, t)
            if n and n > 0 then
                local options = { { index = -1, label = 'Stock' } }
                for i = 0, n - 1 do
                    local txt = label(GetModTextLabel(veh, t, i), nil)
                    options[#options + 1] = { index = i, label = txt or ('Option ' .. (i + 1)) }
                end
                mods[#mods + 1] = { type = t, label = SLOT_NAMES[t] or label(GetModSlotName(veh, t), 'Slot ' .. t), current = GetVehicleMod(veh, t), options = options }
            end
        end
    end
    local extras = {}
    for id = 0, 20 do
        if DoesExtraExist(veh, id) then extras[#extras + 1] = { id = id, on = IsVehicleExtraTurnedOn(veh, id) } end
    end
    local pri, sec = GetVehicleColours(veh)
    local pearl, wheel = GetVehicleExtraColours(veh)
    local neonOn = IsVehicleNeonLightEnabled(veh, 0) or IsVehicleNeonLightEnabled(veh, 1)
    local nr, ng, nb = GetVehicleNeonLightsColour(veh)
    local liveries = GetVehicleLiveryCount(veh)
    local opt = function(list) local o = {} for _, e in ipairs(list) do o[#o + 1] = { value = e[1], label = e[2] } end return o end
    cb({
        ok = true, mods = mods, extras = extras, liveries = liveries and liveries > 0 and liveries or 0,
        colors = opt(COLORS), wheelTypes = opt(WHEEL_TYPES), tints = opt(TINTS), plates = opt(PLATES), xenonColors = opt(XENON),
        current = { color1 = pri, color2 = sec, pearl = pearl, wheelcolor = wheel, wheeltype = GetVehicleWheelType(veh), tint = GetVehicleWindowTint(veh),
            plate = GetVehicleNumberPlateTextIndex(veh), livery = GetVehicleLivery(veh), neon = { on = neonOn, r = nr, g = ng, b = nb },
            xenon = { on = IsToggleModOn(veh, 22), color = GetVehicleXenonLightsColor(veh) } },
    })
end)

-- live preview: shown on the car, reverted when the tablet closes or the quote is sent
RegisterNUICallback('preview', function(data, cb)
    local veh = VM.vehicle and VM.vehicle.entity
    if veh and DoesEntityExist(veh) and type(data) == 'table' and type(data.kind) == 'string' then
        pcall(applyCosmetic, veh, data.kind, data.value)
    end
    cb({})
end)

RegisterNUICallback('previewReset', function(_, cb)
    local veh = VM.vehicle and VM.vehicle.entity
    if veh and DoesEntityExist(veh) and VM.snapshot then
        pcall(function() lib.setVehicleProperties(veh, VM.snapshot) end)
    end
    cb({})
end)

-- ---------------------------------------------------------------------------
--  effects of a finished line on the real vehicle
-- ---------------------------------------------------------------------------
local function applyEffect(veh, e)
    SetVehicleModKit(veh, 0)
    if e.t == 'repair' then
        if e.system == 'engine' then
            SetVehicleEngineHealth(veh, math.max(GetVehicleEngineHealth(veh), 400.0 + (e.value or 0) * 6.0))
        elseif e.system == 'body' then
            local v = e.value or 0
            SetVehicleBodyHealth(veh, math.max(GetVehicleBodyHealth(veh), 400.0 + v * 6.0))
            if v >= 95 and Config.Work.fixedDeformation then
                local eh = GetVehicleEngineHealth(veh)
                SetVehicleFixed(veh)
                SetVehicleDeformationFixed(veh)
                SetVehicleEngineHealth(veh, eh)
            end
        elseif e.system == 'tires' then
            for i = 0, 7 do SetVehicleTyreFixed(veh, i) end
        end
    elseif e.t == 'tune' then
        local def = Config.Tuning.stats[e.stat]
        if def then
            if def.modType then SetVehicleMod(veh, def.modType, e.level - 1, false)
            elseif def.toggle then ToggleVehicleMod(veh, def.toggle, e.level > 0) end
        end
    elseif e.t == 'swap' then
        SetVehicleMod(veh, 11, (e.modLevel or 1) - 1, false)
    elseif e.t == 'cosmetic' then
        applyCosmetic(veh, e.kind, e.value)
    elseif e.t == 'dyno' then
        SendNUIMessage({ type = 'dyno', data = e.result })
    end
end

-- ---------------------------------------------------------------------------
--  performing a paid order
-- ---------------------------------------------------------------------------
local working = false

local ERRORS = {
    missing_parts = 'You are missing parts.', not_at_bay = 'Move into the service bay.', vehicle_not_in_bay = 'Park the vehicle inside the bay.',
    vehicle_not_here = 'The vehicle is not here any more.', need_toolbox = 'You need your toolbox.', off_duty = 'Go on duty first.',
    too_fast = 'Slow down, take your time.', not_paid = 'The order is not paid yet.', unknown_order = 'That order is not yours.',
}

local function lineSeconds(line)
    if line.t == 'dyno' then return Config.Dyno.seconds end
    if line.t == 'cosmetic' then return math.max(3, math.floor(Config.Work.secondsPerLine * 0.6)) end
    return Config.Work.secondsPerLine
end

RegisterNUICallback('perform', function(data, cb)
    cb({})
    if working or type(data) ~= 'table' or not VM.vehicle then return end
    local order = data.order
    if type(order) ~= 'table' or type(order.lines) ~= 'table' then return end
    local veh = VM.vehicle.entity
    if not DoesEntityExist(veh) then return VM.notify('The vehicle is gone.', 'error') end
    working = true
    VM.working = true
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'working', data = true })
    -- the preview is gone, the real work starts
    if VM.snapshot then pcall(function() lib.setVehicleProperties(veh, VM.snapshot) end) end

    local ped = PlayerPedId()
    local isRepairish = false
    for _, l in ipairs(order.lines) do if l.t == 'repair' or l.t == 'tune' or l.t == 'swap' then isRepairish = true end end
    if isRepairish then SetVehicleDoorOpen(veh, 4, false, false) end

    local completed
    for idx = (order.done or 0) + 1, #order.lines do
        local line = order.lines[idx]
        SendNUIMessage({ type = 'progress', data = { id = order.id, idx = idx, total = #order.lines, label = line.label } })
        local ok = lib.progressBar({
            duration = lineSeconds(line) * 1000, label = line.label, useWhileDead = false, canCancel = true,
            disable = { move = true, car = true, combat = true },
            anim = { dict = 'mini@repair', clip = 'fixing_a_player', flag = 1 },
        })
        if not ok then VM.notify('You stopped working.', 'error') break end
        local res = VM.trigger('vbrp-mechanic:cb:call', 'perform', { id = order.id, netId = VM.vehicle.netId })
        if not res or not res.ok then
            local msg = ERRORS[res and res.error] or ('Could not do that: ' .. tostring(res and res.error))
            if res and res.error == 'missing_parts' and res.label then msg = ('You need %dx %s.'):format(res.need or 1, res.label) end
            VM.notify(msg, 'error')
            break
        end
        applyEffect(veh, res.effect)
        SendNUIMessage({ type = 'lineDone', data = { id = order.id, idx = idx, total = #order.lines, condition = res.condition } })
        if res.completed then completed = res.completed break end
    end

    if isRepairish and DoesEntityExist(veh) then SetVehicleDoorShut(veh, 4, false) end
    ClearPedTasks(ped)
    working = false
    VM.working = false
    if VM.open then SetNuiFocus(true, true) end
    SendNUIMessage({ type = 'working', data = false })

    if completed then
        VM.snapshot = nil
        local ok, props = pcall(function() return lib.getVehicleProperties(veh) end)
        if ok and props then TriggerServerEvent('vbrp-mechanic:server:saveProps', order.id, props) end
        SendNUIMessage({ type = 'completed', data = { id = order.id, commission = completed.commission, xp = completed.xp, levelUp = completed.levelUp } })
        VM.notify(('Job done. Commission $%d, +%d XP.'):format(completed.commission or 0, completed.xp or 0), 'success')
        if VM.vehicle then
            local ok2, props2 = pcall(function() return lib.getVehicleProperties(veh) end)
            VM.snapshot = ok2 and props2 or nil
        end
    else
        SendNUIMessage({ type = 'progressStop', data = { id = order.id } })
    end
end)

-- crafting at the parts counter
RegisterNUICallback('craft', function(data, cb)
    cb({})
    if working or type(data) ~= 'table' or type(data.item) ~= 'string' then return end
    working = true
    VM.working = true
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'working', data = true })
    local res = VM.trigger('vbrp-mechanic:cb:call', 'craft_start', { item = data.item })
    if not res or not res.ok then
        working = false VM.working = false if VM.open then SetNuiFocus(true, true) end SendNUIMessage({ type = 'working', data = false })
        local msg = res and res.error == 'missing_materials' and ('You need %dx %s.'):format(res.need or 1, res.label or 'materials')
            or res and res.error == 'level_too_low' and ('Needs mechanic level %d.'):format(res.need or 0) or 'You cannot craft that now.'
        VM.notify(msg, 'error')
        SendNUIMessage({ type = 'craftDone', data = { ok = false } })
        return
    end
    local ok = lib.progressBar({
        duration = res.seconds * 1000, label = 'Crafting', useWhileDead = false, canCancel = true,
        disable = { move = true, car = true, combat = true }, anim = { dict = 'mini@repair', clip = 'fixing_a_player', flag = 1 },
    })
    if not ok then
        VM.trigger('vbrp-mechanic:cb:call', 'craft_cancel', {})
        working = false VM.working = false if VM.open then SetNuiFocus(true, true) end SendNUIMessage({ type = 'working', data = false })
        VM.notify('Crafting cancelled, materials returned.', 'error')
        SendNUIMessage({ type = 'craftDone', data = { ok = false } })
        return
    end
    local done = VM.trigger('vbrp-mechanic:cb:call', 'craft_finish', {})
    working = false VM.working = false if VM.open then SetNuiFocus(true, true) end SendNUIMessage({ type = 'working', data = false })
    if done and done.ok then VM.notify(('Crafted: %s'):format(done.label or data.item), 'success')
    else VM.notify('Crafting failed' .. (done and done.error == 'inventory_full' and ' (inventory full, materials returned)' or ''), 'error') end
    SendNUIMessage({ type = 'craftDone', data = { ok = done and done.ok == true } })
end)
