-- ============================================================================
--  vbrp-construction  -  client. Target zones, hub ped + menus, progress bar. The client NEVER decides yields, pay, or timing.
-- ============================================================================
local RES = 'vbrp-construction'
local QBCore = exports['qb-core']:GetCoreObject()
local H = Config.Hub

local busy, nonce, stamp = false, nil, nil
local Unavail = {}            -- [nodeId] = true while cooling down (server broadcast)
local hubPed

local function toast(kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4000)
    else
        QBCore.Functions.Notify((title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 4000)
    end
end

local function idle() busy, nonce = false, nil end
local function watchdog(ms)
    local s = GetGameTimer()
    stamp = s
    SetTimeout(ms or 6000, function() if stamp == s and busy and not nonce then idle() end end)
end
RegisterNetEvent(RES .. ':client:idle', function() idle() end)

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

local function addBlip(c, b)
    if not b then return end
    local blip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(blip, b.sprite) SetBlipColour(blip, b.color) SetBlipScale(blip, b.scale or 0.8) SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(b.name) EndTextCommandSetBlipName(blip)
end

local function openMenu(m)
    if GetResourceState('qb-menu') == 'started' then exports['qb-menu']:openMenu(m) end
end

local function itemLabel(item)
    local d = QBCore.Shared.Items[item]
    return d and d.label or item
end
local function describe(t)
    local parts = {}
    for item, n in pairs(t) do parts[#parts + 1] = ('%dx %s'):format(n, itemLabel(item)) end
    table.sort(parts)
    return table.concat(parts, ', ')
end

-- ---------------------------------------------------------------------------
--  Node targets
-- ---------------------------------------------------------------------------
local function requestWork(id)
    if busy then return end
    busy = true
    watchdog(6000)
    TriggerServerEvent(RES .. ':server:work', id)
end

local function animFor(kind, key)
    local node = kind == 'work' and Config.Nodes[key] or nil
    local a = node and node.anim or (Config.Anim and Config.Anim[kind]) or nil
    if not a then return { animDict = 'amb@world_human_hammering@male@base', anim = 'base', flags = 49 }, nil end
    local an
    if a.task then an = { task = a.task } else an = { animDict = a.dict, anim = a.clip, flags = a.flags or 49 } end
    local prop
    if a.prop then prop = { model = a.prop.model, bone = a.prop.bone, coords = a.prop.coords, rotation = a.prop.rotation } end
    return an, prop
end

RegisterNetEvent(RES .. ':client:start', function(n, durationMs, kind, key, label)
    if not busy or nonce then
        if type(n) == 'string' then TriggerServerEvent(RES .. ':server:cancel', n) end
        return
    end
    if type(n) ~= 'string' or type(durationMs) ~= 'number' or (kind ~= 'work' and kind ~= 'process') then return idle() end
    nonce = n
    local an, prop = animFor(kind, key)
    exports['progressbar']:Progress({
        name = RES .. '_' .. kind,
        duration = durationMs,
        label = type(label) == 'string' and label or Config.Text.working,
        useWhileDead = false,
        canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        animation = an,
        prop = prop,
    }, function(cancelled)
        local cur = nonce
        if not cur then return end
        if cancelled then
            TriggerServerEvent(RES .. ':server:cancel', cur)
            idle()
        else
            TriggerServerEvent(RES .. ':server:finish', cur)
            SetTimeout(5000, function() if nonce == cur then idle() end end)
        end
    end)
end)

RegisterNetEvent(RES .. ':client:node', function(id, available)
    if type(id) ~= 'string' then return end
    Unavail[id] = (not available) or nil
end)

local function setupNodes()
    for id, node in pairs(Config.Nodes) do
        local opt = {
            type = 'client', icon = node.icon or 'fas fa-hammer', label = node.label,
            canInteract = function() return not busy and not Unavail[id] end,
            action = function() requestWork(id) end,
        }
        if node.tool then opt.item = node.tool end
        exports['ox_target']:AddCircleZone(RES .. ':' .. id, node.coords, node.radius or 2.0, {
            name = RES .. ':' .. id, debugPoly = false, useZ = true,
        }, { options = { opt }, distance = node.distance or ((node.radius or 2.0) + 1.5) })
        if node.blip then addBlip(node.coords, node.blip) end
    end
end

CreateThread(function()
    setupNodes()
    Wait(3000)
    QBCore.Functions.TriggerCallback(RES .. ':cb:snapshot', function(list)
        if type(list) ~= 'table' then return end
        for _, id in ipairs(list) do if type(id) == 'string' then Unavail[id] = true end end
    end)
end)

-- ---------------------------------------------------------------------------
--  Hub menus
-- ---------------------------------------------------------------------------
local openHub

RegisterNetEvent(RES .. ':client:hubDo', function(action)
    if type(action) ~= 'string' then return end
    TriggerServerEvent(RES .. ':server:hub', action)
end)

openHub = function()
    QBCore.Functions.TriggerCallback(RES .. ':cb:hub', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = H.label, txt = H.menuText or ('Level ' .. (d.level or 0)), isMenuHeader = true } }
        if d.hasJob then
            if d.onDuty then
                m[#m + 1] = { header = 'Clock out', txt = 'End your shift', params = { event = RES .. ':client:hubDo', args = 'duty_off' } }
            elseif d.canSignOn then
                m[#m + 1] = { header = d.isWorker and 'Clock in' or 'Sign on', txt = Config.Text.signOnHint, params = { event = RES .. ':client:hubDo', args = 'duty_on' } }
            end
        end
        if #(d.gear or {}) > 0 then m[#m + 1] = { header = 'Shop', txt = 'Gear and supplies (cash)', params = { event = RES .. ':client:gearMenu' } } end
        if #(d.recipes or {}) > 0 then m[#m + 1] = { header = Config.BenchLabel or 'Workbench', txt = 'Turn materials into goods', params = { event = RES .. ':client:benchMenu' } } end
        if d.buyer then m[#m + 1] = { header = 'Sell goods', txt = 'The ' .. string.lower(H.label) .. ' buys your haul', params = { event = RES .. ':client:sellMenu' } } end
        if d.hasJob and d.isWorker then m[#m + 1] = { header = 'Quit the job', params = { event = RES .. ':client:hubDo', args = 'quit' } } end
        m[#m + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        openMenu(m)
    end)
end
RegisterNetEvent(RES .. ':client:hubMenu', function() openHub() end)

RegisterNetEvent(RES .. ':client:benchMenu', function()
    QBCore.Functions.TriggerCallback(RES .. ':cb:hub', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = Config.BenchLabel or 'Workbench', txt = 'Stay close to the workbench', isMenuHeader = true } }
        for _, r in ipairs(d.recipes or {}) do
            local txt = describe(r.inputs) .. ' -> ' .. describe(r.outputs)
            if r.locked then m[#m + 1] = { header = r.label .. ' (level ' .. r.minLevel .. ')', txt = txt, isMenuHeader = true }
            else m[#m + 1] = { header = r.label, txt = txt, params = { event = RES .. ':client:process', args = r.id } } end
        end
        m[#m + 1] = { header = 'Back', params = { event = RES .. ':client:hubMenu' } }
        openMenu(m)
    end)
end)
RegisterNetEvent(RES .. ':client:process', function(id)
    if busy or type(id) ~= 'string' then return end
    busy = true
    watchdog(6000)
    TriggerServerEvent(RES .. ':server:process', id)
end)

RegisterNetEvent(RES .. ':client:gearMenu', function()
    QBCore.Functions.TriggerCallback(RES .. ':cb:hub', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Shop', txt = 'Paid in cash.', isMenuHeader = true } }
        for _, g in ipairs(d.gear or {}) do
            for _, amt in ipairs(g.amounts or { 1 }) do
                local head = ('%dx %s  -  $%d'):format(amt, itemLabel(g.item), g.price * amt)
                if g.locked then m[#m + 1] = { header = head, txt = ('Needs level %d'):format(g.minLevel or 0), isMenuHeader = true }
                else m[#m + 1] = { header = head, txt = g.desc or '', params = { event = RES .. ':client:buy', args = { g.item, amt } } } end
            end
        end
        m[#m + 1] = { header = 'Back', params = { event = RES .. ':client:hubMenu' } }
        openMenu(m)
    end)
end)
RegisterNetEvent(RES .. ':client:buy', function(args)
    if type(args) ~= 'table' or type(args[1]) ~= 'string' or type(args[2]) ~= 'number' then return end
    TriggerServerEvent(RES .. ':server:buy', args[1], args[2])
end)

RegisterNetEvent(RES .. ':client:sellMenu', function()
    QBCore.Functions.TriggerCallback(RES .. ':cb:hub', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = H.label, txt = Config.SellHint or 'Fixed prices.', isMenuHeader = true } }
        if #(d.sellable or {}) > 0 then
            m[#m + 1] = { header = 'Sell everything', txt = ('About $%d'):format(d.estimate or 0), params = { event = RES .. ':client:sell', args = 'all' } }
            for _, s in ipairs(d.sellable) do
                m[#m + 1] = { header = ('Sell %dx %s'):format(s.count, itemLabel(s.item)), txt = ('$%d each'):format(s.price), params = { event = RES .. ':client:sell', args = s.item } }
            end
        else
            m[#m + 1] = { header = 'Nothing to sell', isMenuHeader = true }
        end
        m[#m + 1] = { header = 'Back', params = { event = RES .. ':client:hubMenu' } }
        openMenu(m)
    end)
end)
RegisterNetEvent(RES .. ':client:sell', function(which)
    if type(which) ~= 'string' then return end
    TriggerServerEvent(RES .. ':server:sell', which)
end)

-- ---------------------------------------------------------------------------
--  Hub ped (streamed by distance)
-- ---------------------------------------------------------------------------
local function spawnHub()
    local hash = loadModel(H.model)
    if not hash then return end
    local ped = CreatePed(4, hash, H.coords.x, H.coords.y, H.coords.z - 1.0, H.coords.w, false, false)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, H.scenario or 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(hash)
    hubPed = ped
    exports['ox_target']:AddTargetEntity(ped, {
        options = { { type = 'client', icon = H.icon or 'fas fa-user-tie', label = 'Talk to the ' .. H.label, action = function() openHub() end } },
        distance = H.interactDistance,
    })
end

local function removeHub()
    if hubPed and DoesEntityExist(hubPed) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(hubPed) end)
        DeleteEntity(hubPed)
    end
    hubPed = nil
end

CreateThread(function()
    addBlip(H.coords, H.blip)
    local lim = 90.0
    while true do
        local d = #(GetEntityCoords(PlayerPedId()) - vec3(H.coords.x, H.coords.y, H.coords.z))
        if d < lim and not (hubPed and DoesEntityExist(hubPed)) then hubPed = nil spawnHub()
        elseif d >= lim + 20.0 and hubPed then removeHub() end
        Wait(d < lim and 2000 or 4000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeHub()
    for id in pairs(Config.Nodes) do pcall(function() exports['ox_target']:RemoveZone(RES .. ':' .. id) end) end
end)
