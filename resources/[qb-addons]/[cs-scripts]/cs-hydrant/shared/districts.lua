Config.Districts = {
    {
        id = "vinewood",
        label = "Vinewood",
        qualityModifier = 15, -- added to a hydrant's rolled base quality
        maxPressure = 100,
        polygon = {
            vector2(-1500.0, 400.0),
            vector2(-1000.0, 400.0),
            vector2(-1000.0, 800.0),
            vector2(-1500.0, 800.0),
        },
    },
    {
        id = "industrial",
        label = "La Mesa / Industrial",
        qualityModifier = -25,
        maxPressure = 80,
        polygon = {
            vector2(700.0, -3000.0),
            vector2(1400.0, -3000.0),
            vector2(1400.0, -2300.0),
            vector2(700.0, -2300.0),
        },
    },
    {
        id = "downtown",
        label = "Downtown Los Santos",
        qualityModifier = 0,
        maxPressure = 100,
        polygon = {
            vector2(-200.0, -800.0),
            vector2(400.0, -800.0),
            vector2(400.0, -200.0),
            vector2(-200.0, -200.0),
        },
    },
}

Config.DefaultDistrict = {
    id = "default",
    label = "Unincorporated",
    qualityModifier = -5,
    maxPressure = 90,
}

-- Standard ray-casting point-in-polygon test, shared by client (UI/debug) and
-- server (authoritative district lookup) so both agree on hydrant placement.
function Districts_PointInPolygon(point, polygon)
    local inside = false
    local j = #polygon
    for i = 1, #polygon do
        local pi, pj = polygon[i], polygon[j]
        if ((pi.y > point.y) ~= (pj.y > point.y)) then
            local slope = (point.y - pi.y) / (pj.y - pi.y)
            local xCross = pi.x + slope * (pj.x - pi.x)
            if point.x < xCross then
                inside = not inside
            end
        end
        j = i
    end
    return inside
end

function Districts_Resolve(coords)
    local point = vector2(coords.x, coords.y)
    for _, district in ipairs(Config.Districts) do
        if Districts_PointInPolygon(point, district.polygon) then
            return district
        end
    end
    return Config.DefaultDistrict
end
