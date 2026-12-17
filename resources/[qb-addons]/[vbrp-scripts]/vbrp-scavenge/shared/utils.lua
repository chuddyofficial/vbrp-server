-- Shared helpers (loaded on both client and server after config.lua)
Utils = {}

function Utils.Dbg(...)
    if not Config.Debug then return end
    local parts = {}
    for i = 1, select('#', ...) do
        parts[i] = tostring((select(i, ...)))
    end
    print('^5[vbrp-scavenge]^7 ' .. table.concat(parts, ' '))
end

-- Normalises a model hash to an unsigned 32-bit integer so signed/unsigned
-- representations of the same hash compare equal. Returns nil for non-numbers.
function Utils.NormHash(h)
    h = tonumber(h)
    if not h then return nil end
    h = math.tointeger(h)
    if not h then return nil end
    return h % 4294967296
end

local function roundToGrid(v, grid)
    return math.floor(v / grid + 0.5)
end

-- Cooldown key for a container: world position rounded to `grid` metres.
-- Used identically by the client (to hide the option) and the server (to enforce the cooldown).
function Utils.ContainerKey(x, y, z, grid)
    grid = (type(grid) == 'number' and grid > 0) and grid or 1.0
    return ('%d:%d:%d'):format(roundToGrid(x, grid), roundToGrid(y, grid), roundToGrid(z, grid))
end

function Utils.IsFiniteNumber(n)
    return type(n) == 'number' and n == n and n > -100000.0 and n < 100000.0
end

function Utils.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function Utils.ShallowCopy(t)
    if type(t) ~= 'table' then return {} end
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

-- Random integer between min and max (inclusive); tolerates swapped/float input.
function Utils.RandInt(min, max)
    min = math.floor(tonumber(min) or 1)
    max = math.floor(tonumber(max) or min)
    if max < min then min, max = max, min end
    return math.random(min, max)
end

-- true with probability p (0.0 - 1.0)
function Utils.Chance(p)
    p = tonumber(p) or 0
    if p <= 0 then return false end
    return math.random() < p
end
