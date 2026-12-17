local tabletOpen = false

local function openTablet(modules)
    if tabletOpen then return end
    tabletOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = "open", modules = modules })
end

local function closeTablet()
    if not tabletOpen then return end
    tabletOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = "close" })
end

RegisterNetEvent('cs-tablet:client:open', function(modules)
    openTablet(modules)
end)

RegisterNUICallback('close', function(_, cb)
    closeTablet()
    cb({})
end)

-- ── Generic forwarders: NUI action -> server event, same payload shape ──

local FORWARDS = {
    getProfile = 'cs-tablet:server:getProfile',
    getBanking = 'cs-tablet:server:getBanking',
    transfer = 'cs-tablet:server:transfer',
    getBusinesses = 'cs-tablet:server:getBusinesses',
    searchCitizens = 'cs-tablet:server:searchCitizens',
    searchVehicles = 'cs-tablet:server:searchVehicles',
    getWarrants = 'cs-tablet:server:getWarrants',
    createWarrant = 'cs-tablet:server:createWarrant',
    clearWarrant = 'cs-tablet:server:clearWarrant',
    getReports = 'cs-tablet:server:getReports',
    createReport = 'cs-tablet:server:createReport',
    getNotes = 'cs-tablet:server:getNotes',
    addNote = 'cs-tablet:server:addNote',
    deleteNote = 'cs-tablet:server:deleteNote',
    getAnnouncements = 'cs-tablet:server:getAnnouncements',
    postAnnouncement = 'cs-tablet:server:postAnnouncement',
    sendDispatch = 'cs-tablet:server:sendDispatch',
}

for nuiAction, serverEvent in pairs(FORWARDS) do
    RegisterNUICallback(nuiAction, function(data, cb)
        TriggerServerEvent(serverEvent, table.unpack(data.args or {}))
        cb({})
    end)
end

-- ── Server -> NUI passthroughs ───────────────────────────────────────

local PASSTHROUGHS = {
    'profile', 'banking', 'businesses', 'citizenResults', 'vehicleResults',
    'warrants', 'reports', 'notes', 'announcements', 'dispatchAlert',
}

for _, name in ipairs(PASSTHROUGHS) do
    RegisterNetEvent('cs-tablet:client:' .. name, function(data)
        SendNUIMessage({ action = name, data = data })
    end)
end

if Config.TabletCommand then
    RegisterCommand(Config.TabletCommand, function()
        TriggerServerEvent('cs-tablet:server:openTablet')
    end, false)
end
