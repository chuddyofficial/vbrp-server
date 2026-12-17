-- realistic-combat (client): NPC hit-location reactions, event driven.
-- Ownership / damage model: see the README block at the top of config.lua.
-- Flow: gameEventTriggered(CEventNetworkEntityDamage) -> queue victim -> next frame evaluate
-- the hit once (shotgun pellets collapse into one evaluation) -> optional effects, which a
-- single timer thread decays and which sleeps itself when no affected ped is left.

local states = {}   -- [ped] = per-ped state (see getState)
local pending = {}  -- [ped] = weapon hash of the latest hit, evaluated next frame
local processing = false
local reaperRunning = false

-- BOOL natives may be a Lua boolean or 0/1 depending on runtime: never compare with == 1.
local function isTrue(v)
    return v == true or v == 1
end

local GROUPS = {
    [joaat('GROUP_PISTOL')]  = 'pistol',
    [joaat('GROUP_SMG')]     = 'smg',
    [joaat('GROUP_RIFLE')]   = 'rifle',
    [joaat('GROUP_MG')]      = 'mg',
    [joaat('GROUP_SHOTGUN')] = 'shotgun',
    [joaat('GROUP_SNIPER')]  = 'sniper',
    [joaat('GROUP_HEAVY')]   = 'heavy',
    [joaat('GROUP_MELEE')]   = 'melee',
    [joaat('GROUP_THROWN')]  = 'thrown',
}

local function groupOf(weapon)
    if not weapon or weapon == 0 then return nil end
    return GROUPS[GetWeapontypeGroup(weapon)]
end

local function getBodyPart(bone)
    return Config.Bones[bone] or 'NONE'
end

local function getState(ped)
    local s = states[ped]
    if not s then
        s = {
            -- first hit seen: assume the ped was at full health before it
            lastHealth = GetEntityMaxHealth(ped),
            legHits = 0,
            limpUntil = nil,
            armHitUntil = nil,
            baseAccuracy = GetPedAccuracy(ped),
            nextStagger = 0,
            bleedTicks = 0,
            nextBleed = 0,
            lastTouched = GetGameTimer(),
        }
        states[ped] = s
    end
    return s
end

local function canControl(ped)
    if NetworkGetEntityIsNetworked(ped) then
        return NetworkHasControlOfEntity(ped)
    end
    return true
end

-- Effects ------------------------------------------------------------------------------------

local function applyLegHit(ped, state)
    state.legHits = math.min(state.legHits + 1, 10)
    local rate = math.max(Config.MinMoveRate, 1.0 - (state.legHits * Config.LegHitSlowStep))
    SetPedMoveRateOverride(ped, rate)
    state.limpUntil = GetGameTimer() + Config.LimpDuration
end

local function applyArmHit(ped, state)
    state.armHitUntil = GetGameTimer() + Config.ArmHitDuration
    SetPedAccuracy(ped, math.max(0, state.baseAccuracy - Config.ArmHitAccuracyPenalty))
end

local function tryStagger(ped, state, part, group)
    local base = Config.StaggerChance[part]
    if not base then return end
    local scale = (group and Config.StaggerGroupScale[group])
    if scale == nil then scale = Config.DefaultStaggerScale end
    local now = GetGameTimer()
    if now < state.nextStagger then return end
    if isTrue(IsPedRagdoll(ped)) or isTrue(IsPedInAnyVehicle(ped, false)) then return end
    if math.random(100) <= base * scale then
        state.nextStagger = now + Config.StaggerCooldown
        SetPedToRagdoll(ped, Config.StaggerDuration[1], Config.StaggerDuration[2], 0, false, false, false)
    end
end

local function maybeStartBleed(state, part, group)
    local b = Config.NpcBleed
    if not b or not b.Enabled or not b.Parts[part] then return end
    if group and not b.Groups[group] then return end
    if math.random(100) <= b.Chance then
        state.bleedTicks = b.MaxTicks
        state.nextBleed = GetGameTimer() + b.TickMs
    end
end

local function resetPed(ped, state)
    if DoesEntityExist(ped) then
        if state.limpUntil or state.legHits > 0 then SetPedMoveRateOverride(ped, 1.0) end
        if state.armHitUntil then SetPedAccuracy(ped, state.baseAccuracy) end
    end
end

