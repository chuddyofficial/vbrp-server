-- ============================================================================
--  vbrp-lumber  -  client. Tree props only mirror the server's node state; every decision is server side.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local F = Config.Job.foreman
local busy, nonce, pendingNode = false, nil, nil
local depleted, Props, Resolved = {}, {}, {}
local foremanPed

local function toast(kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4000)
    else
        QBCore.Functions.Notify((title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or 'primary', ms or 4000)
    end
end

local function idle() busy, nonce, pendingNode = false, nil, nil end
local function watchdog(ms)
    busy = true
    SetTimeout(ms or 6000, function() if busy and not nonce then idle() end end)
end
RegisterNetEvent('vbrp-lumber:client:idle', idle)

local function loadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if HasModelLoaded(hash) then return hash end
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local t = GetGameTimer()
    while not HasModelLoaded(hash) do
        Wait(10)
        if GetGameTimer() - t > 5000 then return nil end
    end
    return hash
end

local function loadDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local t = GetGameTimer()
    while not HasAnimDictLoaded(dict) do
        Wait(10)
        if GetGameTimer() - t > 5000 then return false end
    end
    return true
end

-- ---------------------------------------------------------------------------
--  Tree props + targets (one option per tool; ox_target hides an option when the item is missing)
-- ---------------------------------------------------------------------------
local function startFell(nodeId, toolName)
    if busy then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return end
    pendingNode = nodeId
    watchdog(6000)
    TriggerServerEvent('vbrp-lumber:server:fell', nodeId, toolName)
end

local function optionsFor(nodeId)
    local opts = {}
    for _, toolName in ipairs(Config.ToolOrder) do
        local tool = Config.Tools[toolName]
        opts[#opts + 1] = {
            type = 'client', icon = toolName == 'chainsaw' and 'fas fa-screwdriver-wrench' or 'fas fa-tree', label = 'Fell with ' .. tool.label, item = toolName,
            canInteract = function() return not busy and not depleted[nodeId] end,
            action = function() startFell(nodeId, toolName) end,
        }
    end
    return opts
end

local function removeProp(id)
    local e = Props[id]
    if not e then return end
    Props[id] = nil
    if DoesEntityExist(e) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(e) end)
        SetEntityAsMissionEntity(e, true, true)
        DeleteEntity(e)
    end
end

local function resolveZ(node)
    local r = Resolved[node.id]
    if r and r.done then return r.z end
    r = r or { tries = 0 }
    Resolved[node.id] = r
    RequestCollisionAtCoord(node.coords.x, node.coords.y, node.coords.z)
    local found, gz = GetGroundZFor_3dCoord(node.coords.x, node.coords.y, node.coords.z + 60.0, false)
    if found then r.z, r.done = gz, true return gz end
    r.tries = r.tries + 1
    if r.tries >= 5 then r.z, r.done = node.coords.z, true return r.z end
    return nil
end

