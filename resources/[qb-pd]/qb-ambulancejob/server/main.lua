local PlayerInjuries = {}
local PlayerWeaponWounds = {}
while GetResourceState('qb-core') ~= 'started' do Wait(0) end
local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' })
while not QBCore do Wait(0) QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' }) end
local sharedItems = exports['qb-core']:GetShared('Items')
local doctorCount = 0
local doctorCalled = false
local Doctors = {}

-- Events

-- Compatibility with txAdmin Menu's heal options.
-- This is an admin only server side event that will pass the target player id or -1.
AddEventHandler('txAdmin:events:healedPlayer', function(eventData)
	if GetInvokingResource() ~= 'monitor' or type(eventData) ~= 'table' or type(eventData.id) ~= 'number' then
		return
	end

	TriggerClientEvent('hospital:client:Revive', eventData.id)
	TriggerClientEvent('hospital:client:HealInjuries', eventData.id, 'full')
end)

-- Hospital bill mail goes to the caller's own phone mailbox (replaces qb-phone:server:sendNewMail)
local lastBillMail = {}
RegisterNetEvent('hospital:server:sendBillMail', function(mail)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if not Player or type(mail) ~= 'table' then return end
	if GetResourceState('qb-phone') ~= 'started' then return end
	local now = GetGameTimer()
	if lastBillMail[src] and now - lastBillMail[src] < 5000 then return end
	lastBillMail[src] = now
	if type(mail.subject) ~= 'string' or type(mail.message) ~= 'string' then return end
	exports['qb-phone']:SendMail(Player.PlayerData.citizenid, {
		sender = type(mail.sender) == 'string' and mail.sender:sub(1, 60) or 'Hospital',
		subject = mail.subject:sub(1, 100),
		body = (mail.message:sub(1, 1000):gsub('<br ?/?>', '\n'):gsub('<[^>]+>', ''))
	})
end)

AddEventHandler('playerDropped', function() lastBillMail[source] = nil end)

RegisterNetEvent('hospital:server:SendToBed', function(bedId, isRevive, hospitalIndex)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if not Player then return end
	if not (Config.Locations['hospital'][hospitalIndex] and Config.Locations['hospital'][hospitalIndex]['beds'][bedId]) then return end
	TriggerClientEvent('hospital:client:SendToBed', src, bedId,Config.Locations['hospital'][hospitalIndex]['beds'][bedId], isRevive)
	TriggerClientEvent('hospital:client:SetBed', -1, bedId, true, hospitalIndex)
	Player.RemoveMoney('bank', Config.BillCost, 'respawned-at-hospital')
	exports['qb-management']:ApplyLedgerTransaction('job', 'ems', 'checking', Config.BillCost, 'deposit', 'Player treatment', nil)
	TriggerClientEvent('hospital:client:SendBillEmail', src, Config.BillCost, Config.Locations['hospital'][hospitalIndex]['name'])
end)

