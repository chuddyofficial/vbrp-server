-- ============================================================================
--  vbrp-recycling  -  client. Intent only: ask the server to start, play the bar, report finished.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()
local D = Config.Job.depot
local busy, nonce = false, nil
local depotPed

local function toast(kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4000)
    else
        QBCore.Functions.Notify((title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or 'primary', ms or 4000)
    end
end

local function idle() busy, nonce = false, nil end

local function watchdog(ms)
    local stamp = GetGameTimer()
    busy = true
    SetTimeout(ms or 6000, function() if busy and not nonce and stamp then idle() end end)
end

RegisterNetEvent('vbrp-recycling:client:idle', idle)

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

-- ---------------------------------------------------------------------------
--  Progress bar for a server-started action
-- ---------------------------------------------------------------------------
local ANIMS = {
    search = { dict = 'amb@prop_human_bum_bin@idle_a', clip = 'idle_a' },   -- VERIFY
    process = { dict = 'mini@repair', clip = 'fixing_a_ped' },
}

RegisterNetEvent('vbrp-recycling:client:start', function(n, durationMs, kind, label)
    if not busy or nonce then
        if type(n) == 'string' then TriggerServerEvent('vbrp-recycling:server:cancel', n) end
        return
    end
    if type(n) ~= 'string' or type(durationMs) ~= 'number' or not ANIMS[kind] then return idle() end
    nonce = n
    local a = ANIMS[kind]
    exports['progressbar']:Progress({
        name = 'vbrp_recycling',
        duration = durationMs,
        label = type(label) == 'string' and label or 'Working...',
        useWhileDead = false,
        canCancel = true,
        controlDisables = { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        animation = { animDict = a.dict, anim = a.clip, flags = 49 },
    }, function(cancelled)
        local cur = nonce
        if not cur then return end
        if cancelled then
            TriggerServerEvent('vbrp-recycling:server:cancel', cur)
            idle()
        else
            TriggerServerEvent('vbrp-recycling:server:finish', cur)
            SetTimeout(5000, function() if nonce == cur then idle() end end)
        end
    end)
end)

-- ---------------------------------------------------------------------------
--  Targets: collection points + dumpsters
-- ---------------------------------------------------------------------------
local function startSearch(kind, ref)
    if busy then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return end
    watchdog(6000)
    TriggerServerEvent('vbrp-recycling:server:search', kind, ref)
end

CreateThread(function()
    for _, p in ipairs(Config.Points) do
        exports['ox_target']:AddCircleZone('vbrp_recycling_' .. p.id, p.coords, p.radius, {
            name = 'vbrp_recycling_' .. p.id, debugPoly = false, useZ = false,
        }, {
            options = { {
                type = 'client', icon = 'fas fa-recycle', label = 'Sort through the ' .. p.label:lower(),
                canInteract = function() return not busy end,
                action = function() startSearch('pile', p.id) end,
            } },
            distance = 2.5,
        })
        if Config.PointBlips then
            local b = AddBlipForCoord(p.coords.x, p.coords.y, p.coords.z)
            SetBlipSprite(b, 365) SetBlipColour(b, 2) SetBlipScale(b, 0.6) SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('Recycling pile') EndTextCommandSetBlipName(b)
        end
    end
    exports['ox_target']:AddTargetModel(Config.DumpsterModels, {
        options = { {
            type = 'client', icon = 'fas fa-dumpster', label = 'Search the dumpster',
            canInteract = function() return not busy end,
            action = function(entity)
                if not entity or not DoesEntityExist(entity) then return end
                local c = GetEntityCoords(entity)
                startSearch('dumpster', { x = c.x, y = c.y, z = c.z })
            end,
        } },
        distance = 2.0,
    })
end)

-- ---------------------------------------------------------------------------
--  Depot ped + menus
-- ---------------------------------------------------------------------------
local function process(id)
    if busy or type(id) ~= 'string' then return end
    watchdog(6000)
    TriggerServerEvent('vbrp-recycling:server:process', id)
end

local function describe(map)
    local t = {}
    for item, n in pairs(map) do
        local def = QBCore.Shared.Items[item]
        t[#t + 1] = ('%dx %s'):format(n, def and def.label or item)
    end
    table.sort(t)
    return table.concat(t, ', ')
end

local function openDepot()
    QBCore.Functions.TriggerCallback('vbrp-recycling:cb:depot', function(d)
        if type(d) ~= 'table' then return toast('error', 'Depot', 'The depot manager is busy. Try again.', 3000) end
        local m = { { header = 'Recycling Depot', txt = ('Recycling level %d'):format(d.level or 0), isMenuHeader = true } }
        if d.canSignOn and not d.onDuty then
            m[#m + 1] = { header = d.isRecycler and 'Clock in' or 'Sign on as a Recycler', txt = d.gradeName ~= '' and ('Start as ' .. d.gradeName) or 'Start your shift', params = { event = 'vbrp-recycling:client:depotAction', args = 'duty_on' } }
        elseif not d.canSignOn and not d.isRecycler then
            m[#m + 1] = { header = 'You have another job', txt = 'Leave it before joining the recycling crew', isMenuHeader = true }
        end
        if d.onDuty then
            m[#m + 1] = { header = 'Process materials', txt = 'Crush, sort and strip what you collected', params = { event = 'vbrp-recycling:client:processMenu' } }
            m[#m + 1] = { header = 'Sell materials', txt = d.estimate > 0 and ('Roughly $%d in your bags'):format(d.estimate) or 'Nothing to sell yet', params = { event = 'vbrp-recycling:client:sellMenu' } }
            m[#m + 1] = { header = 'Clock out', params = { event = 'vbrp-recycling:client:depotAction', args = 'duty_off' } }
        end
        if d.isRecycler then
            m[#m + 1] = { header = 'Quit recycling job', params = { event = 'vbrp-recycling:client:depotAction', args = 'quit' } }
        end
        m[#m + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        exports['qb-menu']:openMenu(m)
    end)
end

local ALLOWED = { duty_on = true, duty_off = true, quit = true }
RegisterNetEvent('vbrp-recycling:client:depotAction', function(action)
    if type(action) ~= 'string' or not ALLOWED[action] then return end
    TriggerServerEvent('vbrp-recycling:server:depot', action)
end)

RegisterNetEvent('vbrp-recycling:client:processMenu', function()
    QBCore.Functions.TriggerCallback('vbrp-recycling:cb:depot', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Process materials', txt = 'Done at the depot bench', isMenuHeader = true } }
        for _, r in ipairs(d.recipes or {}) do
            if r.locked then
                m[#m + 1] = { header = r.label .. ' (level ' .. r.minLevel .. ')', txt = describe(r.inputs) .. ' -> ' .. describe(r.outputs), isMenuHeader = true }
            else
                m[#m + 1] = { header = r.label, txt = describe(r.inputs) .. ' -> ' .. describe(r.outputs), params = { event = 'vbrp-recycling:client:process', args = r.id } }
            end
        end
        m[#m + 1] = { header = 'Back', params = { event = 'vbrp-recycling:client:depotMenu' } }
        exports['qb-menu']:openMenu(m)
    end)
end)

RegisterNetEvent('vbrp-recycling:client:process', function(id) process(id) end)
RegisterNetEvent('vbrp-recycling:client:depotMenu', function() openDepot() end)

RegisterNetEvent('vbrp-recycling:client:sellMenu', function()
    QBCore.Functions.TriggerCallback('vbrp-recycling:cb:depot', function(d)
        if type(d) ~= 'table' then return end
        local m = { { header = 'Depot buyer', txt = 'Prices are set by the server. Processed goods pay more.', isMenuHeader = true } }
        if #(d.sellable or {}) > 0 then
            m[#m + 1] = { header = 'Sell everything', txt = ('About $%d'):format(d.estimate), params = { event = 'vbrp-recycling:client:sell', args = 'all' } }
            for _, s in ipairs(d.sellable) do
                local def = QBCore.Shared.Items[s.item]
                m[#m + 1] = { header = ('Sell %dx %s'):format(s.count, def and def.label or s.item), txt = ('$%d each'):format(s.price), params = { event = 'vbrp-recycling:client:sell', args = s.item } }
            end
        else
            m[#m + 1] = { header = 'Nothing to sell', isMenuHeader = true }
        end
        m[#m + 1] = { header = 'Back', params = { event = 'vbrp-recycling:client:depotMenu' } }
        exports['qb-menu']:openMenu(m)
    end)
end)

RegisterNetEvent('vbrp-recycling:client:sell', function(which)
    if type(which) ~= 'string' then return end
    TriggerServerEvent('vbrp-recycling:server:sell', which)
end)

local function spawnPed()
    local hash = loadModel(D.model)
    if not hash then return end
    local ped = CreatePed(4, hash, D.coords.x, D.coords.y, D.coords.z - 1.0, D.coords.w, false, false)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(hash)
    depotPed = ped
    exports['ox_target']:AddTargetEntity(ped, {
        options = { { type = 'client', icon = 'fas fa-recycle', label = 'Talk to the Depot Manager', action = function() openDepot() end } },
        distance = D.interactDistance,
    })
end

local function removePed()
    if depotPed and DoesEntityExist(depotPed) then
        pcall(function() exports['ox_target']:RemoveTargetEntity(depotPed) end)
        DeleteEntity(depotPed)
    end
    depotPed = nil
end

CreateThread(function()
    local b = AddBlipForCoord(D.coords.x, D.coords.y, D.coords.z)
    SetBlipSprite(b, D.blip.sprite) SetBlipColour(b, D.blip.color) SetBlipScale(b, D.blip.scale) SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(D.blip.name) EndTextCommandSetBlipName(b)
    local lim = 90.0
    while true do
        local d = #(GetEntityCoords(PlayerPedId()) - vec3(D.coords.x, D.coords.y, D.coords.z))
        if d < lim and not (depotPed and DoesEntityExist(depotPed)) then depotPed = nil spawnPed()
        elseif d >= lim + 20.0 and depotPed then removePed() end
        Wait(d < lim and 2000 or 4000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removePed()
    for _, p in ipairs(Config.Points) do pcall(function() exports['ox_target']:RemoveZone('vbrp_recycling_' .. p.id) end) end
end)
