-- Gang stash through qb-inventory: id gang_<name>, opened only by members whose rank has manage_stash,
-- standing next to a configured stash location (checked here, not on the client).
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

local lastOpen = {}

--- Stash locations of a gang as a list of vector3
function VG.StashLocations(gang)
    local cfg = Config.Gangs[gang]
    local s = cfg and cfg.stash
    local list = {}
    if s == nil then return list end
    if type(s) == 'vector3' or type(s) == 'vector4' then
        list[1] = vector3(s.x, s.y, s.z)
    elseif type(s) == 'table' then
        for _, v in ipairs(s) do
            if v and v.x and v.y and v.z then list[#list + 1] = vector3(v.x, v.y, v.z) end
        end
    end
    return list
end

local function stashSize(gang)
    local stats = VG.GetStats(gang)
    local extraLevels = math.max(0, (stats and stats.level or 1) - 1)
    return Config.Stash.slots + (Config.Stash.slotsPerLevel or 0) * extraLevels,
           Config.Stash.weight + (Config.Stash.weightPerLevel or 0) * extraLevels
end

local function nearStash(src, gang)
    local locations = VG.StashLocations(gang)
    if #locations == 0 then return not Config.Stash.requireLocation end
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    local pos = GetEntityCoords(ped)
    for _, loc in ipairs(locations) do
        if #(pos - loc) <= Config.Stash.distance then return true end
    end
    return false
end

local function openStash(ctx)
    if not ctx.perms.manage_stash then return VG.Fail('no_permission') end
    if not nearStash(ctx.src, ctx.gang) then return VG.Fail('too_far') end

    local now = GetGameTimer()
    if lastOpen[ctx.src] and now - lastOpen[ctx.src] < Config.Stash.openCooldownMs then return VG.Fail('slow_down') end
    lastOpen[ctx.src] = now

    local slots, weight = stashSize(ctx.gang)
    exports['qb-inventory']:OpenInventory(ctx.src, 'gang_' .. ctx.gang, {
        label = QBCore.Shared.Gangs[ctx.gang].label .. ' Stash',
        maxweight = weight,
        slots = slots,
    })
    VG.Log(ctx.gang, ctx.cid, 'stash_open', { name = ctx.name })
    return VG.Ok({})
end

VG.Register('stash.open', { mutating = true }, openStash)

-- ox_target entry point (the world interaction); same checks as the menu button
RegisterNetEvent('vbrp-gangmenu:server:openStash', function()
    local src = source
    if VG.RateLimited(src, true) then return end
    local ctx = VG.GetContext(src)
    if not ctx then return end
    local result = openStash(ctx)
    if not result.ok then VG.Notify(src, 'You cannot open the gang stash here.', 'error') end
end)

-- client needs the locations of its own gang only, to draw ox_target zones
QBCore.Functions.CreateCallback('vbrp-gangmenu:server:getLocations', function(source, cb)
    local ctx = VG.GetContext(source)
    if not ctx then return cb(nil) end
    local stash = {}
    for _, v in ipairs(VG.StashLocations(ctx.gang)) do stash[#stash + 1] = { x = v.x, y = v.y, z = v.z } end
    local cfg = Config.Gangs[ctx.gang]
    local garage
    if cfg and cfg.garage and cfg.garage.menu then
        local m = cfg.garage.menu
        garage = { x = m.x, y = m.y, z = m.z, w = m.w or 0.0 }
    end
    cb({ gang = ctx.gang, stash = stash, garage = garage, radius = Config.Stash.targetRadius })
end)

AddEventHandler('playerDropped', function()
    lastOpen[source] = nil
end)
