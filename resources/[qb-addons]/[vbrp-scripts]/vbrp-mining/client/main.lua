-- ============================================================================
--  vbrp-mining  -  client core: shared state, helpers, blips, /mining stats window
--  The client NEVER decides node state, rewards or timing. It only sends intent and renders what the server says.
-- ============================================================================
QBCore = exports['qb-core']:GetCoreObject()

VMC = {
    busy = false,          -- an action request / action is in flight (blocks double starts)
    nonce = nil,           -- nonce of the running action (server issued)
    pendingNode = nil,     -- node id we asked about
    depleted = {},         -- [nodeId] = true (mirror of the server broadcast)
    truckNet = nil,        -- network id of my haul truck (server told us)
    truckPlate = nil,
}

function VMC.Toast(kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerEvent('vbrp:client:toast', kind, title, msg, ms or 4000)
    else
        QBCore.Functions.Notify((title and (title .. ': ') or '') .. tostring(msg or ''), kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 4000)
    end
end

function VMC.Dbg(...)
    if Config.Debug then print('^3[vbrp-mining]^0', ...) end
end

--- release the "busy" lock; used on every server answer and as a watchdog
function VMC.Idle()
    VMC.busy = false
    VMC.nonce = nil
    VMC.pendingNode = nil
end

--- watchdog: if the server never answers a request, unlock after `ms`
function VMC.Watchdog(ms)
    local stamp = GetGameTimer()
    VMC.stamp = stamp
    SetTimeout(ms or 6000, function()
        if VMC.stamp == stamp and VMC.busy and not VMC.nonce then VMC.Idle() end
    end)
end

RegisterNetEvent('vbrp-mining:client:idle', function()
    VMC.Idle()
end)

function VMC.LoadDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local t = GetGameTimer()
    while not HasAnimDictLoaded(dict) do
        Wait(10)
        if GetGameTimer() - t > 5000 then return false end
    end
    return true
end

function VMC.LoadModel(model)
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

function VMC.AddBlip(coords, b)
    if not b or b.hidden then return nil end
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, b.sprite or 618)
    SetBlipColour(blip, b.color or 47)
    SetBlipScale(blip, b.scale or 0.8)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(b.name or 'Mining')
    EndTextCommandSetBlipName(blip)
    return blip
end

CreateThread(function()
    for _, site in ipairs(Config.Sites) do
        VMC.AddBlip(site.center, site.blip)
    end
    local f = Config.Job.foreman
    VMC.AddBlip(f.coords, f.blip)
    if Config.Haul.enabled then
        VMC.AddBlip(Config.Haul.depot.coords, Config.Haul.depot.blip)
    end
end)

-- ---------------------------------------------------------------------------
--  /mining : the server sends the numbers, we show them in a qb-menu window
-- ---------------------------------------------------------------------------
local function fmt(n) return tostring(math.floor(tonumber(n) or 0)) end

RegisterNetEvent('vbrp-mining:client:stats', function(d)
    if type(d) ~= 'table' then return end
    local menu = {
        { header = 'Mining', txt = ('Level %s  -  %s / %s XP'):format(fmt(d.level), fmt(d.xp), fmt(d.nextLevelXp)), isMenuHeader = true },
        { header = 'Reputation', txt = ('%s (%s)'):format(d.repTier or 'Newcomer', fmt(d.rep)), isMenuHeader = true },
        { header = 'Lifetime', txt = ('%s rocks struck  |  %s ore  |  %s rare  |  %s legendary  |  %s hauled'):format(
            fmt(d.nodes), fmt(d.ore), fmt(d.rare), fmt(d.legendary), fmt(d.hauled)), isMenuHeader = true },
    }
    if (tonumber(d.luck) or 1) > 1.0 then
        menu[#menu + 1] = { header = 'Luck booster', txt = ('x%.2f on rare finds'):format(d.luck), isMenuHeader = true }
    end
    if d.shift then
        menu[#menu + 1] = { header = 'Current shift', txt = ('%s min  |  %s strikes  |  %s ore  |  %s rare  |  %s legendary  |  %s hauled  |  %s XP'):format(
            fmt(d.shift.minutes), fmt(d.shift.strikes), fmt(d.shift.ore), fmt(d.shift.rare), fmt(d.shift.legendary), fmt(d.shift.hauled), fmt(d.shift.xp)), isMenuHeader = true }
    else
        menu[#menu + 1] = { header = d.onDuty and 'On duty' or 'Off duty', txt = d.onDuty and 'Shift running' or 'Clock in with the foreman for shift bonuses', isMenuHeader = true }
    end
    menu[#menu + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
    if GetResourceState('qb-menu') == 'started' then
        exports['qb-menu']:openMenu(menu)
    else
        VMC.Toast('info', 'Mining', ('Level %s, %s ore mined, %s rare'):format(fmt(d.level), fmt(d.ore), fmt(d.rare)), 7000)
    end
end)

TriggerEvent('chat:addSuggestion', '/mining', 'Show your mining level and stats')