-- Timer thread: decays limp / aim penalty, ticks bleed, drops stale states. Exits when idle.
local function startReaper()
    if reaperRunning then return end
    reaperRunning = true
    CreateThread(function()
        while next(states) do
            Wait(Config.PollInterval)
            local now = GetGameTimer()
            for ped, state in pairs(states) do
                if not DoesEntityExist(ped) or isTrue(IsPedDeadOrDying(ped, true)) then
                    states[ped] = nil
                else
                    if state.limpUntil then
                        if now > state.limpUntil then
                            state.legHits = 0
                            state.limpUntil = nil
                            SetPedMoveRateOverride(ped, 1.0)
                        elseif canControl(ped) then
                            -- AI tasks can reset the override, so keep re-asserting it while limping
                            SetPedMoveRateOverride(ped, math.max(Config.MinMoveRate, 1.0 - (state.legHits * Config.LegHitSlowStep)))
                        end
                    end
                    if state.armHitUntil and now > state.armHitUntil then
                        state.armHitUntil = nil
                        SetPedAccuracy(ped, state.baseAccuracy)
                    end
                    if state.bleedTicks > 0 and now >= state.nextBleed and canControl(ped) then
                        local b = Config.NpcBleed
                        state.bleedTicks = state.bleedTicks - 1
                        state.nextBleed = now + b.TickMs
                        local h = GetEntityHealth(ped)
                        if h > b.MinHealth then
                            local newH = math.max(b.MinHealth, h - b.TickDamage)
                            SetEntityHealth(ped, newH)
                            state.lastHealth = newH
                        end
                    end
                    -- idle and untouched for a while: forget it so the table cannot grow forever
                    if not state.limpUntil and not state.armHitUntil and state.bleedTicks <= 0
                        and now - state.lastTouched > 20000 then
                        states[ped] = nil
                    end
                end
            end
        end
        reaperRunning = false
    end)
end

-- Hit evaluation -----------------------------------------------------------------------------

local function evaluateHit(ped, weapon)
    if not DoesEntityExist(ped) or isTrue(IsPedDeadOrDying(ped, true)) then
        states[ped] = nil
        return
    end
    if not canControl(ped) then return end

    local state = getState(ped)
    state.lastTouched = GetGameTimer()

    local health = GetEntityHealth(ped)
    local dealt = math.max(0, state.lastHealth - health)
    state.lastHealth = health

    local hit, bone = GetPedLastDamageBone(ped)
    ClearPedLastDamageBone(ped)
    if not isTrue(hit) then
        startReaper()
        return
    end

    local part = getBodyPart(bone)
    local group = groupOf(weapon)
    -- Only weapons with a known gun group count as bullets. Explosions, fire, vehicles
    -- (no group), launchers, thrown items and melee get no headshot kill / stagger / bleed.
    local isBullet = group ~= nil and group ~= 'heavy' and group ~= 'thrown' and group ~= 'melee'

    if Config.HeadshotBones[part] then
        if isBullet and Config.HeadshotKillGroups[group] and dealt >= Config.MinHeadshotDamage then
            SetEntityHealth(ped, 0)
            states[ped] = nil
            return
        end
    else
        -- limb damage scaling: give back the share a limb would not really cost
        local scale = Config.PartDamageScale[part]
        if scale and scale < 1.0 and dealt > 0 and health > 100 and group ~= 'heavy' and group ~= 'thrown' then
            local refunded = math.min(GetEntityMaxHealth(ped), health + math.floor(dealt * (1.0 - scale) + 0.5))
            if refunded > health then
                SetEntityHealth(ped, refunded)
                state.lastHealth = refunded
            end
        end

        if Config.LegBones[part] then
            applyLegHit(ped, state)
        elseif Config.ArmBones[part] then
            applyArmHit(ped, state)
        elseif isBullet then
            tryStagger(ped, state, part, group)
        end
        if isBullet then maybeStartBleed(state, part, group) end
    end

    startReaper()
end

local function processPending()
    processing = true
    Wait(0) -- let the engine finish applying the damage that raised the event
    local batch = pending
    pending = {}
    for ped, weapon in pairs(batch) do
        evaluateHit(ped, weapon)
    end
    processing = false
    if next(pending) then
        CreateThread(processPending)
    end
end

local function inScope(victim, attacker, playerPed)
    local scope = Config.Scope
    if scope == 'all' then return true end
    if scope == 'player' then return attacker == playerPed end
    return isTrue(IsPedInCombat(victim, playerPed))
end

AddEventHandler('gameEventTriggered', function(name, data)
    if name ~= 'CEventNetworkEntityDamage' or not Config.Enabled then return end
    local victim, attacker, weapon = data[1], data[2], data[7]
    if not victim or victim == 0 or not IsEntityAPed(victim) then return end

    local playerPed = PlayerPedId()
    if victim == playerPed or isTrue(IsPedAPlayer(victim)) then return end
    if not Config.AffectAnimals and not isTrue(IsPedHuman(victim)) then return end
    if #(GetEntityCoords(victim) - GetEntityCoords(playerPed)) > Config.ScanRadius then return end
    if not inScope(victim, attacker, playerPed) then return end

    pending[victim] = weapon or 0
    if not processing then
        CreateThread(processPending)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for ped, state in pairs(states) do
        resetPed(ped, state)
    end
    states = {}
end)
