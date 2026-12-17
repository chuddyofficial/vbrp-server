local QBCore = exports['qb-core']:GetCoreObject()

local inTerminal = false

local function playTerminalAnim(ped, coords, heading)
    ClearPedTasksImmediately(ped)
    TaskStartScenarioAtPosition(ped, Config.Scenario, coords.x, coords.y, coords.z, heading, 0, false, true)
end

local function stopTerminalAnim(ped)
    ClearPedTasksImmediately(ped)
end

local function isPolice()
    local job = (QBCore.Functions.GetPlayerData() or {}).job or {}
    return job.type == 'leo' or job.name == Config.Job
end

local function openDutyTerminal()
    if inTerminal then return end
    if not isPolice() then return end
    inTerminal = true

    local ped = PlayerPedId()
    local coords = Config.Terminal.coords
    local heading = Config.Terminal.heading

    playTerminalAnim(ped, coords, heading)

    local PlayerData = QBCore.Functions.GetPlayerData()
    local job = PlayerData.job or {}
    local grade = job.grade or {}
    local md = PlayerData.metadata or {}
    local callsign = md.callsign
    if callsign == nil or callsign == '' or callsign == 'NO CALLSIGN' then callsign = '---' end

    SendNUIMessage({
        action = 'open',
        onDuty = job.onduty or false,
        officerName = (PlayerData.charinfo and (PlayerData.charinfo.firstname .. ' ' .. PlayerData.charinfo.lastname)) or GetPlayerName(PlayerId()),
        officerRank = grade.name or 'Recruit',
        callsign = tostring(callsign),
        dept = job.label or 'Police',
        terminalId = Config.TerminalId,
        version = Config.Version,
        station = Config.StationName,
    })
    SetNuiFocus(true, true)
end

-- always releases focus, hides the UI and stops the animation
local function closeDutyTerminal()
    local was = inTerminal
    inTerminal = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if was then stopTerminalAnim(PlayerPedId()) end
end

RegisterNUICallback('closeTerminal', function(_, cb)
    closeDutyTerminal()
    cb('ok')
end)

RegisterNUICallback('toggleDuty', function(_, cb)
    if not inTerminal or not isPolice() then return cb({}) end
    TriggerEvent('qb-policejob:ToggleDuty')
    Wait(300)
    -- the server re-checks the real duty state itself and records the shift change
    TriggerServerEvent('pd-duty-terminal:server:dutyChanged')
    local PlayerData = QBCore.Functions.GetPlayerData()
    cb({ onDuty = PlayerData.job and PlayerData.job.onduty or false })
end)

-- Launch ps-mdt: close the workstation first, then use the MDT's own export (it does its own job/duty checks)
RegisterNUICallback('openMDT', function(_, cb)
    if not inTerminal then return cb({ ok = false, error = 'Terminal is not open.' }) end
    if GetResourceState('ps-mdt') ~= 'started' then
        return cb({ ok = false, error = 'The MDT is offline right now (ps-mdt is not running).' })
    end
    if not isPolice() then return cb({ ok = false, error = 'Police access only.' }) end
    cb({ ok = true })
    closeDutyTerminal()
    SetTimeout(450, function()
        if GetResourceState('ps-mdt') == 'started' then
            local ok = pcall(function() exports['ps-mdt']:OpenMDT() end)
            if not ok then QBCore.Functions.Notify('Could not open the MDT.', 'error') end
        end
    end)
end)

-- Whitelisted bridge from the NUI to server callbacks
local API = {
    dutyState = 'pd-duty-terminal:server:dutyState',
    roster = 'pd-duty-terminal:server:roster',
    bulletins = 'pd-duty-terminal:server:bulletins',
    shiftLog = 'pd-duty-terminal:server:shiftLog',
    reportList = 'pd-duty-terminal:server:reportList',
    reportGet = 'pd-duty-terminal:server:reportGet',
    reportSave = 'pd-duty-terminal:server:reportSave',
    reportDelete = 'pd-duty-terminal:server:reportDelete',
}

RegisterNUICallback('api', function(data, cb)
    local name = type(data) == 'table' and API[data.method]
    if not inTerminal or not name then return cb({ ok = false }) end
    local answered = false
    QBCore.Functions.TriggerCallback(name, function(res)
        if answered then return end
        answered = true
        cb({ ok = res ~= nil, data = res })
    end, data.arg)
    SetTimeout(8000, function()
        if not answered then
            answered = true
            cb({ ok = false })
        end
    end)
end)

CreateThread(function()
    -- ox_target's qtarget compat treats the centre z as the BOTTOM of the box (it adds half the height), so pass minZ,
    -- otherwise the zone floats one metre above where it was placed
    local c = Config.Terminal.coords
    exports['ox_target']:AddBoxZone('PdDutyTerminal', vector3(c.x, c.y, c.z - 1.0), 0.6, 0.6, {
        name = 'PdDutyTerminal',
        heading = Config.Terminal.heading,
        debugPoly = false,
        minZ = Config.Terminal.coords.z - 1.0,
        maxZ = Config.Terminal.coords.z + 1.0,
    }, {
        options = {
            {
                type = 'client',
                event = 'pd-duty-terminal:client:open',
                icon = 'fas fa-desktop',
                label = 'Use Duty Computer',
                job = Config.Job,
            },
        },
        distance = 2.0,
    })
end)

RegisterNetEvent('pd-duty-terminal:client:open', function()
    openDutyTerminal()
end)

-- safety: if the player dies / gets into a vehicle / loses the job mid-session, force close the UI
CreateThread(function()
    while true do
        Wait(500)
        if inTerminal then
            local ped = PlayerPedId()
            if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) or not isPolice() then
                closeDutyTerminal()
            end
        end
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    if inTerminal then closeDutyTerminal() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
    if inTerminal then ClearPedTasksImmediately(PlayerPedId()) end
end)
