local QBCore = exports['qb-core']:GetCoreObject()

local drinkCooldowns = {} -- [citizenid] = nextDrinkAllowedAtMs
local syncCooldowns = {} -- [src] = nextSyncAllowedAtMs

local function now()
    return GetGameTimer()
end

local function notify(src, message, kind)
    TriggerClientEvent('cs-hydrant:client:notify', src, message, kind or "error")
end

-- ═══════════════════════════════════════════
--  SHARED GATE
-- ═══════════════════════════════════════════
-- Every net event goes through this: rate limit, real player, not dead/cuffed, coords are a real vector3,
-- and the player's SERVER-side ped is close to them. `create` = this action may start tracking a hydrant
-- nobody touched yet (only unscrew); everything else on an untracked hydrant sees a throw-away Closed default.
-- Returns Player, hydrant (or nil after telling the player why).
local function gate(src, coords, extraDistance, create)
    if not Validation_CheckRateLimit(src) then return nil end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Jobs_IsIncapacitated(Player) then return nil end

    if not Validation_IsNearHydrant(src, coords, Config.MaxDistance + (extraDistance or 1.0)) then
        if Hydrant_ValidCoords(coords) then notify(src, Loc('tooFar')) end
        return nil
    end

    local hydrant = create and State_Get(coords) or State_Peek(coords)
    if not hydrant then return nil end
    return Player, hydrant
end

-- Re-validation when a timed action completes: the world may have changed while the progress bar ran.
-- Returns Player, hydrant (tracked) or nil.
local function completionGate(src, entry)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Jobs_IsIncapacitated(Player) then return nil end

    local hydrant = State_Find(entry.coords)
    if not hydrant then return nil end
    if not Validation_IsNearHydrant(src, hydrant.coords, Config.MaxDistance + 3.0) then return nil end
    return Player, hydrant
end

-- ═══════════════════════════════════════════
--  SKILL HELPERS
-- ═══════════════════════════════════════════

local function getSkillTier(xp)
    local tier = Config.Skill.levels[1]
    for _, level in ipairs(Config.Skill.levels) do
        if xp >= level.xp then
            tier = level
        end
    end
    return tier
end

local function getPlayerXp(Player)
    local meta = Player.PlayerData.metadata[Config.Skill.metadataKey]
    return type(meta) == "table" and tonumber(meta.xp) or 0
end

local function addPlayerXp(Player, amount)
    local meta = Player.PlayerData.metadata[Config.Skill.metadataKey]
    if type(meta) ~= "table" then meta = { xp = 0 } end
    meta.xp = (tonumber(meta.xp) or 0) + amount
    Player.Functions.SetMetaData(Config.Skill.metadataKey, meta)
    Persistence_AddXp(Player.PlayerData.citizenid, amount)
end

-- ═══════════════════════════════════════════
--  TOOL RESOLUTION
-- ═══════════════════════════════════════════

-- Picks the best tool the player is actually carrying, server-side only.
-- Returns toolKey, toolConfig, itemSlot (slot nil for the "hand" fallback).
local function resolvePlayerTool(src, hydrant)
    for _, toolKey in ipairs(Config.DefaultToolOrder) do
        local toolCfg = Config.Tools[toolKey]

        if toolCfg and not (toolCfg.onlyWhenJammed and hydrant.state ~= HydrantState.Jammed) then
            if not toolCfg.item then
                return toolKey, toolCfg, nil
            end

            local item = Inventory.GetItem(src, toolCfg.item)
            if item then
                local durability = item.metadata.durability or 100
                if durability > 0 then
                    return toolKey, toolCfg, item.slot
                end
            end
        end
    end
    return nil, nil, nil
end

