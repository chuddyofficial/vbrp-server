-- Condition on the road: a worn system changes how the car drives, and the driver reports distance, hard stops and crash damage
-- to the server (which owns the wear formulas). Only the driver's client does this, one vehicle at a time.
local QBCore = exports['qb-core']:GetCoreObject()

local SKIP_CLASS = { [13] = true, [14] = true, [15] = true, [16] = true, [21] = true }
local FLOATS = { 'fInitialDriveForce', 'fBrakeForce', 'fTractionCurveMax', 'fTractionCurveMin', 'fSuspensionForce', 'fInitialDriveMaxFlatVel', 'fBrakeBiasFront', 'fDownforceModifier' }

local cur = { veh = 0, plate = nil, cond = nil, tune = {}, handling = {} }
local base = {}     -- [entity] = { float = original value }
local acc, last = {}, {}
local flags = {}    -- effect state timers

local function resetAcc() acc = { km = 0.0, speedSum = 0.0, n = 0, hardBrakes = 0, engineLost = 0.0, bodyLost = 0.0, since = GetGameTimer() } end
resetAcc()

local function factor(sys, field)
    local list = Config.Effects[sys]
    local v = cur.cond and cur.cond[sys] or 100
    local f = 1.0
    if list then
        for _, step in ipairs(list) do
            if v < step.below and step[field] then f = step[field] end
        end
    end
    return f
end

local function flag(sys, field)
    local list = Config.Effects[sys]
    local v = cur.cond and cur.cond[sys] or 100
    local on = false
    if list then
        for _, step in ipairs(list) do
            if v < step.below and step[field] then on = step[field] end
        end
    end
    return on
end

local function applyFloats(veh)
    local b = base[veh]
    if not b or not cur.cond then return end
    local h = cur.handling or {}
    local power, drive, brake = factor('engine', 'power'), factor('transmission', 'drive'), factor('brakes', 'brake')
    local force, traction = factor('suspension', 'force'), factor('tires', 'traction')
    local function set(name, value) SetVehicleHandlingFloat(veh, 'CHandlingData', name, value + 0.0) end
    set('fInitialDriveForce', b.fInitialDriveForce * power * drive)
    set('fBrakeForce', b.fBrakeForce * brake)
    set('fTractionCurveMax', b.fTractionCurveMax * traction)
    set('fTractionCurveMin', b.fTractionCurveMin * traction)
    set('fSuspensionForce', b.fSuspensionForce * force * (1 + (tonumber(h.springs) or 0) / 100))
    set('fInitialDriveMaxFlatVel', b.fInitialDriveMaxFlatVel * (1 + (tonumber(h.gearing) or 0) / 100))
    set('fBrakeBiasFront', math.max(0.1, math.min(0.9, b.fBrakeBiasFront * (1 + (tonumber(h.brakebias) or 0) / 100))))
    set('fDownforceModifier', b.fDownforceModifier * (1 + (tonumber(h.aero) or 0) / 100))
end

local function captureBase(veh)
    if base[veh] then return end
    local b = {}
    for _, f in ipairs(FLOATS) do b[f] = GetVehicleHandlingFloat(veh, 'CHandlingData', f) end
    base[veh] = b
end

local function applyTune(veh)
    SetVehicleModKit(veh, 0)
    for key, level in pairs(cur.tune or {}) do
        local def = Config.Tuning.stats[key]
        level = tonumber(level) or 0
        if def then
            if def.modType and GetVehicleMod(veh, def.modType) ~= level - 1 then SetVehicleMod(veh, def.modType, level - 1, false)
            elseif def.toggle then ToggleVehicleMod(veh, def.toggle, level > 0) end
        end
    end
end

local function enter(veh)
    for e in pairs(base) do if not DoesEntityExist(e) then base[e] = nil end end
    cur.veh = veh
    cur.plate = VM.plateOf(veh)
    cur.cond = nil
    local res = VM.trigger('vbrp-mechanic:cb:condition', cur.plate)
    if type(res) == 'table' then
        cur.cond, cur.tune, cur.handling = res.condition, res.tune or {}, res.handling or {}
        captureBase(veh)
        applyTune(veh)
        applyFloats(veh)
        local worst, worstKey = 100, nil
        for k, v in pairs(cur.cond) do if v < worst then worst, worstKey = v, k end end
        if worst < 35 then VM.notify('Warning: this vehicle needs a mechanic (' .. tostring(worstKey) .. ').', 'error') end
    end
    resetAcc()
    last = { eng = GetVehicleEngineHealth(veh), bod = GetVehicleBodyHealth(veh), pos = GetEntityCoords(veh), speed = GetEntitySpeed(veh) * 3.6,
             running = GetIsVehicleEngineRunning(veh), t = GetGameTimer() }
    flags = { stall = GetGameTimer() + math.random(20000, 50000), misfire = GetGameTimer() + math.random(5000, 12000),
              flicker = GetGameTimer() + math.random(6000, 15000), burst = GetGameTimer() + math.random(20000, 50000), heat = 0, noStartUntil = 0 }
end

