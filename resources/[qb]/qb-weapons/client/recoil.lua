-- Heavy/realistic recoil profile. Values are pitch-kick strength per shot;
-- climb (full-auto) weapons ramp harder than they recover, matching real-world muzzle rise.
local recoils = {
    -- Handguns (snappy, short kick)
    [`weapon_pistol`] = 1.1,
    [`weapon_pistol_mk2`] = 1.3,
    [`weapon_combatpistol`] = 1.0,
    [`weapon_appistol`] = 1.2,
    [`weapon_stungun`] = 0.1,
    [`weapon_pistol50`] = 2.2,
    [`weapon_snspistol`] = 0.9,
    [`weapon_heavypistol`] = 1.5,
    [`weapon_vintagepistol`] = 1.1,
    [`weapon_flaregun`] = 1.6,
    [`weapon_marksmanpistol`] = 2.4,
    [`weapon_revolver`] = 2.0,
    [`weapon_revolver_mk2`] = 2.0,
    [`weapon_doubleaction`] = 1.4,
    [`weapon_snspistol_mk2`] = 1.0,
    [`weapon_raypistol`] = 1.0,
    [`weapon_ceramicpistol`] = 1.0,
    [`weapon_navyrevolver`] = 1.8,
    [`weapon_gadgetpistol`] = 0.9,
    [`weapon_pistolxm3`] = 1.3,

    -- Submachine Guns (moderate climb, fast follow-up)
    [`weapon_microsmg`] = 1.6,
    [`weapon_smg`] = 1.4,
    [`weapon_smg_mk2`] = 1.3,
    [`weapon_assaultsmg`] = 1.4,
    [`weapon_combatpdw`] = 1.5,
    [`weapon_machinepistol`] = 1.5,
    [`weapon_minismg`] = 1.2,
    [`weapon_raycarbine`] = 1.3,
    [`weapon_tecpistol`] = 1.3,

    -- Shotguns (very heavy single-shot kick)
    [`weapon_pumpshotgun`] = 2.6,
    [`weapon_sawnoffshotgun`] = 2.8,
    [`weapon_assaultshotgun`] = 2.2,
    [`weapon_bullpupshotgun`] = 2.0,
    [`weapon_musket`] = 2.6,
    [`weapon_heavyshotgun`] = 2.4,
    [`weapon_dbshotgun`] = 2.8,
    [`weapon_autoshotgun`] = 2.0,
    [`weapon_pumpshotgun_mk2`] = 2.6,
    [`weapon_combatshotgun`] = 2.2,

    -- Assault Rifles (strong climb on auto)
    [`weapon_assaultrifle`] = 2.0,
    [`weapon_assaultrifle_mk2`] = 2.0,
    [`weapon_carbinerifle`] = 2.1,
    [`weapon_carbinerifle_mk2`] = 2.1,
    [`weapon_advancedrifle`] = 1.9,
    [`weapon_specialcarbine`] = 2.0,
    [`weapon_bullpuprifle`] = 1.9,
    [`weapon_compactrifle`] = 1.8,
    [`weapon_specialcarbine_mk2`] = 2.0,
    [`weapon_bullpuprifle_mk2`] = 1.9,
    [`weapon_militaryrifle`] = 2.2,
    [`weapon_heavyrifle`] = 2.3,
    [`weapon_tacticalrifle`] = 2.0,

    -- Light Machine Guns (heaviest sustained climb)
    [`weapon_mg`] = 2.6,
    [`weapon_combatmg`] = 2.7,
    [`weapon_gusenberg`] = 2.4,
    [`weapon_combatmg_mk2`] = 2.7,

    -- Sniper Rifles (massive single kick, no auto)
    [`weapon_sniperrifle`] = 3.2,
    [`weapon_heavysniper`] = 3.8,
    [`weapon_marksmanrifle`] = 2.6,
    [`weapon_remotesniper`] = 3.2,
    [`weapon_heavysniper_mk2`] = 3.6,
    [`weapon_marksmanrifle_mk2`] = 2.6,
    [`weapon_precisionrifle`] = 2.8,

    -- Heavy Weapons
    [`weapon_rpg`] = 0.0,
    [`weapon_grenadelauncher`] = 1.8,
    [`weapon_grenadelauncher_smoke`] = 1.8,
    [`weapon_minigun`] = 1.6,
    [`weapon_firework`] = 1.0,
    [`weapon_railgun`] = 3.0,
    [`weapon_hominglauncher`] = 0.0,
    [`weapon_compactlauncher`] = 1.4,
    [`weapon_rayminigun`] = 1.5,

    -- Custom Weapons (NoobySloth Custom-Weapons pack)
    [`weapon_ak47`] = 2.2,
    [`weapon_de`] = 1.9,
    [`weapon_fnx45`] = 1.3,
    [`weapon_m4`] = 2.0,
    [`weapon_hk416`] = 2.0,
    [`weapon_mk14`] = 2.4,
    [`weapon_m110`] = 2.6,
    [`weapon_huntingrifle`] = 2.8,
    [`weapon_ar15`] = 2.0,
    [`weapon_m9`] = 1.2,
    [`weapon_m70`] = 2.4,
    [`weapon_m1911`] = 1.3,
    [`weapon_mac10`] = 1.7,
    [`weapon_uzi`] = 1.6,
    [`weapon_mp9`] = 1.5,
    [`weapon_mossberg`] = 2.6,
    [`weapon_remington`] = 2.6,
    [`weapon_scarh`] = 2.2,
    [`weapon_mp5`] = 1.5,
    [`weapon_ak74`] = 2.1,
    [`weapon_aks74`] = 1.9,
    [`weapon_glock18c`] = 1.1,
    [`weapon_glock22`] = 1.1,
    [`weapon_perforator`] = 1.9,
}

