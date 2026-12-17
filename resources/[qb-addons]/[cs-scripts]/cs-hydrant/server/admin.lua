-- ═══════════════════════════════════════════
--  ADMIN
-- ═══════════════════════════════════════════
local QBCore = exports['qb-core']:GetCoreObject()

local function isAdmin(src)
    return QBCore.Functions.HasPermission(src, Config.AdminPermission)
end

local function districtLabel(districtId)
    for _, d in ipairs(Config.Districts) do
        if d.id == districtId then return d.label end
    end
    if districtId == Config.DefaultDistrict.id then return Config.DefaultDistrict.label end
    return nil
end

RegisterCommand(Config.AdminCommand, function(src)
    if src == 0 then return end -- console

    if not isAdmin(src) then
        TriggerClientEvent('cs-hydrant:client:notify', src, Loc('noPermission'), "error")
        return
    end

    local list = {}
    for _, hydrant in pairs(State_GetAll()) do
        if hydrant.state ~= HydrantState.Closed then
            list[#list + 1] = {
                key = hydrant.key,
                coords = hydrant.coords,
                state = hydrant.state,
                pressure = hydrant.pressure,
                quality = hydrant.quality,
                districtId = hydrant.districtId,
            }
        end
    end

    local districts = {}
    for _, d in ipairs(Config.Districts) do
        districts[#districts + 1] = { id = d.id, label = d.label, outage = State_GetDistrict(d.id).outage }
    end
    districts[#districts + 1] = {
        id = Config.DefaultDistrict.id, label = Config.DefaultDistrict.label,
        outage = State_GetDistrict(Config.DefaultDistrict.id).outage,
    }

    TriggerClientEvent('cs-hydrant:client:openAdminMenu', src, list, districts)
end, false)

RegisterNetEvent('cs-hydrant:server:admin:forceCloseAll', function()
    local src = source
    if not Validation_CheckRateLimit(src) or not isAdmin(src) then return end

    for _, hydrant in pairs(State_GetAll()) do
        if hydrant.state ~= HydrantState.Closed or hydrant.openedBy or hydrant.lockedBy then
            State_Patch(hydrant, { state = HydrantState.Closed, openedBy = false, openedAt = false, lockedBy = false })
        end
    end

    TriggerClientEvent('cs-hydrant:client:notify', src, Loc('adminHydrantsReset'), "success")
end)

RegisterNetEvent('cs-hydrant:server:admin:setOutage', function(districtId, outage)
    local src = source
    if not Validation_CheckRateLimit(src) or not isAdmin(src) then return end
    if type(districtId) ~= "string" or type(outage) ~= "boolean" then return end

    local label = districtLabel(districtId)
    if not label then return end -- not a configured district

    State_SetDistrictOutage(districtId, outage)

    TriggerClientEvent('cs-hydrant:client:notify', src, outage and Loc('adminOutageStarted', label) or Loc('adminOutageEnded', label), "success")
    Log_PlayerAction('outage', outage and "District Outage Started" or "District Outage Ended", src, vector3(0.0, 0.0, 0.0), { { name = "District", value = label, inline = true } })
end)

RegisterNetEvent('cs-hydrant:server:admin:setContaminated', function(coords)
    local src = source
    if not Validation_CheckRateLimit(src) or not isAdmin(src) then return end
    if not Hydrant_ValidCoords(coords) then return end

    local hydrant = State_Get(coords)
    if not hydrant then return end
    State_Patch(hydrant, { quality = Config.Quality.ContaminatedThreshold - 10, state = HydrantState.Contaminated, openedBy = false, openedAt = false })
    Log_PlayerAction('contamination', "Hydrant Contaminated (admin)", src, hydrant.coords)
end)

RegisterNetEvent('cs-hydrant:server:admin:toggleDebug', function()
    local src = source
    if not isAdmin(src) then return end

    TriggerClientEvent('cs-hydrant:client:toggleDebug', src)
end)
