local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })

local isMenuOpen = false
local currentOrgType, currentOrgName = nil, nil

-- Every server callback this resource exposes is namespaced qb-management:server:X.
-- Rather than hand-register a RegisterNUICallback per action (40+), the NUI posts
-- { action = 'callback', name = 'X', payload = {...} } and we forward it generically.
local ALLOWED_CALLBACKS = {
    openManagement = true, hireEmployee = true, fireEmployee = true, promoteEmployee = true, getNearbyPlayers = true,
    clockIn = true, clockOut = true, getTimeclockStatus = true, getEmployeeHours = true, getAttendanceReport = true,
    getPayrollPreview = true, runPayroll = true, getPayrollHistory = true, setRankPay = true,
    getFinanceOverview = true, getTransactions = true, getAnalytics = true, depositFunds = true, withdrawFunds = true, transferLedger = true,
    getBusinessInvoices = true, sendBusinessInvoice = true, cancelBusinessInvoice = true, getMyInvoices = true, payMyInvoice = true, declineMyInvoice = true,
    getInventoryOverview = true, setLowStockThreshold = true, requestPurchase = true, getPurchaseOrders = true, resolvePurchaseOrder = true,
    getSchedule = true, createShift = true, getMyShifts = true, acceptShift = true, requestShiftSwap = true, acceptShiftSwap = true,
    requestLeave = true, getLeaveRequests = true, resolveLeaveRequest = true,
    submitApplication = true, getApplications = true, resolveApplication = true, setApplicationNotes = true,
    getEmployeeProfile = true, addReview = true, addNote = true, addWarning = true, awardAchievement = true,
    getBusinessSettings = true, updateBusinessSettings = true, getRankPermissions = true, setRankPermissions = true,
    getAnnouncements = true, postAnnouncement = true,
    getMySharedAccounts = true, createSharedAccount = true, renameSharedAccount = true, deleteSharedAccount = true,
    inviteToSharedAccount = true, removeFromSharedAccount = true, setSharedMemberLimit = true,
    consoleSummary = true, -- read-only aggregates for the console (server/console.lua)
}

RegisterNUICallback('callback', function(data, cb)
    if not ALLOWED_CALLBACKS[data.name] then return cb({ success = false, message = 'Unknown action' }) end
    QBCore.Functions.TriggerCallback('qb-management:server:' .. data.name, function(result)
        cb(result)
    end, data.payload or {})
end)

RegisterNUICallback('closeManagement', function(_, cb)
    isMenuOpen = false
    currentOrgType, currentOrgName = nil, nil
    SetNuiFocus(false, false)
    cb('ok')
end)

RegisterNUICallback('openStash', function(_, cb)
    if currentOrgType and currentOrgName then
        TriggerServerEvent('qb-management:server:openStash', currentOrgType, currentOrgName)
    end
    cb('ok')
end)

local function OpenManagement(orgType, orgName)
    if isMenuOpen then return end
    currentOrgType, currentOrgName = orgType, orgName
    isMenuOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', orgType = orgType, orgName = orgName })
end

RegisterNetEvent('qb-management:client:announcement', function(payload)
    SendNUIMessage({ action = 'announcement', data = payload })
    QBCore.Functions.Notify(('[%s] %s'):format(payload.label, payload.message), 'primary', 8000)
end)

RegisterNetEvent('qb-management:client:closeMenu', function()
    isMenuOpen = false
    currentOrgType, currentOrgName = nil, nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end)

RegisterCommand('apply', function(_, args)
    local orgName = args[1]
    if not orgName then
        QBCore.Functions.Notify('Usage: /apply [job or gang name]', 'error')
        return
    end

    local orgType = Config.Locations[orgName] and 'job' or (Config.GangLocations[orgName] and 'gang' or nil)
    if not orgType then
        QBCore.Functions.Notify('No such business or gang: ' .. orgName, 'error')
        return
    end

    local dialog = exports['qb-input']:ShowInput({
        header = 'Apply to ' .. orgName,
        submitText = 'Submit',
        inputs = {
            { text = 'Age', name = 'age', type = 'number', isRequired = true },
            { text = 'Experience', name = 'experience', type = 'text', isRequired = true },
            { text = 'Availability', name = 'availability', type = 'text', isRequired = true },
        },
    })
    if not dialog then return end

    QBCore.Functions.TriggerCallback('qb-management:server:submitApplication', function(result)
        QBCore.Functions.Notify(result.message, result.success and 'success' or 'error')
    end, { orgType = orgType, orgName = orgName, age = dialog.age, experience = dialog.experience, availability = dialog.availability })
end, false)

