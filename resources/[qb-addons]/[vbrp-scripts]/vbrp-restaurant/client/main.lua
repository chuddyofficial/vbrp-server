local QBCore = exports['qb-core']:GetCoreObject()

local Rests = {}
local zones, blips = {}, {}
local PlayerJob = nil
local uiOpen, uiMode, uiRid = false, nil, nil

local function jobOf() return PlayerJob or (QBCore.Functions.GetPlayerData() or {}).job end

local function staffHere(r)
    local j = jobOf()
    return j and j.name == r.job and j.onduty
end

local function bossHere(r)
    local j = jobOf()
    return staffHere(r) and (j.isboss or (j.grade and j.grade.isboss))
end

-- ---------------------------------------------------------------------------
--  NUI
-- ---------------------------------------------------------------------------
local function closeUI()
    if not uiOpen then return end
    uiOpen = false; uiMode = nil; uiRid = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openUI(data)
    if not data or not data.ok then
        if data and data.msg then lib.notify({ type = 'error', description = data.msg }) end
        return
    end
    uiOpen = true; uiMode = data.mode; uiRid = data.rid
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', data = data })
end

RegisterNUICallback('close', function(_, cb) closeUI(); cb('ok') end)

local ALLOWED = { menu = true, order = true, kitchen = true, ticket = true, manage = true, setDish = true, hire = true, setGrade = true, fire = true, withdraw = true }

RegisterNUICallback('call', function(body, cb)
    local name = body and body.name
    if not uiOpen or not ALLOWED[name] then return cb({ ok = false }) end
    local a = body.args or {}
    local res
    if name == 'menu' or name == 'kitchen' or name == 'manage' then
        res = lib.callback.await('vbrp-restaurant:cb:' .. name, false, uiRid)
    elseif name == 'order' then
        res = lib.callback.await('vbrp-restaurant:cb:order', false, uiRid, a.cart, a.method, a.tip and true or false)
    elseif name == 'ticket' then
        res = lib.callback.await('vbrp-restaurant:cb:ticket', false, uiRid, a.id, a.action)
    elseif name == 'setDish' then
        res = lib.callback.await('vbrp-restaurant:cb:setDish', false, uiRid, a.item, a.enabled and true or false, a.price)
    elseif name == 'hire' then
        res = lib.callback.await('vbrp-restaurant:cb:hire', false, uiRid, a.target, a.grade)
    elseif name == 'setGrade' then
        res = lib.callback.await('vbrp-restaurant:cb:setGrade', false, uiRid, a.cid, a.grade)
    elseif name == 'fire' then
        res = lib.callback.await('vbrp-restaurant:cb:fire', false, uiRid, a.cid)
    elseif name == 'withdraw' then
        res = lib.callback.await('vbrp-restaurant:cb:withdraw', false, uiRid, a.amount)
    end
    cb(res or { ok = false })
end)

RegisterNetEvent('vbrp-restaurant:client:dirty', function(rid, msg)
    if msg then lib.notify({ type = 'inform', title = 'Restaurant', description = msg }) end
    if uiOpen and uiMode == 'kitchen' and uiRid == rid then
        local res = lib.callback.await('vbrp-restaurant:cb:kitchen', false, rid)
        if res and res.ok then SendNUIMessage({ action = 'update', data = res }) end
    end
end)

-- ---------------------------------------------------------------------------
--  Deliver order picker
-- ---------------------------------------------------------------------------
local function deliverMenu(r)
    local list = lib.callback.await('vbrp-restaurant:cb:readyList', false, r.id)
    if not list or #list == 0 then
        return lib.notify({ type = 'inform', description = 'No orders are ready' })
    end
    local options = {}
    for _, t in ipairs(list) do
        local parts = {}
        for _, l in ipairs(t.items) do parts[#parts + 1] = l.qty .. 'x ' .. l.label end
        options[#options + 1] = {
            title = ('#%d  %s'):format(t.id, t.customer or 'Guest'),
            description = table.concat(parts, ', ') .. (t.here and '' or '  (customer not at the counter)'),
            icon = t.here and 'hand-holding' or 'person-walking',
            disabled = not t.here,
            onSelect = function() TriggerServerEvent('vbrp-restaurant:server:deliver', r.id, t.id) end,
        }
    end
    lib.registerContext({ id = 'vbrp_rest_deliver', title = r.label .. ' - Deliver order', options = options })
    lib.showContext('vbrp_rest_deliver')
end

-- ---------------------------------------------------------------------------
--  Zones / blips
-- ---------------------------------------------------------------------------
local function clearAll()
    for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    zones, blips = {}, {}
end

local function addZone(p, option)
    option.distance = option.distance or Config.TargetDistance
    zones[#zones + 1] = exports.ox_target:addSphereZone({
        coords = vec3(p.x, p.y, p.z), radius = Config.TargetRadius, debug = false, options = { option },
    })
end

local function build()
    clearAll()
    Rests = lib.callback.await('vbrp-restaurant:cb:config', false) or {}
    for _, r in ipairs(Rests) do
        local pts = r.points
        if pts.menu then
            addZone(pts.menu, { name = 'vr_menu_' .. r.id, icon = 'fa-solid fa-utensils', label = 'Order food',
                onSelect = function() openUI(lib.callback.await('vbrp-restaurant:cb:menu', false, r.id)) end })
            if r.blip then
                local b = AddBlipForCoord(pts.menu.x, pts.menu.y, pts.menu.z)
                SetBlipSprite(b, r.blip.sprite or 106); SetBlipColour(b, r.blip.color or 1); SetBlipScale(b, r.blip.scale or 0.8)
                SetBlipAsShortRange(b, true)
                BeginTextCommandSetBlipName('STRING'); AddTextComponentSubstringPlayerName(r.label); EndTextCommandSetBlipName(b)
                blips[#blips + 1] = b
            end
        end
        if pts.kitchen then
            addZone(pts.kitchen, { name = 'vr_kit_' .. r.id, icon = 'fa-solid fa-receipt', label = 'Kitchen orders',
                canInteract = function() return staffHere(r) end,
                onSelect = function() openUI(lib.callback.await('vbrp-restaurant:cb:kitchen', false, r.id)) end })
        end
        if pts.pass then
            addZone(pts.pass, { name = 'vr_pass_' .. r.id, icon = 'fa-solid fa-bell-concierge', label = 'Open the pass',
                canInteract = function() return staffHere(r) end,
                onSelect = function() TriggerServerEvent('vbrp-restaurant:server:openPass', r.id) end })
        end
        if pts.deliver then
            addZone(pts.deliver, { name = 'vr_del_' .. r.id, icon = 'fa-solid fa-hand-holding-heart', label = 'Deliver order',
                canInteract = function() return staffHere(r) end,
                onSelect = function() deliverMenu(r) end })
        end
        if pts.manager then
            addZone(pts.manager, { name = 'vr_mgr_' .. r.id, icon = 'fa-solid fa-briefcase', label = 'Manager menu',
                canInteract = function() return bossHere(r) end,
                onSelect = function() openUI(lib.callback.await('vbrp-restaurant:cb:manage', false, r.id)) end })
        end
    end
end

RegisterNetEvent('vbrp-restaurant:client:reload', function() build() end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job) PlayerJob = job end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() PlayerJob = nil; build() end)

CreateThread(function()
    Wait(1500)
    build()
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    clearAll()
    if uiOpen then SetNuiFocus(false, false) end
end)