RegisterNetEvent('hospital:server:RespawnAtHospital', function(hospitalIndex)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if not Player then return end
	-- the death screen is the only caller: the server must already know the player is dead/down
	if not (Player.PlayerData.metadata['isdead'] or Player.PlayerData.metadata['inlaststand']) then return end
	-- full death: giving up here takes the character off duty, locks it and sends the player back to the character menu
	-- (vbrp-fulldeath). Jailed characters keep the normal jail bed respawn.
	if Player.PlayerData.metadata['injail'] <= 0 and GetResourceState('vbrp-fulldeath') == 'started' then
		local hospital = Config.Locations['hospital'][hospitalIndex]
		local bed = hospital and hospital['beds'] and hospital['beds'][1]
		if exports['vbrp-fulldeath']:FullDeath(src, 'respawn', bed and bed.coords or nil) then return end
	end
	if Player.PlayerData.metadata['injail'] > 0 then
		for i = 1, #Config.Locations['jailbeds'] do
			local v = Config.Locations['jailbeds'][i]
			if not v.taken then
				TriggerClientEvent('hospital:client:SendToBed', src, i, v, true)
				TriggerClientEvent('hospital:client:SetBed2', -1, i, true)
				if Config.WipeInventoryOnRespawn then
					Player.ClearInventory()
					MySQL.Async.execute('UPDATE players SET inventory = ? WHERE citizenid = ?', { json.encode({}), Player.PlayerData.citizenid })
					TriggerClientEvent('QBCore:Notify', src, Lang:t('error.possessions_taken'), 'error')
				end
				Player.RemoveMoney('bank', Config.BillCost, 'respawned-at-hospital')
				exports['qb-management']:ApplyLedgerTransaction('job', 'ems', 'checking', Config.BillCost, 'deposit', 'Player treatment', nil)
				TriggerClientEvent('hospital:client:SendBillEmail', src, Config.BillCost)
				return
			end
		end

		TriggerClientEvent('hospital:client:SendToBed', src, 1, Config.Locations['jailbeds'][1], true)
		TriggerClientEvent('hospital:client:SetBed', -1, 1, true)
		if Config.WipeInventoryOnRespawn then
			Player.ClearInventory()
			MySQL.Async.execute('UPDATE players SET inventory = ? WHERE citizenid = ?', { json.encode({}), Player.PlayerData.citizenid })
			TriggerClientEvent('QBCore:Notify', src, Lang:t('error.possessions_taken'), 'error')
		end
		Player.RemoveMoney('bank', Config.BillCost, 'respawned-at-hospital')
		exports['qb-management']:ApplyLedgerTransaction('job', 'ems', 'checking', Config.BillCost, 'deposit', 'Player treatment', nil)
		TriggerClientEvent('hospital:client:SendBillEmail', src, Config.BillCost)
	else
		if not Config.Locations['hospital'][hospitalIndex] then return end
		for i = 1, #Config.Locations['hospital'][hospitalIndex]['beds'] do
			local v = Config.Locations['hospital'][hospitalIndex]['beds'][i]
			if not v.taken then
				TriggerClientEvent('hospital:client:SendToBed', src, i, v, true)
				TriggerClientEvent('hospital:client:SetBed', -1, i, true, hospitalIndex)
				if Config.WipeInventoryOnRespawn then
					Player.ClearInventory()
					MySQL.update('UPDATE players SET inventory = ? WHERE citizenid = ?', { json.encode({}), Player.PlayerData.citizenid })
					TriggerClientEvent('QBCore:Notify', src, Lang:t('error.possessions_taken'), 'error')
				end
				Player.RemoveMoney('bank', Config.BillCost, 'respawned-at-hospital')
				exports['qb-management']:ApplyLedgerTransaction('job', 'ems', 'checking', Config.BillCost, 'deposit', 'Player treatment', nil)
				TriggerClientEvent('hospital:client:SendBillEmail', src, Config.BillCost, Config.Locations['hospital'][hospitalIndex]['name'])
				return
			end
		end
		-- All beds were full, placing in first bed as fallback
		TriggerClientEvent('hospital:client:SendToBed', src, 1, Config.Locations['hospital'][hospitalIndex]['beds'][1], true)
		TriggerClientEvent('hospital:client:SetBed', -1, 1, true, hospitalIndex)
		if Config.WipeInventoryOnRespawn then
			Player.ClearInventory()
			MySQL.update('UPDATE players SET inventory = ? WHERE citizenid = ?', { json.encode({}), Player.PlayerData.citizenid })
			TriggerClientEvent('QBCore:Notify', src, Lang:t('error.possessions_taken'), 'error')
		end
		Player.RemoveMoney('bank', Config.BillCost, 'respawned-at-hospital')
		exports['qb-management']:ApplyLedgerTransaction('job', 'ems', 'checking', Config.BillCost, 'deposit', 'Player treatment', nil)
		TriggerClientEvent('hospital:client:SendBillEmail', src, Config.BillCost, Config.Locations['hospital'][hospitalIndex]['name'])
	end
end)

local lastAlert = {}
RegisterNetEvent('hospital:server:ambulanceAlert', function(text)
	local src = source
	if type(text) ~= 'string' or #text > 200 then return end
	local nowMs = GetGameTimer()
	if lastAlert[src] and nowMs - lastAlert[src] < 5000 then return end
	lastAlert[src] = nowMs
	local ped = GetPlayerPed(src)
	local coords = GetEntityCoords(ped)
	local players = QBCore.Functions.GetQBPlayers()
	for _, v in pairs(players) do
		if v.PlayerData.job.name == 'ems' and v.PlayerData.job.onduty then
			TriggerClientEvent('hospital:client:ambulanceAlert', v.PlayerData.source, coords, text)
		end
	end
end)

