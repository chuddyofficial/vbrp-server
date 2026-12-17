-- ============================================================================
--  vbrp-mining  -  client: rock props + ox_target + the mining action
--  Rock props are only decoration that mirrors the server's node state ("depleted" broadcasts). Picking a tool and
--  pressing the target option only sends "start" to the server; the server answers with a nonce + duration, we play
--  the animation / progress bar, and report "finished". Every decision (drops, wear, depletion, cooldown) is server side.
-- ============================================================================
local Props = {}       -- [nodeId] = entity
local Resolved = {}    -- [nodeId] = { z = number, tries = n }
local Targeted = {}    -- [entity] = true

local function modelFor(node)
    local list = Config.NodeModels
    return list[(node.index % #list) + 1]
end

local function headingFor(node)
    return ((node.index * 67) % 360) + 0.0
end

-- ---------------------------------------------------------------------------
--  Target options (one per tool; ox_target hides an option when the item is missing)
-- ---------------------------------------------------------------------------
local function startMine(nodeId, toolName)
    if VMC.busy then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return end
    VMC.busy = true
    VMC.pendingNode = nodeId
    TriggerServerEvent('vbrp-mining:server:start', nodeId, toolName)
    VMC.Watchdog(6000)
end

local function optionsFor(nodeId)
    local opts = {}
    for _, toolName in ipairs(Config.ToolOrder) do
        local tool = Config.Tools[toolName]
        opts[#opts + 1] = {
            type = 'client',
            icon = toolName == 'jackhammer' and 'fas fa-screwdriver-wrench' or 'fas fa-hammer',
            label = 'Mine with ' .. tool.label,
            item = toolName,
            action = function() startMine(nodeId, toolName) end,
            canInteract = function()
                return not VMC.busy and not VMC.depleted[nodeId]
            end,
        }
    end
    return opts
end

local function removeProp(nodeId)
    local e = Props[nodeId]
    if not e then return end
    Props[nodeId] = nil
    if DoesEntityExist(e) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(e) end)
        Targeted[e] = nil
        SetEntityAsMissionEntity(e, true, true)
        DeleteEntity(e)
    end
end

local function resolveZ(node, site)
    local r = Resolved[node.id]
    if r and r.done then return r.z end
    r = r or { tries = 0 }
    Resolved[node.id] = r
    if site.noSnap then
        r.z, r.done = node.coords.z, true
        return r.z
    end
    RequestCollisionAtCoord(node.coords.x, node.coords.y, node.coords.z)
    local found, gz = GetGroundZFor_3dCoord(node.coords.x, node.coords.y, node.coords.z + 60.0, false)
    if found then
        r.z, r.done = gz, true
        return gz
    end
    r.tries = r.tries + 1
    if r.tries >= 5 then
        r.z, r.done = node.coords.z, true      -- ground never answered: use the configured estimate
        return r.z
    end
    return nil
end

local function spawnProp(node)
    local site = Config.SiteById[node.site]
    local z = resolveZ(node, site)
    if not z then return end
    local hash = VMC.LoadModel(modelFor(node))
    if not hash then return end
    local e = CreateObject(hash, node.coords.x, node.coords.y, z, false, false, false)
    if not e or e == 0 then SetModelAsNoLongerNeeded(hash) return end
    SetEntityHeading(e, headingFor(node))
    if not site.noSnap then PlaceObjectOnGroundProperly(e) end
    FreezeEntityPosition(e, true)
    SetEntityCollision(e, true, true)
    SetModelAsNoLongerNeeded(hash)
    Props[node.id] = e
    Targeted[e] = true
    exports['ox_target']:AddTargetEntity(e, {
        options = optionsFor(node.id),
        distance = Config.TargetRadius + 1.0,
    })
end

-- streaming loop: props only exist near the player and only while the server says the node is available
CreateThread(function()
    local limit2 = Config.PropRenderDistance * Config.PropRenderDistance
    while true do
        local pc = GetEntityCoords(PlayerPedId())
        local spawned = 0
        for _, node in ipairs(Config.NodeList) do
            local dx, dy = pc.x - node.coords.x, pc.y - node.coords.y
            local near = (dx * dx + dy * dy) <= limit2 and math.abs(pc.z - node.coords.z) < 120.0
            local have = Props[node.id]
            if have and (not near or VMC.depleted[node.id] or not DoesEntityExist(have)) then
                removeProp(node.id)
                have = nil
            end
            if near and not have and not VMC.depleted[node.id] and spawned < 3 then
                spawnProp(node)
                spawned = spawned + 1
            end
        end
        Wait(spawned > 0 and 250 or 1500)
    end
end)

-- ---------------------------------------------------------------------------
--  Node state from the server
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-mining:client:node', function(id, available)
    if type(id) ~= 'string' or not Config.Nodes[id] then return end
    if available then
        VMC.depleted[id] = nil
    else
        VMC.depleted[id] = true
        removeProp(id)
    end
end)

local function syncSnapshot()
    for _ = 1, 10 do
        local done = false
        QBCore.Functions.TriggerCallback('vbrp-mining:cb:snapshot', function(list)
            if type(list) == 'table' then
                VMC.depleted = {}
                for _, id in ipairs(list) do
                    if Config.Nodes[id] then VMC.depleted[id] = true end
                end
                done = true
            end
        end)
        local t = GetGameTimer()
        while not done and GetGameTimer() - t < 4000 do Wait(100) end
        if done then return end
        Wait(3000)
    end
end

CreateThread(function()
    Wait(2500)
    syncSnapshot()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    CreateThread(syncSnapshot)
end)

-- ---------------------------------------------------------------------------
--  The strike itself
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-mining:client:start', function(nonce, durationMs, toolName, label)
    if not VMC.busy or not VMC.pendingNode or VMC.nonce then
        -- we did not ask for this: tell the server to drop it
        if type(nonce) == 'string' then TriggerServerEvent('vbrp-mining:server:cancel', nonce) end
        return
    end
    local tool = Config.Tools[toolName]
    local node = Config.Nodes[VMC.pendingNode]
    if not tool or not node or type(nonce) ~= 'string' or type(durationMs) ~= 'number' then
        TriggerServerEvent('vbrp-mining:server:cancel', tostring(nonce))
        return VMC.Idle()
    end
    VMC.nonce = nonce

    local ped = PlayerPedId()
    local e = Props[node.id]
    local tc = (e and DoesEntityExist(e)) and GetEntityCoords(e) or node.coords
    TaskTurnPedToFaceCoord(ped, tc.x, tc.y, tc.z, 500)
    Wait(520)

    exports['progressbar']:Progress({
        name = 'vbrp_mining',
        duration = durationMs,
        label = type(label) == 'string' and label or 'Mining...',
        useWhileDead = false,
        canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        animation = { animDict = tool.anim.dict, anim = tool.anim.clip, flags = tool.anim.flag or 1 },
        prop = { model = tool.prop.model, bone = tool.prop.bone, coords = tool.prop.pos, rotation = tool.prop.rot },
    }, function(cancelled)
        local n = VMC.nonce
        if not n then return end
        if cancelled then
            TriggerServerEvent('vbrp-mining:server:cancel', n)
            VMC.Idle()
        else
            TriggerServerEvent('vbrp-mining:server:finish', n)
            -- the server answers with client:idle; unlock ourselves if it never does
            SetTimeout(5000, function() if VMC.nonce == n then VMC.Idle() end end)
        end
    end)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(Props) do removeProp(id) end
end)
