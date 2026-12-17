local markers = {}

RegisterNetEvent('vbrp-leavemarker:client:add', function(data)
    if type(data) ~= 'table' or type(data.x) ~= 'number' or type(data.y) ~= 'number' or type(data.z) ~= 'number' then return end
    markers[#markers + 1] = {
        x = data.x, y = data.y, z = data.z,
        id = tonumber(data.id) or 0,
        name = type(data.name) == 'string' and data.name:sub(1, 40) or nil,
        reason = type(data.reason) == 'string' and data.reason:sub(1, 30) or Config.DefaultReason,
        born = GetGameTimer(),
    }
    while #markers > Config.MaxMarkers do table.remove(markers, 1) end
end)

local function text(str, x, y, scale, r, g, b, a, font)
    SetTextFont(font or 4)
    SetTextScale(0.0, scale)
    SetTextColour(r, g, b, a)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(str)
    EndTextCommandDisplayText(x, y)
end

local function drawCard(m, camDist, alpha, remaining)
    -- world position just above the spot, projected to the screen
    local onScreen, sx, sy = GetScreenCoordFromWorldCoord(m.x, m.y, m.z + 1.55)
    if not onScreen then return end

    -- shrink with distance, never below 55 % of full size
    local k = math.max(0.55, math.min(1.0, 14.0 / math.max(camDist, 1.0)))
    local w, h = 0.105 * k, 0.062 * k
    local a = math.floor(alpha)
    local c = Config.Color

    DrawRect(sx, sy, w, h, 10, 12, 20, math.floor(a * 0.78))
    DrawRect(sx, sy - h / 2 + 0.0016, w, 0.0032, c.r, c.g, c.b, a)           -- accent line on top

    text(Config.Title, sx, sy - h * 0.42, 0.22 * k, c.r, c.g, c.b, a)
    local line = m.name or ('ID ' .. m.id)
    text(line, sx, sy - h * 0.2, 0.36 * k, 255, 255, 255, a)
    local sub = m.name and ('ID %d  -  %s'):format(m.id, m.reason) or m.reason
    text(sub, sx, sy + h * 0.1, 0.22 * k, 175, 184, 200, a)

    -- time left bar
    local frac = math.max(0.0, math.min(1.0, remaining))
    local bw = w - 0.012 * k
    DrawRect(sx, sy + h / 2 - 0.006 * k, bw, 0.003, 40, 46, 62, math.floor(a * 0.8))
    DrawRect(sx - (bw * (1.0 - frac)) / 2, sy + h / 2 - 0.006 * k, bw * frac, 0.003, c.r, c.g, c.b, a)
end

CreateThread(function()
    while true do
        if #markers == 0 then
            Wait(750)
        else
            local now = GetGameTimer()
            local cam = GetGameplayCamCoord()
            local drew = false
            for i = #markers, 1, -1 do
                local m = markers[i]
                local age = (now - m.born) / 1000.0
                if age >= Config.Duration then
                    table.remove(markers, i)
                else
                    local camDist = #(cam - vector3(m.x, m.y, m.z))
                    if camDist <= Config.DrawDistance then
                        drew = true
                        local fadeIn = math.min(1.0, age / 0.5)
                        local fadeOut = math.min(1.0, (Config.Duration - age) / 2.5)
                        local alpha = 255 * math.min(fadeIn, fadeOut)
                        local c = Config.Color
                        local ground = m.z - 0.95
                        -- flat ring on the ground and a slowly spinning arrow above the spot
                        DrawMarker(25, m.x, m.y, ground + 0.03, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.9, 0.9, 0.9, c.r, c.g, c.b, math.floor(alpha * 0.55), false, false, 2, false, nil, nil, false)
                        DrawMarker(2, m.x, m.y, m.z + 0.85, 0.0, 0.0, 0.0, 180.0, 0.0, (now / 12) % 360.0, 0.22, 0.22, 0.22, c.r, c.g, c.b, math.floor(alpha), true, false, 2, false, nil, nil, false)
                        drawCard(m, camDist, alpha, (Config.Duration - age) / Config.Duration)
                    end
                end
            end
            Wait(drew and 0 or 250)
        end
    end
end)