RegisterNetEvent('hospital:server:LeaveBed', function(id, hospitalIndex)
	TriggerClientEvent('hospital:client:SetBed', -1, id, false, hospitalIndex)
end)

RegisterNetEvent('hospital:server:SyncInjuries', function(data)
	local src = source
	PlayerInjuries[src] = data
end)

RegisterNetEvent('hospital:server:SetWeaponDamage', function(data)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player then
		PlayerWeaponWounds[Player.PlayerData.source] = data
	end
end)

RegisterNetEvent('hospital:server:RestoreWeaponDamage', function()
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if not Player then return end
	PlayerWeaponWounds[Player.PlayerData.source] = nil
end)

RegisterNetEvent('hospital:server:SetDeathStatus', function(isDead)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player then
		Player.SetMetaData('isdead', isDead)
	end
end)

RegisterNetEvent('hospital:server:SetLaststandStatus', function(bool)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player then
		Player.SetMetaData('inlaststand', bool)
	end
end)

RegisterNetEvent('hospital:server:SetArmor', function(amount)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	amount = tonumber(amount)
	if Player and amount and amount == amount then
		Player.SetMetaData('armor', math.max(0, math.min(100, math.floor(amount))))
	end
end)

RegisterNetEvent('hospital:server:TreatWounds', function(playerId)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	playerId = tonumber(playerId)
	local Patient = playerId and exports['qb-core']:GetPlayer(playerId)
	if Patient and Player then
		if Player.PlayerData.job.name == 'ems' and (playerId == src or #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(playerId))) <= 15.0) then
			exports['qb-inventory']:RemoveItem(src, 'bandage', 1, false, 'hospital:server:TreatWounds')
			TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems['bandage'], 'remove')
			TriggerClientEvent('hospital:client:HealInjuries', Patient.PlayerData.source, 'full')
		end
	end
end)

RegisterNetEvent('hospital:server:AddDoctor', function(job)
	local srcP = exports['qb-core']:GetPlayer(source)
	if job == 'ems' and srcP and srcP.PlayerData.job.name == 'ems' and not Doctors[source] then
		local src = source
		doctorCount = doctorCount + 1
		TriggerClientEvent('hospital:client:SetDoctorCount', -1, doctorCount)
		Doctors[src] = true
	end
end)

RegisterNetEvent('hospital:server:RemoveDoctor', function(job)
	if job == 'ems' and Doctors[source] then
		local src = source
		doctorCount = doctorCount - 1
		TriggerClientEvent('hospital:client:SetDoctorCount', -1, doctorCount)
		Doctors[src] = nil
	end
end)

AddEventHandler('playerDropped', function()
	local src = source
	if Doctors[src] then
		doctorCount = doctorCount - 1
		TriggerClientEvent('hospital:client:SetDoctorCount', -1, doctorCount)
		Doctors[src] = nil
	end
end)

RegisterNetEvent('hospital:server:RevivePlayer', function(playerId, isOldMan)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	playerId = tonumber(playerId)
	local Patient = playerId and exports['qb-core']:GetPlayer(playerId)
	local oldMan = isOldMan or false
	if Patient and Player then
		-- helper must actually be next to the patient (own revive via firstaid is allowed)
		if playerId ~= src and #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(playerId))) > 15.0 then return end
		if Player.PlayerData.job.name == 'ems' or QBCore.Functions.HasItem(src, 'firstaid', 1) then
			if oldMan then
				if Player.RemoveMoney('cash', 5000, 'revived-player') then
					exports['qb-inventory']:RemoveItem(src, 'firstaid', 1, false, 'hospital:server:RevivePlayer')
					TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems['firstaid'], 'remove')
					TriggerClientEvent('hospital:client:Revive', Patient.PlayerData.source)
				else
					TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_enough_money'), 'error')
				end
			else
				exports['qb-inventory']:RemoveItem(src, 'firstaid', 1, false, 'hospital:server:RevivePlayer')
				TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems['firstaid'], 'remove')
				TriggerClientEvent('hospital:client:Revive', Patient.PlayerData.source)
			end
		else
			MySQL.insert('INSERT INTO bans (name, license, discord, ip, reason, expire, bannedby) VALUES (?, ?, ?, ?, ?, ?, ?)', {
				GetPlayerName(src),
				QBCore.Functions.GetIdentifier(src, 'license'),
				QBCore.Functions.GetIdentifier(src, 'discord'),
				QBCore.Functions.GetIdentifier(src, 'ip'),
				'Trying to revive theirselves or other players',
				2147483647,
				'qb-ambulancejob'
			})
			TriggerEvent('qb-log:server:CreateLog', 'ambulancejob', 'Player Banned', 'red', string.format('%s was banned by %s for %s', GetPlayerName(src), 'qb-ambulancejob', 'Trying to revive theirselves or other players'), true)
			DropPlayer(src, 'You were permanently banned by the server for: Exploiting')
		end
	end
