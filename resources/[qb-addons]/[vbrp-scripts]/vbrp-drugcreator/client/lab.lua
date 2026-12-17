while GetResourceState('qb-core') ~= 'started' do Wait(0) end
local QBCore = exports['qb-core']:GetCoreObject()
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject() end
while GetResourceState('ox_target') ~= 'started' do Wait(0) end

local labs = {} -- [id] = { coords, blip, drugType, hasRecipe, propHandle }
local labTargetsByCoordKey = {}
local drugTypeChoices = {} -- cached from the server for the placement menu

local function coordKey(coords)
    return ('%.2f_%.2f_%.2f'):format(coords.x, coords.y, coords.z)
end

local function removeLabEntity(id)
    local lab = labs[id]
    if not lab then return end
    if lab.blip then RemoveBlip(lab.blip) end
    if lab.propHandle and DoesEntityExist(lab.propHandle) then DeleteEntity(lab.propHandle) end

    local key = coordKey(lab.coords)
    if labTargetsByCoordKey[key] then
        exports['ox_target']:RemoveZone(labTargetsByCoordKey[key])
        labTargetsByCoordKey[key] = nil
    end
    labs[id] = nil
end

local function spawnLabProp(lab)
    local drugType = Config.DrugTypes[lab.drugType]
    if not drugType or not drugType.labProp then return nil end

    local hash = GetHashKey(drugType.labProp)
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(0) end
    if not HasModelLoaded(hash) then return nil end

    local prop = CreateObject(hash, lab.coords.x, lab.coords.y, lab.coords.z - 1.0, false, false, false)
    SetEntityHeading(prop, lab.coords.w or 0.0)
    FreezeEntityPosition(prop, true)
    SetModelAsNoLongerNeeded(hash)
    return prop
end

local function addLabEntity(id, coords, drugType, hasRecipe)
    if labs[id] then removeLabEntity(id) end

    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, Config.Blips.lab.sprite)
    SetBlipColour(blip, Config.Blips.lab.color)
    SetBlipScale(blip, Config.Blips.lab.scale)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Config.Blips.lab.label)
    EndTextCommandSetBlipName(blip)

    local lab = { coords = coords, blip = blip, drugType = drugType, hasRecipe = hasRecipe }
    lab.propHandle = spawnLabProp(lab)
    labs[id] = lab

    local zoneName = ('vbrp_drugcreator_lab_%d'):format(id)
    exports['ox_target']:AddBoxZone(zoneName, vector3(coords.x, coords.y, coords.z), 1.5, 1.5, {
        name = zoneName,
        heading = coords.w or 0.0,
        debugPoly = false,
        minZ = coords.z - 1.5,
        maxZ = coords.z + 1.5,
    }, {
        options = {
            {
                type = 'client',
                event = 'vbrp-drugcreator:client:openLabProcess',
                icon = 'fas fa-flask',
                label = 'Use Lab',
                args = { labId = id },
            },
            {
                type = 'client',
                event = 'vbrp-drugcreator:client:openLabRecipe',
                icon = 'fas fa-vial',
                label = 'Configure Recipe (Staff)',
                canInteract = function() return IsDrugCreatorStaff() end,
                args = { labId = id },
            },
            {
                type = 'client',
                event = 'vbrp-drugcreator:client:deleteLabPrompt',
                icon = 'fas fa-trash',
                label = 'Delete Lab (Staff)',
                canInteract = function() return IsDrugCreatorStaff() end,
                args = { labId = id },
            },
        },
        distance = Config.Lab.interactionDistance + 1.0,
    })
    labTargetsByCoordKey[coordKey(coords)] = zoneName
end

RegisterNetEvent('vbrp-drugcreator:client:syncLabs', function(serverLabs)
    local seen = {}
    for _, lab in ipairs(serverLabs) do
        seen[lab.id] = true
        addLabEntity(lab.id, lab.coords, lab.drugType, lab.hasRecipe)
    end
    for id in pairs(labs) do
        if not seen[id] then removeLabEntity(id) end
    end
end)

