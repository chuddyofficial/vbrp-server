-- ============================================================================
--  vbrp-cooking  -  client: staff tools. /cookstation (aim at a prop and register it), /cookstations (manage)
-- ============================================================================
local placing = false
local outlined = nil

local function clearOutline()
    if outlined and DoesEntityExist(outlined) then SetEntityDrawOutline(outlined, false) end
    outlined = nil
end

local function rotToDir(rot)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local c = math.abs(math.cos(rx))
    return vec3(-math.sin(rz) * c, math.cos(rz) * c, math.sin(rx))
end

--- ray from the gameplay camera. returns hit, coords, entity
local function aimRay()
    local cam = GetGameplayCamCoord()
    local dir = rotToDir(GetGameplayCamRot(2))
    local to = cam + dir * (Config.PlaceMaxAimDistance + 4.0)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, to.x, to.y, to.z, 17, PlayerPedId(), 7)
    local _, hit, coords, _, entity = GetShapeTestResult(ray)
    return hit == 1, coords, entity
end

local function typeOptions()
    local out = {}
    for _, key in ipairs(Config.StationTypeOrder) do
        out[#out + 1] = { value = key, label = Config.StationTypes[key].label .. '  -  ' .. Config.StationTypes[key].desc }
    end
    return out
end

function VCC.PlaceCleanup()
    placing = false
    clearOutline()
    pcall(lib.hideTextUI)
end

local function finishPlace(entity, coords, model)
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    local ph = GetEntityHeading(ped)
    local input = lib.inputDialog('Register cooking station', {
        { type = 'select', label = 'Station type', required = true, options = typeOptions(), default = 'stove' },
        { type = 'input', label = 'Label', description = 'Shown in the menu header (optional)', max = 40 },
        { type = 'input', label = 'Job or gang restriction', description = 'Leave empty so anyone can use it. Example: burgershot', max = 40 },
    })
    if not input then return VCC.Toast('primary', 'Cooking', 'Cancelled') end
    TriggerServerEvent('vbrp-cooking:server:createStation', {
        type = input[1], label = input[2] or '', job = input[3] or '',
        model = model, x = coords.x, y = coords.y, z = coords.z, h = entity ~= 0 and GetEntityHeading(entity) or ph,
        sx = pc.x, sy = pc.y, sz = pc.z - 0.0, sh = ph,
    })
end

local function placeLoop()
    if placing then return end
    placing = true
    local lastText = ''
    VCC.Toast('primary', 'Cooking', 'Aim at the stove, grill, oven or table and press E. Stand where the cook should stand.', 6000)
    while placing do
        Wait(0)
        DisableControlAction(0, 24, true)
        DisableControlAction(0, 25, true)
        DisableControlAction(0, 140, true)
        DisableControlAction(0, 141, true)
        DisableControlAction(0, 142, true)
        local ped = PlayerPedId()
        local hit, coords, entity = aimRay()
        local valid = hit and #(GetEntityCoords(ped) - coords) <= Config.PlaceMaxAimDistance
        local ent = 0
        if valid and entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) == 3 then ent = entity end
        if ent ~= outlined then
            clearOutline()
            if ent ~= 0 then
                outlined = ent
                SetEntityDrawOutline(ent, true)
                SetEntityDrawOutlineColor(255, 79, 158, 255)
            end
        end
        local text
        if not valid then
            text = '**Cooking station placement**  \nAim at a prop  \n[BACKSPACE] Cancel'
        elseif ent ~= 0 then
            text = ('**Cooking station placement**  \nObject model: %s  \n[E] Select this object  \n[BACKSPACE] Cancel'):format(GetEntityModel(ent))
        else
            text = '**Cooking station placement**  \nNo object here, will use this spot  \n[E] Select this point  \n[BACKSPACE] Cancel'
        end
        if text ~= lastText then
            lastText = text
            lib.showTextUI(text, { position = 'right-center' })
        end
        if valid then
            DrawMarker(28, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.08, 0.08, 0.08, 255, 79, 158, 180, false, false, 2, false, nil, nil, false)
        end
        if IsDisabledControlJustPressed(0, 177) or IsControlJustPressed(0, 177) or IsEntityDead(ped) then
            VCC.PlaceCleanup()
            return VCC.Toast('primary', 'Cooking', 'Cancelled')
        end
        if valid and IsControlJustPressed(0, 38) then
            local target = ent ~= 0 and GetEntityCoords(ent) or coords
            local model = ent ~= 0 and GetEntityModel(ent) or 0
            if #(GetEntityCoords(ped) - target) > Config.PlaceMaxStandDistance + 1.0 then
                VCC.Toast('error', 'Cooking', 'Stand closer: the spot where you stand becomes the cooking spot')
            else
                VCC.PlaceCleanup()
                return finishPlace(ent, target, model)
            end
        end
    end
    VCC.PlaceCleanup()
