-- VBRP: extra exports inside ox_target (loaded from fxmanifest). Scripts call exports.ox_target:AddBoxZone(...), AddTargetEntity, AddTargetModel,
-- RemoveZone, SpawnPed, AllowTargeting and so on, with the option format they already use. Nothing is drawn here: ox_target does all of it.

local ox = exports.ox_target
local qt = exports.qtarget -- ox_target `provide`s qtarget; its compat layer already converts qb-style zone/entity options

local function getPlayerData()
	local ok, pd = pcall(function() return exports['qb-core']:GetCoreObject().Functions.GetPlayerData() end)
	return ok and pd or nil
end

-- job/gang value (string, array or name->grade map) -> name->grade map; nil when it means "everyone"
local function groupMap(v, into)
	if v == nil or v == false then return into end
	into = into or {}
	if type(v) == 'string' then
		if v == 'all' then return nil end
		into[v] = into[v] or 0
	elseif type(v) == 'table' then
		for k, g in pairs(v) do
			if type(k) == 'number' then
				if g == 'all' then return nil end
				into[g] = into[g] or 0
			else
				if k == 'all' then return nil end
				into[k] = tonumber(g) or 0
			end
		end
	end
	return into
end

-- true when the player holds any of the listed items (string, array of names, or name -> count map)
local function hasAnyItem(list)
	local pd = getPlayerData()
	local items = pd and pd.items
	if not items then return false end
	local counts = {}
	for _, it in pairs(items) do
		if type(it) == 'table' and it.name then
			counts[it.name] = (counts[it.name] or 0) + (tonumber(it.amount) or 1)
		end
	end
	if type(list) == 'string' then return (counts[list] or 0) >= 1 end
	if type(list) ~= 'table' then return true end
	local any = false
	for k, v in pairs(list) do
		any = true
		local name, need = v, 1
		if type(k) ~= 'number' then name, need = k, math.max(1, tonumber(v) or 1) end
		if (counts[name] or 0) >= need then return true end
	end
	return not any
end