end)

RegisterNetEvent('hospital:server:SendDoctorAlert', function(hospitalName)
	local src = source
	if type(hospitalName) ~= 'string' or #hospitalName > 60 then return end
	if not doctorCalled then
		doctorCalled = true
		local players = QBCore.Functions.GetQBPlayers()
		for _, v in pairs(players) do
			if v.PlayerData.job.name == 'ems' and v.PlayerData.job.onduty then
				TriggerClientEvent('QBCore:Notify', v.PlayerData.source, Lang:t('info.dr_needed', { hospital = hospitalName }), 'ems')
			end
		end
		SetTimeout(Config.DocCooldown * 60000, function()
			doctorCalled = false
		end)
	else
		TriggerClientEvent('QBCore:Notify', src, 'Doctor has already been notified', 'error')
	end
end)

RegisterNetEvent('hospital:server:UseFirstAid', function(targetId)
	local src = source
	targetId = tonumber(targetId)
	if not targetId then return end
	local Target = exports['qb-core']:GetPlayer(targetId)
	if Target then
		TriggerClientEvent('hospital:client:CanHelp', targetId, src)
	end
end)

RegisterNetEvent('hospital:server:CanHelp', function(helperId, canHelp)
	local src = source
	helperId = tonumber(helperId)
	if not helperId or not GetPlayerName(helperId) then return end
	if canHelp then
		TriggerClientEvent('hospital:client:HelpPerson', helperId, src)
	else
		TriggerClientEvent('QBCore:Notify', helperId, Lang:t('error.cant_help'), 'error')
	end
end)

RegisterNetEvent('hospital:server:removeBandage', function()
	local Player = exports['qb-core']:GetPlayer(source)
	if not Player then return end
	exports['qb-inventory']:RemoveItem(source, 'bandage', 1, false, 'hospital:server:removeBandage')
end)

RegisterNetEvent('hospital:server:removeIfaks', function()
	local Player = exports['qb-core']:GetPlayer(source)
	if not Player then return end
	exports['qb-inventory']:RemoveItem(source, 'ifaks', 1, false, 'hospital:server:removeIfaks')
end)

RegisterNetEvent('hospital:server:removePainkillers', function()
	local Player = exports['qb-core']:GetPlayer(source)
	if not Player then return end
	exports['qb-inventory']:RemoveItem(source, 'painkillers', 1, false, 'hospital:server:removePainkillers')
end)

local lastHungerReset = {}
RegisterNetEvent('hospital:server:resetHungerThirst', function()
	local Player = exports['qb-core']:GetPlayer(source)

	if not Player then return end

	-- cooldown: stops a client from spamming this as a free food/water refill
	local nowMs = GetGameTimer()
	if lastHungerReset[source] and nowMs - lastHungerReset[source] < 30000 then return end
	lastHungerReset[source] = nowMs

	Player.SetMetaData('hunger', 100)
	Player.SetMetaData('thirst', 100)

	TriggerClientEvent('hud:client:UpdateNeeds', source, 100, 100)
end)

RegisterNetEvent('qb-ambulancejob:server:stash', function()
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if not Player then return end
	local citizenId = Player.PlayerData.citizenid
	local stashName = 'ambulancestash_' .. citizenId
	exports['qb-inventory']:OpenInventory(src, stashName)
end)

