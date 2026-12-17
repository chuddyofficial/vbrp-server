local QBCore = exports['qb-core']:GetCoreObject()

local state = {}       -- [src] = { worn = bool, on = bool }
local lastAction = {}  -- [src] = GetGameTimer()

local function hasItem(src)
    local ok, v = pcall(function() return exports['qb-inventory']:HasItem(src, Config.Item) end)
    return ok and v and true or false
end

local function isOfficer(Player)
    local job = Player and Player.PlayerData and Player.PlayerData.job
    return job and job.type == Config.JobType
end

local function push(src, changed)
    local st = state[src] or { worn = false, on = false }
    TriggerClientEvent('vbrp-bodycam:client:state', src, st.worn == true, st.on == true, changed)
end

-- Is this officer's camera worn AND turned on? (ps-mdt asks this before listing a camera)
exports('IsLive', function(src)
    local st = state[tonumber(src) or -1]
    return st ~= nil and st.worn == true and st.on == true
end)
exports('GetState', function(src)
    local st = state[tonumber(src) or -1]
    return st and { worn = st.worn == true, on = st.on == true } or { worn = false, on = false }
end)

QBCore.Functions.CreateUseableItem(Config.Item, function(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if not isOfficer(Player) then
        return TriggerClientEvent('QBCore:Notify', src, 'This is police equipment.', 'error')
    end
    local st = state[src] or { worn = false, on = false }
    TriggerClientEvent('vbrp-bodycam:client:menu', src, st.worn == true, st.on == true)
end)

-- action: 'wear' | 'remove' | 'on' | 'off'
RegisterNetEvent('vbrp-bodycam:server:set', function(action)
    local src = source
    if action ~= 'wear' and action ~= 'remove' and action ~= 'on' and action ~= 'off' then return end
    local now = GetGameTimer()
    if lastAction[src] and now - lastAction[src] < Config.RateLimitMs then return end
    lastAction[src] = now

    local Player = QBCore.Functions.GetPlayer(src)
    if not isOfficer(Player) or not hasItem(src) then return end
    local st = state[src] or { worn = false, on = false }
    state[src] = st

    if action == 'wear' then
        if st.worn then return end
        st.worn, st.on = true, false
    elseif action == 'remove' then
        if not st.worn then return end
        st.worn, st.on = false, false
    elseif action == 'on' then
        if not st.worn then return TriggerClientEvent('QBCore:Notify', src, 'Put the body camera on first.', 'error') end
        if st.on then return end
        st.on = true
    elseif action == 'off' then
        if not st.on then return end
        st.on = false
    end
    push(src, action)
end)

-- duty off: camera off and taken off
AddEventHandler('QBCore:Server:OnJobUpdate', function(src, job)
    if not Config.AutoOffWhenOffDuty then return end
    local st = state[src]
    if st and (st.worn or st.on) and (not job or job.onduty ~= true or job.type ~= Config.JobType) then
        st.worn, st.on = false, false
        push(src, 'remove')
    end
end)

-- the item left the inventory (dropped, stashed, stolen): the camera comes off
CreateThread(function()
    while true do
        Wait(Config.CheckItemSeconds * 1000)
        for src, st in pairs(state) do
            if st.worn and not hasItem(src) then
                st.worn, st.on = false, false
                push(src, 'remove')
            end
        end
    end
end)

local function clear(src) state[src] = nil; lastAction[src] = nil end
AddEventHandler('playerDropped', function() clear(source) end)
AddEventHandler('QBCore:Server:OnPlayerUnload', function(src) clear(src) end)

-- staff / testing: give yourself one
QBCore.Commands.Add('givebodycam', 'Give a body camera (staff)', { { name = 'id', help = 'Player ID (default: you)' } }, false, function(src, args)
    local target = tonumber(args[1]) or src
    if not QBCore.Functions.GetPlayer(target) then return end
    exports['qb-inventory']:AddItem(target, Config.Item, 1, false, false, 'vbrp-bodycam:give')
end, 'admin')
