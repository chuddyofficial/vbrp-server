-- ============================================================================
--  vbrp-careers  -  client / COURIER & FREIGHT desk (assignment board at the depot)
-- ============================================================================
local C = Config.Courier

local function acceptOffer(data)
    QBCore.Functions.TriggerCallback('vbrp-careers:cb:start', function(ok, err)
        if not ok then CareerNotify(err or 'Could not start the assignment.', 'error') end
    end, C.career, data and data.id)
end

RegisterNetEvent('vbrp-careers:client:acceptOffer', function(data) acceptOffer(data) end)

local function openBoard()
    QBCore.Functions.TriggerCallback('vbrp-careers:cb:offers', function(ok, offers)
        if not ok then return CareerNotify(offers or 'No assignments right now.', 'error') end
        local menu = { { header = 'Delivery assignments', txt = 'Pick one. They expire in about two minutes.', isMenuHeader = true } }
        for _, o in ipairs(offers) do
            menu[#menu + 1] = {
                header = ('%s - %s'):format(o.label, o.vehicle),
                txt = ('%d drops | %s | up to %d min | about $%d'):format(o.drops, o.parcels, o.minutes, o.estimate),
                params = { event = 'vbrp-careers:client:acceptOffer', args = { id = o.id } },
            }
        end
        menu[#menu + 1] = { header = 'Close', params = { event = 'qb-menu:client:closeMenu' } }
        exports['qb-menu']:openMenu(menu)
    end, C.career)
end

CareerAddDesk('vbrp_careers_courier_desk', C.desk.coords, C.desk.radius, {
    {
        icon = 'fas fa-clipboard-list',
        label = 'Get delivery assignments',
        action = function() openBoard() end,
    },
    {
        icon = 'fas fa-chart-line',
        label = 'View career levels',
        action = function() ExecuteCommand('careers') end,
    },
})

local deskBlip = CareerAddBlip(C.desk.coords, C.desk.blip.sprite, C.desk.blip.colour, C.desk.blip.label)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if deskBlip and DoesBlipExist(deskBlip) then RemoveBlip(deskBlip) end
end)