RegisterCommand('management', function()
    local PlayerData = QBCore.Functions.GetPlayerData()
    if PlayerData.job and PlayerData.job.name ~= 'unemployed' then
        OpenManagement('job', PlayerData.job.name)
    elseif PlayerData.gang and PlayerData.gang.name ~= 'none' then
        OpenManagement('gang', PlayerData.gang.name)
    end
end, false)

-- Shared (player-pooled) accounts aren't tied to a job/gang, and a player can belong to several at
-- once, so this opens a picker instead of jumping straight into the management shell.
RegisterCommand('sharedaccounts', function()
    if isMenuOpen then return end
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'openSharedPicker' })
    isMenuOpen = true
end, false)

RegisterNUICallback('openSharedAccount', function(data, cb)
    isMenuOpen = false -- picker used its own focus state; OpenManagement will re-set it
    OpenManagement('shared', data.orgName)
    cb('ok')
end)

-- Zones: job businesses

CreateThread(function()
    if not Config.UseTarget then return end
    for orgName, locations in pairs(Config.Locations) do
        for i, coords in ipairs(locations) do
            exports['ox_target']:AddCircleZone('mgmt_job_' .. orgName .. '_' .. i, coords, 1.5, { name = 'mgmt_job_' .. orgName .. '_' .. i, useZ = true }, {
                options = {
                    {
                        icon = 'fas fa-briefcase',
                        label = 'Open Management',
                        action = function()
                            local PlayerData = QBCore.Functions.GetPlayerData()
                            if PlayerData.job and PlayerData.job.name == orgName then
                                OpenManagement('job', orgName)
                            end
                        end,
                    },
                },
                distance = 2.0,
            })
        end
    end
end)

CreateThread(function()
    if not Config.UseTarget then return end
    for orgName, locations in pairs(Config.GangLocations) do
        for i, coords in ipairs(locations) do
            exports['ox_target']:AddCircleZone('mgmt_gang_' .. orgName .. '_' .. i, coords, 1.5, { name = 'mgmt_gang_' .. orgName .. '_' .. i, useZ = true }, {
                options = {
                    {
                        icon = 'fas fa-users',
                        label = 'Open Gang Management',
                        action = function()
                            local PlayerData = QBCore.Functions.GetPlayerData()
                            if PlayerData.gang and PlayerData.gang.name == orgName then
                                OpenManagement('gang', orgName)
                            end
                        end,
                    },
                },
                distance = 2.0,
            })
        end
    end
end)

-- Fallback zones (no ox_target): walk in + press E, matching the old qb-management's ComboZone flow.

if not Config.UseTarget then
    CreateThread(function()
        local zones = {}
        local orgLookup = {}

        for orgName, locations in pairs(Config.Locations) do
            for _, coords in ipairs(locations) do
                local zone = CircleZone:Create(coords, 2.0, { name = 'mgmt_job_' .. orgName, debugPoly = false })
                zones[#zones + 1] = zone
                orgLookup[zone] = { orgType = 'job', orgName = orgName }
            end
        end
        for orgName, locations in pairs(Config.GangLocations) do
            for _, coords in ipairs(locations) do
                local zone = CircleZone:Create(coords, 2.0, { name = 'mgmt_gang_' .. orgName, debugPoly = false })
                zones[#zones + 1] = zone
                orgLookup[zone] = { orgType = 'gang', orgName = orgName }
            end
        end

        if #zones == 0 then return end

        local combo = ComboZone:Create(zones, { name = 'mgmt_combo', debugPoly = false })
        local insideZone = nil

        combo:onPlayerInOut(function(isPointInside, zone)
            if isPointInside then
                insideZone = zone
                exports['qb-core']:DrawText('Open Management [E]')
                CreateThread(function()
                    while insideZone do
                        Wait(0)
                        if IsControlJustPressed(0, 38) then
                            local ctx = orgLookup[insideZone]
                            local PlayerData = QBCore.Functions.GetPlayerData()
                            if ctx and ctx.orgType == 'job' and PlayerData.job and PlayerData.job.name == ctx.orgName then
                                OpenManagement('job', ctx.orgName)
                            elseif ctx and ctx.orgType == 'gang' and PlayerData.gang and PlayerData.gang.name == ctx.orgName then
                                OpenManagement('gang', ctx.orgName)
                            end
                        end
                    end
                end)
            else
                insideZone = nil
                exports['qb-core']:HideText()
            end
        end)
    end)
end

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    if isMenuOpen then SetNuiFocus(false, false) end
end)
