while GetResourceState('qb-core') ~= 'started' do Wait(0) end
QBCore = exports['qb-core']:GetCoreObject()
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject() end

---Checks whether `src` is allowed to use the drug creator staff tools.
---True for VBRP's existing admin/god ACE tiers or the dedicated
---'drugcreator' object (see Config.PermissionObjects).
---@param src number
---@return boolean
function IsDrugCreatorStaff(src)
    return QBCore.Functions.HasPermission(src, Config.PermissionObjects)
end

---Rejects the caller and returns false if they lack permission, so every
---handler can do `if not CheckDrugCreatorPerm(src) then return end`.
---@param src number
---@return boolean
function CheckDrugCreatorPerm(src)
    if IsDrugCreatorStaff(src) then return true end
    TriggerClientEvent('QBCore:Notify', src, 'You are not authorized to use this.', 'error')
    return false
end

QBCore.Functions.CreateCallback('vbrp-drugcreator:server:amIStaff', function(source, cb)
    cb(IsDrugCreatorStaff(source))
end)
