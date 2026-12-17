-- Armory shop registration + shooting range ammo issuance

local armoryRegistered = false

local function ensureArmoryShop()
    if armoryRegistered then return end
    armoryRegistered = true
    exports['qb-inventory']:CreateShop({
        name = 'policearmory',
        label = Lang:t('menu.pol_armory'),
        items = {
            { name = 'weapon_stungun',     price = 0, amount = 5 },
            { name = 'weapon_nightstick',  price = 0, amount = 5 },
            { name = 'weapon_pistol',      price = 0, amount = 5 },
            { name = 'weapon_combatpistol',price = 0, amount = 5 },
            { name = 'weapon_pumpshotgun', price = 0, amount = 5 },
            { name = 'weapon_carbinerifle',price = 0, amount = 5 },
            -- PD-specific weapons (custom_weapons pack, see its README's
            -- "Add the weapons to your police armory" section)
            { name = 'weapon_glock22',     price = 0, amount = 5 }, -- PD Glock 22 (glock17 doesn't exist in the pack)
            { name = 'weapon_m4',          price = 0, amount = 5 },
            { name = 'weapon_ar15',        price = 0, amount = 5 },
            { name = 'weapon_scarh',       price = 0, amount = 5 },
            { name = 'weapon_mk14',        price = 0, amount = 5 },
            { name = 'pistol_ammo',        price = 0, amount = 500 },
            { name = 'rifle_ammo',         price = 0, amount = 500 },
            { name = 'shotgun_ammo',       price = 0, amount = 200 },
            { name = 'snp_ammo',           price = 0, amount = 100 },
            { name = 'armor',              price = 0, amount = 20 },
            { name = 'empty_evidence_bag', price = 0, amount = 50 },
            { name = 'fingerprint_scanner',price = 0, amount = 5 },
            { name = 'k9_whistle',         price = 0, amount = 5 },
            { name = 'breathalyzer',       price = 0, amount = 5 },
            { name = 'radar_gun',          price = 0, amount = 5 },
            { name = 'miranda_card',       price = 0, amount = 10 },
            { name = 'vehicle_inspector',  price = 0, amount = 5 },
            { name = 'firstaid',           price = 0, amount = 10 },
        },
    })
end

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        ensureArmoryShop()
    end
end)

RegisterNetEvent('qb-policejob:server:openArmory', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return end
    ensureArmoryShop()
    exports['qb-inventory']:OpenShop(src, 'policearmory')
end)

local lastRangeAmmo = {}
RegisterNetEvent('qb-policejob:server:rangeAmmo', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if Player.PlayerData.job.type ~= 'leo' then return end
    -- cooldown so the range cannot be used as an unlimited free ammo source
    local nowMs = GetGameTimer()
    if lastRangeAmmo[src] and nowMs - lastRangeAmmo[src] < 60000 then return end
    lastRangeAmmo[src] = nowMs
    Player.Functions.AddItem(Config.ShootingRange.ammoItem, Config.ShootingRange.ammoPerRound)
    TriggerClientEvent('QBCore:Notify', src, Lang:t('info.range_ammo_issued'), 'success')
end)
