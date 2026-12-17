-- ============================================================================
--  vbrp-careers  -  client / SANITATION desk (clock-in at the depot)
-- ============================================================================
local S = Config.Sanitation

local function startRoute()
    QBCore.Functions.TriggerCallback('vbrp-careers:cb:start', function(ok, err)
        if not ok then CareerNotify(err or 'Could not start a route.', 'error') end
    end, S.career)
end

CareerAddDesk('vbrp_careers_sanitation_desk', S.desk.coords, S.desk.radius, {
    {
        icon = 'fas fa-trash',
        label = 'Start a collection route',
        action = function() startRoute() end,
    },
    {
        icon = 'fas fa-chart-line',
        label = 'View career levels',
        action = function() ExecuteCommand('careers') end,
    },
})

local deskBlip = CareerAddBlip(S.desk.coords, S.desk.blip.sprite, S.desk.blip.colour, S.desk.blip.label)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if deskBlip and DoesBlipExist(deskBlip) then RemoveBlip(deskBlip) end
end)
