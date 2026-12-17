while GetResourceState('qb-core') ~= 'started' do Wait(0) end
while not QBCore do Wait(0) end

local recipesByLab = {}
local ProcessLast = {} -- [src] = last process time, so the lab cannot be spammed

AddEventHandler('playerDropped', function() ProcessLast[source] = nil end)

local function loadRecipes()
    local rows = MySQL.query.await('SELECT * FROM drugcreator_recipes', {})
    recipesByLab = {}
    for _, row in ipairs(rows) do
        recipesByLab[row.lab_id] = {
            id = row.id,
            labId = row.lab_id,
            itemName = row.item_name,
            strainName = row.strain_name,
            effectPreset = row.effect_preset,
        }
    end

    for labId, recipe in pairs(recipesByLab) do
        exports['vbrp-drugcreator']:SetLabRecipe(labId, recipe)
        exports['vbrp-drugcreator']:RegisterRecipeItem(recipe.itemName)
    end
end

AddEventHandler('vbrp-drugcreator:server:labsLoaded', loadRecipes)

---Returns every QBCore shared item that has real inventory art (i.e. isn't
---using the generic placeholder image), for the staff item-search NUI.
QBCore.Functions.CreateCallback('vbrp-drugcreator:server:searchItems', function(source, cb, query)
    local src = source
    if not IsDrugCreatorStaff(src) then cb({}) return end

    query = type(query) == 'string' and query:lower() or ''
    local results = {}
    for name, item in pairs(QBCore.Shared.Items) do
        if item.image and item.image ~= 'placeholder.png' then
            if query == '' or name:lower():find(query, 1, true) or (item.label or ''):lower():find(query, 1, true) then
                results[#results + 1] = { name = name, label = item.label, image = item.image }
                if #results >= 50 then break end
            end
        end
    end

    table.sort(results, function(a, b) return a.label < b.label end)
    cb(results)
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:getEffectPresets', function(_, cb)
    local list = {}
    for key in pairs(Config.EffectPresets) do
        list[#list + 1] = key
    end
    table.sort(list)
    cb(list)
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:getLabRecipe', function(source, cb, labId)
    local recipe = recipesByLab[labId]
    if not recipe then cb(nil) return end

    local itemInfo = QBCore.Shared.Items[recipe.itemName]
    cb({
        id = recipe.id,
        labId = recipe.labId,
        itemName = recipe.itemName,
        itemLabel = itemInfo and itemInfo.label or recipe.itemName,
        itemImage = itemInfo and itemInfo.image or 'placeholder.png',
        strainName = recipe.strainName,
        effectPreset = recipe.effectPreset,
    })
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:createRecipe', function(source, cb, labId, itemName, strainName, effectPreset)
    local src = source
    if not CheckDrugCreatorPerm(src) then cb(false, 'Not authorized') return end

    local lab = exports['vbrp-drugcreator']:GetLab(labId)
    if not lab then cb(false, 'Lab not found') return end

    if type(itemName) ~= 'string' or not QBCore.Shared.Items[itemName] then
        cb(false, 'Invalid item')
        return
    end

    if type(strainName) ~= 'string' or #strainName < 1 or #strainName > 100 then
        cb(false, 'Invalid strain name')
        return
    end

    if effectPreset ~= nil and (type(effectPreset) ~= 'string' or not Config.EffectPresets[effectPreset]) then
        cb(false, 'Invalid effect preset')
        return
    end

    local drugTypeDef = Config.DrugTypes[lab.drugType]
    if not drugTypeDef then
        cb(false, "This lab's drug type is no longer configured")
        return
    end

    if not effectPreset then
        effectPreset = drugTypeDef.defaultEffectPreset
    end

    local Player = QBCore.Functions.GetPlayer(src)
    MySQL.query.await(
        'INSERT INTO drugcreator_recipes (lab_id, item_name, strain_name, effect_preset, created_by) VALUES (?, ?, ?, ?, ?) '
        .. 'ON DUPLICATE KEY UPDATE item_name = VALUES(item_name), strain_name = VALUES(strain_name), effect_preset = VALUES(effect_preset)',
        { labId, itemName, strainName, effectPreset, Player and Player.PlayerData.citizenid or nil })

    local row = MySQL.single.await('SELECT * FROM drugcreator_recipes WHERE lab_id = ?', { labId })
    if not row then cb(false, 'Database error') return end

    local recipe = {
        id = row.id,
        labId = row.lab_id,
        itemName = row.item_name,
        strainName = row.strain_name,
        effectPreset = row.effect_preset,
    }
    recipesByLab[labId] = recipe
    exports['vbrp-drugcreator']:SetLabRecipe(labId, recipe)
    exports['vbrp-drugcreator']:RegisterRecipeItem(recipe.itemName)

    cb(true)
end)

---Consumes the correct raw ingredient for a lab's drug type and gives the
---finished item with the recipe's strain name stamped into its metadata.
QBCore.Functions.CreateCallback('vbrp-drugcreator:server:processAtLab', function(source, cb, labId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then cb(false, 'Not found') return end

    local lab = exports['vbrp-drugcreator']:GetLab(labId)
    if not lab then cb(false, 'Lab not found') return end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or #(GetEntityCoords(ped) - vector3(lab.coords.x, lab.coords.y, lab.coords.z)) > 15.0 then
        cb(false, 'You are too far away')
        return
    end

    local now = GetGameTimer()
    if ProcessLast[src] and now - ProcessLast[src] < 1500 then cb(false, 'Slow down') return end
    ProcessLast[src] = now

    local recipe = recipesByLab[labId]
    if not recipe then cb(false, 'This lab has no recipe set up') return end

    local drugType = Config.DrugTypes[lab.drugType]
    if not drugType then cb(false, 'Invalid drug type') return end

    local ingredient = drugType.growRequired and Config.RawPlantItem or drugType.rawItem
    local amount = drugType.growRequired and 1 or (drugType.rawItemAmount or 1)

    if not ingredient then cb(false, 'Misconfigured drug type') return end

    local removed = exports['qb-inventory']:RemoveItem(src, ingredient, amount, false, 'vbrp-drugcreator:process')
    if not removed then cb(false, 'Missing ingredients') return end

    local metadata = {
        description = ('Strain: %s'):format(recipe.strainName),
        strainName = recipe.strainName,
        effectPreset = recipe.effectPreset,
    }
    local added = exports['qb-inventory']:AddItem(src, recipe.itemName, 1, false, metadata, 'vbrp-drugcreator:process')

    if not added then
        -- Refund the consumed ingredient if we couldn't give the output (e.g. inventory full).
        exports['qb-inventory']:AddItem(src, ingredient, amount, false, false, 'vbrp-drugcreator:process-refund')
        cb(false, 'Inventory full')
        return
    end

    if math.random(100) <= Config.Dispatch.processChance then
        TriggerClientEvent('vbrp-drugcreator:client:triggerDispatch', src, 'process')
    end

    cb(true, recipe.itemName, recipe.effectPreset)
end)
