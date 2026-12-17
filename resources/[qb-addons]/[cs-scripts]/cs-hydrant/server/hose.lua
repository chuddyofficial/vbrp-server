-- ═══════════════════════════════════════════
--  PUBLIC SERVER API  (for vbrp-firefighter and any other server script)
-- ═══════════════════════════════════════════
--
--  exports['cs-hydrant']:GetNearestHydrant(coords, radius)
--      Nearest TRACKED hydrant within `radius` metres (default 25) or nil. Returns a copy:
--      { key, coords, state, pressure, quality, effectivePressure, districtId, outage, distance }
--      "Tracked" = somebody has already interacted with it (the server cannot see map props, it only learns
--      about a hydrant when a client touches it). To use a hydrant nobody touched yet, pass the hydrant
--      prop's coordinates (GetEntityCoords on the client) to UseHose below - it is tracked on first use.
--
--  exports['cs-hydrant']:GetHydrantState(coords)  ->  same table as above for the hydrant at `coords`
--      (a default Closed record if it is not tracked yet), or nil for invalid coords.
--
--  exports['cs-hydrant']:UseHose(src, coords)  ->  ok (boolean), info (table | string reason)
--      A firefighter draws water from the hydrant at `coords` for a hose. Checks (all server-side):
--      the player is an on-duty fire job (Config.Jobs.Fire / Config.JobTypes.Fire), alive, within
--      Config.Hose.Range of the hydrant; the hydrant is not Burst/Frozen/Contaminated, its district has
--      no outage, and hydrant + district pressure are at least Config.Hose.MinPressure. Each success
--      costs Config.Hose.PressureCost pressure (so a hose line empties a hydrant, and the district recovers
--      slowly) and is limited by Config.Hose.CooldownMs per hydrant.
--      The ACTIVE-FIRE-INCIDENT check belongs to the caller: vbrp-firefighter knows its incidents,
--      cs-hydrant does not. Only call UseHose while the player is fighting an incident.
--
--  Local server event (TriggerEvent from another resource's SERVER script, not a net event, so clients
--  cannot fire it):
--      TriggerEvent('cs-hydrant:server:hoseUsed', src, coords)
--      Same as the UseHose export; the result is answered with
--      TriggerEvent('cs-hydrant:server:hoseResult', src, ok, infoOrReason)
--      and the firefighter gets a notification on failure.
--
--  Events emitted by cs-hydrant that other server scripts can listen to:
--      'cs-hydrant:server:stateChanged'  (key, coords, newState, oldState)
--      'cs-hydrant:server:ready'         ()  - persisted hydrants finished loading
--      'cs-hydrant:server:triggerBurst'  (coords, causedBySrc)  - you may also TRIGGER this to burst a hydrant
local QBCore = exports['qb-core']:GetCoreObject()

local function describe(hydrant, distance)
    local effective, district = State_EffectivePressure(hydrant)
    return {
        key = hydrant.key,
        coords = hydrant.coords,
        state = hydrant.state,
        pressure = hydrant.pressure,
        quality = hydrant.quality,
        effectivePressure = effective,
        districtId = hydrant.districtId,
        outage = district.outage,
        distance = distance,
    }
end

exports('GetNearestHydrant', function(coords, radius)
    if not Hydrant_ValidCoords(coords) then return nil end
    radius = tonumber(radius) or 25.0
    if radius > 200.0 then radius = 200.0 end
    local hydrant, distance = State_Find(coords, radius)
    if not hydrant then return nil end
    return describe(hydrant, distance)
end)

exports('GetHydrantState', function(coords)
    if not Hydrant_ValidCoords(coords) then return nil end
    local hydrant, distance = State_Find(coords)
    if not hydrant then return describe(State_Peek(coords), nil) end
    return describe(hydrant, distance)
end)

local function useHose(src, coords)
    local cfg = Config.Hose
    if not cfg or not cfg.Enabled then return false, "disabled" end
    if type(src) ~= "number" then return false, "bad source" end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return false, "no player" end
    if not Jobs_IsFire(Player) then return false, "not fire" end
    if cfg.RequireOnDuty and Player.PlayerData.job.onduty == false then return false, "off duty" end
    if Jobs_IsIncapacitated(Player) then return false, "incapacitated" end

    if not Hydrant_ValidCoords(coords) then return false, "bad coords" end
    if not Validation_IsNearHydrant(src, coords, cfg.Range) then return false, "too far" end
    if not Hydrants_Ready then return false, "not ready" end

    local hydrant = State_Get(coords)
    if not hydrant then return false, "untracked" end

    local state = hydrant.state
    if state == HydrantState.Burst or state == HydrantState.Frozen or state == HydrantState.Contaminated then
        return false, "unusable"
    end

    local effective, district = State_EffectivePressure(hydrant)
    if district.outage then return false, "outage" end
    if effective < cfg.MinPressure then return false, "low pressure" end

    local nowMs = GetGameTimer()
    if hydrant.hoseAt and (nowMs - hydrant.hoseAt) < cfg.CooldownMs then return false, "cooldown" end
    hydrant.hoseAt = nowMs

    hydrant.pressure = math.max(0, hydrant.pressure - cfg.PressureCost)
    district.pressure = math.max(0, district.pressure - cfg.PressureCost * 0.25)
    hydrant.dirty = true

    Log_PlayerAction('hose', "Hydrant Hose Used", src, hydrant.coords)
    return true, describe(hydrant, #(hydrant.coords - coords))
end

exports('UseHose', useHose)

-- AddEventHandler (not RegisterNetEvent): only server scripts can raise this.
AddEventHandler('cs-hydrant:server:hoseUsed', function(src, coords)
    local ok, info = useHose(tonumber(src), coords)
    if not ok and tonumber(src) then
        TriggerClientEvent('cs-hydrant:client:notify', tonumber(src), ("Hydrant: %s"):format(tostring(info)), "error")
    end
    TriggerEvent('cs-hydrant:server:hoseResult', src, ok, info)
end)
