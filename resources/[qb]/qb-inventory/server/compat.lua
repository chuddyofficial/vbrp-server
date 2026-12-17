---------------------------
-- server/compat.lua
---------------------------

while GetResourceState('qb-core') ~= 'started' do Wait(0) end
QBCore = exports['qb-core']:GetCoreObject()
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject() end

-- Legacy bridge for scripts that still use the old events. These run on the client's say-so, so every value is
-- bounded here: a client must not be able to build its own shop, open someone from across the map, or
-- name an arbitrary giant stash.
local MAX_STASH_WEIGHT = (Config.StashSize and Config.StashSize.maxweight or 100000) * 2
local MAX_STASH_SLOTS = (Config.StashSize and Config.StashSize.slots or 50) * 2
local BLOCKED_STASH_PREFIX = { 'glovebox', 'trunk', 'player', 'society' }

local function stashAllowed(identifier)
    if type(identifier) ~= 'string' or identifier == '' or #identifier > 80 then return false end
    local lower = identifier:lower()
    for _, prefix in ipairs(BLOCKED_STASH_PREFIX) do
        if lower:sub(1, #prefix) == prefix then return false end
    end
    return true
end

-- Stashes that belong to a job / gang / citizen: the caller must be that job / gang / citizen.
local function ownerStashAllowed(src, identifier)
    local lower = identifier:lower()
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false end
    local pd = P.PlayerData
    local bossJob = lower:match('^boss[_%-](.+)$')
    if bossJob then return pd.job and pd.job.name:lower() == bossJob end
    local gangName = lower:match('^gang[_%-](.+)$')
    if gangName then return pd.gang and pd.gang.name:lower() == gangName end
    local policeCid = lower:match('^policestash[_%-](.+)$')
    if policeCid then return pd.job and pd.job.type == 'leo' and policeCid == tostring(pd.citizenid):lower() end
    local emsCid = lower:match('^ambulancestash[_%-](.+)$')
    -- VBRP: the EMS job is called 'ems' (type 'ems'); 'ambulance' kept for compatibility
    if emsCid then return pd.job and (pd.job.type == 'ems' or pd.job.name:lower() == 'ems' or pd.job.name:lower() == 'ambulance') and emsCid == tostring(pd.citizenid):lower() end
    return true
end

local lastOpen = {}

RegisterNetEvent('inventory:server:OpenInventory', function(name, data_or_targetid, slots)
    local src = source
    if not name then return end

    local now = GetGameTimer()
    if lastOpen[src] and now - lastOpen[src] < 500 then return end
    lastOpen[src] = now

    if name == 'shop' then
        -- shops are created by server scripts (qb-shops etc.). A shop whose items and prices come from a client
        -- would let that client sell itself anything for any price, so only an existing shop can be opened.
        local shopIdentifier = tostring(data_or_targetid)
        pcall(function() exports['qb-inventory']:OpenShop(src, shopIdentifier) end)
    elseif name == 'otherplayer' or name == 'player' then
        local targetId = tonumber(data_or_targetid)
        if not targetId or targetId == src then return end
        local myPed, targetPed = GetPlayerPed(src), GetPlayerPed(targetId)
        if not myPed or myPed == 0 or not targetPed or targetPed == 0 then return end
        if #(GetEntityCoords(myPed) - GetEntityCoords(targetPed)) > 4.0 then return end
        -- SECURITY: only on-duty police, or a target who is dead / in last stand / handcuffed per server metadata
        -- (normal robberies go through qb-inventory:server:robPlayer, which has its own hands-up handshake)
        local me, target = QBCore.Functions.GetPlayer(src), QBCore.Functions.GetPlayer(targetId)
        if not me or not target then return end
        local md = target.PlayerData.metadata or {}
        local job = me.PlayerData.job or {}
        local isLeo = job.type == 'leo' and job.onduty
        if not (isLeo or md.isdead or md.inlaststand or md.ishandcuffed) then return end
        exports['qb-inventory']:OpenInventoryById(src, targetId)
    else
        local identifier
        local inventoryData
        if type(slots) == 'table' then
            identifier = data_or_targetid
            inventoryData = {
                label = type(slots.label) == 'string' and slots.label or tostring(identifier),
                maxweight = math.min(tonumber(slots.maxweight) or Config.StashSize.maxweight, MAX_STASH_WEIGHT),
                slots = math.min(tonumber(slots.slots) or Config.StashSize.slots, MAX_STASH_SLOTS),
            }
        else
            identifier = name
            inventoryData = {
                label = tostring(name),
                maxweight = math.min(tonumber(data_or_targetid) or Config.StashSize.maxweight, MAX_STASH_WEIGHT),
                slots = math.min(tonumber(slots) or Config.StashSize.slots, MAX_STASH_SLOTS),
            }
        end
        if stashAllowed(identifier) and ownerStashAllowed(src, identifier) then
            exports['qb-inventory']:OpenInventory(src, identifier, inventoryData)
        end
    end
end)

AddEventHandler('playerDropped', function() lastOpen[source] = nil end)

-- Server-only: a client firing these could give itself any item. Other server scripts can still TriggerEvent them.
AddEventHandler('QBCore:Server:AddItem', function(src, item, amount, slot, info)
    if type(src) ~= 'number' or not item or not amount then return end
    exports['qb-inventory']:AddItem(src, item, tonumber(amount), slot, info, 'legacy_event_compat')
end)

AddEventHandler('QBCore:Server:RemoveItem', function(src, item, amount, slot)
    if type(src) ~= 'number' or not item or not amount then return end
    exports['qb-inventory']:RemoveItem(src, item, tonumber(amount), slot, 'legacy_event_compat')
end)

QBCore.Functions.CreateCallback('QBCore:Server:HasItem', function(source, cb, item, amount)
    local hasItem = exports['qb-inventory']:HasItem(source, item, amount)
    cb(hasItem)
end)

print('^[2]QB-Inventory: ^7Legacy Compatibility Bridge (Smart Version) Loaded!^0')