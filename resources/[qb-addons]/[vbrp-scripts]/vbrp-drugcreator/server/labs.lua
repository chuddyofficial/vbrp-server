while GetResourceState('qb-core') ~= 'started' do Wait(0) end
while not QBCore do Wait(0) end

local labsCache = {}

local function loadLabs()
    local labs = MySQL.query.await('SELECT * FROM drugcreator_labs', {})
    labsCache = {}
    for _, lab in ipairs(labs) do
        labsCache[lab.id] = {
            id = lab.id,
            coords = vector4(lab.x, lab.y, lab.z, lab.heading),
            drugType = lab.drug_type,
            recipe = nil,
        }
    end
end

local function labPublic(lab)
    return {
        id = lab.id,
        coords = lab.coords,
        drugType = lab.drugType,
        hasRecipe = lab.recipe ~= nil,
    }
end

local function broadcastLabs()
    local list = {}
    for _, lab in pairs(labsCache) do
        list[#list + 1] = labPublic(lab)
    end
    TriggerClientEvent('vbrp-drugcreator:client:syncLabs', -1, list)
end

exports('GetLab', function(labId) return labsCache[labId] end)
exports('SetLabRecipe', function(labId, recipe)
    if labsCache[labId] then
        labsCache[labId].recipe = recipe
        broadcastLabs()
    end
end)
exports('BroadcastLabs', broadcastLabs)

AddEventHandler('vbrp-drugcreator:server:dbReady', function()
    loadLabs()
    TriggerEvent('vbrp-drugcreator:server:labsLoaded')
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:getLabs', function(_, cb)
    local list = {}
    for _, lab in pairs(labsCache) do
        list[#list + 1] = labPublic(lab)
    end
    cb(list)
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:getDrugTypes', function(_, cb)
    local list = {}
    for key, def in pairs(Config.DrugTypes) do
        list[#list + 1] = { key = key, label = def.label, growRequired = def.growRequired }
    end
    cb(list)
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:createLab', function(source, cb, coords, drugType)
    local src = source
    if not CheckDrugCreatorPerm(src) then cb(false) return end
    if type(coords) ~= 'table' or type(coords.x) ~= 'number' or type(coords.y) ~= 'number' or type(coords.z) ~= 'number' then
        cb(false, 'Invalid location')
        return
    end
    if type(drugType) ~= 'string' or not Config.DrugTypes[drugType] then
        cb(false, 'Invalid drug type')
        return
    end

    local Player = QBCore.Functions.GetPlayer(src)
    local id = MySQL.insert.await('INSERT INTO drugcreator_labs (x, y, z, heading, drug_type, created_by) VALUES (?, ?, ?, ?, ?, ?)', {
        coords.x, coords.y, coords.z, coords.heading or 0.0, drugType,
        Player and Player.PlayerData.citizenid or nil,
    })

    if not id then cb(false, 'Database error') return end

    labsCache[id] = { id = id, coords = vector4(coords.x, coords.y, coords.z, coords.heading or 0.0), drugType = drugType, recipe = nil }
    broadcastLabs()
    cb(true, id)
end)

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:deleteLab', function(source, cb, labId)
    local src = source
    if not CheckDrugCreatorPerm(src) then cb(false) return end
    if type(labId) ~= 'number' or not labsCache[labId] then cb(false) return end

    MySQL.query.await('DELETE FROM drugcreator_labs WHERE id = ?', { labId })
    labsCache[labId] = nil
    broadcastLabs()
    cb(true)
end)
