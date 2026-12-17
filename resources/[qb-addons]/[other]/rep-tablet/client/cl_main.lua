Core = exports['qb-core']:GetCoreObject()
local tabletProp = 0
local tabletModel = joaat(Config.TabletProp or 'prop_cs_tablet')
local isOpen = false
PlayerData = nil

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    PlayerData = Core.Functions.GetPlayerData()
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    PlayerData = nil
end)

RegisterNetEvent('QBCore:Player:SetPlayerData', function(val)
    PlayerData = val
end)

RegisterNetEvent('QBCore:Client:OnPlayerUpdated', function(key, val)
    if key == 'items' and PlayerData then
        PlayerData.items = val
    end
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        PlayerData = Core.Functions.GetPlayerData()
    end
end)

local function LoadAnimation(dict)
    RequestAnimDict(dict)
    while not HasAnimDictLoaded(dict) do Wait(1) end
end

local function deleteTablet()
    if tabletProp and tabletProp ~= 0 then
        DeleteObject(tabletProp)
        tabletProp = 0
    end
end

local function LoopAnim()
    CreateThread(function()
        local ped = PlayerPedId()
        while isOpen do
            if not IsEntityPlayingAnim(ped, 'amb@code_human_in_bus_passenger_idles@female@tablet@base', 'base', 3) then
                LoadAnimation('amb@code_human_in_bus_passenger_idles@female@tablet@base')
                TaskPlayAnim(ped, 'amb@code_human_in_bus_passenger_idles@female@tablet@base', 'base', 8.0, 8.0, -1, 50, 0, false, false, false)
            end
            Wait(250)
        end
        ClearPedTasks(ped)
    end)
end

local function Anim()
    deleteTablet()
    RequestModel(tabletModel)
    while not HasModelLoaded(tabletModel) do Wait(1) end
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    tabletProp = CreateObject(tabletModel, pos.x, pos.y, pos.z, true, true, false)
    AttachEntityToEntity(tabletProp, ped, GetPedBoneIndex(ped, 60309), 0.03, 0.002, -0.05, 10.0, 160.0, 0.0, true, true, false, true, 0, true)
    SetModelAsNoLongerNeeded(tabletModel)
    SetEntityCompletelyDisableCollision(tabletProp, false, true)
    LoopAnim()
end

local function hasTablet()
    if PlayerData and PlayerData.items then
        for _, v in pairs(PlayerData.items) do
            if v.name == (Config.Item or 'tablet') then return true end
        end
    end
    return false
end
exports('hasTablet', hasTablet)

RegisterNUICallback('HasTablet', function(_, cb) cb(hasTablet()) end)

local function CustomNotification(title, text, icon, color, timeout)
    SendNUIMessage({ type = 'toast', data = { title = title or 'Tablet', text = text or '', icon = icon or 'fas fa-bell', color = color or '#3fa6ff', timeout = timeout or 4500 } })
end
exports('CustomNotification', CustomNotification)

-- ---------------------------------------------------------------------------
--  what the tablet shows on top: time of day, weather
-- ---------------------------------------------------------------------------
local WEATHER = {
    { 'EXTRASUNNY', 'Sunny', 'fa-sun' }, { 'CLEAR', 'Clear', 'fa-sun' }, { 'CLOUDS', 'Cloudy', 'fa-cloud' }, { 'OVERCAST', 'Overcast', 'fa-cloud' },
    { 'CLEARING', 'Clearing', 'fa-cloud-sun' }, { 'RAIN', 'Rain', 'fa-cloud-rain' }, { 'THUNDER', 'Thunderstorm', 'fa-cloud-bolt' },
    { 'SMOG', 'Smog', 'fa-smog' }, { 'FOGGY', 'Fog', 'fa-smog' }, { 'SNOW', 'Snow', 'fa-snowflake' }, { 'SNOWLIGHT', 'Light snow', 'fa-snowflake' },
    { 'BLIZZARD', 'Blizzard', 'fa-snowflake' }, { 'XMAS', 'Snow', 'fa-snowflake' }, { 'NEUTRAL', 'Calm', 'fa-cloud-sun' },
}
local function weatherNow()
    local hash = GetPrevWeatherTypeHashName()
    for _, w in ipairs(WEATHER) do
        if joaat(w[1]) == hash then return { label = w[2], icon = w[3] } end
    end
    return { label = 'Fair', icon = 'fa-cloud-sun' }
