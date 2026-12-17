local QBCore = exports['qb-core']:GetCoreObject()

-- Only one timed hydrant action at a time. Set when a server-approved action starts (not when a request is
-- merely sent, so a refused request can never leave the flag stuck) and always cleared in finish/cancel.
local busy = false
local current = nil -- { prop, sound } of the running action, for cleanup on resource stop

-- ═══════════════════════════════════════════
--  HELPERS
-- ═══════════════════════════════════════════

local function faceCoords(coords)
    local ped = PlayerPedId()
    local pedCoords = GetEntityCoords(ped)
    SetEntityHeading(ped, GetHeadingFromVector_2d(coords.x - pedCoords.x, coords.y - pedCoords.y))
end

local function attachToolProp(animConfig)
    if not animConfig.prop or not Hydrant_LoadModel(animConfig.prop) then return nil end

    local ped = PlayerPedId()
    local boneIndex = GetPedBoneIndex(ped, animConfig.boneId)
    local p = animConfig.propPlacement or { 0, 0, 0, 0, 0, 0 }
    local object = CreateObject(animConfig.prop, 0.0, 0.0, 0.0, true, true, false)
    AttachEntityToEntity(object, ped, boneIndex, p[1], p[2], p[3], p[4], p[5], p[6], true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(animConfig.prop)
    return object
end

-- Starts the animation / prop / sound of an action. Returns the handles so they can be released.
local function startAnim(animConfig)
    local handles = { prop = nil, sound = nil }
    if not animConfig or not animConfig.dict then return handles end

    local ped = PlayerPedId()
    if Hydrant_LoadAnimDict(animConfig.dict) then
        TaskPlayAnim(ped, animConfig.dict, animConfig.clip, 8.0, -8.0, -1, animConfig.flag, 0, false, false, false)
    end
    handles.prop = attachToolProp(animConfig)

    if animConfig.sound then
        handles.sound = GetSoundId()
        PlaySoundFromEntity(handles.sound, animConfig.sound.name, ped, animConfig.sound.set, false, 0)
    end
    return handles
end

local function stopAnim(handles)
    if not handles then return end
    ClearPedTasks(PlayerPedId())
    if handles.prop and DoesEntityExist(handles.prop) then
        DeleteObject(handles.prop)
    end
    if handles.sound then
        StopSound(handles.sound)
        ReleaseSoundId(handles.sound)
    end
end

-- Runs one timed action: animation + progress bar, then onFinish() (which may block, e.g. a minigame).
-- `duration` is what the server issued the nonce for; the progress bar must last that long.
local function runAction(animConfig, duration, label, onFinish)
    if busy then return end
    if type(duration) ~= "number" or duration < 100 or duration > 120000 then return end
    if IsEntityDead(PlayerPedId()) then return end

    busy = true
    local handles = startAnim(animConfig)
    current = handles

    local function release()
        stopAnim(handles)
        current = nil
        busy = false
    end

    local ok, err = pcall(Progress.Run, {
        duration = duration,
        label = label,
        disableMovement = true,
        disableCombat = true,
        onFinish = function()
            stopAnim(handles)
            local finished, finishErr = pcall(onFinish)
            if not finished then
                print(("^1[cs-hydrant] action failed: %s^0"):format(tostring(finishErr)))
            end
            current = nil
            busy = false
        end,
        onCancel = function()
            release()
            Notify.Send(Loc('cancelled'), "error")
        end,
    })

    if not ok then
        print(("^1[cs-hydrant] progress failed: %s^0"):format(tostring(err)))
        release()
    end
end

local function validStart(coords, nonce)
    return Hydrant_ValidCoords(coords) and type(nonce) == "string"
end

-- ═══════════════════════════════════════════
--  UNSCREW
-- ═══════════════════════════════════════════

function Interactions_Unscrew(coords)
    if busy then return end
    faceCoords(coords)
    -- the server picks the tool and tells us which animation / difficulty to use
    TriggerServerEvent('cs-hydrant:server:requestUnscrew', coords)
end

RegisterNetEvent('cs-hydrant:client:startUnscrew', function(coords, nonce, duration, toolKey, skillDifficulty, toolSlot)
    if not validStart(coords, nonce) then return end

    local animConfig = Config.Animations[toolKey] or Config.Animations.hand
    runAction(animConfig, duration, Loc('unscrewing'), function()
        local skillResult = Minigame.RunSkillCheck(skillDifficulty)
        TriggerServerEvent('cs-hydrant:server:completeUnscrew', coords, nonce, toolKey, skillResult, toolSlot)
    end)
end)

-- ═══════════════════════════════════════════
--  DRINK
-- ═══════════════════════════════════════════

function Interactions_Drink(coords)
    if busy then return end
    faceCoords(coords)
    TriggerServerEvent('cs-hydrant:server:requestDrink', coords)
end

RegisterNetEvent('cs-hydrant:client:startDrink', function(coords, nonce)
    if not validStart(coords, nonce) then return end
    runAction(Config.Animations.drink, Config.DrinkTime, Loc('drinking'), function()
        TriggerServerEvent('cs-hydrant:server:completeDrink', coords, nonce)
    end)
end)

-- ═══════════════════════════════════════════
--  FILL BOTTLE
-- ═══════════════════════════════════════════

function Interactions_FillBottle(coords)
    if busy then return end
    faceCoords(coords)
    TriggerServerEvent('cs-hydrant:server:requestFillBottle', coords)
end

RegisterNetEvent('cs-hydrant:client:startFillBottle', function(coords, nonce)
    if not validStart(coords, nonce) then return end
    runAction(Config.Animations.fillBottle, Config.FillBottleTime, Loc('fillingBottle'), function()
        TriggerServerEvent('cs-hydrant:server:completeFillBottle', coords, nonce)
    end)
end)

-- ═══════════════════════════════════════════
--  CLOSE CAP / LOCK / UNLOCK
-- ═══════════════════════════════════════════

function Interactions_CloseCap(coords)
    TriggerServerEvent('cs-hydrant:server:closeCap', coords)
end

function Interactions_Lock(coords)
    TriggerServerEvent('cs-hydrant:server:lock', coords)
end

function Interactions_Unlock(coords)
    TriggerServerEvent('cs-hydrant:server:unlock', coords)
end

-- ═══════════════════════════════════════════
--  REPAIR (fire)
-- ═══════════════════════════════════════════

function Interactions_Repair(coords)
    if busy then return end
    faceCoords(coords)
    TriggerServerEvent('cs-hydrant:server:requestRepair', coords)
end

RegisterNetEvent('cs-hydrant:client:startRepair', function(coords, nonce)
    if not validStart(coords, nonce) then return end
    runAction(Config.Animations.repair, Config.RepairTime, Loc('repairing'), function()
        TriggerServerEvent('cs-hydrant:server:completeRepair', coords, nonce)
    end)
end)

-- ═══════════════════════════════════════════
--  FLUSH (fire)
-- ═══════════════════════════════════════════

function Interactions_Flush(coords)
    if busy then return end
    faceCoords(coords)
    TriggerServerEvent('cs-hydrant:server:requestFlush', coords)
end

RegisterNetEvent('cs-hydrant:client:startFlush', function(coords, nonce)
    if not validStart(coords, nonce) then return end
    runAction(nil, Config.FlushTime, Loc('flushing'), function()
        TriggerServerEvent('cs-hydrant:server:completeFlush', coords, nonce)
    end)
end)

-- ═══════════════════════════════════════════
--  THAW
-- ═══════════════════════════════════════════

function Interactions_Thaw(coords)
    if busy then return end
    faceCoords(coords)
    TriggerServerEvent('cs-hydrant:server:requestThaw', coords)
end

RegisterNetEvent('cs-hydrant:client:startThaw', function(coords, nonce)
    if not validStart(coords, nonce) then return end
    runAction(Config.Animations.thaw, Config.ThawTime, Loc('thawing'), function()
        TriggerServerEvent('cs-hydrant:server:completeThaw', coords, nonce)
    end)
end)

-- ═══════════════════════════════════════════
--  INSPECT
-- ═══════════════════════════════════════════

function Interactions_Inspect(coords)
    QBCore.Functions.TriggerCallback('cs-hydrant:server:inspect', function(result)
        if not result then return end
        if result.exact then
            Notify.Send(Loc('quality_inspect', ("%s (%.0f)"):format(result.label, result.exact)), "primary")
        else
            Notify.Send(Loc('quality_inspect', result.label), "primary")
        end
    end, coords)
end

-- ═══════════════════════════════════════════
--  GENERIC NOTIFY RELAY (server -> client)
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-hydrant:client:notify', function(message, notifyType)
    if type(message) ~= "string" then return end
    Notify.Send(message, notifyType)
end)

-- resource stop: do not leave a drill glued to the player's hand or a looping drill sound running
function Interactions_Cleanup()
    if current then
        stopAnim(current)
        current = nil
    end
    busy = false
end
