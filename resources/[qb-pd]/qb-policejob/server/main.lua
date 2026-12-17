-- Variables
while GetResourceState('qb-core') ~= 'started' do Wait(0) end
QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' })
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' }) end
local sharedWeapons = exports['qb-core']:GetShared('Weapons')
local updatingCops = false

-- Functions

local function UpdateBlips()
    local dutyPlayers = {}
    local players = QBCore.Functions.GetQBPlayers()
    for i = 1, #players do
        local v = players[i]
        if v and (v.PlayerData.job.type == 'leo' or v.PlayerData.job.type == 'ems') and v.PlayerData.job.onduty then
            local coords = GetEntityCoords(GetPlayerPed(v.PlayerData.source))
            local heading = GetEntityHeading(GetPlayerPed(v.PlayerData.source))
            dutyPlayers[#dutyPlayers + 1] = {
                source = v.PlayerData.source,
                label = v.PlayerData.metadata['callsign'],
                job = v.PlayerData.job.name,
                location = {
                    x = coords.x,
                    y = coords.y,
                    z = coords.z,
                    w = heading
                }
            }
        end
    end
    TriggerClientEvent('police:client:UpdateBlips', -1, dutyPlayers)
end

local function GetCurrentCops()
    local amount = 0
    local players = QBCore.Functions.GetQBPlayers()
    for _, v in pairs(players) do
        if v and v.PlayerData.job.type == 'leo' and v.PlayerData.job.onduty then
            amount += 1
        end
    end
    return amount
end

-- Callbacks

QBCore.Functions.CreateCallback('police:GetDutyPlayers', function(_, cb)
    local dutyPlayers = {}
    local players = QBCore.Functions.GetQBPlayers()
    for _, v in pairs(players) do
        if v and v.PlayerData.job.type == 'leo' and v.PlayerData.job.onduty then
            dutyPlayers[#dutyPlayers + 1] = {
                source = v.PlayerData.source,
                label = v.PlayerData.metadata['callsign'],
                job = v.PlayerData.job.name
            }
        end
    end
    cb(dutyPlayers)
end)

QBCore.Functions.CreateCallback('police:GetCops', function(_, cb)
    local amount = 0
    local players = QBCore.Functions.GetQBPlayers()
    for _, v in pairs(players) do
        if v and v.PlayerData.job.type == 'leo' and v.PlayerData.job.onduty then
            amount = amount + 1
        end
    end
    cb(amount)
end)

QBCore.Functions.CreateCallback('police:server:isPlayerDead', function(_, cb, playerId)
    local Player = exports['qb-core']:GetPlayer(playerId)
    if not Player then cb(false) return end
    cb(Player.PlayerData.metadata['isdead'])
end)

QBCore.Functions.CreateCallback('police:IsSilencedWeapon', function(source, cb, weapon)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player or not sharedWeapons[weapon] then cb(false) return end
    local itemInfo = Player.GetItemByName(sharedWeapons[weapon]['name'])
    local retval = false
    if itemInfo then
        if itemInfo.info and itemInfo.info.attachments then
            for k in pairs(itemInfo.info.attachments) do
                if itemInfo.info.attachments[k].component == 'COMPONENT_AT_AR_SUPP_02' or
                    itemInfo.info.attachments[k].component == 'COMPONENT_AT_AR_SUPP' or
                    itemInfo.info.attachments[k].component == 'COMPONENT_AT_PI_SUPP_02' or
                    itemInfo.info.attachments[k].component == 'COMPONENT_AT_PI_SUPP' then
                    retval = true
                end
            end
        end
    end
    cb(retval)
end)

QBCore.Functions.CreateCallback('police:server:IsPoliceForcePresent', function(_, cb)
    local retval = false
    local players = QBCore.Functions.GetQBPlayers()
    for _, v in pairs(players) do
        if v and v.PlayerData.job.type == 'leo' and v.PlayerData.job.grade.level >= 2 then
            retval = true
            break
        end
    end
    cb(retval)
end)

-- Events

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        CreateThread(function()
            MySQL.query("DELETE FROM inventories WHERE identifier = 'policetrash'")
        end)
    end
end)

