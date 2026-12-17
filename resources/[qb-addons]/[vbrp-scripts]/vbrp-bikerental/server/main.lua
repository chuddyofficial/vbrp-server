local QBCore = exports['qb-core']:GetCoreObject()

local rentals = {}   -- src -> netId of the bike they have out
local lastRent = {}  -- src -> os.time() of the last rental
local allowed = {}   -- model hash -> true

for _, bike in ipairs(Config.Bikes) do allowed[joaat(bike.model)] = true end

local function removeBike(src)
    local netId = rentals[src]
    rentals[src] = nil
    if not netId then return end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity and entity ~= 0 and DoesEntityExist(entity) then DeleteEntity(entity) end
end

local function nearGuy(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local p = GetEntityCoords(ped)
    for _, loc in ipairs(Config.Locations) do
        local g = Config.PedPosition(loc)
        if #(vector2(p.x, p.y) - vector2(g.x, g.y)) <= Config.RentRadius then return true end
    end
    return false
end

-- the client asks first, then spawns the bike and reports it back
QBCore.Functions.CreateCallback('vbrp-bikerental:server:canRent', function(source, cb, model)
    if type(model) ~= 'string' or not allowed[joaat(model)] then return cb(false, 'That bike is not available.') end
    if not nearGuy(source) then return cb(false, 'You are too far from the bike guy.') end
    local wait = (lastRent[source] or 0) + Config.Cooldown - os.time()
    if wait > 0 then return cb(false, ('Slow down, try again in %d seconds.'):format(wait)) end
    lastRent[source] = os.time()
    removeBike(source) -- one bike per person; the old one goes back to the stand
    cb(true)
end)

RegisterNetEvent('vbrp-bikerental:server:registered', function(netId)
    local src = source
    if type(netId) ~= 'number' then return end
    -- the bike was only just created on the client, so give the server a moment to see it
    CreateThread(function()
        for _ = 1, 20 do
            local entity = NetworkGetEntityFromNetworkId(netId)
            if entity and entity ~= 0 and DoesEntityExist(entity) then
                if allowed[GetEntityModel(entity)] then rentals[src] = netId end
                return
            end
            Wait(250)
        end
    end)
end)

QBCore.Functions.CreateCallback('vbrp-bikerental:server:hasBike', function(source, cb)
    cb(rentals[source] ~= nil)
end)

RegisterNetEvent('vbrp-bikerental:server:return', function()
    local src = source
    if not rentals[src] then return end
    if not nearGuy(src) then return end
    removeBike(src)
end)

AddEventHandler('playerDropped', function()
    local src = source
    removeBike(src)
    lastRent[src] = nil
end)