local function sendReport()
    if cur.plate and acc.n > 0 and (acc.km > 0.02 or acc.engineLost > 0 or acc.bodyLost > 0 or acc.hardBrakes > 0) then
        TriggerServerEvent('vbrp-mechanic:server:report', cur.plate, {
            km = acc.km, avg = acc.n > 0 and acc.speedSum / acc.n or 0, hardBrakes = acc.hardBrakes, engineLost = acc.engineLost, bodyLost = acc.bodyLost,
        })
    end
    resetAcc()
end

local function leave()
    sendReport()
    cur.veh, cur.plate, cur.cond = 0, nil, nil
end

RegisterNetEvent('vbrp-mechanic:client:condition', function(plate, cond)
    if plate == cur.plate and type(cond) == 'table' then
        cur.cond = cond
        if cur.veh ~= 0 and DoesEntityExist(cur.veh) then applyFloats(cur.veh) end
    end
end)

-- ---------------------------------------------------------------------------
--  per-second tick while driving
-- ---------------------------------------------------------------------------
local function misfire(veh)
    CreateThread(function()
        local untilT = GetGameTimer() + 350
        while GetGameTimer() < untilT and DoesEntityExist(veh) do
            SetVehicleEngineTorqueMultiplier(veh, 0.15)
            Wait(0)
        end
        if DoesEntityExist(veh) then SetVehicleEngineTorqueMultiplier(veh, 1.0) end
    end)
end

local function flicker(veh)
    CreateThread(function()
        for _ = 1, 4 do
            if not DoesEntityExist(veh) then return end
            SetVehicleLights(veh, 1)
            Wait(90)
            SetVehicleLights(veh, 0)
            Wait(110)
        end
    end)
end

local function tick(veh)
    local now = GetGameTimer()
    local speed = GetEntitySpeed(veh) * 3.6
    local pos = GetEntityCoords(veh)

    -- distance and speed
    local dist = #(pos - last.pos)
    if dist < 80.0 then acc.km = acc.km + dist / 1000.0 end
    acc.speedSum = acc.speedSum + speed
    acc.n = acc.n + 1
    if last.speed > 60.0 and last.speed - speed > 35.0 then acc.hardBrakes = acc.hardBrakes + 1 end

    -- crash damage (our own health changes are written into `last` so they are never counted)
    local eng, bod = GetVehicleEngineHealth(veh), GetVehicleBodyHealth(veh)
    if last.eng - eng > 15.0 then acc.engineLost = acc.engineLost + (last.eng - eng) end
    if last.bod - bod > 15.0 then acc.bodyLost = acc.bodyLost + (last.bod - bod) end
    last.eng, last.bod = eng, bod

    if cur.cond then
        -- engine start trouble (electrical)
        local running = GetIsVehicleEngineRunning(veh)
        local noStart = flag('electrical', 'noStart')
        if running and not last.running and noStart and now > flags.noStartUntil and math.random() < noStart then
            SetVehicleEngineOn(veh, false, true, true)
            flags.noStartUntil = now + 3000
            VM.notify('It will not start. Try again.', 'error')
            running = false
        end
        last.running = running

        if running then
            if flag('engine', 'stall') and now > flags.stall then
                SetVehicleEngineOn(veh, false, true, true)
                flags.stall = now + math.random(25000, 70000)
                VM.notify('The engine stalled.', 'error')
            end
            if flag('engine', 'misfire') and now > flags.misfire then
                misfire(veh)
                flags.misfire = now + math.random(5000, 12000)
            end
            if flag('engine', 'smoke') and eng > 380.0 then
                SetVehicleEngineHealth(veh, 380.0)
                last.eng = 380.0
            end
            if flag('radiator', 'overheat') and speed > 5.0 then
                local h = math.max(300.0, eng - 6.0)
                SetVehicleEngineHealth(veh, h)
                last.eng = h
                if now > flags.heat then
                    flags.heat = now + 45000
                    VM.notify('The engine is overheating.', 'error')
                end
            end
            if flag('electrical', 'flicker') and now > flags.flicker then
                flicker(veh)
                flags.flicker = now + math.random(8000, 20000)
            end
            if flag('tires', 'burst') and speed > 70.0 and now > flags.burst then
                SetVehicleTyreBurst(veh, math.random(0, 3), false, 1000.0)
                flags.burst = now + math.random(25000, 60000)
                VM.notify('A tyre blew out.', 'error')
            end
        end
    end

    last.pos, last.speed = pos, speed
    if now - acc.since >= Config.Wear.reportEverySeconds * 1000 then sendReport() end
end

CreateThread(function()
    Wait(4000)
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and not SKIP_CLASS[GetVehicleClass(veh)] then
            if veh ~= cur.veh then
                if cur.veh ~= 0 then leave() end
                enter(veh)
            end
            tick(veh)
            Wait(1000)
        else
            if cur.veh ~= 0 then leave() end
            Wait(1500)
        end
    end
end)

AddEventHandler('onClientResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    -- give the car its own numbers back
    if cur.veh ~= 0 and DoesEntityExist(cur.veh) and base[cur.veh] then
        for _, f in ipairs(FLOATS) do SetVehicleHandlingFloat(cur.veh, 'CHandlingData', f, base[cur.veh][f] + 0.0) end
    end
end)