local function openDrugTypePicker(onPicked)
    if #drugTypeChoices == 0 then
        QBCore.Functions.Notify('No drug types configured.', 'error')
        return
    end

    local options = {}
    for _, dt in ipairs(drugTypeChoices) do
        options[#options + 1] = {
            title = dt.label,
            description = dt.growRequired and 'Requires a grow zone harvest' or 'Lab-only (uses raw chemicals)',
            onSelect = function() onPicked(dt.key) end,
        }
    end

    lib.registerContext({
        id = 'vbrp_drugcreator_type_picker',
        title = 'Select Lab Type',
        options = options,
    })
    lib.showContext('vbrp_drugcreator_type_picker')
end

RegisterCommand('createlab', function()
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:getDrugTypes', function(types)
        drugTypeChoices = types
        openDrugTypePicker(function(drugTypeKey)
            StartPlacementMode(Config.PlacementProp, function(coords)
                QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:createLab', function(success)
                    if success then
                        QBCore.Functions.Notify('Lab created.', 'success')
                    else
                        QBCore.Functions.Notify('Failed to create lab (missing permission?).', 'error')
                    end
                end, { x = coords.x, y = coords.y, z = coords.z, heading = coords.w }, drugTypeKey)
            end)
        end)
    end)
end, false)

RegisterNetEvent('vbrp-drugcreator:client:deleteLabPrompt', function(data)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:deleteLab', function(success)
        if success then
            QBCore.Functions.Notify('Lab deleted.', 'success')
        else
            QBCore.Functions.Notify('Failed to delete lab.', 'error')
        end
    end, data.labId)
end)

-- Recipe configuration NUI (staff only, server re-checks permission anyway)
RegisterNetEvent('vbrp-drugcreator:client:openLabRecipe', function(data)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:getLabRecipe', function(recipe)
        QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:getEffectPresets', function(presets)
            SetNuiFocus(true, true)
            SendNUIMessage({
                action = 'openRecipeEditor',
                labId = data.labId,
                recipe = recipe,
                effectPresets = presets,
            })
        end)
    end, data.labId)
end)

RegisterNUICallback('recipe:searchItems', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:searchItems', function(results)
        cb({ results = results })
    end, data.query or '')
end)

RegisterNUICallback('recipe:save', function(data, cb)
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:createRecipe', function(success, err)
        cb({ success = success, error = err })
    end, data.labId, data.itemName, data.strainName, data.effectPreset)
end)

RegisterNUICallback('recipe:close', function(_, cb)
    SetNuiFocus(false, false)
    cb({})
end)

-- Process/craft flow: consumes ingredients, runs a progress bar, gives item.
RegisterNetEvent('vbrp-drugcreator:client:openLabProcess', function(data)
    local lab = labs[data.labId]
    if not lab then return end
    if not lab.hasRecipe then
        QBCore.Functions.Notify('This lab has no recipe configured yet.', 'error')
        return
    end

    local drugType = Config.DrugTypes[lab.drugType]
    local processTime = (drugType and drugType.processTimeMs) or 30000

    if lib.progressBar({
        duration = processTime,
        label = 'Processing...',
        useWhileDead = false,
        canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'amb@prop_human_bbq@male@idle_a', clip = 'idle_c', flag = 49 },
    }) then
        QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:processAtLab', function(success, itemNameOrErr)
            if success then
                QBCore.Functions.Notify('Batch complete.', 'success')
            else
                QBCore.Functions.Notify(itemNameOrErr or 'Failed to process.', 'error')
            end
        end, data.labId)
    end
end)

CreateThread(function()
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:getLabs', function(serverLabs)
        for _, lab in ipairs(serverLabs) do
            addLabEntity(lab.id, lab.coords, lab.drugType, lab.hasRecipe)
        end
    end)
end)