-- How much of a weapon's kick recovers between shots. Lower = climbs harder and settles slower (heavy realism).
local RECOVERY_SETTLE_RATE = 0.35

-- Recoil is applied by ONE worker thread that drains a list of pending kicks, instead of one
-- thread per shot (full-auto used to spawn dozens of overlapping Wait(0) threads). Each pending
-- kick still gets 0.22 (third person) / 1.1 (first person) of pitch per frame until its budget is
-- spent, so the feel is identical; the camera native is just called once per frame.
-- The worker exists only while a kick is pending, so nothing runs per frame when not shooting.
-- (Damage multipliers are NOT here: realistic-weapons owns them. This file is camera kick only.)
local MAX_PENDING_KICKS = 16
local pendingKicks = {}
local kickWorker = false

local function startKickWorker()
    if kickWorker then return end
    kickWorker = true
    CreateThread(function()
        while #pendingKicks > 0 do
            Wait(0)
            local firstPerson = GetFollowPedCamViewMode() == 4
            local pitchStep = 0.0
            local lowKick = false
            for i = #pendingKicks, 1, -1 do
                local k = pendingKicks[i]
                if firstPerson then
                    if k.budget > 0.1 then
                        pitchStep = pitchStep + 1.1
                        k.budget = k.budget - 1.1
                    else
                        pitchStep = pitchStep + 0.05
                        k.budget = k.budget - 0.1
                        lowKick = true
                    end
                else
                    pitchStep = pitchStep + 0.22
                    k.budget = k.budget - 0.22
                end
                if k.budget <= 0 then
                    table.remove(pendingKicks, i)
                end
            end
            local p = GetGameplayCamRelativePitch()
            if firstPerson then
                SetGameplayCamRelativePitch(p + pitchStep, lowKick and 0.333 or RECOVERY_SETTLE_RATE)
            else
                SetGameplayCamRelativePitch(p + pitchStep, 0.12)
            end
        end
        kickWorker = false
    end)
end

AddEventHandler('CEventGunShot', function(entities, eventEntity, args)
    local ped = PlayerPedId()
    if eventEntity ~= ped then return end
    if IsPedDoingDriveby(ped) then return end
    local weap = GetSelectedPedWeapon(ped)
    local kick = recoils[weap]
    if not kick or kick == 0 then return end

    if #pendingKicks < MAX_PENDING_KICKS then
        pendingKicks[#pendingKicks + 1] = { budget = kick }
    end
    startKickWorker()
end)