QBCore.Functions.CreateCallback('cs-hydrant:server:getAvailableTool', function(source, cb, coords)
    -- read-only: State_Peek never creates a record
    if not Hydrant_ValidCoords(coords) or not Validation_IsNearHydrant(source, coords, Config.MaxDistance + 3.0) then
        cb(nil)
        return
    end
    local toolKey, toolCfg = resolvePlayerTool(source, State_Peek(coords))
    if not toolKey then
        cb(nil)
        return
    end
    cb({ key = toolKey, label = toolCfg.label, unscrewTime = toolCfg.unscrewTime, skillCheckDifficulty = toolCfg.skillCheckDifficulty })
end)

-- ═══════════════════════════════════════════
--  WITNESS ROLL
-- ═══════════════════════════════════════════

-- GetClockHours is not guaranteed on the server; fall back to the real-world hour.
local function gameHour()
    if GetClockHours then
        local ok, hour = pcall(GetClockHours)
        if ok and type(hour) == "number" then return hour end
    end
    return tonumber(os.date("%H")) or 12
end

-- Returns true when somebody saw it (police were alerted).
local function rollWitness(src, coords, toolCfg)
    if not Config.Witness.enabled then return false end

    local hour = gameHour()
    local hourFactor = (hour >= 7 and hour <= 21) and Config.Witness.populationMultiplierDay or Config.Witness.populationMultiplierNight
    local chance = Config.Witness.baseChance * (toolCfg.witnessChanceMultiplier or 1.0) * hourFactor

    if math.random() <= chance then
        Dispatch.Alert({
            title = "Vandalism Report",
            message = Loc('witnessDispatchMessage', ("%.0f, %.0f"):format(coords.x, coords.y)),
            coords = coords,
            jobs = Config.Jobs.Police,
        })
        Log_PlayerAction('witness', "Hydrant Tampering Witnessed", src, coords)
        return true
    end
    return false
end

-- Bill a witnessed illegal opening: bank first, then cash. Returns the amount taken.
local function chargeIllegalOpenFine(Player)
    local fine = Config.IllegalOpen and Config.IllegalOpen.Fine or 0
    if fine <= 0 then return 0 end
    if Player.Functions.RemoveMoney("bank", fine, "cs-hydrant-illegal-open") then return fine end
    if Player.Functions.RemoveMoney("cash", fine, "cs-hydrant-illegal-open") then return fine end
    return 0
end

-- ═══════════════════════════════════════════
--  UNSCREW FLOW
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-hydrant:server:requestUnscrew', function(coords)
    local src = source
    local ok, err = pcall(function()
        local Player, hydrant = gate(src, coords, 1.0, true)
        if not Player then return end

        local state = hydrant.state
        if state == HydrantState.Locked then return notify(src, Loc('isLocked')) end
        if state == HydrantState.Burst then return notify(src, Loc('isBurst')) end
        if state == HydrantState.Frozen then return notify(src, Loc('isFrozen')) end
        if state == HydrantState.Contaminated then return notify(src, Loc('needsFlush')) end
        -- Jammed is allowed on purpose: it is the only state the bare-hands tool works on
        if state == HydrantState.Open then return notify(src, Loc('alreadyOpen')) end

        if State_GetDistrict(hydrant.districtId).outage then
            return notify(src, Loc('districtOutage'))
        end

        local toolKey, toolCfg, slot = resolvePlayerTool(src, hydrant)
        if not toolKey then return notify(src, Loc('needTool')) end

        local skillTier = getSkillTier(getPlayerXp(Player))
        local duration = math.floor(toolCfg.unscrewTime * skillTier.progressMultiplier)
        local witnessed = rollWitness(src, hydrant.coords, toolCfg)
        local nonce = Validation_IssueNonce(src, "unscrew", hydrant.coords, duration, {
            toolKey = toolKey, slot = slot, coords = hydrant.coords, witnessed = witnessed,
        })

        TriggerClientEvent('cs-hydrant:client:startUnscrew', src, hydrant.coords, nonce, duration, toolKey, toolCfg.skillCheckDifficulty, slot)
    end)

    if not ok then
        print(("^1[cs-hydrant] requestUnscrew failed for src %s: %s^0"):format(src, tostring(err)))
        notify(src, "Hydrant error - check server console")
    end
end)

