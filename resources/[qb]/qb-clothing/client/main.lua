local QBCore = exports['qb-core']:GetCoreObject()
local PlayerData = {}

-- menu session
local creatingCharacter = false      -- true while the menu is open (exported as IsCreatingCharacter)
local session = nil                  -- { mode, storeIndex, price, saving }
local previousSkin = nil             -- copy of the skin when the menu opened, used to revert and to detect changes
local myOutfits = {}                 -- [outfitId] = { name, skin } of the player's saved outfits
local presetOutfits = {}             -- [index] = job preset outfit
local customCamLocation = nil        -- fixed camera position for job wardrobes

-- store / wardrobe zones (key prompt path)
local inZone = false
local zoneKind = nil                 -- 'store' | 'room'
local zoneIndex = nil

local removeWear = false

local skinData = {
    ["face"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["face2"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["facemix"] = {
        skinMix = 0,
        shapeMix = 0,
        defaultSkinMix = 0.0,
        defaultShapeMix = 0.0,
    },
    ["pants"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["hair"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["eyebrows"] = {
        item = -1,
        texture = 1,
        defaultItem = -1,
        defaultTexture = 1,
    },
    ["beard"] = {
        item = -1,
        texture = 1,
        defaultItem = -1,
        defaultTexture = 1,
    },
    ["blush"] = {
        item = -1,
        texture = 1,
        defaultItem = -1,
        defaultTexture = 1,
    },
    ["lipstick"] = {
        item = -1,
        texture = 1,
        defaultItem = -1,
        defaultTexture = 1,
    },
    ["makeup"] = {
        item = -1,
        texture = 1,
        defaultItem = -1,
        defaultTexture = 1,
    },
    ["ageing"] = {
        item = -1,
        texture = 0,
        defaultItem = -1,
        defaultTexture = 0,
    },
    ["arms"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["t-shirt"] = {
        item = 1,
        texture = 0,
        defaultItem = 1,
        defaultTexture = 0,
    },
    ["torso2"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["vest"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["bag"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["shoes"] = {
        item = 0,
        texture = 0,
        defaultItem = 1,
        defaultTexture = 0,
    },
    ["mask"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["hat"] = {
        item = -1,
        texture = 0,
        defaultItem = -1,
        defaultTexture = 0,
    },
    ["glass"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["ear"] = {
        item = -1,
        texture = 0,
        defaultItem = -1,
        defaultTexture = 0,
    },
    ["watch"] = {
        item = -1,
        texture = 0,
        defaultItem = -1,
        defaultTexture = 0,
    },
    ["bracelet"] = {
        item = -1,
        texture = 0,
        defaultItem = -1,
        defaultTexture = 0,
    },
    ["accessory"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["decals"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["eye_color"] = {
        item = -1,
        texture = 0,
        defaultItem = -1,
        defaultTexture = 0,
    },
    ["moles"] = {
        item = 0,
        texture = 0,
        defaultItem = -1,
        defaultTexture = 0,
    },
    ["nose_0"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["nose_1"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["nose_2"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["nose_3"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },

    ["nose_4"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["nose_5"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["cheek_1"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["cheek_2"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["cheek_3"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["eye_opening"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["lips_thickness"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["jaw_bone_width"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["eyebrown_high"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["eyebrown_forward"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["jaw_bone_back_lenght"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["chimp_bone_lowering"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["chimp_bone_lenght"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["chimp_bone_width"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["chimp_hole"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
    ["neck_thikness"] = {
        item = 0,
        texture = 0,
        defaultItem = 0,
        defaultTexture = 0,
    },
}

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    TriggerServerEvent("qb-clothes:loadPlayerSkin")
    PlayerData = QBCore.Functions.GetPlayerData()
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(JobInfo)
    PlayerData.job = JobInfo
end)

RegisterNetEvent('QBCore:Client:OnGangUpdate', function(GangInfo)
    PlayerData.gang = GangInfo
end)

---------------------------------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------------------------------
local function L(key, subs) return Lang:t(key, subs) end

local function notify(message, kind)
    QBCore.Functions.Notify(message, kind or 'primary')
end

local function clamp(v, lo, hi)
    if hi < lo then return lo end
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function round(v) return math.floor(v + 0.5) end

local langCache
local function nuiLang()
    if langCache then return langCache end
    langCache = {}
    for key, phrase in pairs(Lang.phrases) do
        if key:sub(1, 4) == 'nui.' then langCache[key:sub(5)] = phrase end
    end
    return langCache
end

local function copySkin(skin)
    return json.decode(json.encode(skin))
end

local SKIN_FIELDS = { 'item', 'texture', 'shapeMix', 'skinMix' }
local function skinsEqual(a, b)
    for key, va in pairs(a) do
        local vb = b[key]
        if type(va) == 'table' then
            if type(vb) ~= 'table' then return false end
            for _, field in ipairs(SKIN_FIELDS) do
                if (va[field] or 0) ~= (vb[field] or 0) then return false end
            end
        end
    end
    return true
end

local function playerGender()
    local info = QBCore.Functions.GetPlayerData().charinfo
    return (info and tonumber(info.gender) == 1) and 1 or 0
end

local function hasTracker()
    local meta = QBCore.Functions.GetPlayerData().metadata
    return meta and meta['tracker'] and true or false
end

--- Can this player change clothes right now? (not dead, cuffed, in a vehicle, ragdolling or in a menu already)
local function canChangeClothes()
    if creatingCharacter then return false end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, true) or IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedSwimming(ped) then
        return false
    end
    local meta = QBCore.Functions.GetPlayerData().metadata or {}
    if meta['isdead'] or meta['inlaststand'] or meta['ishandcuffed'] then return false end
    return true
end

---------------------------------------------------------------------------------------------------
-- categories: how each skin entry maps onto the ped
---------------------------------------------------------------------------------------------------
local clothingCategorys = {
    ["arms"]        = {type = "variation",  id = 3},
    ["t-shirt"]     = {type = "variation",  id = 8},
    ["torso2"]      = {type = "variation",  id = 11},
    ["pants"]       = {type = "variation",  id = 4},
    ["vest"]        = {type = "variation",  id = 9},
    ["shoes"]       = {type = "variation",  id = 6},
    ["bag"]         = {type = "variation",  id = 5},
    ["accessory"]   = {type = "variation",  id = 7},
    ["decals"]      = {type = "variation",  id = 10},
    ["mask"]        = {type = "mask",       id = 1},
    ["hair"]        = {type = "hair",       id = 2},
    ["face"]        = {type = "face",       id = 2},
    ["face2"]       = {type = "face",       id = 2},
    ["facemix"]     = {type = "mix",        id = 2},
    ["eyebrows"]    = {type = "overlay",    id = 2},
    ["beard"]       = {type = "overlay",    id = 1},
    ["blush"]       = {type = "overlay",    id = 5},
    ["lipstick"]    = {type = "overlay",    id = 8},
    ["makeup"]      = {type = "overlay",    id = 4},
    ["ageing"]      = {type = "ageing",     id = 3},
    ["hat"]         = {type = "prop",       id = 0},
    ["glass"]       = {type = "prop",       id = 1},
    ["ear"]         = {type = "prop",       id = 2},
    ["watch"]       = {type = "prop",       id = 6},
    ["bracelet"]    = {type = "prop",       id = 7},
    ["eye_color"]   = {type = "eye_color",  id = 1},
    ["moles"]       = {type = "moles",      id = 9},
    -- face shape sliders: id is the SetPedFaceFeature index
    ["nose_0"] = {type = "feature", id = 0},  ["nose_1"] = {type = "feature", id = 1},
    ["nose_2"] = {type = "feature", id = 2},  ["nose_3"] = {type = "feature", id = 3},
    ["nose_4"] = {type = "feature", id = 4},  ["nose_5"] = {type = "feature", id = 5},
    ["eyebrown_high"] = {type = "feature", id = 6},   ["eyebrown_forward"] = {type = "feature", id = 7},
    ["cheek_1"] = {type = "feature", id = 8},  ["cheek_2"] = {type = "feature", id = 9},  ["cheek_3"] = {type = "feature", id = 10},
    ["eye_opening"] = {type = "feature", id = 11},    ["lips_thickness"] = {type = "feature", id = 12},
    ["jaw_bone_width"] = {type = "feature", id = 13}, ["jaw_bone_back_lenght"] = {type = "feature", id = 14},
    ["chimp_bone_lowering"] = {type = "feature", id = 15}, ["chimp_bone_lenght"] = {type = "feature", id = 16},
    ["chimp_bone_width"] = {type = "feature", id = 17},    ["chimp_hole"] = {type = "feature", id = 18},
    ["neck_thikness"] = {type = "feature", id = 19},
}

--- What the game allows for one category right now: { kind, itemMin, itemMax, texMax }. texMax is nil when there is no variant.
local function categoryLimits(key, ped)
    local c = clothingCategorys[key]
    if not c then return nil end
    local t = c.type

    if t == "variation" or t == "mask" then
        local count = GetNumberOfPedDrawableVariations(ped, c.id)
        local textures = GetNumberOfPedTextureVariations(ped, c.id, GetPedDrawableVariation(ped, c.id))
        return { kind = t, itemMin = 0, itemMax = math.max(count - 1, 0), texMax = math.max(textures - 1, 0) }
    elseif t == "hair" then
        return { kind = "hair", itemMin = 0, itemMax = math.max(GetNumberOfPedDrawableVariations(ped, c.id) - 1, 0), texMax = math.max(GetNumHairColors() - 1, 0) }
    elseif t == "face" then
        return { kind = "face", itemMin = 0, itemMax = 45, texMax = 45 }
    elseif t == "mix" then
        return { kind = "mix", itemMin = 0, itemMax = 1 }
    elseif t == "overlay" then
        return { kind = "overlay", itemMin = -1, itemMax = GetNumHeadOverlayValues(c.id) - 1, texMax = math.max(GetNumHairColors() - 1, 0) }
    elseif t == "ageing" then
        return { kind = "ageing", itemMin = -1, itemMax = GetNumHeadOverlayValues(c.id) - 1 }
    elseif t == "prop" then
        local count = GetNumberOfPedPropDrawableVariations(ped, c.id)
        local index = GetPedPropIndex(ped, c.id)
        local textures = index >= 0 and GetNumberOfPedPropTextureVariations(ped, c.id, index) or 0
        return { kind = "prop", itemMin = -1, itemMax = count - 1, texMax = math.max(textures - 1, 0) }
    elseif t == "eye_color" then
        return { kind = "eye", itemMin = -1, itemMax = 31 }
    elseif t == "moles" then
        return { kind = "moles", itemMin = -1, itemMax = GetNumHeadOverlayValues(c.id) - 1, texMax = 10 }
    elseif t == "feature" then
        return { kind = "feature", itemMin = -10, itemMax = 10 }
    end
    return nil
end

local function buildMaxValues()
    local ped = PlayerPedId()
    local out = {}
    for key in pairs(clothingCategorys) do
        out[key] = categoryLimits(key, ped)
    end
    return out
end

function GetMaxValues()
    SendNUIMessage({ action = "updateMax", maxValues = buildMaxValues() })
end

local function modelList()
    return playerGender() == 0 and Config.ManPlayerModels or Config.WomanPlayerModels
end

local function modelInfo()
    local list = modelList()
    if type(list) ~= 'table' or #list == 0 then return nil end
    local current = GetEntityModel(PlayerPedId())
    local index = 1
    for i, name in ipairs(list) do
        if GetHashKey(name) == current then index = i break end
    end
    return { names = list, index = index }
end

local function sendValues(rebase)
    local info = (session and (session.mode == 'creator' or session.mode == 'full')) and modelInfo() or nil
    SendNUIMessage({
        action = "setValues",
        currentClothing = skinData,
        rebase = rebase and true or false,
        models = info and { index = info.index } or nil,
    })
end

---------------------------------------------------------------------------------------------------
-- camera: orbits the player, eased towards the wanted angle / distance / height every frame
---------------------------------------------------------------------------------------------------
local cam = -1
local camCustom = false
local camNow = { angle = 0.0, dist = 2.0, z = 0.2 }
local camGoal = { angle = 0.0, dist = 2.0, z = 0.2 }
-- 0 full body, 1 head, 2 torso, 3 legs, 4 feet
local CAM_PRESETS = {
    [0] = { dist = 2.0, z = 0.2 },
    [1] = { dist = 0.75, z = 0.65 },
    [2] = { dist = 1.0, z = 0.2 },
    [3] = { dist = 1.0, z = -0.5 },
    [4] = { dist = 0.9, z = -0.85 },
}

local function applyCam()
    if not DoesCamExist(cam) then return end
    local p = GetEntityCoords(PlayerPedId())
    if camCustom and customCamLocation then
        SetCamCoord(cam, customCamLocation.x, customCamLocation.y, customCamLocation.z)
        PointCamAtCoord(cam, p.x, p.y, p.z + 0.2)
        return
    end
    local rad = math.rad(camNow.angle)
    SetCamCoord(cam, p.x + math.cos(rad) * camNow.dist, p.y + math.sin(rad) * camNow.dist, p.z + camNow.z)
    PointCamAtCoord(cam, p.x, p.y, p.z + camNow.z)
end

local function enableCam()
    local ped = PlayerPedId()
    if DoesCamExist(cam) then
        RenderScriptCams(false, false, 0, true, false)
        DestroyCam(cam, false)
    end
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    camGoal.angle = GetEntityHeading(ped) + 90.0
    camGoal.dist = CAM_PRESETS[0].dist
    camGoal.z = CAM_PRESETS[0].z
    camNow.angle, camNow.dist, camNow.z = camGoal.angle, camGoal.dist, camGoal.z
    camCustom = customCamLocation ~= nil
    applyCam()
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 350, true, true)

    CreateThread(function()
        while creatingCharacter and DoesCamExist(cam) do
            camNow.angle = camNow.angle + (camGoal.angle - camNow.angle) * 0.25
            camNow.dist = camNow.dist + (camGoal.dist - camNow.dist) * 0.25
            camNow.z = camNow.z + (camGoal.z - camNow.z) * 0.25
            applyCam()
            Wait(0)
        end
    end)
end

local function disableCam()
    RenderScriptCams(false, true, 250, true, false)
    if DoesCamExist(cam) then DestroyCam(cam, false) end
    cam = -1
    camCustom = false
    FreezeEntityPosition(PlayerPedId(), false)
end

RegisterNUICallback('camera', function(data, cb)
    cb('ok')
    if not creatingCharacter or type(data) ~= 'table' then return end
    local value = tonumber(data.value)
    if not value then return end

    if camCustom then -- leaving the fixed wardrobe camera: start orbiting from the front
        camCustom = false
        camNow.angle = GetEntityHeading(PlayerPedId()) + 90.0
        camGoal.angle = camNow.angle
        camNow.dist, camNow.z = CAM_PRESETS[0].dist, CAM_PRESETS[0].z
        camGoal.dist, camGoal.z = camNow.dist, camNow.z
    end

    if data.action == 'rotate' then
        camGoal.angle = camGoal.angle + clamp(value, -45.0, 45.0)
    elseif data.action == 'zoom' then
        camGoal.dist = clamp(camGoal.dist + clamp(value, -1.0, 1.0), 0.45, 3.0)
    elseif data.action == 'preset' then
        local preset = CAM_PRESETS[round(value)]
        if preset then
            camGoal.dist = preset.dist
            camGoal.z = preset.z
        end
    end
end)

---------------------------------------------------------------------------------------------------
-- applying a change to the ped (and the skinData that gets saved)
---------------------------------------------------------------------------------------------------
local function applyHeadBlend(ped)
    SetPedHeadBlendData(ped, skinData["face"].item, skinData["face2"].item, nil, skinData["face"].texture, skinData["face2"].texture, nil, skinData["facemix"].shapeMix, skinData["facemix"].skinMix, nil, true)
end

local function overlayValue(item)
    return item < 0 and 255 or item
end

--- data = { clothingType, type = 'item'|'texture'|'skinMix'|'shapeMix', articleNumber }. Anything unknown or out of range is
--- clamped or ignored, so a bad value can never reach the natives.
function ChangeVariation(data)
    if type(data) ~= 'table' then return end
    local key, kind, value = data.clothingType, data.type, tonumber(data.articleNumber)
    local def, entry = clothingCategorys[key], skinData[key]
    if not def or not entry or not value or value ~= value then return end

    local ped = PlayerPedId()
    local lim = categoryLimits(key, ped)
    if not lim then return end
    local t = def.type

    if t == "mix" then
        if kind ~= 'skinMix' and kind ~= 'shapeMix' then return end
        entry[kind] = clamp(value, 0.0, 1.0)
        applyHeadBlend(ped)
        return
    end

    if kind == 'item' then
        local item = clamp(round(value), lim.itemMin, lim.itemMax)
        if t == "variation" or t == "mask" then
            SetPedComponentVariation(ped, def.id, item, 0, key == "pants" and 0 or 2)
            entry.item = item
            entry.texture = 0
        elseif t == "hair" then
            applyHeadBlend(ped)
            SetPedComponentVariation(ped, def.id, item, 0, 0)
            entry.item = item
        elseif t == "face" then
            entry.item = item
            applyHeadBlend(ped)
        elseif t == "overlay" or t == "ageing" then
            SetPedHeadOverlay(ped, def.id, overlayValue(item), 1.0)
            entry.item = item
        elseif t == "prop" then
            if item >= 0 then
                SetPedPropIndex(ped, def.id, item, 0, true)
            else
                ClearPedProp(ped, def.id)
            end
            entry.item = item
            entry.texture = 0
        elseif t == "eye_color" then
            if item >= 0 then SetPedEyeColor(ped, item) end
            entry.item = item
        elseif t == "moles" then
            SetPedHeadOverlay(ped, def.id, overlayValue(item), (entry.texture or 0) / 10)
            entry.item = item
        elseif t == "feature" then
            SetPedFaceFeature(ped, def.id, item / 10)
            entry.item = item
        end
    elseif kind == 'texture' then
        if lim.texMax == nil then return end
        local texture = clamp(round(value), 0, lim.texMax)
        if t == "variation" or t == "mask" then
            SetPedComponentVariation(ped, def.id, GetPedDrawableVariation(ped, def.id), texture, 0)
        elseif t == "hair" then
            SetPedHairColor(ped, texture, texture)
        elseif t == "face" then
            entry.texture = texture
            applyHeadBlend(ped)
        elseif t == "overlay" then
            SetPedHeadOverlayColor(ped, def.id, 1, texture, 0)
        elseif t == "prop" then
            if entry.item >= 0 then SetPedPropIndex(ped, def.id, entry.item, texture, true) end
        elseif t == "moles" then
            if entry.item >= 0 then SetPedHeadOverlay(ped, def.id, entry.item, texture / 10) end
        end
        entry.texture = texture
    end
end

--- Puts a saved skin back on the ped (clothes, props, head blend, overlays, face shape).
local function restoreSkin(snapshot)
    local copy = copySkin(snapshot)
    TriggerEvent('qb-clothing:client:loadPlayerClothing', copy, PlayerPedId())
end
function resetClothing(data) restoreSkin(data) end

---------------------------------------------------------------------------------------------------
-- menu session
---------------------------------------------------------------------------------------------------
local function showPrompt()
    if not inZone then return end
    local text
    if zoneKind == 'room' then
        text = L('notify.prompt_zone_room', { key = Config.InteractKey or 'E' })
    else
        local store = Config.Stores[zoneIndex]
        if not store then return end
        text = L('notify.prompt_zone_' .. store.shopType, { key = Config.InteractKey or 'E' })
    end
    exports['qb-core']:DrawText(text, 'left')
end

--- Closes the menu. revert = put the look from before the menu back. Safe to call twice.
local function closeSession(revert)
    if not creatingCharacter then return end
    if revert and previousSkin then restoreSkin(previousSkin) end
    creatingCharacter = false
    session = nil
    previousSkin = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = "close" })
    disableCam()
    TriggerEvent('qb-clothing:client:onMenuClose')
    showPrompt()
end

local function cacheOutfits(rows)
    myOutfits = {}
    local slim = {}
    if type(rows) == 'table' then
        for _, row in ipairs(rows) do
            if type(row.outfitId) == 'string' then
                myOutfits[row.outfitId] = { name = row.outfitname, skin = row.skin }
                slim[#slim + 1] = { outfitId = row.outfitId, outfitname = row.outfitname }
            end
        end
    end
    return slim
end

local function cachePresets(list)
    presetOutfits = {}
    local out = {}
    if type(list) == 'table' then
        for index, outfit in ipairs(list) do
            if type(outfit) == 'table' and type(outfit.outfitData) == 'table' then
                presetOutfits[index] = outfit
                out[#out + 1] = { index = index, label = tostring(outfit.outfitLabel or index) }
            end
        end
    end
    return out
end

--- Watches the open menu: death, a vehicle, handcuffs or a stun close it and put the old look back.
local function startWatch()
    CreateThread(function()
        while creatingCharacter do
            Wait(250)
            if session and session.mode ~= 'creator' then
                local ped = PlayerPedId()
                local meta = QBCore.Functions.GetPlayerData().metadata or {}
                if IsEntityDead(ped) or IsPedInAnyVehicle(ped, true) or meta['isdead'] or meta['inlaststand'] or meta['ishandcuffed'] then
                    -- if a save is on its way the server decides; otherwise the unsaved look is dropped
                    local saving = session.saving
                    closeSession(not saving)
                    if saving then notify(L('notify.busy'), 'error') end
                end
            end
        end
    end)
end

--- mode: 'creator' (new character, cannot be cancelled), 'full' (admin / everything), 'clothing', 'barber', 'surgeon',
--- 'outfits' (outfit changer only), 'wardrobe' (job wardrobe: presets + my outfits + clothes).
--- opts: storeIndex (priced stores), price (display only, the server charges), outfits (my outfits), presets.
function openMenu(allowedMenus, mode, opts)
    opts = opts or {}
    mode = mode or 'full'
    if creatingCharacter then return false end
    if mode ~= 'creator' and not canChangeClothes() then
        notify(L('notify.busy'), 'error')
        return false
    end

    PlayerData = QBCore.Functions.GetPlayerData()
    previousSkin = copySkin(skinData)
    session = { mode = mode, storeIndex = opts.storeIndex, price = tonumber(opts.price) or 0, saving = false }
    creatingCharacter = true

    local outfits = opts.outfits ~= nil and cacheOutfits(opts.outfits) or {}
    local presets = cachePresets(opts.presets)
    local models = (mode == 'creator' or mode == 'full') and modelInfo() or nil

    exports['qb-core']:HideText()
    SendNUIMessage({
        action = "open",
        mode = mode,
        menus = allowedMenus,
        currentClothing = skinData,
        maxValues = buildMaxValues(),
        hasTracker = hasTracker(),
        lang = nuiLang(),
        price = session.price,
        maxOutfits = Config.MaxOutfits or 30,
        outfits = outfits,
        presets = presets,
        models = models,
    })
    SetNuiFocus(true, true)
    SetCursorLocation(0.9, 0.25)
    FreezeEntityPosition(PlayerPedId(), true)
    enableCam()
    startWatch()
    return true
end

exports('IsCreatingCharacter', function()
    return creatingCharacter
end)

RegisterNUICallback('updateSkin', function(data, cb)
    cb('ok')
    if not creatingCharacter or type(data) ~= 'table' then return end
    if data.clothingType == "accessory" then
        if hasTracker() then
            notify(L('notify.error_bracelet'), 'error')
            return
        end
        if tonumber(data.articleNumber) == 13 and data.type == 'item' then return end
    end
    ChangeVariation(data)
    GetMaxValues()
end)

RegisterNUICallback('TrackerError', function(_, cb)
    notify(L('notify.error_bracelet'), 'error')
    cb('ok')
end)

RegisterNUICallback('revertAll', function(_, cb)
    if creatingCharacter and previousSkin then
        restoreSkin(previousSkin)
        GetMaxValues()
        sendValues(false)
    end
    cb('ok')
end)

-- Done: saves the look (and charges the store price on the server when there is one). The menu stays open if that fails.
RegisterNUICallback('confirm', function(_, cb)
    if not creatingCharacter or not session or session.saving then return cb({ ok = false }) end

    local changed = session.mode == 'creator' or not skinsEqual(skinData, previousSkin)
    if not changed then
        closeSession(false)
        notify(L('notify.no_changes'))
        return cb({ ok = true })
    end

    local current = session
    current.saving = true
    local model = GetEntityModel(PlayerPedId())
    QBCore.Functions.TriggerCallback('qb-clothing:server:saveLook', function(res)
        current.saving = false
        local stillOpen = creatingCharacter and session == current
        if res and res.ok then
            notify((res.price or 0) > 0 and L('notify.saved_paid', { price = res.price }) or L('notify.saved'), 'success')
            if stillOpen then closeSession(false) end
            return cb({ ok = true })
        end

        local message = (res and res.reason == 'funds') and L('notify.no_funds', { price = res.price or 0 }) or L('notify.save_failed')
        notify(message, 'error')
        if not stillOpen then
            TriggerServerEvent("qb-clothes:loadPlayerSkin") -- the menu closed while saving: put the saved look back
        end
        cb({ ok = false, reason = res and res.reason or 'save', message = message })
    end, model, json.encode(skinData), current.storeIndex, true)
end)

local function cancelMenu(_, cb)
    if creatingCharacter and session and session.mode ~= 'creator' and not session.saving then
        local changed = not skinsEqual(skinData, previousSkin)
        closeSession(changed)
        if changed then notify(L('notify.cancelled')) end
    end
    cb('ok')
end
RegisterNUICallback('cancel', cancelMenu)
RegisterNUICallback('close', cancelMenu)

---------------------------------------------------------------------------------------------------
-- outfits
---------------------------------------------------------------------------------------------------
local function savedOutfitCount()
    local n = 0
    for _ in pairs(myOutfits) do n = n + 1 end
    return n
end

RegisterNUICallback('saveOutfit', function(data, cb)
    cb('ok')
    if not creatingCharacter or type(data) ~= 'table' or type(data.outfitName) ~= 'string' then return end
    if savedOutfitCount() >= (Config.MaxOutfits or 30) then
        notify(L('nui.outfit_limit', { max = Config.MaxOutfits or 30 }), 'error')
        return
    end
    TriggerServerEvent('qb-clothes:saveOutfit', data.outfitName, GetEntityModel(PlayerPedId()), skinData)
end)

RegisterNUICallback('renameOutfit', function(data, cb)
    cb('ok')
    if not creatingCharacter or type(data) ~= 'table' or type(data.outfitId) ~= 'string' or type(data.outfitName) ~= 'string' then return end
    TriggerServerEvent('qb-clothing:server:renameOutfit', data.outfitId, data.outfitName)
end)

RegisterNUICallback('removeOutfit', function(data, cb)
    cb('ok')
    if not creatingCharacter or type(data) ~= 'table' or type(data.outfitId) ~= 'string' then return end
    local outfit = myOutfits[data.outfitId]
    if not outfit then return end
    TriggerServerEvent('qb-clothing:server:removeOutfit', outfit.name, data.outfitId)
    notify(L('notify.info_deleteOutfit', { outfit = tostring(outfit.name) }))
end)

RegisterNUICallback('selectOutfit', function(data, cb)
    cb('ok')
    if not creatingCharacter or type(data) ~= 'table' then return end
    local oData
    if data.kind == 'preset' then
        local outfit = presetOutfits[tonumber(data.index)]
        if outfit then oData = { outfitData = outfit.outfitData, outfitName = outfit.outfitLabel } end
    elseif data.kind == 'mine' and type(data.outfitId) == 'string' then
        local outfit = myOutfits[data.outfitId]
        if outfit then oData = { outfitData = outfit.skin, outfitName = outfit.name, outfitId = data.outfitId } end
    end
    if not oData then return end
    TriggerEvent('qb-clothing:client:loadOutfit', oData)
    GetMaxValues()
    sendValues(false)
end)

RegisterNetEvent('qb-clothing:client:reloadOutfits')
AddEventHandler('qb-clothing:client:reloadOutfits', function(myOutfitsList)
    local slim = cacheOutfits(myOutfitsList)
    SendNUIMessage({ action = "reloadMyOutfits", outfits = slim })
end)

-- Player model switch (character creator / admin menu only)
RegisterNUICallback('setCurrentPed', function(data, cb)
    if not creatingCharacter or not session or (session.mode ~= 'creator' and session.mode ~= 'full') or type(data) ~= 'table' then
        return cb('')
    end
    local list = modelList()
    local index = tonumber(data.ped)
    local name = type(list) == 'table' and index and list[round(index)] or nil
    if not name then return cb('') end
    cb(name)
    ChangeToSkinNoUpdate(name, function()
        GetMaxValues()
        sendValues(true)
    end)
end)

---------------------------------------------------------------------------------------------------
-- opening: stores, wardrobes, outfit changer, admin, character creation
---------------------------------------------------------------------------------------------------
local function openWardrobe(requiredJob, gradeLevel)
    local gender = playerGender() == 1 and "female" or "male"
    local byJob = Config.Outfits[requiredJob]
    local list = byJob and byJob[gender] and byJob[gender][tonumber(gradeLevel) or 0]
    QBCore.Functions.TriggerCallback('qb-clothing:server:getOutfits', function(result)
        openMenu({
            {menu = "roomOutfits", label = "Presets", selected = true},
            {menu = "myOutfits", label = "My Outfits", selected = false},
            {menu = "character", label = "Clothing", selected = false},
            {menu = "accessoires", label = "Accessories", selected = false}
        }, 'wardrobe', { outfits = result, presets = list })
    end)
end

RegisterNetEvent('qb-clothing:client:getOutfits', function(requiredJob, gradeLevel)
    openWardrobe(requiredJob, gradeLevel)
end)

-- Public clothing store: the player's saved outfits are one section away.
function OpenClothingStoreMenu(storeIndex, price)
    QBCore.Functions.TriggerCallback('qb-clothing:server:getOutfits', function(result)
        openMenu({
            {menu = "character", label = "Clothing", selected = true},
            {menu = "accessoires", label = "Accessories", selected = false},
            {menu = "myOutfits", label = "My Outfits", selected = false}
        }, 'clothing', { outfits = result, storeIndex = storeIndex, price = price })
    end)
end

--- Opens store `index` after the server confirms the player is standing at it.
local function openStore(index)
    local store = Config.Stores[index]
    if not store or creatingCharacter then return end
    if not canChangeClothes() then return notify(L('notify.busy'), 'error') end

    QBCore.Functions.TriggerCallback('qb-clothing:server:canOpen', function(res)
        if not res or not res.ok then return notify(L('notify.busy'), 'error') end
        customCamLocation = nil
        if store.shopType == 'barber' then
            openMenu({ {menu = "clothing", label = "Hair", selected = true} }, 'barber', { storeIndex = index, price = res.price })
        elseif store.shopType == 'surgeon' then
            openMenu({ {menu = "clothing", label = "Features", selected = true} }, 'surgeon', { storeIndex = index, price = res.price })
        else
            OpenClothingStoreMenu(index, res.price)
        end
    end, 'store', index)
end

local function openRoom(index)
    local room = Config.ClothingRooms[index]
    if not room or creatingCharacter then return end
    if not canChangeClothes() then return notify(L('notify.busy'), 'error') end

    QBCore.Functions.TriggerCallback('qb-clothing:server:canOpen', function(res)
        if not res or not res.ok then
            return notify(res and res.reason == 'job' and L('notify.wardrobe_job') or L('notify.busy'), 'error')
        end
        customCamLocation = room.cameraLocation
        openWardrobe(room.requiredJob, res.grade)
    end, 'room', index)
end

-- Wardrobes and outfit locations of other resources (apartments, houses, lockers, the radial menu).
RegisterNetEvent('qb-clothing:client:openOutfitMenu', function()
    if creatingCharacter then return end
    QBCore.Functions.TriggerCallback('qb-clothing:server:getOutfits', function(result)
        customCamLocation = nil
        openMenu({ {menu = "myOutfits", label = "My Outfits", selected = true} }, 'outfits', { outfits = result })
    end)
end)

exports('OpenOutfitMenu', function()
    TriggerEvent('qb-clothing:client:openOutfitMenu')
end)

-- Admin / staff: the full menu, free, can be cancelled.
RegisterNetEvent('qb-clothing:client:openMenu')
AddEventHandler('qb-clothing:client:openMenu', function()
    customCamLocation = nil
    openMenu({
        {menu = "character", label = "Character", selected = true},
        {menu = "clothing", label = "Features", selected = false},
        {menu = "accessoires", label = "Accessories", selected = false}
    }, 'full')
end)

---------------------------------------------------------------------------------------------------
-- blips and zones
---------------------------------------------------------------------------------------------------
CreateThread(function()
    for _, store in pairs(Config.Stores) do
        local blipConfig = Config.Blips and Config.Blips[store.shopType]
        if blipConfig and blipConfig.enabled then
            local blip = AddBlipForCoord(store.coords.x, store.coords.y, store.coords.z)
            SetBlipSprite(blip, blipConfig.sprite)
            SetBlipColour(blip, blipConfig.colour)
            SetBlipScale(blip, blipConfig.scale)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName("STRING")
            AddTextComponentString(L('store.' .. store.shopType))
            EndTextCommandSetBlipName(blip)
        end
    end
end)

if Config.UseTarget then
    CreateThread(function()
        local labels = { barber = {"fas fa-chair-office", "store.barber"}, clothing = {"fas fa-clothes-hanger", "store.clothing"}, surgeon = {"fas fa-scalpel", "store.surgeon"} }
        if GetResourceState('interact') == 'started' then
            for k, v in pairs(Config.Stores) do
                local info = labels[v.shopType]
                if info then
                    exports.interact:AddInteraction({
                        coords = vec3(v.coords),
                        distance = 5.0,
                        interactDst = 1.5,
                        id = 'qb_clothing_store_' .. k, -- needed for removing interactions
                        options = {
                            {
                                type = "client",
                                action = function() openStore(k) end,
                                icon = info[1],
                                label = L(info[2]),
                            },
                        },
                    })
                end
            end
        end

        for k, v in pairs(Config.ClothingRooms) do
            -- ox_target's qtarget compat treats the centre z as the bottom of the box, so pass minZ (coords.z - 2)
            exports['ox_target']:AddBoxZone('clothing_' .. v.requiredJob .. k, vector3(v.coords.x, v.coords.y, v.coords.z - 2), v.length, v.width, {
                name = 'clothing_' .. v.requiredJob .. k,
                debugPoly = false,
                minZ = v.coords.z - 2,
                maxZ = v.coords.z + 2,
            }, {
                options = {
                    {
                        type = "client",
                        action = function() openRoom(k) end,
                        icon = "fas fa-sign-in-alt",
                        label = L('store.outfitchanger'),
                        job = v.requiredJob
                    },
                },
                distance = 3
            })
        end
    end)
else
    CreateThread(function()
        local zones = {}
        for k, v in pairs(Config.Stores) do
            zones[#zones + 1] = BoxZone:Create(v.coords, v.length, v.width, {
                name = 'store:' .. k,
                minZ = v.coords.z - 2,
                maxZ = v.coords.z + 2,
                debugPoly = false,
            })
        end

        local clothingCombo = ComboZone:Create(zones, {name = "clothingCombo", debugPoly = false})
        clothingCombo:onPlayerInOut(function(isPointInside, _, zone)
            if isPointInside then
                local index = zone and zone.name and tonumber(zone.name:match('^store:(%d+)$'))
                if not index or not Config.Stores[index] then return end
                zoneKind, zoneIndex, inZone = 'store', index, true
                showPrompt()
            elseif zoneKind == 'store' then
                inZone = false
                exports['qb-core']:HideText()
            end
        end)

        local roomZones = {}
        for k, v in pairs(Config.ClothingRooms) do
            roomZones[#roomZones + 1] = BoxZone:Create(v.coords, v.length, v.width, {
                name = 'room:' .. k,
                minZ = v.coords.z - 2,
                maxZ = v.coords.z + 2,
                debugPoly = false,
            })
        end

        local clothingRoomsCombo = ComboZone:Create(roomZones, {name = "clothingRoomsCombo", debugPoly = false})
        clothingRoomsCombo:onPlayerInOut(function(isPointInside, _, zone)
            if isPointInside then
                local index = zone and zone.name and tonumber(zone.name:match('^room:(%d+)$'))
                local room = index and Config.ClothingRooms[index]
                if not room then return end
                PlayerData = QBCore.Functions.GetPlayerData()
                local source = room.isGang and PlayerData.gang or PlayerData.job
                if source and source.name == room.requiredJob then
                    zoneKind, zoneIndex, inZone = 'room', index, true
                    showPrompt()
                end
            elseif zoneKind == 'room' then
                inZone = false
                exports['qb-core']:HideText()
            end
        end)
    end)
end

-- One key for every store and wardrobe. Players can rebind it in the FiveM key bindings.
RegisterCommand('qbclothing_interact', function()
    if not inZone or creatingCharacter then return end
    if zoneKind == 'store' then
        openStore(zoneIndex)
    elseif zoneKind == 'room' then
        openRoom(zoneIndex)
    end
end, false)
RegisterKeyMapping('qbclothing_interact', 'Clothing store / wardrobe', 'keyboard', Config.InteractKey or 'E')

---------------------------------------------------------------------------------------------------
-- lifecycle
---------------------------------------------------------------------------------------------------
AddEventHandler('onResourceStart', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    PlayerData = QBCore.Functions.GetPlayerData()
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    if creatingCharacter then
        if previousSkin then restoreSkin(previousSkin) end
        SetNuiFocus(false, false)
        RenderScriptCams(false, false, 0, true, false)
        if DoesCamExist(cam) then DestroyCam(cam, false) end
        FreezeEntityPosition(PlayerPedId(), false)
        creatingCharacter = false
    end
    if inZone then exports['qb-core']:HideText() end
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    if creatingCharacter then closeSession(false) end
    inZone = false
end)

RegisterNetEvent("qb-clothes:loadSkin")
AddEventHandler("qb-clothes:loadSkin", function(_, model, data)
    model = model ~= nil and tonumber(model) or false
    Citizen.CreateThread(function()
        RequestModel(model)
        while not HasModelLoaded(model) do
            RequestModel(model)
            Citizen.Wait(0)
        end
        SetPlayerModel(PlayerId(), model)
        SetPedComponentVariation(PlayerPedId(), 0, 0, 0, 2)
        data = json.decode(data)
        TriggerEvent('qb-clothing:client:loadPlayerClothing', data, PlayerPedId())
    end)
end)

RegisterNetEvent('qb-clothing:client:loadPlayerClothing')
AddEventHandler('qb-clothing:client:loadPlayerClothing', function(data, ped)
    if ped == nil then ped = PlayerPedId() end

    for i = 0, 11 do
        SetPedComponentVariation(ped, i, 0, 0, 0)
    end

    for i = 0, 7 do
        ClearPedProp(ped, i)
    end

    -- Fill in any keys missing from a partial/foreign skin save with defaults
    for key, default in pairs(skinData) do
        if not data[key] then
            data[key] = default
        end
    end

    -- Face
    if not data["facemix"] or not data["face2"] then
        data["facemix"] = skinData["facemix"]
        data["facemix"].shapeMix = data["facemix"].defaultShapeMix
        data["facemix"].skinMix = data["facemix"].defaultSkinMix
        data["face2"] = skinData["face2"]
    end

    SetPedHeadBlendData(ped, data["face"].item, data["face2"].item, nil, data["face"].texture, data["face2"].texture, nil, data["facemix"].shapeMix, data["facemix"].skinMix, nil, true)

    -- Pants
    SetPedComponentVariation(ped, 4, data["pants"].item, 0, 0)
    SetPedComponentVariation(ped, 4, data["pants"].item, data["pants"].texture, 0)

    -- Hair
    SetPedComponentVariation(ped, 2, data["hair"].item, 0, 0)
    SetPedHairColor(ped, data["hair"].texture, data["hair"].texture)

    -- Eyebrows
    SetPedHeadOverlay(ped, 2, data["eyebrows"].item, 1.0)
    SetPedHeadOverlayColor(ped, 2, 1, data["eyebrows"].texture, 0)

    -- Beard
    SetPedHeadOverlay(ped, 1, data["beard"].item, 1.0)
    SetPedHeadOverlayColor(ped, 1, 1, data["beard"].texture, 0)

    -- Blush
    SetPedHeadOverlay(ped, 5, data["blush"].item, 1.0)
    SetPedHeadOverlayColor(ped, 5, 1, data["blush"].texture, 0)

    -- Lipstick
    SetPedHeadOverlay(ped, 8, data["lipstick"].item, 1.0)
    SetPedHeadOverlayColor(ped, 8, 1, data["lipstick"].texture, 0)

    -- Makeup
    SetPedHeadOverlay(ped, 4, data["makeup"].item, 1.0)
    SetPedHeadOverlayColor(ped, 4, 1, data["makeup"].texture, 0)

    -- Ageing
    SetPedHeadOverlay(ped, 3, data["ageing"].item, 1.0)
    SetPedHeadOverlayColor(ped, 3, 1, data["ageing"].texture, 0)

    -- Arms
    SetPedComponentVariation(ped, 3, data["arms"].item, 0, 2)
    SetPedComponentVariation(ped, 3, data["arms"].item, data["arms"].texture, 0)

    -- T-Shirt
    SetPedComponentVariation(ped, 8, data["t-shirt"].item, 0, 2)
    SetPedComponentVariation(ped, 8, data["t-shirt"].item, data["t-shirt"].texture, 0)

    -- Vest
    SetPedComponentVariation(ped, 9, data["vest"].item, 0, 2)
    SetPedComponentVariation(ped, 9, data["vest"].item, data["vest"].texture, 0)

    -- Torso 2
    SetPedComponentVariation(ped, 11, data["torso2"].item, 0, 2)
    SetPedComponentVariation(ped, 11, data["torso2"].item, data["torso2"].texture, 0)

    -- Shoes
    SetPedComponentVariation(ped, 6, data["shoes"].item, 0, 2)
    SetPedComponentVariation(ped, 6, data["shoes"].item, data["shoes"].texture, 0)

    -- Mask
    SetPedComponentVariation(ped, 1, data["mask"].item, 0, 2)
    SetPedComponentVariation(ped, 1, data["mask"].item, data["mask"].texture, 0)

    -- Badge
    SetPedComponentVariation(ped, 10, data["decals"].item, 0, 2)
    SetPedComponentVariation(ped, 10, data["decals"].item, data["decals"].texture, 0)

    -- Accessory
    SetPedComponentVariation(ped, 7, data["accessory"].item, 0, 2)
    SetPedComponentVariation(ped, 7, data["accessory"].item, data["accessory"].texture, 0)

    -- Bag
    SetPedComponentVariation(ped, 5, data["bag"].item, 0, 2)
    SetPedComponentVariation(ped, 5, data["bag"].item, data["bag"].texture, 0)

    -- Hat
    if data["hat"].item ~= -1 and data["hat"].item ~= 0 then
        SetPedPropIndex(ped, 0, data["hat"].item, data["hat"].texture, true)
    else
        ClearPedProp(ped, 0)
    end

    -- Glass
    if data["glass"].item ~= -1 and data["glass"].item ~= 0 then
        SetPedPropIndex(ped, 1, data["glass"].item, data["glass"].texture, true)
    else
        ClearPedProp(ped, 1)
    end

    -- Ear
    if data["ear"].item ~= -1 and data["ear"].item ~= 0 then
        SetPedPropIndex(ped, 2, data["ear"].item, data["ear"].texture, true)
    else
        ClearPedProp(ped, 2)
    end

    -- Watch
    if data["watch"].item ~= -1 and data["watch"].item ~= 0 then
        SetPedPropIndex(ped, 6, data["watch"].item, data["watch"].texture, true)
    else
        ClearPedProp(ped, 6)
    end

    -- Bracelet
    if data["bracelet"].item ~= -1 and data["bracelet"].item ~= 0 then
        SetPedPropIndex(ped, 7, data["bracelet"].item, data["bracelet"].texture, true)
    else
        ClearPedProp(ped, 7)
    end

    if data["eye_color"].item ~= -1 and data["eye_color"].item ~= 0 then
        SetPedEyeColor(ped, data['eye_color'].item)
    end

    if data["moles"].item ~= -1 and data["moles"].item ~= 0 then
        SetPedHeadOverlay(ped, 9, data['moles'].item, (data['moles'].texture / 10))
    end

    SetPedFaceFeature(ped, 0, (data['nose_0'].item / 10))
    SetPedFaceFeature(ped, 1, (data['nose_1'].item / 10))
    SetPedFaceFeature(ped, 2, (data['nose_2'].item / 10))
    SetPedFaceFeature(ped, 3, (data['nose_3'].item / 10))
    SetPedFaceFeature(ped, 4, (data['nose_4'].item / 10))
    SetPedFaceFeature(ped, 5, (data['nose_5'].item / 10))
    SetPedFaceFeature(ped, 6, (data['eyebrown_high'].item / 10))
    SetPedFaceFeature(ped, 7, (data['eyebrown_forward'].item / 10))
    SetPedFaceFeature(ped, 8, (data['cheek_1'].item / 10))
    SetPedFaceFeature(ped, 9, (data['cheek_2'].item / 10))
    SetPedFaceFeature(ped, 10,(data['cheek_3'].item / 10))
    SetPedFaceFeature(ped, 11, (data['eye_opening'].item / 10))
    SetPedFaceFeature(ped, 12, (data['lips_thickness'].item / 10))
    SetPedFaceFeature(ped, 13, (data['jaw_bone_width'].item / 10))
    SetPedFaceFeature(ped, 14, (data['jaw_bone_back_lenght'].item / 10))
    SetPedFaceFeature(ped, 15, (data['chimp_bone_lowering'].item / 10))
    SetPedFaceFeature(ped, 16, (data['chimp_bone_lenght'].item / 10))
    SetPedFaceFeature(ped, 17, (data['chimp_bone_width'].item / 10))
    SetPedFaceFeature(ped, 18, (data['chimp_hole'].item / 10))
    SetPedFaceFeature(ped, 19, (data['neck_thikness'].item / 10))
    skinData = data
end)

---------------------------------------------------------------------------------------------------
-- model switch / character creation
---------------------------------------------------------------------------------------------------
function ChangeToSkinNoUpdate(skin, onDone)
    local model = GetHashKey(skin)
    if not IsModelInCdimage(model) or not IsModelValid(model) then return end
    CreateThread(function()
        local timeout = GetGameTimer() + 10000
        RequestModel(model)
        while not HasModelLoaded(model) do
            if GetGameTimer() > timeout then return end
            RequestModel(model)
            Wait(0)
        end
        SetPlayerModel(PlayerId(), model)
        SetModelAsNoLongerNeeded(model)
        SetPedComponentVariation(PlayerPedId(), 0, 0, 0, 2)
        if creatingCharacter then FreezeEntityPosition(PlayerPedId(), true) end

        local freemode = skin == "mp_m_freemode_01" or skin == "mp_f_freemode_01"
        for k, v in pairs(skinData) do
            if freemode or (k ~= "face" and k ~= "hair" and k ~= "face2") then
                ChangeVariation({ clothingType = k, articleNumber = v.defaultItem, type = "item" })
                ChangeVariation({ clothingType = k, articleNumber = v.defaultTexture, type = "texture" })
            end
        end
        if freemode then
            ChangeVariation({ clothingType = "facemix", articleNumber = skinData["facemix"].defaultShapeMix, type = "shapeMix" })
            ChangeVariation({ clothingType = "facemix", articleNumber = skinData["facemix"].defaultSkinMix, type = "skinMix" })
        end
        if onDone then onDone() end
    end)
end

RegisterNetEvent('qb-clothes:client:CreateFirstCharacter')
AddEventHandler('qb-clothes:client:CreateFirstCharacter', function()
    QBCore.Functions.GetPlayerData(function(pData)
        local skin = "mp_m_freemode_01"
        if pData.charinfo.gender == 1 then
            skin = "mp_f_freemode_01"
        end

        customCamLocation = nil
        openMenu({
            {menu = "character", label = "Character", selected = true},
            {menu = "clothing", label = "Features", selected = false},
            {menu = "accessoires", label = "Accessories", selected = false}
        }, 'creator')

        ChangeToSkinNoUpdate(skin, function()
            GetMaxValues()
            sendValues(true)
        end)
    end)
end)

function typeof(var)
    local _type = type(var);
    if(_type ~= "table" and _type ~= "userdata") then
        return _type;
    end
    local _meta = getmetatable(var);
    if(_meta ~= nil and _meta._NAME ~= nil) then
        return _meta._NAME;
    else
        return _type;
    end
end

RegisterNetEvent('qb-clothing:client:loadOutfit')
AddEventHandler('qb-clothing:client:loadOutfit', function(oData)
    local ped = PlayerPedId()

    local data = oData.outfitData

    if typeof(data) ~= "table" then data = json.decode(data) end
    if typeof(data) ~= "table" then return end

    for k in pairs(data) do
        -- skip entries this version of the clothing menu does not know (an older or edited outfit)
        if skinData[k] and type(data[k]) == 'table' then
            skinData[k].item = data[k].item
            skinData[k].texture = data[k].texture

            -- To secure backwards compability for facemixing
            if data[k].shapeMix then
                skinData[k].shapeMix = data[k].shapeMix
            end

            if data[k].skinMix then
                skinData[k].skinMix = data[k].skinMix
            end
        end
    end

    -- Pants
    if data["pants"] ~= nil then
        SetPedComponentVariation(ped, 4, data["pants"].item, data["pants"].texture, 0)
    end

    -- Arms
    if data["arms"] ~= nil then
        SetPedComponentVariation(ped, 3, data["arms"].item, data["arms"].texture, 0)
    end

    -- T-Shirt
    if data["t-shirt"] ~= nil then
        SetPedComponentVariation(ped, 8, data["t-shirt"].item, data["t-shirt"].texture, 0)
    end

    -- Vest
    if data["vest"] ~= nil then
        SetPedComponentVariation(ped, 9, data["vest"].item, data["vest"].texture, 0)
    end

    -- Torso 2
    if data["torso2"] ~= nil then
        SetPedComponentVariation(ped, 11, data["torso2"].item, data["torso2"].texture, 0)
    end

    -- Shoes
    if data["shoes"] ~= nil then
        SetPedComponentVariation(ped, 6, data["shoes"].item, data["shoes"].texture, 0)
    end

    -- Bag
    if data["bag"] ~= nil then
        SetPedComponentVariation(ped, 5, data["bag"].item, data["bag"].texture, 0)
    end

    -- Badge
    if data["decals"] ~= nil then
        SetPedComponentVariation(ped, 10, data["decals"].item, data["decals"].texture, 0)
    end

    -- Accessory
    if data["accessory"] ~= nil then
        if QBCore.Functions.GetPlayerData().metadata["tracker"] then
            SetPedComponentVariation(ped, 7, 13, 0, 0)
        else
            SetPedComponentVariation(ped, 7, data["accessory"].item, data["accessory"].texture, 0)
        end
    else
        if QBCore.Functions.GetPlayerData().metadata["tracker"] then
            SetPedComponentVariation(ped, 7, 13, 0, 0)
        else
            SetPedComponentVariation(ped, 7, -1, 0, 2)
        end
    end

    -- Mask
    if data["mask"] ~= nil then
        SetPedComponentVariation(ped, 1, data["mask"].item, data["mask"].texture, 0)
    end

    -- Bag
    if data["bag"] ~= nil then
        SetPedComponentVariation(ped, 5, data["bag"].item, data["bag"].texture, 0)
    end

    -- Hat
    if data["hat"] ~= nil then
        if data["hat"].item ~= -1 and data["hat"].item ~= 0 then
            SetPedPropIndex(ped, 0, data["hat"].item, data["hat"].texture, true)
        else
            ClearPedProp(ped, 0)
        end
    end

    -- Glass
    if data["glass"] ~= nil then
        if data["glass"].item ~= -1 and data["glass"].item ~= 0 then
            SetPedPropIndex(ped, 1, data["glass"].item, data["glass"].texture, true)
        else
            ClearPedProp(ped, 1)
        end
    end

    -- Ear
    if data["ear"] ~= nil then
        if data["ear"].item ~= -1 and data["ear"].item ~= 0 then
            SetPedPropIndex(ped, 2, data["ear"].item, data["ear"].texture, true)
        else
            ClearPedProp(ped, 2)
        end
    end

    -- Watch
    if data["watch"] ~= nil then
        if data["watch"].item ~= -1 and data["watch"].item ~= 0 then
            SetPedPropIndex(ped, 6, data["watch"].item, data["watch"].texture, true)
        else
            ClearPedProp(ped, 6)
        end
    end

    -- Bracelet
    if data["bracelet"] ~= nil then
        if data["bracelet"].item ~= -1 and data["bracelet"].item ~= 0 then
            SetPedPropIndex(ped, 7, data["bracelet"].item, data["bracelet"].texture, true)
        else
            ClearPedProp(ped, 7)
        end
    end

    -- only while the clothing menu is open: other resources (uniforms, tracker) use this event silently
    if oData.outfitName ~= nil and creatingCharacter then
        QBCore.Functions.Notify(Lang:t('notify.outfit_worn', { name = tostring(oData.outfitName) }))
    end
end)

local faceProps = {
    [1] = { ["Prop"] = -1, ["Texture"] = -1 },
    [2] = { ["Prop"] = -1, ["Texture"] = -1 },
    [3] = { ["Prop"] = -1, ["Texture"] = -1 },
    [4] = { ["Prop"] = -1, ["Palette"] = -1, ["Texture"] = -1 }, -- this is actually a pedtexture variations, not a prop
    [5] = { ["Prop"] = -1, ["Palette"] = -1, ["Texture"] = -1 }, -- this is actually a pedtexture variations, not a prop
    [6] = { ["Prop"] = -1, ["Palette"] = -1, ["Texture"] = -1 }, -- this is actually a pedtexture variations, not a prop
}

function loadAnimDict( dict )
    while ( not HasAnimDictLoaded( dict ) ) do
        RequestAnimDict( dict )
        Citizen.Wait( 5 )
    end
end

RegisterNetEvent("qb-clothing:client:adjustfacewear")
AddEventHandler("qb-clothing:client:adjustfacewear",function(type)
    if QBCore.Functions.GetPlayerData().metadata["ishandcuffed"] then return end
    removeWear = not removeWear
    local AnimSet = "mp_masks@on_foot"
    local AnimationOn = "put_on_mask"
    local AnimationOff = "put_on_mask"
    local PropIndex = 0

    faceProps[6]["Prop"] = GetPedDrawableVariation(PlayerPedId(), 0)
    faceProps[6]["Palette"] = GetPedPaletteVariation(PlayerPedId(), 0)
    faceProps[6]["Texture"] = GetPedTextureVariation(PlayerPedId(), 0)

    for i = 0, 3 do
        if GetPedPropIndex(PlayerPedId(), i) ~= -1 then
            faceProps[i+1]["Prop"] = GetPedPropIndex(PlayerPedId(), i)
        end
        if GetPedPropTextureIndex(PlayerPedId(), i) ~= -1 then
            faceProps[i+1]["Texture"] = GetPedPropTextureIndex(PlayerPedId(), i)
        end
    end

    if GetPedDrawableVariation(PlayerPedId(), 1) ~= -1 then
        faceProps[4]["Prop"] = GetPedDrawableVariation(PlayerPedId(), 1)
        faceProps[4]["Palette"] = GetPedPaletteVariation(PlayerPedId(), 1)
        faceProps[4]["Texture"] = GetPedTextureVariation(PlayerPedId(), 1)
    end

    if GetPedDrawableVariation(PlayerPedId(), 11) ~= -1 then
        faceProps[5]["Prop"] = GetPedDrawableVariation(PlayerPedId(), 11)
        faceProps[5]["Palette"] = GetPedPaletteVariation(PlayerPedId(), 11)
        faceProps[5]["Texture"] = GetPedTextureVariation(PlayerPedId(), 11)
    end

    if type == 1 then
        PropIndex = 0
    elseif type == 2 then
        PropIndex = 1

        AnimSet = "clothingspecs"
        AnimationOn = "take_off"
        AnimationOff = "take_off"

    elseif type == 3 then
        PropIndex = 2
    elseif type == 4 then
        PropIndex = 1
        if removeWear then
            AnimSet = "missfbi4"
            AnimationOn = "takeoff_mask"
            AnimationOff = "takeoff_mask"
        end
    elseif type == 5 then
        PropIndex = 11
        AnimSet = "oddjobs@basejump@ig_15"
        AnimationOn = "puton_parachute"
        AnimationOff = "puton_parachute"
        --mp_safehouseshower@male@ male_shower_idle_d_towel
        --mp_character_creation@customise@male_a drop_clothes_a
        --oddjobs@basejump@ig_15 puton_parachute_bag
    end

    loadAnimDict( AnimSet )
    if type == 5 then
        if removeWear then
            SetPedComponentVariation(PlayerPedId(), 3, 2, faceProps[6]["Texture"], faceProps[6]["Palette"])
        end
    end
    if removeWear then
        TaskPlayAnim( PlayerPedId(), AnimSet, AnimationOff, 4.0, 3.0, -1, 49, 1.0, 0, 0, 0 )
        Citizen.Wait(500)
        if type ~= 5 then
            if type == 4 then
                SetPedComponentVariation(PlayerPedId(), PropIndex, -1, -1, -1)
            else
                if type ~= 2 then
                    ClearPedProp(PlayerPedId(), tonumber(PropIndex))
                end
            end
        end
    else
        TaskPlayAnim( PlayerPedId(), AnimSet, AnimationOn, 4.0, 3.0, -1, 49, 1.0, 0, 0, 0 )
        Citizen.Wait(500)
        if type ~= 5 and type ~= 2 then
            if type == 4 then
                SetPedComponentVariation(PlayerPedId(), PropIndex, faceProps[type]["Prop"], faceProps[type]["Texture"], faceProps[type]["Palette"])
            else
                SetPedPropIndex( PlayerPedId(), tonumber(PropIndex), tonumber(faceProps[PropIndex+1]["Prop"]), tonumber(faceProps[PropIndex+1]["Texture"]), false)
            end
        end
    end
    if type == 5 then
        if not removeWear then
            SetPedComponentVariation(PlayerPedId(), 3, 1, faceProps[6]["Texture"], faceProps[6]["Palette"])
            SetPedComponentVariation(PlayerPedId(), PropIndex, faceProps[type]["Prop"], faceProps[type]["Texture"], faceProps[type]["Palette"])
        else
            SetPedComponentVariation(PlayerPedId(), PropIndex, -1, -1, -1)
        end
        Citizen.Wait(1800)
    end
    if type == 2 then
        Citizen.Wait(600)
        if removeWear then
            ClearPedProp(PlayerPedId(), tonumber(PropIndex))
        end

        if not removeWear then
            Citizen.Wait(140)
            SetPedPropIndex( PlayerPedId(), tonumber(PropIndex), tonumber(faceProps[PropIndex+1]["Prop"]), tonumber(faceProps[PropIndex+1]["Texture"]), false)
        end
    end
    if type == 4 and removeWear then
        Citizen.Wait(1200)
    end
    ClearPedTasks(PlayerPedId())
end)

------------------------------refreshskin-------------------

RegisterCommand("refreshskin", function()
    local playerPed = PlayerPedId()
    local health = GetEntityHealth(playerPed)
    reloadSkin(health)
end)

function reloadSkin(health)
    local model

    local gender = QBCore.Functions.GetPlayerData().charinfo.gender
    local maxhealth = GetEntityMaxHealth(PlayerPedId())

    if gender == 1 then -- Gender is ONE for FEMALE
        model = GetHashKey("mp_f_freemode_01") -- Female Model
    else
        model = GetHashKey("mp_m_freemode_01") -- Male Model
    end

    RequestModel(model)

    SetPlayerModel(PlayerId(), model)
    SetModelAsNoLongerNeeded(model)
    Citizen.Wait(1000) -- Safety Delay

    TriggerServerEvent("qb-clothes:loadPlayerSkin") -- LOADING PLAYER'S CLOTHES
    TriggerServerEvent("qb-clothing:loadPlayerSkin") -- LOADING PLAYER'S CLOTHES - Event 2

    SetPedMaxHealth(PlayerId(), maxhealth)
    Citizen.Wait(1000) -- Safety Delay
    SetEntityHealth(PlayerPedId(), health)
end
