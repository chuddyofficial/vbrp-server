-- vbrp-placer: fly a free camera, aim with the crosshair, click to place, ENTER prints (and saves) the config line.
-- Admin only (the /placer command is registered on the server with Config.Permission).

local K = Config.Keys
local entries = PlacerEntries

local active = false
local cam = nil
local camPos = vector3(0.0, 0.0, 0.0)
local camPitch, camYaw = 0.0, 0.0
local sel = 1
local committed = {}      -- [id] = what has been placed for that entry
local sizes = {}          -- [id] = { length, width, height } of box entries
local polyHeight = {}     -- [id] = zone height of polygons
local outputs = {}        -- [id] = the text produced by the last ENTER
local order = {}          -- entry ids in the order they were first saved
local showExisting = true
local cursor = { ok = false, x = 0.0, y = 0.0, z = 0.0, entity = 0 }
local cursorHeading = 0.0
local jumpIndex = 0
local previewEnt, previewToken = nil, 0
local outlined = nil
local savedPed = nil
local toastText, toastUntil = nil, 0
local copyOpen = false
local lastHud, lastFocus, lastPedMove = 0, 0, 0
local pendingRes = {}     -- scripts that must restart to use what was saved

-- the live position of an entry: what is in the database, or the default from entries.lua
-- returns: list of positions, polygon table, zone size
local function effective(e)
    local all = GlobalState['vbrp:placements']
    local d = all and all[e.id]
    if not d then return e.current, e.currentPoly, e.size end
    if d.list then
        local cur = {}
        for i, p in ipairs(d.list) do cur[i] = vector4(p.x + 0.0, p.y + 0.0, p.z + 0.0, (p.w or 0.0) + 0.0) end
        return cur, nil, e.size
    end
    if d.pts then
        local pts = {}
        for i, p in ipairs(d.pts) do pts[i] = vector2(p.x + 0.0, p.y + 0.0) end
        return nil, { points = pts, minZ = d.minZ, maxZ = d.maxZ }, e.size
    end
    if d.x then
        local v = d.w ~= nil and vector4(d.x + 0.0, d.y + 0.0, d.z + 0.0, d.w + 0.0) or vector3(d.x + 0.0, d.y + 0.0, d.z + 0.0)
        return { v }, nil, d.size or e.size
    end
    return e.current, e.currentPoly, e.size
end

local function isStored(id)
    local list = GlobalState['vbrp:placements:stored']
    if type(list) ~= 'table' then return false end
    for i = 1, #list do
        if list[i] == id then return true end
    end
    return false
end

------------------------------------------------------------
-- helpers
------------------------------------------------------------

local function f4(n) return ('%.4f'):format(n) end
local function v3s(x, y, z) return ('vector3(%s, %s, %s)'):format(f4(x), f4(y), f4(z)) end
local function v4s(x, y, z, h) return ('vector4(%s, %s, %s, %s)'):format(f4(x), f4(y), f4(z), f4(h)) end
local function wrap(h) return h % 360.0 end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function toast(msg, ms)
    toastText, toastUntil = msg, GetGameTimer() + (ms or 3200)
end

local function pressed(c) return IsDisabledControlJustPressed(0, c) end
local function held(c) return IsDisabledControlPressed(0, c) end

local function sizeOf(e)
    local s = sizes[e.id]
    if not s then
        local d = e.size or { length = 1.5, width = 1.5, height = 2.0 }
        s = { length = d.length, width = d.width, height = d.height }
        sizes[e.id] = s
    end
    return s
end

-- how far above the clicked surface the written z is
local function zOff(e)
    if e.zOffset then return e.zOffset end
    if e.kind == 'vehicle' then return Config.VehicleZ end
    if e.kind == 'poly' or e.kind == 'door' then return 0.0 end
    return Config.StandingZ
end

local function findEntry(id)
    for i = 1, #entries do
        if entries[i].id == id then return entries[i] end
    end
    return nil
end

local function camForward()
    local rx, rz = math.rad(camPitch), math.rad(camYaw)
    local c = math.cos(rx)
    return vector3(-math.sin(rz) * c, math.cos(rz) * c, math.sin(rx))
end

------------------------------------------------------------
-- drawing
------------------------------------------------------------

