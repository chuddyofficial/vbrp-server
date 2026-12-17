local function openTablet(source)
    local player = Framework.GetPlayer(source)
    if not player then return end
    local job = Framework.GetJob(player)
    local business = Utils.GetBusinessByJob(job.name)
    if not business then
        return Framework.Notify(source, "You don't work at a managed business", "error")
    end
    TriggerClientEvent('cs-business-manager:client:openTablet', source)
end

local function registerUsableItem()
    if not Config.TabletItem then return end

    if Framework.Name == "qb" then
        exports['qb-core']:CreateUseableItem(Config.TabletItem, function(source)
            openTablet(source)
        end)
    elseif Framework.Name == "qbox" then
        exports.qbx_core:CreateUseableItem(Config.TabletItem, function(source)
            openTablet(source)
        end)
    elseif Framework.Name == "esx" then
        exports['es_extended']:RegisterUsableItem(Config.TabletItem, function(source)
            openTablet(source)
        end)
    end
end

CreateThread(function()
    Wait(1000) -- allow Framework bridge to attach

    if not Framework.Name then
        print("^1[cs-business-manager] No framework detected — resource will not function until Config.Framework is set.^0")
        return
    end

    for _, biz in ipairs(Config.Businesses) do
        if not Framework.DoesJobExist(biz.job) then
            print(("^3[cs-business-manager] Job '%s' for business '%s' was not found in %s. Add it to your framework's job list.^0"):format(biz.job, biz.label, Framework.Name))
        end
    end

    registerUsableItem()
end)

RegisterNetEvent('cs-business-manager:server:openTablet', function()
    openTablet(source)
end)
