-- ============================================================================
--  vbrp-hunting  -  client: animal spawning near the player, behaviour, skin target, ranger/butcher menus, poach detection
--  The client never decides loot, quality, money or fines. It reports intent; the server validates.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

local zoneStatus = {}
for _, z in ipairs(Config.Zones) do zoneStatus[z.id] = z.status end
local mine = {}            -- [entity] = { species, zone, t, netId, nextFlee, nextWander }
local zoneBlips = {}
local busy = false
local lastShot = 0

local function dbg(...) if Config.Debug then print('^3[vbrp-hunting]^0', ...) end end

local function loadModel(name)
    local h = joaat(name)
    if HasModelLoaded(h) then return h end
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer()
    while not HasModelLoaded(h) do
        Wait(10)
        if GetGameTimer() - t > 5000 then return nil end
    end
    return h
end

local function zoneAt(pos)
    for _, z in ipairs(Config.Zones) do
        local dx, dy = pos.x - z.coords.x, pos.y - z.coords.y
        if math.sqrt(dx * dx + dy * dy) <= z.radius then return z end
    end
end

local function groundZ(x, y, startZ)
    local z = startZ
    for _ = 1, 8 do
        local ok, gz = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, z + 0.0, false)
        if ok then return gz end
        z = z - 60.0
    end
    return nil
end