local function text3d(x, y, z, text)
    local onScreen, sx, sy = GetScreenCoordFromWorldCoord(x, y, z)
    if not onScreen then return end
    SetTextScale(0.0, 0.28)
    SetTextFont(4)
    SetTextColour(255, 255, 255, 235)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(sx, sy)
end

local function sphere(x, y, z, size, r, g, b, a)
    DrawMarker(28, x, y, z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, size, size, size, r, g, b, a, false, false, 2, false, nil, nil, false)
end

-- box outline: length runs along the heading, width sideways, z0 is the floor
local function drawBox(x, y, z0, heading, length, width, height, r, g, b)
    local rad = math.rad(heading)
    local fx, fy = -math.sin(rad), math.cos(rad)
    local rx, ry = math.cos(rad), math.sin(rad)
    local hl, hw = length / 2.0, width / 2.0
    local corners = {}
    local signs = { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }
    for i = 1, 4 do
        local sr, sf = signs[i][1], signs[i][2]
        corners[i] = { x + rx * hw * sr + fx * hl * sf, y + ry * hw * sr + fy * hl * sf }
    end
    for i = 1, 4 do
        local p, q = corners[i], corners[i % 4 + 1]
        DrawLine(p[1], p[2], z0, q[1], q[2], z0, r, g, b, 255)
        DrawLine(p[1], p[2], z0 + height, q[1], q[2], z0 + height, r, g, b, 255)
        DrawLine(p[1], p[2], z0, p[1], p[2], z0 + height, r, g, b, 255)
    end
    DrawLine(x, y, z0 + 0.05, x + fx * (hl + 0.5), y + fy * (hl + 0.5), z0 + 0.05, 255, 255, 255, 255)
end

local function drawArrow(x, y, z, heading, len, r, g, b)
    local rad = math.rad(heading)
    local fx, fy = -math.sin(rad), math.cos(rad)
    DrawLine(x, y, z, x + fx * len, y + fy * len, z, r, g, b, 255)
    sphere(x + fx * len, y + fy * len, z, 0.08, r, g, b, 230)
end

-- polygon from { {x,y,z}... } with a common height above each corner's z
local function drawPoly(pts, height, closed, r, g, b)
    for i = 1, #pts do
        local p = pts[i]
        DrawLine(p.x, p.y, p.z, p.x, p.y, p.z + height, r, g, b, 255)
        local q = pts[i + 1] or (closed and pts[1]) or nil
        if q then
            DrawLine(p.x, p.y, p.z, q.x, q.y, q.z, r, g, b, 255)
            DrawLine(p.x, p.y, p.z + height, q.x, q.y, q.z + height, r, g, b, 255)
        end
    end
end

-- where the entry is configured right now (orange, the selected one cyan)
local function drawExisting(e, selected)
    local r, g, b = 255, 150, 40
    if selected then r, g, b = 47, 216, 238 end
    local current, currentPoly, size = effective(e)
    if current then
        for i = 1, #current do
            local c = current[i]
            local d = #(vector3(c.x, c.y, c.z) - camPos)
            if d < Config.MarkerRange then
                sphere(c.x, c.y, c.z, 0.18, r, g, b, 210)
                DrawLine(c.x, c.y, c.z, c.x, c.y, c.z - 1.0, r, g, b, 200)
                local h = (e.kind ~= 'point') and c.w or 0.0
                if e.kind ~= 'point' then drawArrow(c.x, c.y, c.z, h, 0.8, r, g, b) end
                if size and (e.kind == 'box' or e.kind == 'point') then
                    drawBox(c.x, c.y, c.z - zOff(e), h, size.length, size.width, size.height, r, g, b)
                end
                if selected or d < 45.0 then text3d(c.x, c.y, c.z + 0.4, e.label) end
            end
        end
    end
    if currentPoly then
        local pts = {}
        for i = 1, #currentPoly.points do
            local p = currentPoly.points[i]
            pts[i] = { x = p.x, y = p.y, z = currentPoly.minZ }
        end
        if pts[1] and #(vector3(pts[1].x, pts[1].y, pts[1].z) - camPos) < Config.MarkerRange then
            drawPoly(pts, currentPoly.maxZ - currentPoly.minZ, true, r, g, b)
            text3d(pts[1].x, pts[1].y, pts[1].z + 0.6, e.label)
        end
    end
end