-- Callbacks

QBCore.Functions.CreateCallback('hospital:GetDoctors', function(_, cb)
	local amount = 0
	local players = QBCore.Functions.GetQBPlayers()
	for _, v in pairs(players) do
		if v.PlayerData.job.name == 'ems' and v.PlayerData.job.onduty then
			amount = amount + 1
		end
	end
	cb(amount)
end)

QBCore.Functions.CreateCallback('hospital:GetPlayerStatus', function(_, cb, playerId)
	local Player = exports['qb-core']:GetPlayer(playerId)
	local injuries = {}
	injuries['WEAPONWOUNDS'] = {}
	if Player then
		if PlayerInjuries[Player.PlayerData.source] then
			if (PlayerInjuries[Player.PlayerData.source].isBleeding > 0) then
				injuries['BLEED'] = PlayerInjuries[Player.PlayerData.source].isBleeding
			end
			for k, _ in pairs(PlayerInjuries[Player.PlayerData.source].limbs) do
				if PlayerInjuries[Player.PlayerData.source].limbs[k].isDamaged then
					injuries[k] = PlayerInjuries[Player.PlayerData.source].limbs[k]
				end
			end
		end
		if PlayerWeaponWounds[Player.PlayerData.source] then
			for k, v in pairs(PlayerWeaponWounds[Player.PlayerData.source]) do
				injuries['WEAPONWOUNDS'][k] = v
			end
		end
	end
	cb(injuries)
end)

QBCore.Functions.CreateCallback('hospital:GetPlayerBleeding', function(source, cb)
	local src = source
	if PlayerInjuries[src] and PlayerInjuries[src].isBleeding then
		cb(PlayerInjuries[src].isBleeding)
	else
		cb(nil)
	end
end)

-- Killcam (client/killcam.lua): the killer's character name and nothing else. Only answered for someone
-- who just went down, about an online player close to them, once per 10 s, so it cannot be used to look people up.
local killerInfoAsked = {}
QBCore.Functions.CreateCallback('qb-ambulancejob:server:getKillerInfo', function(source, cb, killerId)
	local src = source
	local now = GetGameTimer()
	if killerInfoAsked[src] and now - killerInfoAsked[src] < 10000 then return cb(nil) end
	killerInfoAsked[src] = now
	if not (Config.Killcam and Config.Killcam.Enabled and Config.Killcam.ShowName) then return cb(nil) end
	if type(killerId) ~= 'number' or killerId ~= math.floor(killerId) or killerId <= 0 or killerId == src then return cb(nil) end
	local Player = exports['qb-core']:GetPlayer(src)
	local Killer = exports['qb-core']:GetPlayer(killerId)
	if not Player or not Killer then return cb(nil) end
	local ped, killerPed = GetPlayerPed(src), GetPlayerPed(killerId)
	if not ped or ped == 0 or not killerPed or killerPed == 0 then return cb(nil) end
	-- the client asks ~0.4 s after dying, before laststand revives the ped (1 s+), so its health is still ~0 here
	if GetEntityHealth(ped) >= 130 then return cb(nil) end
	local maxDist = (tonumber(Config.Killcam.MaxDistance) or 250.0) + 50.0
	if #(GetEntityCoords(ped) - GetEntityCoords(killerPed)) > maxDist then return cb(nil) end
	local charinfo = Killer.PlayerData.charinfo
	if type(charinfo) ~= 'table' or type(charinfo.firstname) ~= 'string' then return cb(nil) end
	cb({ name = (charinfo.firstname .. ' ' .. tostring(charinfo.lastname or '')):sub(1, 64) })
end)

AddEventHandler('playerDropped', function() killerInfoAsked[source] = nil end)

-- Commands

QBCore.Commands.Add('911e', Lang:t('info.ems_report'), { { name = 'message', help = Lang:t('info.message_sent') } }, false, function(source, args)
	local src = source
	local message
	if args[1] then message = table.concat(args, ' ') else message = Lang:t('info.civ_call') end
	local ped = GetPlayerPed(src)
	local coords = GetEntityCoords(ped)
	local players = QBCore.Functions.GetQBPlayers()
	for _, v in pairs(players) do
		if v.PlayerData.job.name == 'ems' and v.PlayerData.job.onduty then
			TriggerClientEvent('hospital:client:ambulanceAlert', v.PlayerData.source, coords, message)
		end
	end
end)

