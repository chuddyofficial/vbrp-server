while GetResourceState('qb-core') ~= 'started' do Wait(0) end
local QBCore = exports['qb-core']:GetCoreObject()
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject() end

local cachedIsStaff = false

---Cached client-side check used only to decide whether to *show* staff-only
---ox_target options. The server independently re-checks permission on every
---actual action, so this is a UX convenience, not a security boundary.
function IsDrugCreatorStaff()
    return cachedIsStaff
end

local function refreshStaffFlag()
    QBCore.Functions.TriggerCallback('vbrp-drugcreator:server:amIStaff', function(isStaff)
        cachedIsStaff = isStaff or false
    end)
end

CreateThread(refreshStaffFlag)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', refreshStaffFlag)
RegisterNetEvent('QBCore:Player:SetPlayerData', refreshStaffFlag)

---Rolls a ps-dispatch alert matching the kind of drug activity that
---triggered it. Kept generic here so growzone.lua/lab.lua just fire
---'vbrp-drugcreator:client:triggerDispatch' with a reason string.
RegisterNetEvent('vbrp-drugcreator:client:triggerDispatch', function(reason)
    if GetResourceState('ps-dispatch') ~= 'started' then return end

    if reason == 'harvest' then
        exports['ps-dispatch']:CustomAlert({
            message = 'Suspicious activity reported near a possible grow site',
            dispatchCode = 'drugharvest',
            code = '10-13',
            icon = 'fas fa-seedling',
            priority = 2,
            jobs = { 'leo' },
        })
    elseif reason == 'process' then
        exports['ps-dispatch']:CustomAlert({
            message = 'Chemical smell reported, possible drug lab activity',
            dispatchCode = 'drugprocess',
            code = '10-13',
            icon = 'fas fa-flask',
            priority = 2,
            jobs = { 'leo' },
        })
    elseif reason == 'overdose' then
        exports['ps-dispatch']:CustomAlert({
            message = 'Person found unresponsive, possible overdose',
            dispatchCode = 'overdose',
            code = '10-52',
            icon = 'fas fa-user-injured',
            priority = 1,
            jobs = { 'leo', 'ambulance' },
        })
    end
end)