RegisterNetEvent('qb-policejob:server:stash', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if Player.PlayerData.job.type ~= 'leo' then return end
    local citizenId = Player.PlayerData.citizenid
    local stashName = 'policestash_' .. citizenId
    exports['qb-inventory']:OpenInventory(src, stashName)
end)

RegisterNetEvent('qb-policejob:server:trash', function()
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if Player.PlayerData.job.type ~= 'leo' then return end
    exports['qb-inventory']:OpenInventory(src, 'policetrash', {
        maxweight = 4000000,
        slots = 300,
    })
end)

RegisterNetEvent('qb-policejob:server:evidence', function(currentEvidence)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if Player.PlayerData.job.type ~= 'leo' then return end
    -- only the evidence-drawer stash name format is allowed (client must not open arbitrary stashes)
    if type(currentEvidence) ~= 'string' or #currentEvidence > 64 or not currentEvidence:find(' | Drawer %d+$') then return end
    exports['qb-inventory']:OpenInventory(src, currentEvidence, {
        maxweight = 4000000,
        slots = 500,
    })
end)

-- Billing mail goes to the caller's own phone mailbox (replaces qb-phone:server:sendNewMail)
local lastBillingMail = {}
RegisterNetEvent('police:server:sendBillingMail', function(mail)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player or type(mail) ~= 'table' then return end
    if GetResourceState('qb-phone') ~= 'started' then return end
    local now = GetGameTimer()
    if lastBillingMail[src] and now - lastBillingMail[src] < 5000 then return end
    lastBillingMail[src] = now
    if type(mail.sender) ~= 'string' or type(mail.subject) ~= 'string' or type(mail.message) ~= 'string' then return end
    exports['qb-phone']:SendMail(Player.PlayerData.citizenid, {
        sender = mail.sender:sub(1, 60),
        subject = mail.subject:sub(1, 100),
        body = (mail.message:sub(1, 1000):gsub('<br ?/?>', '\n'):gsub('<[^>]+>', ''))
    })
end)

AddEventHandler('playerDropped', function() lastBillingMail[source] = nil end)

RegisterNetEvent('police:server:policeAlert', function(text)
    local src = source
    local ped = GetPlayerPed(src)
    local coords = GetEntityCoords(ped)
    local players = QBCore.Functions.GetQBPlayers()
    for _, v in pairs(players) do
        if v and v.PlayerData.job.type == 'leo' and v.PlayerData.job.onduty then
            local alertData = { title = Lang:t('info.new_call'), coords = { x = coords.x, y = coords.y, z = coords.z }, description = text }
            if GetResourceState('qb-phone') == 'started' then
                exports['qb-phone']:SendNotification(v.PlayerData.source, { app = 'services', title = alertData.title, msg = tostring(text or '') })
            end
            TriggerClientEvent('police:client:policeAlert', v.PlayerData.source, coords, text)
        end
    end
end)

RegisterNetEvent('police:server:UpdateCurrentCops', function()
    local amount = 0
    local players = QBCore.Functions.GetQBPlayers()
    if updatingCops then return end
    updatingCops = true
    for _, v in pairs(players) do
        if v and v.PlayerData.job.type == 'leo' and v.PlayerData.job.onduty then
            amount += 1
        end
    end
    TriggerClientEvent('police:SetCopCount', -1, amount)
    updatingCops = false
end)

RegisterNetEvent('police:server:SetHandcuffStatus', function(isHandcuffed)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if Player then
        Player.SetMetaData('ishandcuffed', isHandcuffed)
    end
end)

RegisterNetEvent('police:server:showFingerprint', function(playerId)
    local src = source
    TriggerClientEvent('police:client:showFingerprint', playerId, src)
    TriggerClientEvent('police:client:showFingerprint', src, playerId)
end)

RegisterNetEvent('police:server:showFingerprintId', function(sessionId)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    local fid = Player.PlayerData.metadata['fingerprint']
    TriggerClientEvent('police:client:showFingerprintId', sessionId, fid)
    TriggerClientEvent('police:client:showFingerprintId', src, fid)
end)

