-- Read helper for the positions saved with /placer (database). Include it in another resource BEFORE its config:
--     shared_scripts { '@vbrp-placer/shared/lookup.lua', 'config.lua' }   and   dependency 'vbrp-placer'
-- Then use  VBRP.Get('pj_armory')  in the config instead of a hard-coded vector.
-- Works on the server and on the client (the placer publishes the positions in GlobalState, so it never waits).

VBRP = VBRP or {}

local KEY = 'vbrp:placements'
local warned = {}

local function entry(id)
    local all = GlobalState[KEY]
    local p = all and all[id]
    if p == nil and not warned[id] then
        warned[id] = true
        print(('^3[vbrp-placer] no position for "%s" (is vbrp-placer started before this resource?), using 0,0,0^7'):format(tostring(id)))
    end
    return p
end

local function toVec(p)
    if p.w ~= nil then return vector4(p.x + 0.0, p.y + 0.0, p.z + 0.0, p.w + 0.0) end
    return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0)
end

--- One position: vector3 (point entries) or vector4 (entries with a heading).
function VBRP.Get(id)
    local p = entry(id)
    if not p or p.x == nil then return vector4(0.0, 0.0, 0.0, 0.0) end
    return toVec(p)
end

--- A list of positions (vehicle bays, spawn points): { vector4, ... }
function VBRP.GetList(id)
    local p = entry(id)
    local out = {}
    if p and p.list then
        for i = 1, #p.list do out[i] = toVec(p.list[i]) end
    end
    return out
end

--- A polygon zone: { points = { vector2, ... }, minZ = number, maxZ = number }
function VBRP.GetPoly(id)
    local p = entry(id)
    local out = { points = {}, minZ = 0.0, maxZ = 0.0 }
    if p and p.pts then
        for i = 1, #p.pts do out.points[i] = vector2(p.pts[i].x + 0.0, p.pts[i].y + 0.0) end
        out.minZ, out.maxZ = (p.minZ or 0.0) + 0.0, (p.maxZ or 0.0) + 0.0
    end
    return out
end

--- Zone size set in the tool: { length, width, height }, or `default` when none was saved.
function VBRP.GetSize(id, default)
    local all = GlobalState[KEY]
    local p = all and all[id]
    if p and p.size then
        return { length = p.size.length + 0.0, width = p.size.width + 0.0, height = p.size.height + 0.0 }
    end
    return default
end
