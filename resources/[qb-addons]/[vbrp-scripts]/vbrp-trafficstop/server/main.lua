local QBCore = exports['qb-core']:GetCoreObject()
local stops = {}      -- [officerSrc] = { netId, plate, driverSrc, driverCid, started }
local lastOutcome = {}

MySQL.ready(function()
    MySQL.query([[CREATE TABLE IF NOT EXISTS vbrp_trafficstops (
        id INT AUTO_INCREMENT PRIMARY KEY,
        officer_cid VARCHAR(50) NOT NULL,
        officer_name VARCHAR(100) NOT NULL,
        plate VARCHAR(16) NOT NULL,
        driver_cid VARCHAR(50) NULL,
        driver_name VARCHAR(100) NULL,
        outcome VARCHAR(20) NOT NULL,
        detail VARCHAR(255) NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        KEY idx_plate (plate), KEY idx_officer (officer_cid)
    )]])
end)

local function isOnDutyLeo(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P or P.PlayerData.job.type ~= 'leo' or not P.PlayerData.job.onduty then return nil end
    return P
end

local function trim(s) return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

local function findDriver(veh)
    local ped = GetPedInVehicleSeat(veh, -1)
    if ped == 0 then return nil, false end
    for _, id in ipairs(GetPlayers()) do
        if GetPlayerPed(id) == ped then return tonumber(id), true end
    end
    return nil, true -- NPC driver
end

local function offences()
    local classes = {}
    for _, c in ipairs(Config.CitationClasses) do classes[#classes + 1] = c end
    local out = {}
    local ok, rows = pcall(function()
        return MySQL.query.await('SELECT code, label, charge_class, fine FROM mdt_penal_codes ORDER BY label ASC', {})
    end)
    for _, r in ipairs(ok and rows or {}) do
        local f = tonumber(r.fine) or 0
        local classOk = false
        for _, c in ipairs(classes) do if tostring(r.charge_class):lower() == c then classOk = true end end
        if classOk and f >= Config.FineMin and f <= Config.FineMax then
            out[#out + 1] = { code = r.code, label = r.label, fine = f }
        end
    end
    return out
end

local function logStop(officer, plate, driverCid, driverName, outcome, detail)
    MySQL.insert('INSERT INTO vbrp_trafficstops (officer_cid, officer_name, plate, driver_cid, driver_name, outcome, detail) VALUES (?,?,?,?,?,?,?)', {
        officer.PlayerData.citizenid,
        officer.PlayerData.charinfo.firstname .. ' ' .. officer.PlayerData.charinfo.lastname,
        plate, driverCid, driverName, outcome, detail and detail:sub(1, 250) or nil,
    })
end

-- Begin a stop: validates the officer and returns the driver/vehicle/plate data.
QBCore.Functions.CreateCallback('vbrp-trafficstop:begin', function(src, cb, netId)
    local P = isOnDutyLeo(src)
    if not P then return cb({ error = 'On-duty police only.' }) end
    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return cb({ error = 'Vehicle not found.' }) end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > Config.MaxOfficerDistance then
        return cb({ error = 'You are too far from the vehicle.' })
    end
    local plate = trim(GetVehicleNumberPlateText(veh)):upper()
    local dSrc, hasDriver = findDriver(veh)
    if not hasDriver then return cb({ error = 'Nobody is driving this vehicle.' }) end
    local D = dSrc and QBCore.Functions.GetPlayer(dSrc) or nil
    if dSrc and dSrc == src then return cb({ error = 'You cannot stop yourself.' }) end

    local data = { plate = plate, npc = D == nil, model = GetEntityModel(veh) }
    local driverCid, driverName
    if D then
        local ci, md = D.PlayerData.charinfo, D.PlayerData.metadata or {}
        driverCid, driverName = D.PlayerData.citizenid, ci.firstname .. ' ' .. ci.lastname
        local lic = md.licences or md.licenses or {}
        data.driver = { name = driverName, dob = ci.birthdate, gender = (ci.gender == 1 and 'Female' or 'Male'), cid = driverCid }
        data.licences = {
            { label = 'Driver licence', valid = lic.driver == true },
            { label = 'Weapon licence', valid = lic.weapon == true },
            { label = 'Business licence', valid = lic.business == true },
        }
        local answers = {}
        for _, q in ipairs(Config.Questions) do
            local a
            if q.id == 'name' then a = driverName
            elseif q.id == 'dob' then a = tostring(ci.birthdate or 'unknown')
            elseif q.id == 'phone' then a = tostring(ci.phone or 'none on file')
            elseif q.id == 'nat' then a = tostring(ci.nationality or 'unknown')
            elseif q.id == 'owner' then a = nil
            else a = q.scripted end
            answers[#answers + 1] = { q = q.q, a = a or '', id = q.id }
        end
        data.questions = answers
    else
        data.driver = { name = 'Unidentified (NPC driver)', dob = 'unknown', gender = '', cid = nil }
        data.licences = {}
        data.questions = {}
        for _, q in ipairs(Config.Questions) do data.questions[#data.questions + 1] = { q = q.q, a = 'Driver mumbles an answer (roleplay it).', id = q.id } end
    end

    -- plate lookup
    local pv
    pcall(function()
        pv = MySQL.single.await('SELECT citizenid, state, mdt_vehicle_stolen AS stolen, mdt_vehicle_boloactive AS bolo FROM player_vehicles WHERE plate = ?', { plate })
    end)
    if not pv then pcall(function() pv = MySQL.single.await('SELECT citizenid, state FROM player_vehicles WHERE plate = ?', { plate }) end) end
    local plateInfo = { registered = pv ~= nil, owner = 'Not registered', stolen = false, bolo = false, insured = pv ~= nil }
    if pv then
        local o = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ?', { pv.citizenid })
        local ci = o and json.decode(o.charinfo) or nil
        plateInfo.owner = ci and (ci.firstname .. ' ' .. ci.lastname) or pv.citizenid
        plateInfo.stolen = pv.stolen == 1 or pv.stolen == true
        plateInfo.ownerIsDriver = driverCid ~= nil and pv.citizenid == driverCid
    end
    local okb, bolo = pcall(function() return MySQL.scalar.await("SELECT COUNT(*) FROM mdt_bolos WHERE status = 'active' AND type = 'vehicle' AND UPPER(subject_id) = ?", { plate }) end)
    if okb and (tonumber(bolo) or 0) > 0 then plateInfo.bolo = true end
    if driverCid then
        local okp, pb = pcall(function() return MySQL.scalar.await("SELECT COUNT(*) FROM mdt_bolos WHERE status = 'active' AND type = 'person' AND subject_id = ?", { driverCid }) end)
        data.driverBolo = okp and (tonumber(pb) or 0) > 0
    end
    data.plateInfo = plateInfo
    for _, q in ipairs(data.questions) do
        if q.id == 'owner' then q.a = pv and (plateInfo.ownerIsDriver and 'Yes, registered to them.' or 'No, registered to ' .. plateInfo.owner .. '.') or 'Unregistered vehicle.' end
    end

    data.offences = offences()
    data.maxCitations = Config.MaxCitationsPerStop
    data.impoundPrice = Config.ImpoundPrice
    stops[src] = { netId = netId, plate = plate, driverSrc = dSrc, driverCid = driverCid, driverName = driverName, started = os.time() }

    if D then TriggerClientEvent('QBCore:Notify', dSrc, 'Police have signalled you to pull over. Stop your vehicle and stay inside.', 'primary', 8000) end
    cb(data)
end)

-- Citation preflight: the officer's client then calls the existing qb-policejob issueCitation callback.
QBCore.Functions.CreateCallback('vbrp-trafficstop:authCitation', function(src, cb, codes)
    local P = isOnDutyLeo(src)
    local s = stops[src]
    if not P or not s or type(codes) ~= 'table' or #codes == 0 or #codes > Config.MaxCitationsPerStop then return cb({ ok = false }) end
    local veh = NetworkGetEntityFromNetworkId(tonumber(s.netId) or 0)
    if not s.driverSrc or not DoesEntityExist(veh) or #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > Config.MaxOfficerDistance then return cb({ ok = false }) end
    local allowed = {}
    for _, o in ipairs(offences()) do allowed[o.code] = o end
    local list, total = {}, 0
    for _, c in ipairs(codes) do
        local o = allowed[c]
        if not o then return cb({ ok = false }) end
        list[#list + 1] = o.code
        total = total + o.fine
    end
    s.pendingCitations = { codes = list, total = total }
    cb({ ok = true, targetServerId = s.driverSrc, codes = list, total = total })
end)

RegisterNetEvent('vbrp-trafficstop:finish', function(outcome, detail)
    local src = source
    local P = isOnDutyLeo(src)
    local s = stops[src]
    if not P or not s then return end
    if outcome ~= 'warning' and outcome ~= 'citation' and outcome ~= 'impound' and outcome ~= 'arrest' and outcome ~= 'release' then return end
    local veh = NetworkGetEntityFromNetworkId(tonumber(s.netId) or 0)
    if DoesEntityExist(veh) and #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > Config.MaxOfficerDistance then return end
    if outcome == 'citation' and not s.pendingCitations then return end
    local text = trim(detail):sub(1, 180)
    if outcome == 'citation' then text = ('%d offence(s), $%d total. %s'):format(#s.pendingCitations.codes, s.pendingCitations.total, text) end
    logStop(P, s.plate, s.driverCid, s.driverName, outcome, text)
    if s.driverSrc and QBCore.Functions.GetPlayer(s.driverSrc) then
        local msgs = {
            warning = 'The officer gave you a verbal warning and let you go.',
            citation = 'You were issued a traffic citation. Check your phone for the bill.',
            impound = 'The officer requested your vehicle be impounded.',
            arrest = 'You are being detained by police.',
            release = 'The officer ended the stop. You are free to go.',
        }
        TriggerClientEvent('QBCore:Notify', s.driverSrc, msgs[outcome], outcome == 'release' and 'success' or 'error', 9000)
    end
    stops[src] = nil
end)

RegisterNetEvent('vbrp-trafficstop:cancel', function()
    stops[source] = nil
end)

RegisterNetEvent('vbrp-trafficstop:fled', function()
    local src = source
    local P = isOnDutyLeo(src)
    local s = stops[src]
    if not P or not s then return end
    logStop(P, s.plate, s.driverCid, s.driverName, 'fled', 'Vehicle left the stop')
    TriggerClientEvent('QBCore:Notify', src, ('Vehicle %s is FLEEING the traffic stop!'):format(s.plate), 'error', 10000)
    if s.driverSrc then TriggerClientEvent('QBCore:Notify', s.driverSrc, 'You fled a police traffic stop. Police have been informed.', 'error', 8000) end
    stops[src] = nil
end)

QBCore.Functions.CreateCallback('vbrp-trafficstop:log', function(src, cb)
    local P = isOnDutyLeo(src)
    if not P then return cb({}) end
    local job = P.PlayerData.job
    local sup = job.isboss or (tonumber(job.grade and job.grade.level) or 0) >= Config.SupervisorMinGrade
    local rows
    if sup then
        rows = MySQL.query.await('SELECT id, officer_name, plate, driver_name, outcome, detail, UNIX_TIMESTAMP(created_at) AS t FROM vbrp_trafficstops ORDER BY id DESC LIMIT ?', { Config.LogLimit })
    else
        rows = MySQL.query.await('SELECT id, officer_name, plate, driver_name, outcome, detail, UNIX_TIMESTAMP(created_at) AS t FROM vbrp_trafficstops WHERE officer_cid = ? ORDER BY id DESC LIMIT ?', { P.PlayerData.citizenid, Config.LogLimit })
    end
    cb({ rows = rows or {}, supervisor = sup and true or false })
end)

AddEventHandler('playerDropped', function() stops[source] = nil end)
