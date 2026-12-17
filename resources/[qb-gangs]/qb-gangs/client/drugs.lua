local QBCore = exports['qb-core']:GetCoreObject()

local pickupCooldowns = {} -- [index] = timestamp last used

local function isGangMember()
    local PlayerData = QBCore.Functions.GetPlayerData()
    local gang = PlayerData.gang and PlayerData.gang.name
    return gang and gang ~= 'none'
end

local function pickupDrugs(index)
    if not isGangMember() then
        QBCore.Functions.Notify('You have no use for this.', 'error')
        return
    end

    local now = GetGameTimer()
    local last = pickupCooldowns[index]
    if last and (now - last) < (Config.Drugs.pickupCooldown * 1000) then
        QBCore.Functions.Notify('This spot was already picked clean. Try another.', 'error')
        return
    end

    QBCore.Functions.Progressbar('qb_gangs_pickup', 'Gathering product...', Config.Drugs.pickupTime, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true,
    }, {
        animDict = 'anim@amb@business@weed@weed_inspecting_lo_med_high@',
        anim = 'weed_inspecting_lo_high_idle_a',
        flags = 49,
    }, {}, {}, function() -- done
        pickupCooldowns[index] = GetGameTimer()
        TriggerServerEvent('qb-gangs:server:givePackage')
    end, function() -- cancelled
        QBCore.Functions.Notify('Cancelled.', 'error')
    end)
end

local function sellDrugs()
    if not isGangMember() then
        QBCore.Functions.Notify('You have no use for this.', 'error')
        return
    end

    QBCore.Functions.Progressbar('qb_gangs_sell', 'Making the deal...', Config.Drugs.sellTime, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true,
    }, {
        animDict = 'mp_common',
        anim = 'givetake1_b',
        flags = 49,
    }, {}, {}, function() -- done
        TriggerServerEvent('qb-gangs:server:sellDrugs', Config.Drugs.packageWeight)
    end, function()
        QBCore.Functions.Notify('Cancelled.', 'error')
    end)
end

CreateThread(function()
    for i, coords in ipairs(Config.DrugPickups) do
        exports['ox_target']:AddBoxZone('GangDrugPickup_' .. i, coords, 1.0, 1.0, {
            name = 'GangDrugPickup_' .. i,
            debugPoly = false,
            minZ = coords.z - 1.0,
            maxZ = coords.z + 1.0,
        }, {
            options = {
                {
                    type = 'client',
                    event = 'qb-gangs:client:pickupDrugs',
                    icon = 'fas fa-box',
                    label = 'Search for product',
                    index = i,
                },
            },
            distance = 2.0,
        })
    end

    for i, coords in ipairs(Config.DrugSellPoints) do
        exports['ox_target']:AddBoxZone('GangDrugSell_' .. i, coords, 1.0, 1.0, {
            name = 'GangDrugSell_' .. i,
            debugPoly = false,
            minZ = coords.z - 1.0,
            maxZ = coords.z + 1.0,
        }, {
            options = {
                {
                    type = 'client',
                    event = 'qb-gangs:client:sellDrugs',
                    icon = 'fas fa-hand-holding-dollar',
                    label = 'Sell product',
                },
            },
            distance = 2.0,
        })
    end
end)

RegisterNetEvent('qb-gangs:client:pickupDrugs', function(data)
    pickupDrugs(data.index)
end)

RegisterNetEvent('qb-gangs:client:sellDrugs', function()
    sellDrugs()
end)