RegisterNetEvent('cs-hydrant:server:completeUnscrew', function(coords, nonce, toolKey, skillResult, toolSlot)
    local src = source
    if not Validation_CheckRateLimit(src) then return end

    local ok, entry = Validation_RedeemNonce(src, nonce, "unscrew")
    if not ok then return end

    -- The tool, its slot and the hydrant come from what the server decided when it issued the nonce,
    -- not from the arguments the client sent back.
    toolKey = entry.extra and entry.extra.toolKey
    local toolCfg = Config.Tools[toolKey]
    if not toolCfg then return end
    if skillResult ~= "critical" and skillResult ~= "moderate" and skillResult ~= "minor" then skillResult = nil end

    local Player, hydrant = completionGate(src, entry)
    if not Player then return end

    -- the hydrant may have been locked / burst / opened by someone else while the bar ran
    if hydrant.state ~= HydrantState.Closed and hydrant.state ~= HydrantState.Jammed then return end
    if State_GetDistrict(hydrant.districtId).outage then
        return notify(src, Loc('districtOutage'))
    end

    -- spend tool durability / break chance, server-authoritative. The tool must still be in the inventory.
    if toolCfg.item then
        local item = Inventory.GetItem(src, toolCfg.item)
        if not item then return notify(src, Loc('needTool')) end

        local durability = item.metadata.durability or 100
        local skillTier = getSkillTier(getPlayerXp(Player))
        local loss = toolCfg.durabilityLossPerUse * (skillTier.durabilityMultiplier or 1.0)
        durability = math.max(0, durability - loss)
        Inventory.SetDurability(src, toolCfg.item, item.slot, durability)

        if durability <= 0 or (durability < 20 and math.random() <= toolCfg.breakChance) then
            Inventory.RemoveItem(src, toolCfg.item, item.slot, 1)
            notify(src, Loc('toolBroke', toolCfg.label))
        end
    end

    local citizenid = Player.PlayerData.citizenid

    if skillResult == "critical" and Config.SkillCheck.criticalFailBurst then
        notify(src, Loc('skillCheckCriticalFail'))
        TriggerEvent('cs-hydrant:server:triggerBurst', hydrant.coords, src)
        return
    elseif skillResult == "moderate" then
        if hydrant.state ~= Config.SkillCheck.moderateFailState then
            State_Patch(hydrant, { state = Config.SkillCheck.moderateFailState, brokenBy = citizenid })
        end
        notify(src, Loc('skillCheckModerateFail'))
        return
    elseif skillResult == "minor" then
        notify(src, Loc('skillCheckMinorFail'))
        -- a minor fail still opens the hydrant; it only costs the player the slip
    end

    State_Patch(hydrant, { state = HydrantState.Open, openedBy = citizenid, openedAt = now() })

    addPlayerXp(Player, Config.Skill.xpPerSuccess)
    Persistence_BumpStat(citizenid, "hydrants_opened", 1)
    Log_PlayerAction('unscrew', "Hydrant Unscrewed", src, hydrant.coords, { { name = "Tool", value = toolCfg.label, inline = true } })

    if entry.extra.witnessed and not Jobs_IsFire(Player) then
        local fined = chargeIllegalOpenFine(Player)
        if fined > 0 then notify(src, Loc('illegalFine', fined)) end
    end
end)

-- ═══════════════════════════════════════════
--  DRINKING
-- ═══════════════════════════════════════════

-- Can this hydrant deliver water right now? Returns true, or false + locale key.
local function canDraw(hydrant)
    if not State_IsOpenLike(hydrant) then return false, 'notOpen' end
    local pressure, district = State_EffectivePressure(hydrant)
    if district.outage then return false, 'districtOutage' end
    if pressure < Config.Pressure.MinToDraw then return false, 'lowPressure' end
    return true
end

