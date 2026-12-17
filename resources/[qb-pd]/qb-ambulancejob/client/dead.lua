local deadAnimDict = 'dead'
local deadAnim = 'dead_a'
deathTime = 0

-- Functions

local function loadAnimDict(dict)
    while (not HasAnimDictLoaded(dict)) do
        RequestAnimDict(dict)
        Wait(5)
    end
end

function OnDeath()
    if not isDead then
        isDead = true
        TriggerServerEvent('hospital:server:SetDeathStatus', true)
        TriggerServerEvent('InteractSound_SV:PlayOnSource', 'demo', 0.1)
        local player = PlayerPedId()

        while GetEntitySpeed(player) > 0.5 or IsPedRagdoll(player) do
            Wait(10)
        end

        if isDead then
            local pos = GetEntityCoords(player)
            local heading = GetEntityHeading(player)

            local ped = PlayerPedId()
            if IsPedInAnyVehicle(ped) then
                local veh = GetVehiclePedIsIn(ped)
                local vehseats = GetVehicleModelNumberOfSeats(GetHashKey(GetEntityModel(veh)))
                for i = -1, vehseats do
                    local occupant = GetPedInVehicleSeat(veh, i)
                    if occupant == ped then
                        NetworkResurrectLocalPlayer(pos.x, pos.y, pos.z + 0.5, heading, true, false)
                        SetPedIntoVehicle(ped, veh, i)
                    end
                end
            else
                NetworkResurrectLocalPlayer(pos.x, pos.y, pos.z + 0.5, heading, true, false)
            end

            SetEntityInvincible(player, true)
            SetEntityHealth(player, GetEntityMaxHealth(player))
            if IsPedInAnyVehicle(player, false) then
                loadAnimDict('veh@low@front_ps@idle_duck')
                TaskPlayAnim(player, 'veh@low@front_ps@idle_duck', 'sit', 1.0, 1.0, -1, 1, 0, 0, 0, 0)
            else
                loadAnimDict(deadAnimDict)
                TaskPlayAnim(player, deadAnimDict, deadAnim, 1.0, 1.0, -1, 1, 0, 0, 0, 0)
            end
            TriggerServerEvent('hospital:server:ambulanceAlert', Lang:t('info.civ_died'))
        end
    end
end

-- counts the respawn timer down; the hold-to-respawn key is handled in the control thread below
function DeathTimer()
    while isDead do
        Wait(1000)
        deathTime = deathTime - 1
    end
end

-- UI state (NUI is html/index.html)
local deathTimeMax = 0
local uiMode = nil -- 'downed' | 'dead' | 'hide' | nil
local holdStart = nil
local holdProgress = 0.0
local respawning = false
local respawnSentAt = 0
local dramaOn = false
local lastActive = 0
local deathCause, causeAt = nil, 0       -- what put the player down ('Pistol', 'Vehicle'...), nil when unknown
local hospitalInfo, hospitalAt = nil, 0  -- respawn hospital shown on the screen, refreshed every 2 s

local setDrama

-- other files (hospital bed, killcam) drive the same NUI through this
function VBRPDeathUI(data)
    data.action = 'state'
    uiMode = data.mode
    -- the killcam overlay wants a clean picture, no red/grey screen effect under it
    if data.mode == 'treat' or data.mode == 'bed' or data.mode == 'hide' or data.mode == 'killcam' then setDrama('hide') end
    SendNUIMessage(data)
end

function setDrama(mode)
    if mode == 'dead' then
        SetTimecycleModifier('NG_deathfail_BW_base')
        SetTimecycleModifierStrength(0.9)
        AnimpostfxPlay('DeathFailOut', 0, true)
        dramaOn = true
    elseif mode == 'downed' then
        AnimpostfxStop('DeathFailOut')
        SetTimecycleModifier('REDMIST_blend')
        SetTimecycleModifierStrength(0.55)
        dramaOn = true
    elseif dramaOn then
        AnimpostfxStop('DeathFailOut')
        ClearTimecycleModifier()
        dramaOn = false
    end
