-- Field tools: K9 contraband search, pat-down search, breathalyzer, radar gun,
-- and Miranda rights. All gated to on-duty LEO server-side.

local CONTRABAND_ITEMS = {
    'weed_whitewidow', 'weed_skunk', 'weed_purplehaze', 'weed_ogkush', 'weed_amnesia', 'weed_ak47',
    'weed_brick', 'joint', 'cokebaggy', 'coke_brick', 'coke_small_brick', 'meth',
    'weapon_pistol', 'weapon_combatpistol', 'weapon_smg', 'weapon_smg_mk2',
}

local function findContraband(items)
    local found = {}
    for _, item in pairs(items or {}) do
        if item then
            for _, contraband in ipairs(CONTRABAND_ITEMS) do
                if item.name == contraband then
                    found[#found + 1] = { name = item.name, label = item.label, amount = item.amount }
                end
            end
        end
    end
    return found
end

-- K9 Search: search a target player's inventory for contraband.
QBCore.Functions.CreateCallback('qb-policejob:server:k9Search', function(source, cb, targetServerId)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return cb(nil) end

    local Target = QBCore.Functions.GetPlayer(tonumber(targetServerId))
    if not Target then return cb(nil) end

    local found = findContraband(Target.PlayerData.items)
    cb(found)
end)

-- Pat-down search: same contraband check, framed as a manual body search
-- (separate item/animation from K9, same underlying data). Also reports
-- whether any weapons found are covered by a valid carry permit
-- (metadata.licences.weapon, granted via /grantlicense <id> weapon) so an
-- officer can tell a legally-carried firearm from an unlicensed one.
QBCore.Functions.CreateCallback('qb-policejob:server:patDownSearch', function(source, cb, targetServerId)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return cb(nil) end

    local Target = QBCore.Functions.GetPlayer(tonumber(targetServerId))
    if not Target then return cb(nil) end

    local found = findContraband(Target.PlayerData.items)
    local hasWeapon = false
    for _, item in ipairs(found) do
        if item.name:find('^weapon_') then hasWeapon = true break end
    end
    local licenses = Target.PlayerData.metadata.licences or {}

    cb({
        items = found,
        name = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname,
        hasWeapon = hasWeapon,
        weaponLicensed = licenses.weapon == true,
    })
end)

-- Standalone weapon-permit check (no search/animation, just verifies the
-- license) - useful for a quick roadside/traffic-stop check.
QBCore.Functions.CreateCallback('qb-policejob:server:checkWeaponPermit', function(source, cb, targetServerId)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return cb(nil) end

    local Target = QBCore.Functions.GetPlayer(tonumber(targetServerId))
    if not Target then return cb(nil) end

    local licenses = Target.PlayerData.metadata.licences or {}
    cb({ name = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname, licensed = licenses.weapon == true })
end)

-- Breathalyzer: reads a "alcohollevel" metadata value maintained by whatever
-- drinking/alcohol system this server runs (e.g. qb-smallresources' thirst/
-- alcohol handling); defaults to 0 if that metadata key isn't populated by
-- anything, in which case every breathalyzer test simply reads sober.
QBCore.Functions.CreateCallback('qb-policejob:server:breathalyzerTest', function(source, cb, targetServerId)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return cb(nil) end

    local Target = QBCore.Functions.GetPlayer(tonumber(targetServerId))
    if not Target then return cb(nil) end

    local bac = tonumber(Target.PlayerData.metadata.alcohollevel or Target.PlayerData.metadata.isdrunk) or 0
    -- Normalize: some drunk systems store a 0-100 "drunk" meter instead of a
    -- BAC value directly - treat anything above 0 as a rough proxy either way.
    local bacPercent = math.min(100, bac)
    cb({ name = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname, bac = bacPercent })
end)

-- Radar Gun: GetEntitySpeed is client-only, so the client reads the target
-- vehicle's speed itself (it's streamed in and visible to the officer anyway)
-- and just asks the server to confirm the officer is authorized to use one.
QBCore.Functions.CreateCallback('qb-policejob:server:canUseRadarGun', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    cb(Player ~= nil and Player.PlayerData.job.type == 'leo' and Player.PlayerData.job.onduty)
end)

-- Miranda Rights: just notifies the target they're being read their rights
-- (a roleplay/logging aid, not a rules-enforcement mechanic).
RegisterNetEvent('qb-policejob:server:mirandaReadTo', function(targetServerId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return end
    TriggerClientEvent('qb-policejob:client:mirandaRightsRead', tonumber(targetServerId))
end)

-- Useable items ------------------------------------------------------------

QBCore.Functions.CreateUseableItem('k9_whistle', function(source)
    TriggerClientEvent('qb-policejob:client:useK9Search', source)
end)

QBCore.Functions.CreateUseableItem('breathalyzer', function(source)
    TriggerClientEvent('qb-policejob:client:useBreathalyzer', source)
end)

QBCore.Functions.CreateUseableItem('radar_gun', function(source)
    TriggerClientEvent('qb-policejob:client:useRadarGun', source)
end)

QBCore.Functions.CreateUseableItem('miranda_card', function(source)
    TriggerClientEvent('qb-policejob:client:readMirandaRights', source)
end)

QBCore.Functions.CreateUseableItem('vehicle_inspector', function(source)
    TriggerClientEvent('qb-policejob:client:useVehicleInspector', source)
end)