RegisterNetEvent('cs-hydrant:server:requestDrink', function(coords)
    local src = source
    local Player, hydrant = gate(src, coords, 1.0)
    if not Player then return end

    local canUse, why = canDraw(hydrant)
    if not canUse then return notify(src, Loc(why)) end

    local citizenid = Player.PlayerData.citizenid
    local cooldownUntil = drinkCooldowns[citizenid]
    if cooldownUntil and now() < cooldownUntil then
        return notify(src, Loc('onCooldown'))
    end

    if hydrant.quality < Config.Quality.ContaminatedThreshold and not Inventory.HasItem(src, Config.Quality.PurificationItem) then
        return notify(src, Loc('needPurification'))
    end

    local nonce = Validation_IssueNonce(src, "drink", hydrant.coords, Config.DrinkTime)
    TriggerClientEvent('cs-hydrant:client:startDrink', src, hydrant.coords, nonce)
end)

RegisterNetEvent('cs-hydrant:server:completeDrink', function(coords, nonce)
    local src = source
    if not Validation_CheckRateLimit(src) then return end

    local ok, entry = Validation_RedeemNonce(src, nonce, "drink")
    if not ok then return end

    local Player, hydrant = completionGate(src, entry)
    if not Player then return end
    if not canDraw(hydrant) then return end

    local citizenid = Player.PlayerData.citizenid
    if drinkCooldowns[citizenid] and now() < drinkCooldowns[citizenid] then return end

    -- contaminated water costs a purification tablet; no tablet, no drink
    local contaminated = hydrant.quality < Config.Quality.ContaminatedThreshold
    if contaminated and not Inventory.RemoveItem(src, Config.Quality.PurificationItem, nil, 1) then
        return notify(src, Loc('needPurification'))
    end

    drinkCooldowns[citizenid] = now() + Config.PlayerDrinkCooldown

    local pressure, district = State_EffectivePressure(hydrant)
    local thirstAmount = Config.ThirstAmount
    if pressure < Config.Pressure.LowThreshold then
        thirstAmount = thirstAmount * Config.Pressure.LowPressureThirstMultiplier
    end

    hydrant.pressure = math.max(0, hydrant.pressure - Config.Pressure.DrinkCost)
    district.pressure = math.max(0, district.pressure - (Config.Pressure.DrinkCost * 0.1))
    hydrant.dirty = true

    local metadata = Player.PlayerData.metadata
    local newThirst = math.min(100, (metadata.thirst or 0) + thirstAmount)
    Player.Functions.SetMetaData("thirst", newThirst)
    TriggerClientEvent('hud:client:UpdateNeeds', src, metadata.hunger or 100, newThirst)

    if not contaminated then
        local sickRoll = math.random()
        if sickRoll <= (1 - (hydrant.quality / Config.Quality.Max)) * Config.Quality.Effects.vomitChance then
            TriggerClientEvent('cs-hydrant:client:applySickness', src)
        end
    end

    Persistence_BumpStat(citizenid, "liters_drunk", 1)
    notify(src, Loc('refreshed'), "success")
    TriggerClientEvent('cs-hydrant:client:applyWetness', src)
end)

-- ═══════════════════════════════════════════
--  BOTTLE FILLING
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-hydrant:server:requestFillBottle', function(coords)
    local src = source
    if not Config.BottleFilling.enabled then return end

    local Player, hydrant = gate(src, coords, 1.0)
    if not Player then return end

    local canUse, why = canDraw(hydrant)
    if not canUse then return notify(src, Loc(why)) end

    if not Inventory.HasItem(src, Config.BottleFilling.emptyBottleItem) then
        return notify(src, Loc('needBottle'))
    end

    local nonce = Validation_IssueNonce(src, "fillBottle", hydrant.coords, Config.FillBottleTime)
    TriggerClientEvent('cs-hydrant:client:startFillBottle', src, hydrant.coords, nonce)
end)