-- ---------------------------------------------------------------------------
--  zone status sync + blips
-- ---------------------------------------------------------------------------
local function refreshBlips()
    for _, b in ipairs(zoneBlips) do RemoveBlip(b) end
    zoneBlips = {}
    for _, z in ipairs(Config.Zones) do
        local open = zoneStatus[z.id] == 'open'
        local r = AddBlipForRadius(z.coords.x, z.coords.y, z.coords.z, z.radius)
        SetBlipColour(r, open and Config.ZoneBlip.color or 1)
        SetBlipAlpha(r, Config.ZoneBlip.alpha)
        zoneBlips[#zoneBlips + 1] = r
        local b = AddBlipForCoord(z.coords.x, z.coords.y, z.coords.z)
        SetBlipSprite(b, 442)
        SetBlipColour(b, open and Config.ZoneBlip.color or 1)
        SetBlipScale(b, 0.7)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(('%s (%s)'):format(z.label, zoneStatus[z.id]))
        EndTextCommandSetBlipName(b)
        zoneBlips[#zoneBlips + 1] = b
    end
end

RegisterNetEvent('vbrp-hunting:client:zones', function(st)
    if type(st) == 'table' then zoneStatus = st refreshBlips() end
end)

local function init()
    local st = lib.callback.await('vbrp-hunting:zones', false)
    if type(st) == 'table' then zoneStatus = st end
    refreshBlips()
end

CreateThread(function()
    Wait(2500)
    init()
end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() Wait(2000) init() end)

-- ---------------------------------------------------------------------------
--  NPCs + menus
-- ---------------------------------------------------------------------------
local npcs = {}

local function spawnNpc(cfg, label, icon, onSelect)
    local h = loadModel(cfg.model)
    if not h then return end
    local c = cfg.coords
    local ped = CreatePed(4, h, c.x, c.y, c.z - 1.0, c.w, false, false)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    SetModelAsNoLongerNeeded(h)
    exports.ox_target:addLocalEntity(ped, { {
        name = 'vbrp_hunting_' .. label, icon = icon, label = label, distance = 2.5, onSelect = onSelect,
    } })
    npcs[#npcs + 1] = ped
    if cfg.blip then
        local b = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(b, cfg.blip.sprite)
        SetBlipColour(b, cfg.blip.color)
        SetBlipScale(b, cfg.blip.scale)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(cfg.blip.label)
        EndTextCommandSetBlipName(b)
    end
end

local function openRanger()
    local s = lib.callback.await('vbrp-hunting:state', false)
    if not s then return end
    local zl = {}
    for _, z in ipairs(Config.Zones) do zl[#zl + 1] = ('%s: %s'):format(z.label, (s.zones[z.id] or 'open'):upper()) end
    lib.registerContext({
        id = 'vbrp_hunting_ranger', title = 'Hunting Ranger',
        options = {
            { title = s.license and 'Hunting licence: VALID' or ('Buy hunting licence ($%d)'):format(s.fee), icon = 'id-card',
              disabled = s.license, description = s.license and 'You may hunt in open zones.' or 'Required to hunt legally.',
              serverEvent = 'vbrp-hunting:server:buyLicense' },
            { title = ('Level %d / %d'):format(s.level, s.maxLevel), icon = 'chart-line', readOnly = true,
              description = ('%d XP%s | %d harvests | %s'):format(s.xp, s.nextXp and (' (next level at ' .. s.nextXp .. ')') or '', s.kills, s.perks) },
            { title = 'Zones and seasons', icon = 'map', readOnly = true, description = table.concat(zl, '\n') },
            { title = 'Rules', icon = 'gavel', readOnly = true,
              description = 'Hunt only in OPEN zones with a licence. Hit the head/neck for a clean kill. Closed and protected zones, or hunting outside zones, is poaching: fine plus police alert.' },
        },
    })
    lib.showContext('vbrp_hunting_ranger')
end

local function openButcher()
    local list = lib.callback.await('vbrp-hunting:market', false)
    if not list then return end
    local opts = {}
    if #list == 0 then
        opts[1] = { title = 'Nothing to sell', description = 'Bring meat, pelts and trophies.', icon = 'box-open', readOnly = true }
    else
        local total = 0
        for _, r in ipairs(list) do total = total + r.count * r.price end
        opts[#opts + 1] = { title = ('Sell everything (~$%d)'):format(total), icon = 'sack-dollar', serverEvent = 'vbrp-hunting:server:sell', args = 'all' }
        for _, r in ipairs(list) do
            opts[#opts + 1] = { title = ('%s x%d'):format(r.label, r.count), description = ('$%d each today'):format(r.price), icon = 'drumstick-bite',
                serverEvent = 'vbrp-hunting:server:sell', args = r.item }
        end
    end
    lib.registerContext({ id = 'vbrp_hunting_butcher', title = 'Butcher & Fur Trader', options = opts })
    lib.showContext('vbrp_hunting_butcher')
end

CreateThread(function()
    Wait(1500)
    spawnNpc(Config.Ranger, 'Talk to the ranger', 'fa-solid fa-hat-cowboy', openRanger)
    spawnNpc(Config.Butcher, 'Sell game', 'fa-solid fa-drumstick-bite', openButcher)
end)

-- ---------------------------------------------------------------------------
--  spawning + behaviour
-- ---------------------------------------------------------------------------
local function pickSpecies(z)
    local total = 0
    for _, w in pairs(z.species) do total = total + w end
    local r = math.random() * total
    for sp, w in pairs(z.species) do
        r = r - w
        if r <= 0 then return sp end
    end
end

local function removeMine(ent, del)
    if del and DoesEntityExist(ent) then
        SetEntityAsMissionEntity(ent, true, true)
        DeleteEntity(ent)
    end
    mine[ent] = nil
end

local function spawnOne(z, ppos)
    local sp = pickSpecies(z)
    if not sp then return end
    local ang = math.random() * 6.2831
    local d = Config.Spawn.minDist + math.random() * (Config.Spawn.maxDist - Config.Spawn.minDist)
    local x, y = ppos.x + math.cos(ang) * d, ppos.y + math.sin(ang) * d
    local dx, dy = x - z.coords.x, y - z.coords.y
    if math.sqrt(dx * dx + dy * dy) > z.radius - 10.0 then return end
    local gz = groundZ(x, y, ppos.z + 120.0)
    if not gz then return end
    local wok = GetWaterHeight(x, y, gz)
    if wok then return end
    local h = loadModel(Config.Species[sp].model)
    if not h then return end
    local ped = CreatePed(28, h, x, y, gz, math.random(0, 359) + 0.0, true, true)
    SetModelAsNoLongerNeeded(h)
    if not ped or ped == 0 then return end
    local netId = NetworkGetNetworkIdFromEntity(ped)
    SetNetworkIdExistsOnAllMachines(netId, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetPedKeepTask(ped, true)
    mine[ped] = { species = sp, zone = z.id, t = GetGameTimer(), netId = netId, nextFlee = 0, nextWander = 0 }
    dbg('spawned', sp, 'zone', z.id, 'at', math.floor(d))
    local ok = lib.callback.await('vbrp-hunting:register', false, netId, sp, z.id)
    if not ok then removeMine(ped, true) dbg('register refused') end
end

CreateThread(function()
    Wait(5000)
    while true do
        Wait(Config.Spawn.tickMs)
        local ped = PlayerPedId()
        if not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false) then
            local pos = GetEntityCoords(ped)
            local z = zoneAt(pos)
            if z then
                local n = 0
                for e, a in pairs(mine) do if a.zone == z.id and not IsEntityDead(e) then n = n + 1 end end
                local spawned = 0
                while n < Config.Spawn.perPlayer and spawned < Config.Spawn.perTick do
                    spawnOne(z, pos)
                    n, spawned = n + 1, spawned + 1
                    Wait(300)
                end
            end
        end
    end
end)

-- behaviour + despawn
CreateThread(function()
    while true do
        Wait(800)
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local now = GetGameTimer()
        for e, a in pairs(mine) do
            if not DoesEntityExist(e) then
                mine[e] = nil
            else
                local ec = GetEntityCoords(e)
                local d = #(ec - pos)
                if IsEntityDead(e) then
                    if now - a.t > (Config.Spawn.deadSec + Config.Spawn.lifeSec) * 1000 then removeMine(e, true) end
                elseif d > Config.Spawn.despawnDist or now - a.t > Config.Spawn.lifeSec * 1000 then
                    removeMine(e, true)
                else
                    local sp = Config.Species[a.species]
                    local shotNear = (now - lastShot < 6000) and d < sp.flee * 2.2
                    if (d < sp.flee * 0.6 or shotNear) and now > a.nextFlee then
                        a.nextFlee = now + 5000
                        TaskSmartFleePed(e, ped, 150.0, 12000, false, false)
                    elseif now > a.nextWander and now > a.nextFlee then
                        a.nextWander = now + 14000 + math.random(0, 8000)
                        TaskWanderStandard(e, 10.0, 10)
                    end
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for e in pairs(mine) do removeMine(e, true) end
    for _, p in ipairs(npcs) do if DoesEntityExist(p) then DeleteEntity(p) end end
    for _, b in ipairs(zoneBlips) do RemoveBlip(b) end
end)

-- ---------------------------------------------------------------------------
--  skinning (target on dead animals)
-- ---------------------------------------------------------------------------
local models = {}
for _, sp in pairs(Config.Species) do models[#models + 1] = joaat(sp.model) end

exports.ox_target:addModel(models, { {
    name = 'vbrp_hunting_skin', icon = 'fa-solid fa-paw', label = 'Skin animal', distance = 2.2,
    canInteract = function(entity) return not busy and IsEntityDead(entity) and not IsPedAPlayer(entity) end,
    onSelect = function(data)
        local ent = data.entity
        if not ent or not DoesEntityExist(ent) or busy then return end
        local netId = NetworkGetNetworkIdFromEntity(ent)
        local ok, bone = GetPedLastDamageBone(ent)
        if Config.Debug then print('^3[vbrp-hunting]^0 last damage bone', ok, bone) end
        busy = true
        SetTimeout(15000, function() busy = false end)   -- watchdog if the server never answers
        TriggerServerEvent('vbrp-hunting:server:skinStart', netId, ok and bone or 0)
    end,
} })

RegisterNetEvent('vbrp-hunting:client:skinBegin', function(nonce, ms, label)
    local done = lib.progressBar({
        duration = ms, label = ('Field dressing %s...'):format(label or 'animal'), useWhileDead = false, canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'amb@medic@standing@tendtodead@base', clip = 'base', flag = 1 },
    })
    if done then TriggerServerEvent('vbrp-hunting:server:skinFinish', nonce)
    else TriggerServerEvent('vbrp-hunting:server:skinCancel') end
    busy = false
end)

-- ---------------------------------------------------------------------------
--  poach detection: the hunting rifle fired at an animal. Server decides if that is poaching.
-- ---------------------------------------------------------------------------
CreateThread(function()
    local lastReport = 0
    while true do
        Wait(150)
        local ped = PlayerPedId()
        if IsPedShooting(ped) then
            lastShot = GetGameTimer()
            if GetSelectedPedWeapon(ped) == Config.Poach.weapon and GetGameTimer() - lastReport > 4000 then
                local ok, target = GetEntityPlayerIsFreeAimingAt(PlayerId())
                if ok and target and DoesEntityExist(target) and IsEntityAPed(target) and GetPedType(target) == 28 then
                    lastReport = GetGameTimer()
                    TriggerServerEvent('vbrp-hunting:server:shotAnimal')
                end
            end
        end
    end
end)

RegisterNetEvent('vbrp-hunting:client:alert', function()
    pcall(function() exports['ps-dispatch']:Hunting() end)
end)

-- ---------------------------------------------------------------------------
--  staff teleport
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-hunting:client:tp', function(x, y, z)
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    local gz
    for h = 1000.0, 0.0, -50.0 do
        RequestCollisionAtCoord(x, y, h)
        SetEntityCoords(ped, x, y, h, false, false, false, false)
        Wait(80)
        local ok, g = GetGroundZFor_3dCoord(x, y, h, false)
        if ok then gz = g break end
    end
    SetEntityCoords(ped, x, y, (gz or z) + 1.0, false, false, false, false)
    FreezeEntityPosition(ped, false)
end)