local function normalize(params)
	if type(params) ~= 'table' then return { options = {}, distance = 2.5 } end
	local list = params.options or {}
	local out = {}
	for k, v in pairs(list) do
		if type(v) == 'table' then
			local opt = {}
			for kk, vv in pairs(v) do opt[kk] = vv end
			local orig = v

			-- job + gang: ox groups hold both; merge into one name -> grade map ('all' = no restriction)
			if opt.job ~= nil or opt.gang ~= nil then
				local g
				if opt.job ~= nil then g = groupMap(opt.job, {}) end
				if g and opt.gang ~= nil then g = groupMap(opt.gang, g) end
				if opt.job == nil and opt.gang ~= nil then g = groupMap(opt.gang, {}) end
				if g and next(g) == nil then g = nil end
				opt.job = g
			end
			opt.gang = nil

			-- 'qbcommand' calls a QBCore command on the server, 'command' runs a console command
			if opt.type == 'qbcommand' and opt.event and not opt.action then
				local cmd = opt.event
				opt.action = function() TriggerServerEvent('QBCore:CallCommand', cmd, {}) end
				opt.event, opt.type = nil, nil
			end

			-- qb-target hands the whole option table (plus entity) to client/server events, so custom fields
			-- (e.g. shop = 'x') reach the handler. ox only sends its own data, so wrap those events.
			if opt.event and not opt.action and (opt.type == nil or opt.type == 'client' or opt.type == 'server') then
				local ev, isServer = opt.event, opt.type == 'server'
				opt.action = function(arg)
					local payload = {}
					for kk, vv in pairs(orig) do payload[kk] = vv end
					payload.entity = type(arg) == 'table' and arg.entity or arg
					if isServer then TriggerServerEvent(ev, payload) else TriggerEvent(ev, payload) end
				end
				opt.event, opt.type = nil, nil
			end

			-- the old format passes (entity, distance, data) to canInteract; ox passes (entity, distance, coords, name, bone)
			if type(opt.canInteract) == 'function' then
				local original = opt.canInteract
				opt.canInteract = function(entity, distance) return original(entity, distance, orig) end
			end

			-- item / required_item: ox only knows ox_inventory, so check qb-core player items here
			local items = opt.item or opt.required_item
			if items then
				local inner = opt.canInteract
				opt.canInteract = function(entity, distance, ...)
					if not hasAnyItem(items) then return false end
					if inner then return inner(entity, distance, ...) end
					return true
				end
			end
			opt.item, opt.required_item = nil, nil

			-- citizenid restriction
			if opt.citizenid then
				local ids = opt.citizenid
				local inner = opt.canInteract
				opt.canInteract = function(entity, distance, ...)
					local pd = getPlayerData()
					local cid = pd and pd.citizenid
					local ok = false
					if type(ids) == 'table' then
						for _, id in pairs(ids) do if id == cid then ok = true break end end
					else
						ok = ids == cid
					end
					if not ok then return false end
					if inner then return inner(entity, distance, ...) end
					return true
				end
				opt.citizenid = nil
			end

			out[#out + 1] = opt
		end
	end
	return { options = out, distance = params.distance or 2.5 }
end
-- ---------------------------------------------------------------- zones
local function AddBoxZone(name, center, length, width, options, targetoptions)
	return qt:AddBoxZone(name, center, length, width, options or {}, normalize(targetoptions))
end
local function AddCircleZone(name, center, radius, options, targetoptions)
	return qt:AddCircleZone(name, center, radius, options or {}, normalize(targetoptions))
end
local function AddPolyZone(name, points, options, targetoptions)
	options = options or {}
	if not options.minZ then options.minZ = -100 end
	if not options.maxZ then options.maxZ = 800 end
	return qt:AddPolyZone(name, points, options, normalize(targetoptions))
end
local function RemoveZone(name)
	return qt:RemoveZone(name)
end
local function AddEntityZone(_, entity, _, targetoptions)
	return qt:AddTargetEntity(entity, normalize(targetoptions))
end
local function AddComboZone()
	print('^3[ox_target] AddComboZone is not supported by ox_target, ignored^0')
end

exports('AddBoxZone', AddBoxZone)
exports('AddCircleZone', AddCircleZone)
exports('AddPolyZone', AddPolyZone)
exports('RemoveZone', RemoveZone)
exports('AddEntityZone', AddEntityZone)
exports('AddComboZone', AddComboZone)

-- ---------------------------------------------------------------- entities, models, bones
exports('AddTargetEntity', function(entities, params) return qt:AddTargetEntity(entities, normalize(params)) end)
exports('RemoveTargetEntity', function(entities, labels) return qt:RemoveTargetEntity(entities, labels) end)
exports('AddTargetModel', function(models, params) return qt:AddTargetModel(models, normalize(params)) end)
exports('RemoveTargetModel', function(models, labels) return qt:RemoveTargetModel(models, labels) end)
exports('AddTargetBone', function(bones, params) return qt:AddTargetBone(bones, normalize(params)) end)
exports('RemoveTargetBone', function(_, labels) ox:removeGlobalVehicle(labels) end)

-- ---------------------------------------------------------------- global types
exports('AddGlobalPed', function(params) return qt:Ped(normalize(params)) end)
exports('RemoveGlobalPed', function(labels) return qt:RemovePed(labels) end)
exports('AddGlobalVehicle', function(params) return qt:Vehicle(normalize(params)) end)
exports('RemoveGlobalVehicle', function(labels) return qt:RemoveVehicle(labels) end)
exports('AddGlobalObject', function(params) return qt:Object(normalize(params)) end)
exports('RemoveGlobalObject', function(labels) return qt:RemoveObject(labels) end)
exports('AddGlobalPlayer', function(params) return qt:Player(normalize(params)) end)
exports('RemoveGlobalPlayer', function(labels) return qt:RemovePlayer(labels) end)

-- ---------------------------------------------------------------- targeting on/off
local targetingAllowed = true
exports('AllowTargeting', function(state)
	targetingAllowed = state and true or false
	ox:disableTargeting(not targetingAllowed)
end)
exports('IsTargetActive', function() return false end)
exports('IsTargetSuccess', function() return false end)
exports('DisableTarget', function(state) ox:disableTargeting(state and true or false) end)
exports('EnableNUI', function() end)
exports('DisableNUI', function() end)
exports('LeftTarget', function() end)

-- ---------------------------------------------------------------- spawned peds (SpawnPed)
local pedDefs = {}
local pedsReady = false

local function applyPed(ped, v)
	if v.freeze then FreezeEntityPosition(ped, true) end
	if v.invincible then SetEntityInvincible(ped, true) end
	if v.blockevents then SetBlockingOfNonTemporaryEvents(ped, true) end

	if v.animDict and v.anim then
		RequestAnimDict(v.animDict)
		local t = GetGameTimer() + 5000
		while not HasAnimDictLoaded(v.animDict) and GetGameTimer() < t do Wait(0) end
		TaskPlayAnim(ped, v.animDict, v.anim, 8.0, 0, -1, v.flag or 1, 0, false, false, false)
	end

	if v.scenario then
		SetPedCanPlayAmbientAnims(ped, true)
		TaskStartScenarioInPlace(ped, v.scenario, 0, true)
	end

	if v.weapon then
		local hash = type(v.weapon.name) == 'string' and joaat(v.weapon.name) or v.weapon.name
		if hash and IsWeaponValid(hash) then
			SetCanPedEquipWeapon(ped, hash, true)
			GiveWeaponToPed(ped, hash, v.weapon.ammo or 0, v.weapon.hidden or false, true)
			SetPedCurrentWeaponVisible(ped, not v.weapon.hidden, true)
		end
	end

	if v.target then
		local params = normalize(v.target)
		if v.target.useModel then
			qt:AddTargetModel(v.model, params)
		else
			qt:AddTargetEntity(ped, params)
		end
	end

	if v.action then v.action(v) end
end

local function spawnOne(v)
	local model = type(v.model) == 'string' and joaat(v.model) or v.model
	if not IsModelInCdimage(model) then return 0 end
	RequestModel(model)
	local t = GetGameTimer() + 5000
	while not HasModelLoaded(model) and GetGameTimer() < t do Wait(0) end
	if not HasModelLoaded(model) then return 0 end
	local c = v.coords
	local z = v.minusOne and (c.z - 1.0) or c.z
	local w = 0.0
	if type(c) == 'vector4' or (type(c) == 'table' and c.w) then w = c.w end
	local ped = CreatePed(0, model, c.x, c.y, z, w, v.networked or false, true)
	SetModelAsNoLongerNeeded(model)
	applyPed(ped, v)
	return ped
end

local function spawnAll()
	for _, v in pairs(pedDefs) do
		if not v.currentpednumber or v.currentpednumber == 0 or not DoesEntityExist(v.currentpednumber) then
			v.currentpednumber = spawnOne(v)
		end
	end
	pedsReady = true
end

local function addPedDef(v)
	pedDefs[#pedDefs + 1] = v
	if pedsReady or v.spawnNow then
		CreateThread(function() v.currentpednumber = spawnOne(v) end)
	end
end

exports('SpawnPed', function(data)
	local key, value = next(data)
	if type(value) == 'table' and type(key) ~= 'string' then
		for _, v in pairs(data) do addPedDef(v) end
	else
		addPedDef(data)
	end
end)

local function deleteAll()
	for _, v in pairs(pedDefs) do
		if v.currentpednumber and v.currentpednumber ~= 0 then DeleteEntity(v.currentpednumber) end
		v.currentpednumber = 0
	end
	pedsReady = false
end

exports('DeletePeds', deleteAll)
exports('RemoveSpawnedPed', function(peds)
	if type(peds) == 'table' then
		for k, v in pairs(peds) do
			DeleteEntity(v)
			if pedDefs[k] then pedDefs[k].currentpednumber = 0 end
		end
	elseif type(peds) == 'number' then
		DeleteEntity(peds)
	end
end)
exports('GetPeds', function() return pedDefs end)
exports('UpdatePedsData', function(index, data) pedDefs[index] = data end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() CreateThread(spawnAll) end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', deleteAll)

AddEventHandler('onResourceStart', function(res)
	if res ~= GetCurrentResourceName() then return end
	if LocalPlayer.state.isLoggedIn then CreateThread(spawnAll) end
end)

AddEventHandler('onResourceStop', function(res)
	if res == GetCurrentResourceName() then deleteAll() end
end)