end

RegisterNetEvent('vbrp-cooking:client:beginPlace', function()
    CreateThread(placeLoop)
end)

-- ---------------------------------------------------------------------------
--  /cookstations
-- ---------------------------------------------------------------------------
local function stationMenu(st)
    local t = Config.StationTypes[st.type] or { label = st.type }
    lib.registerContext({
        id = 'vbrp_cook_station',
        title = ('#%d  %s'):format(st.id, st.label),
        menu = 'vbrp_cook_list',
        options = {
            { title = 'Teleport', icon = 'location-dot', description = t.label .. (st.job ~= '' and ('  -  ' .. st.job) or ''),
              onSelect = function()
                  local ped = PlayerPedId()
                  SetEntityCoords(ped, st.sx, st.sy, st.sz, false, false, false, false)
                  SetEntityHeading(ped, st.sh)
              end },
            { title = 'Edit type / label / job', icon = 'pen',
              onSelect = function()
                  local input = lib.inputDialog('Edit station #' .. st.id, {
                      { type = 'select', label = 'Station type', required = true, options = typeOptions(), default = st.type },
                      { type = 'input', label = 'Label', default = st.label, max = 40 },
                      { type = 'input', label = 'Job or gang restriction (empty = everyone)', default = st.job, max = 40 },
                  })
                  if input then
                      TriggerServerEvent('vbrp-cooking:server:editStation', st.id, { type = input[1], label = input[2] or '', job = input[3] or '' })
                  end
              end },
            { title = 'Move cooking spot to where I stand', icon = 'person-walking',
              onSelect = function() TriggerServerEvent('vbrp-cooking:server:moveStand', st.id) end },
            { title = 'Remove station', icon = 'trash',
              onSelect = function()
                  local a = lib.alertDialog({ header = 'Remove station #' .. st.id, content = 'This deletes the station and its prompt for everyone.', centered = true, cancel = true })
                  if a == 'confirm' then TriggerServerEvent('vbrp-cooking:server:removeStation', st.id) end
              end },
        },
    })
    lib.showContext('vbrp_cook_station')
end

RegisterNetEvent('vbrp-cooking:client:openManage', function(list)
    local opts = {}
    for _, st in ipairs(list or {}) do
        local t = Config.StationTypes[st.type] or { label = st.type, icon = 'fa-solid fa-utensils' }
        opts[#opts + 1] = {
            title = ('#%d  %s'):format(st.id, st.label),
            description = t.label .. (st.job ~= '' and ('  -  ' .. st.job) or ''),
            icon = t.icon,
            onSelect = function() stationMenu(st) end,
        }
    end
    if #opts == 0 then
        opts[1] = { title = 'No stations yet', description = 'Use /' .. Config.Commands.place .. ' to register one', disabled = true }
    end
    lib.registerContext({ id = 'vbrp_cook_list', title = 'Cooking stations (' .. #list .. ')', options = opts })
    lib.showContext('vbrp_cook_list')
end)
