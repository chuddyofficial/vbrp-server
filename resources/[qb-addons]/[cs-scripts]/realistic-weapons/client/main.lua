-- realistic-weapons (client)
-- Damage model and ownership are documented at the top of config.lua.
-- Everything here is event driven or slept: nothing runs per frame unless a heavy weapon
-- is fatiguing the player's sprint (a few seconds at most).

local UNARMED = `WEAPON_UNARMED`

-- BOOL natives may come back as a Lua boolean or as 0/1 depending on the runtime, so every
-- native result goes through this helper instead of comparing with == 1.
local function isTrue(v)
    return v == true or v == 1
end

-- Group hashes (GetWeapontypeGroup returns the hash of the weapons.meta <Group> tag).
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

local groupCache = {}  -- [weaponHash] = group name or false
local appliedMods = {} -- [weaponHash] = modifier we set (so we can reset on stop / re-apply)
local swayCache = {}   -- [weaponHash] = degrees (0 = none)

local function groupOf(hash)
    local cached = groupCache[hash]
    if cached ~= nil then return cached end
    local g = (Config.WeaponGroupOverride and Config.WeaponGroupOverride[hash]) or GROUPS[GetWeapontypeGroup(hash)] or false
    groupCache[hash] = g
    return g
end

-- Multiplier lookup: per-weapon override > group default > nil (leave the weapon alone).
local function modifierFor(hash)
    local m = Config.DamageModifiers and Config.DamageModifiers[hash]
    if m then return m end
    local g = groupOf(hash)
    if g and Config.GroupDamage then return Config.GroupDamage[g] end
    return nil
end

local function applyModifier(hash, modifier)
    if not modifier then return end
    if appliedMods[hash] == modifier then return end
    SetWeaponDamageModifier(hash, modifier + 0.0)
    appliedMods[hash] = modifier
end

local function applyAllOverrides()
    if not Config.Enabled then return end
    for hash, modifier in pairs(Config.DamageModifiers or {}) do
        applyModifier(hash, modifier)
    end
    local pm = Config.Melee and Config.Melee.PlayerMultiplier or 1.0
    if pm ~= 1.0 then
        SetPlayerMeleeWeaponDamageModifier(PlayerId(), pm + 0.0)
    end
end

local function resetAll()
    for hash in pairs(appliedMods) do
        SetWeaponDamageModifier(hash, 1.0)
    end
    appliedMods = {}
    local pm = Config.Melee and Config.Melee.PlayerMultiplier or 1.0
    if pm ~= 1.0 then
        SetPlayerMeleeWeaponDamageModifier(PlayerId(), 1.0)
    end
end

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    resetAll()
end)

-- A new character loading in re-asserts everything (idempotent SET, so never stacks).
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    appliedMods = {}
    applyAllOverrides()
end)

CreateThread(applyAllOverrides)

-- Particle assets, loaded once with a timeout (the old code busy-waited forever).
local ptfxReady = {}
CreateThread(function()
    local wanted = {}
    if Config.MuzzleSmoke.enabled then wanted[Config.MuzzleSmoke.assetDict] = true end
    if Config.HandSmoke.enabled then wanted[Config.HandSmoke.assetDict] = true end
    for dict in pairs(wanted) do
        RequestNamedPtfxAsset(dict)
        local timeout = GetGameTimer() + 5000
        while not HasNamedPtfxAssetLoaded(dict) and GetGameTimer() < timeout do
            Wait(50)
        end
        ptfxReady[dict] = HasNamedPtfxAssetLoaded(dict)
    end
end)

math.randomseed(GetGameTimer())

local function swayFor(weap)
    local cached = swayCache[weap]
    if cached ~= nil then return cached end
    local s = Config.AutoFireSway and Config.AutoFireSway[weap]
    if s == nil then
        local g = groupOf(weap)
        s = (g and Config.GroupAutoSway and Config.GroupAutoSway[g]) or 0
    end
    swayCache[weap] = s
    return s
end

