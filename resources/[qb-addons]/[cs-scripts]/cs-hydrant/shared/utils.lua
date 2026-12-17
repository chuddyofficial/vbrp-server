HydrantState = {
    Closed = "Closed",
    Open = "Open",
    Jammed = "Jammed",
    Burst = "Burst",
    Locked = "Locked",
    Frozen = "Frozen",
    Contaminated = "Contaminated",
}

function Hydrant_CoordsKey(coords)
    return ("%.1f_%.1f_%.1f"):format(coords.x, coords.y, coords.z)
end

-- state bag key for a given hydrant, e.g. "hydrant:123.0_456.0_12.0"
function Hydrant_StateBagKey(coords)
    return "hydrant:" .. Hydrant_CoordsKey(coords)
end

-- true when the hydrant is flowing water (open or leaking)
function Hydrant_IsFlowing(state)
    return state == HydrantState.Open or state == HydrantState.Jammed
end

-- Anything that crossed the network can be nil, a table, NaN or absurdly far away.
-- Returns true only for a real vector3 with finite, map-sized components.
function Hydrant_ValidCoords(coords)
    if type(coords) ~= 'vector3' then return false end
    local x, y, z = coords.x, coords.y, coords.z
    if x ~= x or y ~= y or z ~= z then return false end -- NaN
    if math.abs(x) > 10000.0 or math.abs(y) > 10000.0 or math.abs(z) > 3000.0 then return false end
    return true
end

function Hydrant_QualityLabel(quality)
    if quality >= 80 then return "Crystal Clear" end
    if quality >= 60 then return "Clear" end
    if quality >= Config.Quality.ContaminatedThreshold then return "Cloudy" end
    if quality >= 15 then return "Murky" end
    return "Contaminated"
end