local function spawnProp(node)
    local z = resolveZ(node)
    if not z then return end
    local hash = loadModel(Config.TreeModels[(node.index % #Config.TreeModels) + 1])
    if not hash then return end
    local e = CreateObject(hash, node.coords.x, node.coords.y, z, false, false, false)
    if not e or e == 0 then SetModelAsNoLongerNeeded(hash) return end
    SetEntityHeading(e, ((node.index * 67) % 360) + 0.0)
    PlaceObjectOnGroundProperly(e)
    FreezeEntityPosition(e, true)
    SetEntityCollision(e, true, true)
    SetModelAsNoLongerNeeded(hash)
    Props[node.id] = e
    exports['ox_target']:AddTargetEntity(e, { options = optionsFor(node.id), distance = Config.TargetRadius + 1.0 })
end

CreateThread(function()
    local limit2 = Config.RenderDistance * Config.RenderDistance
    while true do
        local pc = GetEntityCoords(PlayerPedId())
        local spawned = 0
        for _, node in ipairs(Config.NodeList) do
            local dx, dy = pc.x - node.coords.x, pc.y - node.coords.y
            local nearby = (dx * dx + dy * dy) <= limit2
            local have = Props[node.id]
            if have and (not nearby or depleted[node.id] or not DoesEntityExist(have)) then removeProp(node.id) have = nil end
            if nearby and not have and not depleted[node.id] and spawned < 3 then spawnProp(node) spawned = spawned + 1 end
        end
        Wait(spawned > 0 and 250 or 1500)
    end
end)

RegisterNetEvent('vbrp-lumber:client:node', function(id, available)
    if type(id) ~= 'string' or not Config.Nodes[id] then return end
    if available then depleted[id] = nil else depleted[id] = true removeProp(id) end
end)

local function syncSnapshot()
    for _ = 1, 10 do
        local done = false
        QBCore.Functions.TriggerCallback('vbrp-lumber:cb:snapshot', function(list)
            if type(list) == 'table' then
                depleted = {}
                for _, id in ipairs(list) do if Config.Nodes[id] then depleted[id] = true end end
                done = true
            end
        end)
        local t = GetGameTimer()
        while not done and GetGameTimer() - t < 4000 do Wait(100) end
        if done then return end
        Wait(3000)
    end
end
CreateThread(function() Wait(2500) syncSnapshot() end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() CreateThread(syncSnapshot) end)

-- ---------------------------------------------------------------------------
--  Server-started action (felling or sawmill)
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-lumber:client:start', function(n, durationMs, kind, toolName, label)
    if not busy or nonce then
        if type(n) == 'string' then TriggerServerEvent('vbrp-lumber:server:cancel', n) end
        return
    end
    if type(n) ~= 'string' or type(durationMs) ~= 'number' or (kind ~= 'fell' and kind ~= 'process') then return idle() end
    nonce = n
    local ped = PlayerPedId()
    local data = { name = 'vbrp_lumber', duration = durationMs, label = type(label) == 'string' and label or 'Working...', useWhileDead = false, canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true } }
    if kind == 'fell' then
        local tool = Config.Tools[toolName]
        if not tool then TriggerServerEvent('vbrp-lumber:server:cancel', n) return idle() end
        local e = pendingNode and Props[pendingNode]
        local tc = (e and DoesEntityExist(e)) and GetEntityCoords(e) or (pendingNode and Config.Nodes[pendingNode] and Config.Nodes[pendingNode].coords)
        if tc then TaskTurnPedToFaceCoord(ped, tc.x, tc.y, tc.z, 500) Wait(520) end
        data.animation = { animDict = tool.anim.dict, anim = tool.anim.clip, flags = 1 }
        data.prop = { model = tool.prop.model, bone = tool.prop.bone, coords = tool.prop.pos, rotation = tool.prop.rot }
    else
        data.animation = { animDict = 'mini@repair', anim = 'fixing_a_ped', flags = 49 }
    end
    exports['progressbar']:Progress(data, function(cancelled)
        local cur = nonce
        if not cur then return end
        if cancelled then
            TriggerServerEvent('vbrp-lumber:server:cancel', cur)
            idle()
        else
            TriggerServerEvent('vbrp-lumber:server:finish', cur)
            SetTimeout(5000, function() if nonce == cur then idle() end end)
        end
    end)
end)

-- ---------------------------------------------------------------------------
--  Foreman ped + menus
-- ---------------------------------------------------------------------------
local function describe(map)
    local t = {}
    for item, n in pairs(map) do
        local def = QBCore.Shared.Items[item]
        t[#t + 1] = ('%dx %s'):format(n, def and def.label or item)
    end
    table.sort(t)
    return table.concat(t, ', ')
end

local function openCamp()
    QBCore.Functions.TriggerCallback('vbrp-lumber:cb:camp', function(d)
        if type(d) ~= 'table' then return toast('error', 'Foreman', 'The foreman is busy. Try again.', 3000) end
        local m = { { header = 'Lumber Foreman', txt = ('Lumber level %d'):format(d.level or 0), isMenuHeader = true } }
        if d.canSignOn and not d.onDuty then
            m[#m + 1] = { header = d.isLumberjack and 'Clock in' or 'Sign on as a Lumberjack', txt = d.gradeName ~= '' and ('Start as ' .. d.gradeName) or 'Start your shift', params = { event = 'vbrp-lumber:client:campAction', args = 'duty_on' } }
        elseif not d.canSignOn and not d.isLumberjack then
            m[#m + 1] = { header = 'You have another job', txt = 'Leave it before joining the lumber crew', isMenuHeader = true }
        end
        if d.onDuty then
            m[#m + 1] = { header = 'Sawmill', txt = 'Turn logs into planks and firewood', params = { event = 'vbrp-lumber:client:sawMenu' } }
            m[#m + 1] = { header = 'Sell timber', txt = d.estimate > 0 and ('Roughly $%d in your bags'):format(d.estimate) or 'Nothing to sell yet', params = { event = 'vbrp-lumber:client:sellMenu' } }
            m[#m + 1] = { header = 'Clock out', params = { event = 'vbrp-lumber:client:campAction', args = 'duty_off' } }
        end
        m[#m + 1] = { header = 'Buy gear', txt = 'Felling axe, chainsaw', params = { event = 'vbrp-lumber:client:gearMenu' } }
        if d.isLumberjack then m[#m + 1] = { header = 'Quit lumber job', params = { event = 'vbrp-lumber:client:campAction', args = 'quit' } } end
        m[#m + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        exports['qb-menu']:openMenu(m)
    end)
end

local ALLOWED = { duty_on = true, duty_off = true, quit = true }
RegisterNetEvent('vbrp-lumber:client:campAction', function(action)
    if type(action) ~= 'string' or not ALLOWED[action] then return end
    TriggerServerEvent('vbrp-lumber:server:camp', action)
end)
RegisterNetEvent('vbrp-lumber:client:campMenu', function() openCamp() end)

RegisterNetEvent('vbrp-lumber:client:sawMenu', function()
    QBCore.Functions.TriggerCallback('vbrp-lumber:cb:camp', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Sawmill', txt = 'Stay in the yard while you work', isMenuHeader = true } }
        for _, r in ipairs(d.recipes or {}) do
            local txt = describe(r.inputs) .. ' -> ' .. describe(r.outputs)
            if r.locked then m[#m + 1] = { header = r.label .. ' (level ' .. r.minLevel .. ')', txt = txt, isMenuHeader = true }
            else m[#m + 1] = { header = r.label, txt = txt, params = { event = 'vbrp-lumber:client:process', args = r.id } } end
        end
        m[#m + 1] = { header = 'Back', params = { event = 'vbrp-lumber:client:campMenu' } }
        exports['qb-menu']:openMenu(m)
    end)
end)

RegisterNetEvent('vbrp-lumber:client:process', function(id)
    if busy or type(id) ~= 'string' then return end
    watchdog(6000)
    TriggerServerEvent('vbrp-lumber:server:process', id)
end)

RegisterNetEvent('vbrp-lumber:client:gearMenu', function()
    QBCore.Functions.TriggerCallback('vbrp-lumber:cb:camp', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Lumber gear', txt = 'Paid in cash. Tools wear down with use.', isMenuHeader = true } }
        for _, g in ipairs(d.gear or {}) do
            local def = QBCore.Shared.Items[g.item]
            local head = (def and def.label or g.item) .. ('  -  $%d'):format(g.price)
            if g.locked then m[#m + 1] = { header = head, txt = ('Needs lumber level %d'):format(g.minLevel or 0), isMenuHeader = true }
            else m[#m + 1] = { header = head, txt = g.desc or '', params = { event = 'vbrp-lumber:client:buy', args = g.item } } end
        end
        m[#m + 1] = { header = 'Back', params = { event = 'vbrp-lumber:client:campMenu' } }
        exports['qb-menu']:openMenu(m)
    end)
end)
RegisterNetEvent('vbrp-lumber:client:buy', function(item)
    if type(item) ~= 'string' then return end
    TriggerServerEvent('vbrp-lumber:server:buy', item)
end)

RegisterNetEvent('vbrp-lumber:client:sellMenu', function()
    QBCore.Functions.TriggerCallback('vbrp-lumber:cb:camp', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Timber yard', txt = 'Planks and firewood pay more per log than raw timber.', isMenuHeader = true } }
        if #(d.sellable or {}) > 0 then
            m[#m + 1] = { header = 'Sell everything', txt = ('About $%d'):format(d.estimate), params = { event = 'vbrp-lumber:client:sell', args = 'all' } }
            for _, s in ipairs(d.sellable) do
                local def = QBCore.Shared.Items[s.item]
                m[#m + 1] = { header = ('Sell %dx %s'):format(s.count, def and def.label or s.item), txt = ('$%d each'):format(s.price), params = { event = 'vbrp-lumber:client:sell', args = s.item } }
            end
        else
            m[#m + 1] = { header = 'Nothing to sell', isMenuHeader = true }
        end
        m[#m + 1] = { header = 'Back', params = { event = 'vbrp-lumber:client:campMenu' } }
        exports['qb-menu']:openMenu(m)
    end)
end)
RegisterNetEvent('vbrp-lumber:client:sell', function(which)
    if type(which) ~= 'string' then return end
    TriggerServerEvent('vbrp-lumber:server:sell', which)
end)

local function spawnForeman()
    local hash = loadModel(F.model)
    if not hash then return end
    local ped = CreatePed(4, hash, F.coords.x, F.coords.y, F.coords.z - 1.0, F.coords.w, false, false)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(hash)
    foremanPed = ped
    exports['ox_target']:AddTargetEntity(ped, {
        options = { { type = 'client', icon = 'fas fa-tree', label = 'Talk to the Lumber Foreman', action = function() openCamp() end } },
        distance = F.interactDistance,
    })
end

local function removeForeman()
    if foremanPed and DoesEntityExist(foremanPed) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(foremanPed) end)
        DeleteEntity(foremanPed)
    end
    foremanPed = nil
end

local function addBlip(c, b)
    if not b then return end
    local blip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(blip, b.sprite) SetBlipColour(blip, b.color) SetBlipScale(blip, b.scale) SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(b.name) EndTextCommandSetBlipName(blip)
end

CreateThread(function()
    addBlip(F.coords, F.blip)
    for _, site in ipairs(Config.Sites) do addBlip(site.center, site.blip) end
    local lim = 90.0
    while true do
        local d = #(GetEntityCoords(PlayerPedId()) - vec3(F.coords.x, F.coords.y, F.coords.z))
        if d < lim and not (foremanPed and DoesEntityExist(foremanPed)) then foremanPed = nil spawnForeman()
        elseif d >= lim + 20.0 and foremanPed then removeForeman() end
        Wait(d < lim and 2000 or 4000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeForeman()
    for id in pairs(Props) do removeProp(id) end
end)