end

local function injuryList()
    local list = {}
    for i = 1, #injured do
        local v = injured[i]
        if v and v.severity and v.severity > 0 then
            list[#list + 1] = { label = v.label, sev = v.severity, state = Config.WoundStates[v.severity] }
        end
        if #list >= 5 then break end
    end
    return list
end

local function bleedLabel()
    local level = tonumber(isBleeding) or 0
    if level > 0 and Config.BleedingStates[level] then return Config.BleedingStates[level].label end
    return nil
end

-- where the hold-E respawn will wake the player up: same choice as hospital:client:RespawnAtHospital (main.lua)
local function findRespawnHospital()
    local coords = GetEntityCoords(PlayerPedId())
    local pdata = QBCore.Functions.GetPlayerData()
    if pdata and pdata.metadata and (tonumber(pdata.metadata['injail']) or 0) > 0 then
        -- jailed players go to the prison infirmary instead (server/main.lua)
        local bed = Config.Locations['jailbeds'] and Config.Locations['jailbeds'][1]
        if not bed then return nil end
        return { name = 'Prison Infirmary', distance = math.floor(#(vector3(bed.coords.x, bed.coords.y, bed.coords.z) - coords) + 0.5) }
    end
    local hospital = Config.Locations['hospital'][GetRespawnHospitalIndex()]
    if not hospital then return nil end
    return { name = hospital['name'], distance = math.floor(#(hospital['location'] - coords) + 0.5) }
end

local function respawnHospital()
    local now = GetGameTimer()
    if now - hospitalAt < 2000 then return hospitalInfo end
    hospitalAt = now
    -- an error here must never kill the UI thread
    local ok, info = pcall(findRespawnHospital)
    hospitalInfo = ok and info or nil
    return hospitalInfo
end

-- fresh death (not in laststand yet): remember the cause and start the killcam (client/killcam.lua, own thread)
local function onFreshDeath(victim, attacker, weapon)
    if not weapon or weapon == 0 then weapon = GetPedCauseOfDeath(victim) end
    local now = GetGameTimer()
    -- the event fires several times for one death: the first one with a known cause wins
    if not deathCause or now - causeAt > 10000 then
        deathCause, causeAt = VBRPDeathCauseLabel(attacker, weapon), now
    end
    VBRPStartKillcam(victim, attacker, weapon)
end

-- killed while in laststand: the finishing blow is the cause of death
local function onFinishingBlow(victim, attacker, weapon)
    if not weapon or weapon == 0 then weapon = GetPedCauseOfDeath(victim) end
    local label = VBRPDeathCauseLabel(attacker, weapon)
    if label then deathCause, causeAt = label, GetGameTimer() end
end

-- Damage Handler

AddEventHandler('gameEventTriggered', function(event, data)
    if event == 'CEventNetworkEntityDamage' then
        local victim, attacker, victimDied, weapon = data[1], data[2], data[4], data[7]
        if not IsEntityAPed(victim) then return end
        if victimDied and NetworkGetPlayerIndexFromPed(victim) == PlayerId() and IsEntityDead(PlayerPedId()) then
            if not InLaststand then
                if not isDead then
                    -- capture the killer before SetLaststand yields; a killcam problem must never block the death flow
                    local ok, err = pcall(onFreshDeath, victim, attacker, weapon)
                    if not ok then print(('[qb-ambulancejob] death cause/killcam: %s'):format(tostring(err))) end
                end
                SetLaststand(true)
            elseif InLaststand and not isDead then
                pcall(onFinishingBlow, victim, attacker, weapon)
                SetLaststand(false)
                local playerid = NetworkGetPlayerIndexFromPed(victim)
                local playerName = GetPlayerName(playerid) .. ' ' .. '(' .. GetPlayerServerId(playerid) .. ')' or Lang:t('info.self_death')
                local killerId = NetworkGetPlayerIndexFromPed(attacker)
                local killerName = GetPlayerName(killerId) .. ' ' .. '(' .. GetPlayerServerId(killerId) .. ')' or Lang:t('info.self_death')
                local weaponLabel = (QBCore.Shared.Weapons and QBCore.Shared.Weapons[weapon] and QBCore.Shared.Weapons[weapon].label) or 'Unknown'
                local weaponName = (QBCore.Shared.Weapons and QBCore.Shared.Weapons[weapon] and QBCore.Shared.Weapons[weapon].name) or 'Unknown'
                TriggerServerEvent('qb-log:server:CreateLog', 'death', Lang:t('logs.death_log_title', { playername = playerName, playerid = GetPlayerServerId(playerid) }), 'red', Lang:t('logs.death_log_message', { killername = killerName, playername = playerName, weaponlabel = weaponLabel, weaponname = weaponName }))
                deathTime = Config.DeathTime
                OnDeath()
                DeathTimer()
            end
        end
    end
end)

-- a revive or logout ends this death: the next one starts with an unknown cause
RegisterNetEvent('hospital:client:Revive', function()
    deathCause, causeAt = nil, 0
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    deathCause, causeAt = nil, 0
end)

-- Threads

emsNotified = false

CreateThread(function()
    while true do
        local sleep = 1000
        if isDead or InLaststand then
            sleep = 5
            local ped = PlayerPedId()
            if IsPauseMenuActive() then
                SetFrontendActive(false)
            end
            DisableAllControlActions(0)
            EnableControlAction(0, 1, true)
            EnableControlAction(0, 2, true)
            EnableControlAction(0, 245, true)
            EnableControlAction(0, 38, true)
            EnableControlAction(0, 0, true)
            EnableControlAction(0, 322, true)
            EnableControlAction(0, 288, true)
            EnableControlAction(0, 213, true)
            EnableControlAction(0, 249, true)
            EnableControlAction(0, 46, true)
            EnableControlAction(0, 47, true)

            if isDead then
                if not isInHospitalBed then
                    -- G: call for help again
                    if IsControlJustPressed(0, 47) and not emsNotified then
                        TriggerServerEvent('hospital:server:ambulanceAlert', Lang:t('info.civ_died'))
                        emsNotified = true
                    end

                    -- hold E (Config.RespawnHold seconds) once the timer is over
                    if deathTime <= 0 and not respawning then
                        if IsControlPressed(0, 38) then
                            holdStart = holdStart or GetGameTimer()
                            holdProgress = math.min(1.0, (GetGameTimer() - holdStart) / ((Config.RespawnHold or 5) * 1000))
                            if holdProgress >= 1.0 then
                                respawning = true
                                respawnSentAt = GetGameTimer()
                                holdStart, holdProgress = nil, 0.0
                                TriggerEvent('hospital:client:RespawnAtHospital')
                            end
                        else
                            holdStart, holdProgress = nil, 0.0
                        end
                    else
                        holdStart, holdProgress = nil, 0.0
                    end
                    -- the server refused (no bed / no money): allow another try
                    if respawning and GetGameTimer() - respawnSentAt > 15000 then respawning = false end
                end

                if IsPedInAnyVehicle(ped, false) then
                    loadAnimDict('veh@low@front_ps@idle_duck')
                    if not IsEntityPlayingAnim(ped, 'veh@low@front_ps@idle_duck', 'sit', 3) then
                        TaskPlayAnim(ped, 'veh@low@front_ps@idle_duck', 'sit', 1.0, 1.0, -1, 1, 0, 0, 0, 0)
                    end
                else
                    if isInHospitalBed then
                        if not IsEntityPlayingAnim(ped, inBedDict, inBedAnim, 3) then
                            loadAnimDict(inBedDict)
                            TaskPlayAnim(ped, inBedDict, inBedAnim, 1.0, 1.0, -1, 1, 0, 0, 0, 0)
                        end
                    else
                        if not IsEntityPlayingAnim(ped, deadAnimDict, deadAnim, 3) then
                            loadAnimDict(deadAnimDict)
                            TaskPlayAnim(ped, deadAnimDict, deadAnim, 1.0, 1.0, -1, 1, 0, 0, 0, 0)
                        end
                    end
                end

                SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
            elseif InLaststand then
                sleep = 5

                if LaststandTime <= Config.MinimumRevive then
                    if IsControlJustPressed(0, 47) and not emsNotified then
                        TriggerServerEvent('hospital:server:ambulanceAlert', Lang:t('info.civ_down'))
                        emsNotified = true
                    end
                end

                if not isEscorted then
                    if IsPedInAnyVehicle(ped, false) then
                        loadAnimDict('veh@low@front_ps@idle_duck')
                        if not IsEntityPlayingAnim(ped, 'veh@low@front_ps@idle_duck', 'sit', 3) then
                            TaskPlayAnim(ped, 'veh@low@front_ps@idle_duck', 'sit', 1.0, 1.0, -1, 1, 0, 0, 0, 0)
                        end
                    else
                        loadAnimDict(lastStandDict)
                        if not IsEntityPlayingAnim(ped, lastStandDict, lastStandAnim, 3) then
                            TaskPlayAnim(ped, lastStandDict, lastStandAnim, 1.0, 1.0, -1, 1, 0, 0, 0, 0)
                        end
                    end
                else
                    if IsPedInAnyVehicle(ped, false) then
                        loadAnimDict('veh@low@front_ps@idle_duck')
                        if IsEntityPlayingAnim(ped, 'veh@low@front_ps@idle_duck', 'sit', 3) then
                            StopAnimTask(ped, 'veh@low@front_ps@idle_duck', 'sit', 3)
                        end
                    else
                        loadAnimDict(lastStandDict)
                        if IsEntityPlayingAnim(ped, lastStandDict, lastStandAnim, 3) then
                            StopAnimTask(ped, lastStandDict, lastStandAnim, 3)
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- NUI driver: pushes the state ~7x per second while downed or dead, hides it again afterwards
CreateThread(function()
    while true do
        local sleep = 700
        if isInHospitalBed then
            -- the hospital bed screen is driven from main.lua
        elseif VBRPKillcamActive and VBRPKillcamActive() then
            -- the killcam (killcam.lua) owns the screen; it sends 'hide' when done and the branch below resumes
            sleep = 140
        elseif isDead or InLaststand then
            sleep = 140
            lastActive = GetGameTimer()
            local dead = isDead
            if dead then
                if deathTime > deathTimeMax then deathTimeMax = deathTime end
            else
                deathTimeMax = 0
                respawning = false
            end
            local mode = dead and 'dead' or 'downed'
            if uiMode ~= mode then setDrama(mode) end
            local lastHelp = dead or LaststandTime <= Config.MinimumRevive
            VBRPDeathUI({
                mode = mode,
                time = dead and math.max(deathTime, 0) or LaststandTime,
                total = dead and math.max(deathTimeMax, 1) or Config.ReviveInterval,
                helpIn = dead and 0 or math.max(LaststandTime - Config.MinimumRevive, 0),
                ems = doctorCount or 0,
                notified = emsNotified and true or false,
                canCall = lastHelp,
                hold = holdProgress,
                bill = Config.BillCost,
                wipe = Config.WipeInventoryOnRespawn and true or false,
                bleed = bleedLabel(),
                injuries = injuryList(),
                cause = deathCause,
                hospital = respawnHospital(),
                tips = Config.DeathTips,
            })
        elseif uiMode and uiMode ~= 'hide' and GetGameTimer() - lastActive > 1200 then
            -- grace period so the downed -> dead hand-over does not flicker the screen off
            deathTimeMax = 0
            respawning = false
            holdStart, holdProgress = nil, 0.0
            setDrama('hide')
            VBRPDeathUI({ mode = 'hide' })
        end
        Wait(sleep)
    end
end)