-- what you placed this session (green)
local function drawCommitted(e, selected)
    local c = committed[e.id]
    if not c then return end
    local r, g, b = 90, 255, 150
    if e.kind == 'door' then
        for i = 1, #c.list do sphere(c.list[i].x, c.list[i].y, c.list[i].z, 0.2, r, g, b, 220) end
    elseif e.kind == 'poly' then
        drawPoly(c.pts, polyHeight[e.id] or 2.5, false, r, g, b)
    elseif e.multi then
        for i = 1, #c.list do
            local p = c.list[i]
            sphere(p.x, p.y, p.z, 0.2, r, g, b, 220)
            drawArrow(p.x, p.y, p.z, p.h, 1.2, r, g, b)
            if selected then text3d(p.x, p.y, p.z + 0.5, tostring(i)) end
        end
    else
        sphere(c.x, c.y, c.z, 0.2, r, g, b, 220)
        if e.kind == 'box' then
            local s = sizeOf(e)
            drawBox(c.x, c.y, c.z - zOff(e), c.h, s.length, s.width, s.height, r, g, b)
        elseif e.kind ~= 'point' then
            drawArrow(c.x, c.y, c.z, c.h, 1.0, r, g, b)
        elseif e.size then
            drawBox(c.x, c.y, c.z - zOff(e), 0.0, e.size.length, e.size.width, e.size.height, r, g, b)
        end
        text3d(c.x, c.y, c.z + 0.5, 'placed')
    end
end

------------------------------------------------------------
-- crosshair ray, preview entity
------------------------------------------------------------

local function raycast()
    local to = camPos + camForward() * Config.RayDistance
    local ray = StartExpensiveSynchronousShapeTestLosProbe(camPos.x, camPos.y, camPos.z, to.x, to.y, to.z, -1, PlayerPedId(), 4)
    local _, hit, pos, _, ent = GetShapeTestResult(ray)
    if hit == 1 or hit == true then return true, pos, ent end
    return false, to, 0
end

local function removePreview()
    previewToken = previewToken + 1
    if previewEnt and DoesEntityExist(previewEnt) then DeleteEntity(previewEnt) end
    previewEnt = nil
end

local function setupPreview(e)
    removePreview()
    local model
    if e.kind == 'ped' then model = e.model or Config.FreePedModel end
    if e.kind == 'vehicle' then model = e.model or Config.FreeVehicleModel end
    if not model then return end
    local token = previewToken
    CreateThread(function()
        local hash = joaat(model)
        if not IsModelInCdimage(hash) then
            toast(('Model "%s" does not exist, no preview'):format(model))
            return
        end
        RequestModel(hash)
        local timeout = GetGameTimer() + 5000
        while not HasModelLoaded(hash) do
            if GetGameTimer() > timeout or token ~= previewToken or not active then return end
            Wait(10)
        end
        if token ~= previewToken or not active then
            SetModelAsNoLongerNeeded(hash)
            return
        end
        local ent
        if e.kind == 'ped' then
            ent = CreatePed(4, hash, cursor.x, cursor.y, cursor.z + Config.StandingZ, cursorHeading, false, false)
            SetBlockingOfNonTemporaryEvents(ent, true)
        else
            ent = CreateVehicle(hash, cursor.x, cursor.y, cursor.z + Config.VehicleZ, cursorHeading, false, false)
            SetVehicleDoorsLocked(ent, 2)
        end
        SetEntityCollision(ent, false, false)
        FreezeEntityPosition(ent, true)
        SetEntityInvincible(ent, true)
        SetEntityAlpha(ent, 170, false)
        previewEnt = ent
        SetModelAsNoLongerNeeded(hash)
    end)
end

local function movePreview(e)
    if not previewEnt or not DoesEntityExist(previewEnt) or not cursor.ok then return end
    SetEntityCoordsNoOffset(previewEnt, cursor.x, cursor.y, cursor.z + zOff(e), false, false, false)
    SetEntityHeading(previewEnt, cursorHeading)
end

local function clearOutline()
    if outlined and DoesEntityExist(outlined) then SetEntityDrawOutline(outlined, false) end
    outlined = nil
end

------------------------------------------------------------
-- results
------------------------------------------------------------

