local QBCore = exports['qb-core']:GetCoreObject()

-- last known position and name per player (the ped may already be gone when playerDropped fires)
local cache = {}

local function charName(src)
    local Player = QBCore.Functions.GetPlayer(src)
    local ci = Player and Player.PlayerData and Player.PlayerData.charinfo
    if ci and ci.firstname then
        return ('%s %s'):format(ci.firstname, ci.lastname or '')
    end
    return nil
end

local function remember(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local c = GetEntityCoords(ped)
    if c.x == 0.0 and c.y == 0.0 then return end
    cache[src] = { x = c.x, y = c.y, z = c.z, name = charName(src) or (cache[src] and cache[src].name) }
end

CreateThread(function()
    while true do
        Wait(Config.CacheSeconds * 1000)
        for _, id in ipairs(GetPlayers()) do remember(tonumber(id)) end
    end
end)

local function reasonLabel(reason)
    local r = tostring(reason or ''):lower()
    for _, entry in ipairs(Config.Reasons) do
        if r:find(entry.match, 1, true) then return entry.label end
    end
    return Config.DefaultReason
end

AddEventHandler('playerDropped', function(reason)
    local src = source
    -- refresh from the live ped when possible, otherwise use what was cached
    remember(src)
    local pos = cache[src]
    cache[src] = nil
    if not pos then return end

    local payload = {
        x = pos.x, y = pos.y, z = pos.z,
        id = src,
        name = Config.ShowName and pos.name or nil,
        reason = reasonLabel(reason),
        at = os.time(),
    }

    if Config.ShowTo == 'staff' then
        for _, id in ipairs(GetPlayers()) do
            if IsPlayerAceAllowed(id, Config.StaffAce) then
                TriggerClientEvent('vbrp-leavemarker:client:add', tonumber(id), payload)
            end
        end
    else
        TriggerClientEvent('vbrp-leavemarker:client:add', -1, payload)
    end
end)
