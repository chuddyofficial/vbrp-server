local createdBlips = {}
local createdZones = {}

local function createBlip(business)
    if not business.blip then return end
    local blip = AddBlipForCoord(business.management.x, business.management.y, business.management.z)
    SetBlipSprite(blip, business.blip.sprite)
    SetBlipColour(blip, business.blip.color)
    SetBlipScale(blip, business.blip.scale)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName("STRING")
    AddTextComponentString(business.label)
    EndTextCommandSetBlipName(blip)
    createdBlips[#createdBlips + 1] = blip
end

local function createManagementZone(business)
    local zoneName = "cs_biz_mgmt_" .. business.id
    Target.AddBoxZone(zoneName, business.management, vector3(1.0, 1.0, 2.0), 0.0, {
        {
            icon = "fa-solid fa-briefcase",
            label = "Open Business Management",
            distance = 2.0,
            onSelect = function()
                TriggerServerEvent('cs-business-manager:server:openTablet')
            end,
        },
    })
    createdZones[#createdZones + 1] = zoneName
end

local function createClockZone(business)
    if not business.clockIn then return end
    local zoneName = "cs_biz_clock_" .. business.id
    Target.AddBoxZone(zoneName, business.clockIn, vector3(1.0, 1.0, 2.0), 0.0, {
        {
            icon = "fa-solid fa-clock",
            label = "Clock In / Out",
            distance = 2.0,
            onSelect = function()
                TriggerServerEvent('cs-business-manager:server:toggleDuty')
            end,
        },
    })
    createdZones[#createdZones + 1] = zoneName
end

CreateThread(function()
    Wait(1500) -- allow Framework/Target bridges to attach

    for _, business in ipairs(Config.Businesses) do
        createBlip(business)
        createManagementZone(business)
        createClockZone(business)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, zoneName in ipairs(createdZones) do
        Target.RemoveZone(zoneName)
    end
end)