local function buildOutput(e)
    local c = committed[e.id]
    if not c then return nil end
    local k = e.kind
    local lines = {}
    local function add(s) lines[#lines + 1] = s end

    if k == 'point' then
        add(v3s(c.x, c.y, c.z) .. ',')
    elseif k == 'point4' then
        add(v4s(c.x, c.y, c.z, c.h) .. ',')
    elseif k == 'ped' then
        add(('coords = %s, model = \'%s\''):format(v4s(c.x, c.y, c.z, c.h), e.model or Config.FreePedModel))
    elseif k == 'box' then
        local s = sizeOf(e)
        local ground = c.z - zOff(e)
        add(v4s(c.x, c.y, c.z, c.h) .. ',')
        add(('-- zone: length %.2f, width %.2f, height %.2f   (minZ %.2f, maxZ %.2f)'):format(s.length, s.width, s.height, ground, ground + s.height))
        add(('-- PolyZone: BoxZone:Create(%s, %.2f, %.2f, { heading = %.2f, minZ = %.2f, maxZ = %.2f })'):format(v3s(c.x, c.y, c.z), s.length, s.width, c.h, ground, ground + s.height))
        add(('-- ox_target: exports.ox_target:addBoxZone({ coords = %s, size = vec3(%.2f, %.2f, %.2f), rotation = %.2f })'):format(v3s(c.x, c.y, ground + s.height / 2.0), s.width, s.length, s.height, c.h))
    elseif k == 'vehicle' then
        if e.multi then
            for i = 1, #c.list do add(v4s(c.list[i].x, c.list[i].y, c.list[i].z, c.list[i].h) .. ',') end
        else
            add(v4s(c.x, c.y, c.z, c.h) .. ',')
        end
    elseif k == 'poly' then
        local lowest = c.pts[1] and c.pts[1].z or 0.0
        for i = 1, #c.pts do
            add(('vector2(%s, %s),'):format(f4(c.pts[i].x), f4(c.pts[i].y)))
            if c.pts[i].z < lowest then lowest = c.pts[i].z end
        end
        local h = polyHeight[e.id] or 2.5
        add(('minZ = %.2f, maxZ = %.2f   -- floor %.2f - 1.0 up to floor + %.1f, adjust with PgUp/PgDn'):format(lowest - 1.0, lowest + h, lowest, h))
    elseif k == 'door' then
        for i = 1, #c.list do
            local d = c.list[i]
            add(('{ objHash = %d, objHeading = %s, objCoords = %s },'):format(d.hash, f4(d.heading), v3s(d.x, d.y, d.z)))
        end
    end
    return table.concat(lines, '\n')
end

local function summary()
    local lines = {}
    for i = 1, #order do
        local e = findEntry(order[i])
        if e and outputs[e.id] then
            lines[#lines + 1] = ('-- %s   |   %s'):format(e.label, e.where or '')
            lines[#lines + 1] = outputs[e.id]
            lines[#lines + 1] = ''
        end
    end
    return table.concat(lines, '\n')
end

local function commit(e)
    if not cursor.ok then
        toast('Aim at a surface first')
        return
    end
    local k = e.kind
    if k == 'door' then
        local ent = cursor.entity
        if ent == 0 or not DoesEntityExist(ent) or GetEntityType(ent) ~= 3 then
            toast('Aim at a door (an object) and click')
            return
        end
        local c = committed[e.id] or { list = {} }
        local pos = GetEntityCoords(ent)
        c.list[#c.list + 1] = { hash = GetEntityModel(ent), heading = GetEntityHeading(ent), x = pos.x, y = pos.y, z = pos.z }
        committed[e.id] = c
        toast(('Door %d added. Click the other half of a double door, then ENTER.'):format(#c.list))
    elseif k == 'poly' then
        local c = committed[e.id] or { pts = {} }
        c.pts[#c.pts + 1] = { x = cursor.x, y = cursor.y, z = cursor.z }
        committed[e.id] = c
        toast(('Corner %d added. ENTER finishes, DELETE removes the last corner.'):format(#c.pts))
    elseif e.multi then
        local c = committed[e.id] or { list = {} }
        c.list[#c.list + 1] = { x = cursor.x, y = cursor.y, z = cursor.z + zOff(e), h = cursorHeading }
        committed[e.id] = c
        toast(('Bay %d added. ENTER saves them all, DELETE removes the last.'):format(#c.list))
    else
        committed[e.id] = { x = cursor.x, y = cursor.y, z = cursor.z + zOff(e), h = cursorHeading }
        toast('Placed. Click again to move it, ENTER to save.')
    end
end

local function undo(e)
    local c = committed[e.id]
    if not c then return end
    if c.list then
        table.remove(c.list)
        if #c.list == 0 then committed[e.id] = nil end
        toast('Removed the last one')
    elseif c.pts then
        table.remove(c.pts)
        if #c.pts == 0 then committed[e.id] = nil end
        toast('Removed the last corner')
    else
        committed[e.id] = nil
        toast('Cleared')
    end
end

-- R: load where it is configured now, to see it / nudge it / re-save it
local function loadExisting(e)
    local current, currentPoly, size = effective(e)
    if currentPoly then
        local c = { pts = {} }
        for i = 1, #currentPoly.points do
            local p = currentPoly.points[i]
            c.pts[i] = { x = p.x, y = p.y, z = currentPoly.minZ + 1.0 }
        end
        committed[e.id] = c
        polyHeight[e.id] = math.max(0.5, currentPoly.maxZ - currentPoly.minZ)
        toast('Loaded the current polygon')
        return
    end
    if not current or not current[1] then
        toast('This entry has no current position')
        return
    end
    if e.multi then
        local c = { list = {} }
        for i = 1, #current do
            local p = current[i]
            c.list[i] = { x = p.x, y = p.y, z = p.z, h = p.w }
        end
        committed[e.id] = c
    else
        local p = current[1]
        committed[e.id] = { x = p.x, y = p.y, z = p.z, h = (e.kind ~= 'point') and p.w or 0.0 }
        if e.kind == 'box' and size then
            local s = sizeOf(e)
            s.length, s.width, s.height = size.length, size.width, size.height
        end
    end
    toast('Loaded the current position')
end

-- what goes to the database: the same shapes as the defaults in entries.lua
local function dataFor(e)
    local c = committed[e.id]
    if not c then return nil end
    if e.kind == 'poly' then
        local pts, lowest = {}, c.pts[1] and c.pts[1].z or 0.0
        for i = 1, #c.pts do
            pts[i] = { x = c.pts[i].x, y = c.pts[i].y }
            if c.pts[i].z < lowest then lowest = c.pts[i].z end
        end
        return { pts = pts, minZ = lowest - 1.0, maxZ = lowest + (polyHeight[e.id] or 2.5) }
    end
    if e.multi then
        local list = {}
        for i = 1, #c.list do list[i] = { x = c.list[i].x, y = c.list[i].y, z = c.list[i].z, w = c.list[i].h } end
        return { list = list }
    end
    local d = { x = c.x, y = c.y, z = c.z }
    if e.kind ~= 'point' then d.w = c.h end
    if e.kind == 'box' then
        local s = sizeOf(e)
        d.size = { length = s.length, width = s.width, height = s.height }
    end
    return d
end

local function saveEntry(e)
    if not committed[e.id] and cursor.ok and not e.multi and e.kind ~= 'poly' and e.kind ~= 'door' then commit(e) end
    local text = buildOutput(e)
    if not text then
        toast('Nothing placed yet. Aim and click first.')
        return
    end
    if not outputs[e.id] then order[#order + 1] = e.id end
    outputs[e.id] = text
    print(('^2[placer]^7 %s   (%s)\n%s'):format(e.label, e.where or '', text))
    -- saved in the database by the server; the scripts that use it restart when you leave the tool (or press P)
    TriggerServerEvent('vbrp-placer:server:set', e.id, dataFor(e))
    SendNUIMessage({ action = 'result', label = e.label, where = e.where, text = text })
    toast('Saving to the database...')
end

RegisterNetEvent('vbrp-placer:client:saved', function(id, pending)
    pendingRes = pending or {}
    local e = findEntry(id)
    toast(('Saved%s. It goes live when you leave the tool (or press P).'):format(e and (' "' .. e.label .. '"') or ''), 4500)
end)

RegisterNetEvent('vbrp-placer:client:rejected', function(id)
    outputs[id] = nil
    toast('The server refused that position (out of range or incomplete). Nothing was saved.', 5000)
end)

RegisterNetEvent('vbrp-placer:client:applied', function(done)
    pendingRes = {}
    if done and #done > 0 then
        TriggerEvent('QBCore:Notify', 'Applied: restarted ' .. table.concat(done, ', '), 'success', 7000)
        toast('Applied: restarted ' .. table.concat(done, ', '), 5000)
    else
        toast('Nothing to apply')
    end
end)

-- X: forget the saved position, the default from entries.lua applies again
local function resetEntry(e)
    if not isStored(e.id) then
        toast('Nothing saved for this entry, it already uses the default')
        return
    end
    committed[e.id] = nil
    outputs[e.id] = nil
    TriggerServerEvent('vbrp-placer:server:reset', e.id)
end

local function selectEntry(i)
    sel = ((i - 1) % #entries) + 1
    jumpIndex = 0
    clearOutline()
    setupPreview(entries[sel])
end

local function jumpTo(x, y, z)
    camPos = vector3(x, y, z) - camForward() * 6.0
end

local function jumpToExisting(e)
    local current, currentPoly = effective(e)
    if currentPoly then
        local p = currentPoly.points[1]
        jumpTo(p.x, p.y, currentPoly.minZ + 2.0)
        return
    end
    if not current or #current == 0 then
        toast('This entry has no current position')
        return
    end
    jumpIndex = jumpIndex % #current + 1
    local c = current[jumpIndex]
    jumpTo(c.x, c.y, c.z + 1.0)
    toast(('Flew to the current position (%d / %d)'):format(jumpIndex, #current))
end

local function openCopy()
    local text = summary()
    if text == '' then
        local e = entries[sel]
        text = buildOutput(e) or ''
    end
    if text == '' then
        toast('Nothing to copy yet')
        return
    end
    copyOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'copy', text = text })
end

RegisterNUICallback('copyClosed', function(_, cb)
    copyOpen = false
    SetNuiFocus(false, false)
    cb('ok')
end)

local function placedCount(e)
    local c = committed[e.id]
    if not c then return 0 end
    if c.list then return #c.list end
    if c.pts then return #c.pts end
    return 1
end

local function pushHud()
    local e = entries[sel]
    local nearby = {}
    for i = sel - 3, sel + 3 do
        local idx = ((i - 1) % #entries) + 1
        local x = entries[idx]
        nearby[#nearby + 1] = { label = x.label, done = outputs[x.id] ~= nil or isStored(x.id), placed = committed[x.id] ~= nil, sel = idx == sel }
    end
    local sz
    if e.kind == 'box' then sz = sizeOf(e) end
    if e.kind == 'poly' then sz = { height = polyHeight[e.id] or 2.5 } end
    SendNUIMessage({
        action = 'hud',
        entry = {
            label = e.label, group = e.group, kind = e.kind, where = e.where, hint = e.hint,
            index = sel, total = #entries, placed = placedCount(e), saved = outputs[e.id] ~= nil or isStored(e.id), multi = e.multi and true or false,
        },
        pending = pendingRes,
        list = nearby,
        cursor = { ok = cursor.ok, x = cursor.x, y = cursor.y, z = cursor.z + zOff(e), h = cursorHeading },
        size = sz,
        existing = showExisting,
        toast = (toastText and GetGameTimer() < toastUntil) and toastText or nil,
        saved = #order,
    })
end

-- restart the scripts that use what was saved (leaving the tool, or P)
local function applyNow()
    if #pendingRes == 0 then
        toast('Nothing to apply')
        return
    end
    toast('Restarting ' .. table.concat(pendingRes, ', ') .. ' ...', 4000)
    TriggerServerEvent('vbrp-placer:server:apply')
end

------------------------------------------------------------
-- tool on / off
------------------------------------------------------------

local function floorBelow()
    local to = camPos - vector3(0.0, 0.0, 200.0)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(camPos.x, camPos.y, camPos.z, to.x, to.y, to.z, 1, PlayerPedId(), 4)
    local _, hit, pos = GetShapeTestResult(ray)
    if hit == 1 or hit == true then return vector3(pos.x, pos.y, pos.z + 1.0) end
    return camPos
end

local function stopTool(teleportHere, skipApply)
    if not active then return end
    active = false
    removePreview()
    clearOutline()
    local dest = { coords = savedPed.coords, heading = savedPed.heading }
    if teleportHere then dest = { coords = floorBelow(), heading = wrap(camYaw) } end
    if cam then
        RenderScriptCams(false, false, 0, true, true)
        DestroyCam(cam, false)
        cam = nil
    end
    ClearFocus()
    local ped = PlayerPedId()
    SetEntityCoordsNoOffset(ped, dest.coords.x, dest.coords.y, dest.coords.z, false, false, false)
    SetEntityHeading(ped, dest.heading)
    FreezeEntityPosition(ped, false)
    SetEntityVisible(ped, true, false)
    SetEntityInvincible(ped, false)
    SetEntityCollision(ped, true, true)
    if copyOpen then
        copyOpen = false
        SetNuiFocus(false, false)
    end
    SendNUIMessage({ action = 'hide' })
    local text = summary()
    if text ~= '' then print(('^2[placer]^7 everything you saved this session:\n%s'):format(text)) end
    -- the positions are already in the database: restart the scripts that read them so they use the new ones
    if Config.AutoApply and not skipApply and #pendingRes > 0 then
        TriggerEvent('QBCore:Notify', 'Applying your placements: restarting ' .. table.concat(pendingRes, ', '), 'primary', 6000)
        TriggerServerEvent('vbrp-placer:server:apply')
    end
end

local function loop()
    while active do
        Wait(0)
        local e = entries[sel]
        local dt = GetFrameTime()
        DisableAllControlActions(0)

        if not copyOpen then
            -- look
            camYaw = camYaw - GetDisabledControlNormal(0, 1) * Config.LookSensitivity
            camPitch = clamp(camPitch - GetDisabledControlNormal(0, 2) * Config.LookSensitivity, -89.0, 89.0)

            -- move
            local mult = held(K.fast) and Config.Speed.fast or (held(K.slow) and Config.Speed.slow or 1.0)
            local step = Config.Speed.base * mult * dt
            local yawRad = math.rad(camYaw)
            local fwd = camForward()
            local right = vector3(math.cos(yawRad), math.sin(yawRad), 0.0)
            local move = vector3(0.0, 0.0, 0.0)
            if held(K.forward) then move = move + fwd end
            if held(K.back) then move = move - fwd end
            if held(K.right) then move = move + right end
            if held(K.left) then move = move - right end
            if held(K.up) then move = move + vector3(0.0, 0.0, 1.0) end
            if held(K.down) then move = move - vector3(0.0, 0.0, 1.0) end
            camPos = camPos + move * step
        end

        SetCamCoord(cam, camPos.x, camPos.y, camPos.z)
        SetCamRot(cam, camPitch, 0.0, camYaw, 2)

        local now = GetGameTimer()
        if now - lastFocus > 250 then
            lastFocus = now
            SetFocusPosAndVel(camPos.x, camPos.y, camPos.z, 0.0, 0.0, 0.0)
        end
        if Config.MovePedWithCamera and now - lastPedMove > 250 then
            lastPedMove = now
            SetEntityCoordsNoOffset(PlayerPedId(), camPos.x, camPos.y, camPos.z, false, false, false)
        end

        -- what the crosshair points at
        local hit, pos, ent = raycast()
        cursor.ok, cursor.x, cursor.y, cursor.z, cursor.entity = hit, pos.x, pos.y, pos.z, ent
        movePreview(e)
        if e.kind == 'door' and hit and ent ~= 0 and DoesEntityExist(ent) and GetEntityType(ent) == 3 then
            if outlined ~= ent then
                clearOutline()
                outlined = ent
                SetEntityDrawOutline(ent, true)
                SetEntityDrawOutlineColor(47, 216, 238, 255)
            end
        else
            clearOutline()
        end

        -- draw
        if showExisting then
            for i = 1, #entries do drawExisting(entries[i], i == sel) end
        else
            drawExisting(e, true)
        end
        for i = 1, #entries do
            if committed[entries[i].id] then drawCommitted(entries[i], i == sel) end
        end
        if hit and not copyOpen then
            sphere(cursor.x, cursor.y, cursor.z, 0.1, 255, 79, 158, 230)
            local k = e.kind
            if k == 'box' then
                local s = sizeOf(e)
                drawBox(cursor.x, cursor.y, cursor.z, cursorHeading, s.length, s.width, s.height, 255, 79, 158)
            elseif k == 'point4' or k == 'ped' or k == 'vehicle' then
                drawArrow(cursor.x, cursor.y, cursor.z + 0.05, cursorHeading, 1.2, 255, 79, 158)
            elseif k == 'poly' then
                local c = committed[e.id]
                if c and #c.pts > 0 then
                    local last = c.pts[#c.pts]
                    DrawLine(last.x, last.y, last.z, cursor.x, cursor.y, cursor.z, 255, 79, 158, 255)
                end
            elseif k == 'point' and e.size then
                drawBox(cursor.x, cursor.y, cursor.z, 0.0, e.size.length, e.size.width, e.size.height, 255, 79, 158)
            end
        end

        if not copyOpen then
            -- keys
            if pressed(K.exit) then
                stopTool(false)
                return
            end
            if pressed(K.teleportHere) then
                stopTool(true)
                return
            end
            if pressed(K.nextEntry) then selectEntry(held(K.fast) and sel - 1 or sel + 1) end
            if pressed(K.place) then commit(e) end
            if pressed(K.undo) then undo(e) end
            if pressed(K.save) or pressed(K.saveAlt) then saveEntry(e) end
            if pressed(K.loadExisting) then loadExisting(e) end
            if pressed(K.toggleExisting) then
                showExisting = not showExisting
                toast(showExisting and 'Showing every existing position' or 'Showing only the selected entry')
            end
            if pressed(K.jumpExisting) then jumpToExisting(e) end
            if pressed(K.jumpNewHQ) then
                camPos = vector3(Config.NewHQ.x, Config.NewHQ.y, Config.NewHQ.z)
                camYaw = Config.NewHQ.w
                toast('Flew to the new HQ (Config.NewHQ)')
            end
            if pressed(K.copy) then openCopy() end
            if pressed(K.reset) then resetEntry(e) end
            if pressed(K.apply) then applyNow() end

            -- heading (scroll): the cursor, and the placed single entry follows
            local turn = 0.0
            if pressed(K.rotateUp) then turn = held(K.fast) and 1.0 or 5.0 end
            if pressed(K.rotateDown) then turn = held(K.fast) and -1.0 or -5.0 end
            if turn ~= 0.0 then
                cursorHeading = wrap(cursorHeading + turn)
                local c = committed[e.id]
                if c and c.h and not e.multi then c.h = cursorHeading end
            end

            -- zone size
            local rate = 0.6 * (held(K.fast) and 4.0 or 1.0) * dt
            if e.kind == 'box' then
                local s = sizeOf(e)
                if held(K.lengthUp) then s.length = s.length + rate end
                if held(K.lengthDown) then s.length = math.max(0.1, s.length - rate) end
                if held(K.widthRight) then s.width = s.width + rate end
                if held(K.widthLeft) then s.width = math.max(0.1, s.width - rate) end
                if held(K.heightUp) then s.height = s.height + rate end
                if held(K.heightDown) then s.height = math.max(0.2, s.height - rate) end
            elseif e.kind == 'poly' then
                local h = polyHeight[e.id] or 2.5
                if held(K.heightUp) then h = h + rate end
                if held(K.heightDown) then h = math.max(0.5, h - rate) end
                polyHeight[e.id] = h
            end
        end

        if now - lastHud > 100 then
            lastHud = now
            pushHud()
        end
    end
end

local function startTool()
    if active then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        TriggerEvent('QBCore:Notify', 'Get out of your vehicle first', 'error')
        return
    end
    savedPed = { coords = GetEntityCoords(ped), heading = GetEntityHeading(ped) }
    local rot = GetGameplayCamRot(2)
    camPitch, camYaw = rot.x, rot.z
    camPos = GetGameplayCamCoord()
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, camPos.x, camPos.y, camPos.z)
    SetCamRot(cam, camPitch, 0.0, camYaw, 2)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    FreezeEntityPosition(ped, true)
    SetEntityVisible(ped, false, false)
    SetEntityInvincible(ped, true)
    SetEntityCollision(ped, false, false)
    active = true
    cursorHeading = wrap(camYaw + 180.0)
    selectEntry(sel)
    SendNUIMessage({ action = 'show' })
    toast('Placement tool on. TAB picks what to place, LEFT CLICK places, ENTER saves.', 6000)
    CreateThread(loop)
end

RegisterNetEvent('vbrp-placer:client:toggle', function()
    if active then stopTool(false) else startTool() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if active then stopTool(false, true) end
end)