RegisterNetEvent('police:server:SetTracker', function(targetId)
    local src = source
    local Caller = exports['qb-core']:GetPlayer(src)
    if not Caller or Caller.PlayerData.job.type ~= 'leo' then return end
    targetId = tonumber(targetId)
    if not targetId or not exports['qb-core']:GetPlayer(targetId) then return end
    local playerPed = GetPlayerPed(src)
    local targetPed = GetPlayerPed(targetId)
    local playerCoords = GetEntityCoords(playerPed)
    local targetCoords = GetEntityCoords(targetPed)
    if #(playerCoords - targetCoords) > 2.5 then return DropPlayer(src, 'Attempted exploit abuse') end

    local Target = exports['qb-core']:GetPlayer(targetId)
    if not exports['qb-core']:GetPlayer(src) or not Target then return end

    local TrackerMeta = Target.PlayerData.metadata['tracker']
    if TrackerMeta then
        Target.Functions.SetMetaData('tracker', false)
        TriggerClientEvent('QBCore:Notify', targetId, Lang:t('success.anklet_taken_off'), 'success')
        TriggerClientEvent('QBCore:Notify', src, Lang:t('success.took_anklet_from', { firstname = Target.PlayerData.charinfo.firstname, lastname = Target.PlayerData.charinfo.lastname }), 'success')
        TriggerClientEvent('police:client:SetTracker', targetId, false)
    else
        Target.Functions.SetMetaData('tracker', true)
        TriggerClientEvent('QBCore:Notify', targetId, Lang:t('success.put_anklet'), 'success')
        TriggerClientEvent('QBCore:Notify', src, Lang:t('success.put_anklet_on', { firstname = Target.PlayerData.charinfo.firstname, lastname = Target.PlayerData.charinfo.lastname }), 'success')
        TriggerClientEvent('police:client:SetTracker', targetId, true)
    end
end)

RegisterNetEvent('police:server:SendTrackerLocation', function(coords, requestId)
    local Target = exports['qb-core']:GetPlayer(source)
    if not Target then return end
    -- target must actually wear a tracker, requester must be an on-duty officer, coords must be sane
    if not Target.PlayerData.metadata['tracker'] then return end
    requestId = tonumber(requestId)
    local Requester = requestId and exports['qb-core']:GetPlayer(requestId)
    if not Requester or Requester.PlayerData.job.type ~= 'leo' then return end
    if type(coords) ~= 'table' and type(coords) ~= 'vector3' then return end
    local msg = Lang:t('info.target_location', { firstname = Target.PlayerData.charinfo.firstname, lastname = Target.PlayerData.charinfo.lastname })
    local alertData = {
        title = Lang:t('info.anklet_location'),
        coords = {
            x = coords.x,
            y = coords.y,
            z = coords.z
        },
        description = msg
    }
    TriggerClientEvent('police:client:TrackerMessage', requestId, msg, coords)
    if GetResourceState('qb-phone') == 'started' then
        exports['qb-phone']:SendNotification(requestId, { app = 'services', title = alertData.title, msg = msg })
    end
end)

-- Threads

CreateThread(function()
    while true do
        Wait(1000 * 60 * 10)
        local curCops = GetCurrentCops()
        TriggerClientEvent('police:SetCopCount', -1, curCops)
    end
end)

CreateThread(function()
    while true do
        Wait(5000)
        UpdateBlips()
    end
end)

-- Items

QBCore.Functions.CreateUseableItem('handcuffs', function(source)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player.GetItemByName('handcuffs') then return end
    TriggerClientEvent('police:client:CuffPlayerSoft', src)
end)

QBCore.Functions.CreateUseableItem('moneybag', function(source, item)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    if not Player.GetItemByName('moneybag') or not item.info or item.info == '' then return end
    if not Player.PlayerData.job.type == 'leo' then return end
    if not exports['qb-inventory']:RemoveItem(src, 'moneybag', 1, item.slot, 'qb-policejob:moneybag') then return end
    Player.AddMoney('cash', tonumber(item.info.cash), 'qb-policejob:moneybag')
end)

-- MDT access requires a department-issued tablet; it is now part of Config.DutyKit (server/dutykit.lua),
-- which issues/reclaims it together with the rest of the duty gear.

QBCore.Functions.CreateUseableItem('police_tablet', function(source)
    TriggerClientEvent('qb-policejob:client:openPoliceTablet', source)
end)