QBCore.Commands.Add('status', Lang:t('info.check_health'), {}, false, function(source, _)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player.PlayerData.job.name == 'ems' then
		TriggerClientEvent('hospital:client:CheckStatus', src)
	else
		TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_ems'), 'error')
	end
end)

QBCore.Commands.Add('heal', Lang:t('info.heal_player'), {}, false, function(source, _)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player.PlayerData.job.name == 'ems' then
		TriggerClientEvent('hospital:client:TreatWounds', src)
	else
		TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_ems'), 'error')
	end
end)

QBCore.Commands.Add('revivep', Lang:t('info.revive_player'), {}, false, function(source, _)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player.PlayerData.job.name == 'ems' then
		TriggerClientEvent('hospital:client:RevivePlayer', src)
	else
		TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_ems'), 'error')
	end
end)

QBCore.Commands.Add('revive', Lang:t('info.revive_player_a'), { { name = 'id', help = Lang:t('info.player_id') } }, false, function(source, args)
	local src = source
	if args[1] then
		local Player = exports['qb-core']:GetPlayer(tonumber(args[1]))
		if Player then
			TriggerClientEvent('hospital:client:Revive', Player.PlayerData.source)
		else
			TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_online'), 'error')
		end
	else
		TriggerClientEvent('hospital:client:Revive', src)
	end
end, 'admin')

QBCore.Commands.Add('setpain', Lang:t('info.pain_level'), { { name = 'id', help = Lang:t('info.player_id') } }, false, function(source, args)
	local src = source
	if args[1] then
		local Player = exports['qb-core']:GetPlayer(tonumber(args[1]))
		if Player then
			TriggerClientEvent('hospital:client:SetPain', Player.PlayerData.source)
		else
			TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_online'), 'error')
		end
	else
		TriggerClientEvent('hospital:client:SetPain', src)
	end
end, 'admin')

QBCore.Commands.Add('kill', Lang:t('info.kill'), { { name = 'id', help = Lang:t('info.player_id') } }, false, function(source, args)
	local src = source
	if args[1] then
		local Player = exports['qb-core']:GetPlayer(tonumber(args[1]))
		if Player then
			TriggerClientEvent('hospital:client:KillPlayer', Player.PlayerData.source)
		else
			TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_online'), 'error')
		end
	else
		TriggerClientEvent('hospital:client:KillPlayer', src)
	end
end, 'admin')

QBCore.Commands.Add('aheal', Lang:t('info.heal_player_a'), { { name = 'id', help = Lang:t('info.player_id') } }, false, function(source, args)
	local src = source
	if args[1] then
		local Player = exports['qb-core']:GetPlayer(tonumber(args[1]))
		if Player then
			TriggerClientEvent('hospital:client:adminHeal', Player.PlayerData.source)
		else
			TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_online'), 'error')
		end
	else
		TriggerClientEvent('hospital:client:adminHeal', src)
	end
end, 'admin')

-- Items

QBCore.Functions.CreateUseableItem('ifaks', function(source, item)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player and Player.GetItemByName(item.name) ~= nil then
		TriggerClientEvent('hospital:client:UseIfaks', src)
	end
end)

QBCore.Functions.CreateUseableItem('bandage', function(source, item)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player and Player.GetItemByName(item.name) ~= nil then
		TriggerClientEvent('hospital:client:UseBandage', src)
	end
end)

QBCore.Functions.CreateUseableItem('painkillers', function(source, item)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player and Player.GetItemByName(item.name) ~= nil then
		TriggerClientEvent('hospital:client:UsePainkillers', src)
	end
end)

QBCore.Functions.CreateUseableItem('firstaid', function(source, item)
	local src = source
	local Player = exports['qb-core']:GetPlayer(src)
	if Player and Player.GetItemByName(item.name) ~= nil then
		TriggerClientEvent('hospital:client:UseFirstAid', src)
	end
end)

exports('GetDoctorCount', function() return doctorCount end)
