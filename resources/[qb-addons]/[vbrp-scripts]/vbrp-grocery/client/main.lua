local QBCore = exports['qb-core']:GetCoreObject()

local peds = {}      -- [shopId] = ped
local blips = {}
local open = false
local currentShop = nil

-- ---------------------------------------------------------------------------
--  Blips
-- ---------------------------------------------------------------------------
CreateThread(function()
    for _, s in ipairs(Config.Shops) do
        local t = Config.ShopTypes[s.type]
        local b = AddBlipForCoord(s.coords.x, s.coords.y, s.coords.z)
        SetBlipSprite(b, t.blip.sprite)
        SetBlipColour(b, t.blip.color)
        SetBlipScale(b, 0.7)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(s.label)
        EndTextCommandSetBlipName(b)
        blips[#blips + 1] = b
    end
end)

-- ---------------------------------------------------------------------------
--  Clerks
-- ---------------------------------------------------------------------------
local function openShop(shopId)
    if open then return end
    QBCore.Functions.TriggerCallback('vbrp-grocery:getShop', function(data)
        if not data then
            lib.notify({ type = 'error', description = 'The clerk is not available' })
            return
        end
        open = true
        currentShop = shopId
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', shop = data })
    end, shopId)
end

local function spawnClerk(s)
    local model = joaat(Config.ClerkModels[s.type] or 'mp_m_shopkeep_01')
    RequestModel(model)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < t do Wait(50) end
    if not HasModelLoaded(model) then return end

    local z = s.coords.z
    RequestCollisionAtCoord(s.coords.x, s.coords.y, s.coords.z)
    local ok, gz = GetGroundZFor_3dCoord(s.coords.x, s.coords.y, s.coords.z + 1.0, false)
    if ok and math.abs(gz - z) < 3.0 then z = gz end

    local ped = CreatePed(4, model, s.coords.x, s.coords.y, z, s.coords.w, false, false)
    SetModelAsNoLongerNeeded(model)
    if not ped or ped == 0 then return end
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    peds[s.id] = ped

    local tt = Config.ShopTypes[s.type]
    exports.ox_target:addLocalEntity(ped, {
        {
            name = 'vbrp_grocery_' .. s.id,
            icon = tt.icon,
            label = 'Shop at ' .. s.label,
            distance = Config.InteractDistance,
            onSelect = function() openShop(s.id) end,
        },
    })
end

local function removeClerk(id)
    local ped = peds[id]
    if ped then
        pcall(function() exports.ox_target:removeLocalEntity(ped) end)
        if DoesEntityExist(ped) then DeleteEntity(ped) end
        peds[id] = nil
    end
end

CreateThread(function()
    while true do
        local p = GetEntityCoords(PlayerPedId())
        for _, s in ipairs(Config.Shops) do
            local d = #(p - vec3(s.coords.x, s.coords.y, s.coords.z))
            if d < Config.SpawnDistance then
                if not (peds[s.id] and DoesEntityExist(peds[s.id])) then
                    peds[s.id] = nil
                    spawnClerk(s)
                end
            elseif peds[s.id] and d > Config.SpawnDistance + 25.0 then
                removeClerk(s.id)
            end
        end
        Wait(2000)
    end
end)

-- ---------------------------------------------------------------------------
--  NUI
-- ---------------------------------------------------------------------------
local function closeUi()
    if not open then return end
    open = false
    currentShop = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

RegisterNUICallback('close', function(_, cb)
    closeUi()
    cb('ok')
end)

RegisterNUICallback('buy', function(data, cb)
    if open and currentShop and type(data) == 'table' then
        TriggerServerEvent('vbrp-grocery:buy', currentShop, data.cart, data.account)
    end
    cb('ok')
end)

RegisterNetEvent('vbrp-grocery:refresh', function(shop, success, msg)
    if not open then return end
    SendNUIMessage({ action = 'refresh', shop = shop, success = success, msg = msg })
end)

-- close if the player wanders off / dies
CreateThread(function()
    while true do
        Wait(500)
        if open and currentShop then
            local s
            for _, v in ipairs(Config.Shops) do if v.id == currentShop then s = v break end end
            if not s or #(GetEntityCoords(PlayerPedId()) - vec3(s.coords.x, s.coords.y, s.coords.z)) > Config.ServerMaxDistance or IsEntityDead(PlayerPedId()) then
                closeUi()
            end
        end
    end
end)

-- ---------------------------------------------------------------------------
--  Staff menu
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-grocery:admin', function(list)
    local opts = {}
    for _, s in ipairs(list) do
        opts[#opts + 1] = {
            title = s.label,
            description = ('%s - stock %d%%'):format(s.type, s.pct),
            icon = 'store',
            onSelect = function()
                lib.registerContext({
                    id = 'vbrp_grocery_shop',
                    title = s.label,
                    menu = 'vbrp_grocery_admin',
                    options = {
                        { title = 'Teleport', icon = 'location-arrow', onSelect = function() TriggerServerEvent('vbrp-grocery:adminTp', s.id) end },
                        { title = 'Refill stock', icon = 'boxes-stacked', onSelect = function() TriggerServerEvent('vbrp-grocery:adminRestock', s.id) end },
                    },
                })
                lib.showContext('vbrp_grocery_shop')
            end,
        }
    end
    lib.registerContext({ id = 'vbrp_grocery_admin', title = 'Grocery shops', options = opts })
    lib.showContext('vbrp_grocery_admin')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if open then SetNuiFocus(false, false) end
    for id in pairs(peds) do removeClerk(id) end
    for _, b in ipairs(blips) do RemoveBlip(b) end
end)
