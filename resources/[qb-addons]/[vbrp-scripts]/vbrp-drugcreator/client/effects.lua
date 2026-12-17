while GetResourceState('qb-core') ~= 'started' do Wait(0) end
local QBCore = exports['qb-core']:GetCoreObject()
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject() end

local activeEffect = nil -- name of the currently looped screen effect, if any

local function stopActiveScreenEffect()
    if activeEffect then
        StopScreenEffect(activeEffect)
        activeEffect = nil
    end
end

local function applyStatusDelta(delta)
    if not delta then return end

    -- QBCore's hunger/thirst server events (consumables:server:addHunger /
    -- addThirst) take an absolute value, not a delta, so read the player's
    -- current metadata and add the preset's delta on top of it.
    local PlayerData = QBCore.Functions.GetPlayerData()
    if not PlayerData or not PlayerData.metadata then return end

    if delta.hunger then
        local newHunger = math.max(0, math.min(100, (PlayerData.metadata.hunger or 100) + delta.hunger))
        TriggerServerEvent('consumables:server:addHunger', newHunger)
    end
    if delta.thirst then
        local newThirst = math.max(0, math.min(100, (PlayerData.metadata.thirst or 100) + delta.thirst))
        TriggerServerEvent('consumables:server:addThirst', newThirst)
    end
    if delta.stress then
        TriggerServerEvent('vbrp-drugcreator:server:adjustStress', delta.stress)
    end
end

local function applyHealthArmor(preset)
    local ped = PlayerPedId()
    if preset.health and preset.health ~= 0 then
        local newHealth = math.max(GetEntityHealth(ped) + preset.health, 1)
        SetEntityHealth(ped, newHealth)
    end
    if preset.armor and preset.armor ~= 0 then
        local newArmor = math.max(GetPedArmour(ped) + preset.armor, 0)
        SetPedArmour(ped, newArmor)
    end
end

local function playScreenEffect(preset)
    if not preset.screenEffect then return end
    stopActiveScreenEffect()
    StartScreenEffect(preset.screenEffect, 0, preset.screenEffectLooped or false)
    if preset.screenEffectLooped then
        activeEffect = preset.screenEffect
        if preset.duration then
            SetTimeout(preset.duration, function()
                if activeEffect == preset.screenEffect then
                    StopScreenEffect(preset.screenEffect)
                    activeEffect = nil
                end
            end)
        end
    end
end

local function playWalkClipSet(preset)
    if not preset.walkClipSet then return end
    RequestClipSet(preset.walkClipSet)
    local timeout = GetGameTimer() + 5000
    while not HasClipSetLoaded(preset.walkClipSet) and GetGameTimer() < timeout do
        Wait(0)
    end
    if not HasClipSetLoaded(preset.walkClipSet) then return end

    local ped = PlayerPedId()
    SetPedMovementClipset(ped, preset.walkClipSet, 0.25)

    if preset.duration then
        SetTimeout(preset.duration, function()
            ResetPedMovementClipset(PlayerPedId(), 0.25)
            RemoveClipSet(preset.walkClipSet)
        end)
    end
end

local function playCamShake(preset)
    if not preset.camShake then return end
    ShakeGameplayCam(preset.camShake.name, preset.camShake.intensity or 0.3)
    if preset.duration then
        SetTimeout(preset.duration, function()
            StopGameplayCamShaking(true)
        end)
    end
end

local function triggerOverdose()
    local ped = PlayerPedId()
    QBCore.Functions.Notify(Config.Overdose.notifyMessage, 'error', 6000)

    SetEntityHealth(ped, math.max(GetEntityHealth(ped) + Config.Overdose.health, 1))
    SetPedArmour(ped, math.max(GetPedArmour(ped) + Config.Overdose.armor, 0))

    SetPedToRagdoll(ped, Config.Overdose.ragdollTimeMs, Config.Overdose.ragdollTimeMs, 0, false, false, false)

    if Config.Overdose.dispatchAlert then
        TriggerEvent('vbrp-drugcreator:client:triggerDispatch', 'overdose')
    end
end

---Applies an effect preset by name to the local player. Called after
---consuming a drug item crafted through this resource.
---@param presetName string
function ApplyDrugEffect(presetName)
    local preset = Config.EffectPresets[presetName]
    if not preset then return end

    if preset.overdoseChance and math.random(100) <= preset.overdoseChance then
        triggerOverdose()
        return
    end

    playScreenEffect(preset)
    playWalkClipSet(preset)
    playCamShake(preset)
    applyHealthArmor(preset)
    applyStatusDelta(preset.statusDelta)

    if preset.customHandler and Config.CustomEffectHandlers[preset.customHandler] then
        Config.CustomEffectHandlers[preset.customHandler](preset)
    end
end

RegisterNetEvent('vbrp-drugcreator:client:consumeDrug', function(presetName)
    ApplyDrugEffect(presetName)
end)