RegisterNetEvent('cs-hydrant:server:completeFillBottle', function(coords, nonce)
    local src = source
    if not Validation_CheckRateLimit(src) or not Config.BottleFilling.enabled then return end

    local ok, entry = Validation_RedeemNonce(src, nonce, "fillBottle")
    if not ok then return end

    local Player, hydrant = completionGate(src, entry)
    if not Player then return end
    if not canDraw(hydrant) then return end

    if not Inventory.RemoveItem(src, Config.BottleFilling.emptyBottleItem, nil, 1) then return end

    local added = Inventory.AddItem(src, Config.BottleFilling.filledBottleItem, 1, {
        quality = hydrant.quality,
        districtId = hydrant.districtId,
        filledAt = os.time(),
    })
    if not added then
        -- full inventory / bad item: give the empty bottle back instead of eating it
        Inventory.AddItem(src, Config.BottleFilling.emptyBottleItem, 1)
        return notify(src, Loc('cannotCarry'))
    end

    hydrant.pressure = math.max(0, hydrant.pressure - Config.Pressure.BottleCost)
    hydrant.dirty = true
    notify(src, Loc('bottleFilled'), "success")
end)

-- ═══════════════════════════════════════════
--  CLOSE CAP (whoever opened it, or the fire department)
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-hydrant:server:closeCap', function(coords)
    local src = source
    local Player, hydrant = gate(src, coords, 1.0)
    if not Player then return end

    if hydrant.state ~= HydrantState.Open then return end
    if hydrant.openedBy ~= Player.PlayerData.citizenid and not Jobs_IsFire(Player) then
        return notify(src, Loc('noPermission'))
    end

    State_Patch(hydrant, { state = HydrantState.Closed, openedBy = false, openedAt = false })
end)

-- ═══════════════════════════════════════════
--  INSPECT
-- ═══════════════════════════════════════════

QBCore.Functions.CreateCallback('cs-hydrant:server:inspect', function(source, cb, coords)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return cb(nil) end
    if not Hydrant_ValidCoords(coords) or not Validation_IsNearHydrant(src, coords, Config.MaxDistance + 3.0) then return cb(nil) end

    local hydrant = State_Peek(coords)
    local seesExact = (Jobs_IsFire(Player) and Config.FireSeesQualityValue) or (Jobs_IsEMS(Player) and Config.EMSSeesQualityValue)

    cb({
        exact = seesExact and hydrant.quality or nil,
        label = Hydrant_QualityLabel(hydrant.quality),
        pressure = seesExact and (State_EffectivePressure(hydrant)) or nil,
    })
end)

-- ═══════════════════════════════════════════
--  SYNC (login / resource restart)
-- ═══════════════════════════════════════════
-- Sends every hydrant that is not plain Closed (absent == Closed on the client) with its revision.
-- If the DB rows are not loaded yet, `ready` is false and the client asks again shortly.

local function sendSync(src)
    local list = {}
    if Hydrants_Ready then
        for _, hydrant in pairs(State_GetAll()) do
            if hydrant.state ~= HydrantState.Closed then
                list[#list + 1] = State_Snapshot(hydrant)
            end
        end
    end
    TriggerClientEvent('cs-hydrant:client:syncHydrants', src, list, Hydrants_Ready, Hydrants_Epoch)
end

RegisterNetEvent('cs-hydrant:server:requestSync', function()
    local src = source
    local nowMs = now()
    if syncCooldowns[src] and nowMs < syncCooldowns[src] then return end
    syncCooldowns[src] = nowMs + 2500
    sendSync(src)
end)

-- local server event raised by state.lua when the rows finished loading (not a net event)
AddEventHandler('cs-hydrant:internal:sendSync', function(src)
    sendSync(src)
end)

-- ═══════════════════════════════════════════
--  CLEANUP
-- ═══════════════════════════════════════════

AddEventHandler('playerDropped', function()
    syncCooldowns[source] = nil
end)

-- drink cooldowns are keyed by citizenid and survive a relog on purpose (no reset-by-reconnecting);
-- expired entries are swept so the table cannot grow forever
CreateThread(function()
    while true do
        Wait(300000)
        local nowMs = now()
        for citizenid, untilMs in pairs(drinkCooldowns) do
            if nowMs >= untilMs then drinkCooldowns[citizenid] = nil end
        end
    end
end)