-- Muzzle smoke + random auto-fire sway. Separate from qb-weapons recoil (camera pitch kick).
AddEventHandler('CEventGunShot', function(entities, eventEntity, args)
    if not Config.Enabled then return end
    local ped = PlayerPedId()
    if eventEntity ~= ped then return end
    if isTrue(IsPedDoingDriveby(ped)) then return end

    local silenced = isTrue(IsPedCurrentWeaponSilenced(ped))

    local smoke = Config.MuzzleSmoke
    if smoke.enabled and ptfxReady[smoke.assetDict] and not (silenced and smoke.skipWhenSilenced) then
        local weaponObj = GetCurrentPedWeaponEntityIndex(ped)
        -- StartParticleFxNonLoopedOnPedBone only works on ped bones, not object/weapon bones,
        -- so the muzzle position is read off the weapon object and spawned at that world coord.
        if weaponObj ~= 0 and DoesEntityExist(weaponObj) then
            local boneIndex = GetEntityBoneIndexByName(weaponObj, smoke.boneName)
            if boneIndex ~= -1 then
                local coords = GetWorldPositionOfEntityBone(weaponObj, boneIndex)
                local rot = GetEntityRotation(weaponObj, 2)
                UseParticleFxAssetNextCall(smoke.assetDict)
                StartParticleFxNonLoopedAtCoord(smoke.assetName, coords.x, coords.y, coords.z,
                    rot.x, rot.y, rot.z, smoke.scale, false, false, false)
            end
        end
    end

    local hand = Config.HandSmoke
    if hand.enabled and ptfxReady[hand.assetDict] then
        local boneIndex = GetPedBoneIndex(ped, GetHashKey(hand.boneName))
        if boneIndex ~= -1 then
            UseParticleFxAssetNextCall(hand.assetDict)
            StartParticleFxNonLoopedOnPedBone(hand.assetName, ped,
                hand.offset.x, hand.offset.y, hand.offset.z,
                hand.rotation.x, hand.rotation.y, hand.rotation.z,
                boneIndex, hand.scale, false, false, false)
        end
    end

    local weap = GetSelectedPedWeapon(ped)
    local sway = swayFor(weap)
    if not sway or sway == 0 then return end

    local headingJitter = (math.random() * 2 - 1) * sway
    local pitchJitter = (math.random() * 2 - 1) * (sway * 0.5)
    SetGameplayCamRelativeHeading(GetGameplayCamRelativeHeading() + headingJitter)
    SetGameplayCamRelativePitch(GetGameplayCamRelativePitch() + pitchJitter, 0.15)
end)

-- Heavy weapon sprint fatigue ------------------------------------------------------------
local fatigued = false
local fatigueThread = false

local function startFatigueBlock()
    if fatigueThread then return end
    fatigueThread = true
    CreateThread(function()
        -- Input-only block: nothing persistent is changed, so it can never get stuck.
        while fatigued do
            DisableControlAction(0, 21, true)
            Wait(0)
        end
        fatigueThread = false
    end)
end

local function isHeavy(weap)
    local hw = Config.HeavyWeapons
    if not hw or not hw.Enabled then return false end
    if hw.Exclude and hw.Exclude[weap] then return false end
    if hw.Weapons and hw.Weapons[weap] then return true end
    local g = groupOf(weap)
    return g and hw.Groups and hw.Groups[g] or false
end

-- Main state loop: one cheap poll, slept by state --------------------------------------------
-- unarmed: 500 ms. firearm in hand: ReloadCheckInterval (100 ms). Handles
--   * applying the damage modifier for whatever weapon was just drawn (covers weapons that
--     are not in the override table via the group fallback),
--   * reload interruption (animation level),
--   * heavy weapon sprint budget.
CreateThread(function()
    local currentWeapon = 0
    local clipSize = 0
    local heavy = false
    local lastHealth, lastArmor = 0, 0
    local sprintMs = 0
    local lastTick = GetGameTimer()

    while true do
        local sleep = 500
        if Config.Enabled then
            local ped = PlayerPedId()
            local weap = GetSelectedPedWeapon(ped)

            if weap ~= currentWeapon then
                currentWeapon = weap
                clipSize = 0
                heavy = false
                sprintMs = 0
                fatigued = false
                if weap ~= UNARMED then
                    applyModifier(weap, modifierFor(weap))
                    clipSize = GetWeaponClipSize(weap) or 0
                    heavy = isHeavy(weap)
                end
                lastHealth = GetEntityHealth(ped)
                lastArmor = GetPedArmour(ped)
            end

            if weap ~= UNARMED then
                sleep = Config.ReloadCheckInterval or 100
                local now = GetGameTimer()
                local dt = now - lastTick
                lastTick = now

                if heavy then
                    local sprinting = isTrue(IsPedSprinting(ped))
                    local hw = Config.HeavyWeapons
                    if sprinting and not fatigued then
                        sprintMs = sprintMs + dt
                        if sprintMs >= (hw.SprintSeconds or 6) * 1000 then
                            fatigued = true
                            startFatigueBlock()
                        end
                    elseif fatigued then
                        sprintMs = sprintMs - dt * ((hw.SprintSeconds or 6) / (hw.RecoverSeconds or 4))
                        if sprintMs <= 0 then
                            sprintMs = 0
                            fatigued = false
                        end
                    elseif sprintMs > 0 then
                        sprintMs = math.max(0, sprintMs - dt)
                    end
                end

                if clipSize > 0 then
                    local health = GetEntityHealth(ped)
                    local armor = GetPedArmour(ped)
                    local tookDamage = health < lastHealth or armor < lastArmor
                    lastHealth = health
                    lastArmor = armor

                    if isTrue(IsPedReloading(ped)) then
                        local interrupt = (Config.InterruptReloadOnDamage and tookDamage)
                            or (Config.InterruptReloadOnSprint and isTrue(IsPedSprinting(ped)))
                        if interrupt then
                            ClearPedTasks(ped)
                        end
                    elseif Config.EnableEmptyMagLockout and not tookDamage then
                        local _, inClip = GetAmmoInClip(ped, weap)
                        if inClip == 0 and GetAmmoInPedWeapon(ped, weap) > 0 then
                            MakePedReload(ped)
                        end
                    end
                end
            else
                lastTick = GetGameTimer()
            end
        end
        Wait(sleep)
    end
end)