end

local function buildOpenPayload()
    local pd = PlayerData
    local ci = pd.charinfo or {}
    local job = pd.job or {}
    local money = pd.money or {}
    return {
        me = {
            name = (ci.firstname or '?') .. ' ' .. (ci.lastname or ''),
            citizenid = pd.citizenid,
            job = { name = job.name, label = job.label, grade = job.grade and job.grade.name or '', onduty = job.onduty == true, type = job.type },
            cash = money.cash, bank = money.bank,
        },
        time = { h = GetClockHours(), m = GetClockMinutes(), d = GetClockDayOfMonth(), mo = GetClockMonth(), y = GetClockYear(), dow = GetClockDayOfWeek() },
        weather = weatherNow(),
        hasMdt = GetResourceState('ps-mdt') == 'started',
        vpn = VpnActive and VpnActive() or false,
        jobs = BuildJobList and BuildJobList() or {},
        places = Config.Places,
        hasCrews = HasCrewJobs and HasCrewJobs() or false,
    }
end

-- ---------------------------------------------------------------------------
--  open / close
-- ---------------------------------------------------------------------------
local function OpenTablet()
    if not hasTablet() then
        Core.Functions.Notify("You don't have a tablet.", 'error')
        return
    end
    SetNuiFocus(true, true)
    SendNUIMessage({ type = 'open', data = buildOpenPayload() })
    isOpen = true
    Anim()
    if PushCrew then PushCrew() end
end

local function CloseTablet()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    deleteTablet()
    SendNUIMessage({ type = 'close' })
end
function IsTabletOpen() return isOpen end

RegisterNetEvent('OpenTabletRep', function()
    local waited = 0
    while not PlayerData and waited < 5000 do
        PlayerData = Core.Functions.GetPlayerData()
        Wait(100)
        waited = waited + 100
    end
    if not PlayerData then return end
    if isOpen then return CloseTablet() end
    local md = PlayerData.metadata or {}
    if not md['ishandcuffed'] and not md['inlaststand'] and not md['isdead'] and not IsPauseMenuActive() then
        OpenTablet()
    else
        Core.Functions.Notify('Not available right now.', 'error')
    end
end)

RegisterCommand('tablet', function() TriggerEvent('OpenTabletRep') end, false)
RegisterKeyMapping('tablet', 'Open Tablet', 'keyboard', Config.Key or 'K')

RegisterNUICallback('close', function(_, cb) CloseTablet() cb({}) end)
RegisterNUICallback('Close', function(_, cb) CloseTablet() cb({}) end)

-- The tablet closes itself if the player dies, is cuffed, or the resource restarts.
CreateThread(function()
    while true do
        Wait(isOpen and 500 or 3000)
        if isOpen then
            local md = PlayerData and PlayerData.metadata or {}
            if IsEntityDead(PlayerPedId()) or md['ishandcuffed'] or md['inlaststand'] then CloseTablet() end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocus(false, false) end
    deleteTablet()
end)

-- live clock while open
CreateThread(function()
    while true do
        Wait(isOpen and 3000 or 5000)
        if isOpen then SendNUIMessage({ type = 'tick', data = { time = { h = GetClockHours(), m = GetClockMinutes() }, weather = weatherNow() } }) end
    end
end)

RegisterNUICallback('openMDT', function(_, cb)
    CloseTablet()
    if GetResourceState('ps-mdt') == 'started' then
        exports['ps-mdt']:openCivilianMDT()
    else
        Core.Functions.Notify('The civil portal is not available.', 'error')
    end
    cb({})
end)

RegisterNUICallback('gps', function(data, cb)
    if type(data) == 'table' and tonumber(data.x) and tonumber(data.y) then
        SetNewWaypoint(data.x + 0.0, data.y + 0.0)
        Core.Functions.Notify('Waypoint set.', 'success')
    end
    cb({})
end)

RegisterNUICallback('gps.clear', function(_, cb)
    ClearGpsPlayerWaypoint()
    Core.Functions.Notify('Waypoint cleared.', 'primary')
    cb({})
end)

-- Send a notification to the tablet from anywhere
RegisterNetEvent('rep-tablet:client:CustomNotification', function(title, text, icon, color, timeout)
    CustomNotification(title, text, icon, color, timeout)
end)
