local QBCore = exports['qb-core']:GetCoreObject()

local Cams = {}            -- [id] = { id, label, limit, x, y, z }
local lastSample = {}      -- [src] = GetGameTimer()
local plateCd = {}         -- ["PLATE:camId"] = os.time()

local MULT = (Config.Unit == 'kph') and 3.6 or 2.236936

-- ---------------------------------------------------------------- DB
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_speedcam_cams (
        id INT AUTO_INCREMENT PRIMARY KEY,
        label VARCHAR(60) NOT NULL,
        speed_limit INT NOT NULL,
        x DOUBLE NOT NULL, y DOUBLE NOT NULL, z DOUBLE NOT NULL
    )]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS vbrp_speedcam_hits (
        id INT AUTO_INCREMENT PRIMARY KEY,
        plate VARCHAR(16) NOT NULL,
        citizenid VARCHAR(50) NULL,
        charged_name VARCHAR(100) NULL,
        driver_name VARCHAR(100) NULL,
        cam_id INT NOT NULL,
        cam_label VARCHAR(60) NULL,
        cx DOUBLE NULL, cy DOUBLE NULL,
        speed INT NOT NULL,
        speed_limit INT NOT NULL,
        fine INT NOT NULL,
        status VARCHAR(12) NOT NULL DEFAULT 'paid',
        created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        INDEX (created), INDEX (plate)
    )]])
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_speedcam_cams', {}) or 0
    if count == 0 then
        for _, c in ipairs(Config.SeedCameras) do
            MySQL.insert.await('INSERT INTO vbrp_speedcam_cams (label, speed_limit, x, y, z) VALUES (?, ?, ?, ?, ?)',
                { c.label, c.limit, c.x, c.y, c.z })
        end
    end
    local rows = MySQL.query.await('SELECT id, label, speed_limit, x, y, z FROM vbrp_speedcam_cams', {}) or {}
    for _, r in ipairs(rows) do
        Cams[r.id] = { id = r.id, label = r.label, limit = r.speed_limit, x = r.x + 0.0, y = r.y + 0.0, z = r.z + 0.0 }
    end
    TriggerClientEvent('vbrp-speedcams:client:sync', -1, Cams, Config.Unit)
end)

local function syncAll() TriggerClientEvent('vbrp-speedcams:client:sync', -1, Cams, Config.Unit) end

RegisterNetEvent('vbrp-speedcams:server:requestCams', function()
    TriggerClientEvent('vbrp-speedcams:client:sync', source, Cams, Config.Unit)
end)

-- ---------------------------------------------------------------- helpers
local function fullName(P)
    local ci = P.PlayerData.charinfo
    return (ci.firstname or '') .. ' ' .. (ci.lastname or '')
end

local function tierFine(over)
    for _, t in ipairs(Config.Tiers) do
        if over <= t.maxOver then return t.fine end
    end
    return Config.Tiers[#Config.Tiers].fine
end

local function logFine(msg)
    print('[vbrp-speedcams] ' .. msg)
    pcall(function()
        TriggerEvent('qb-log:server:CreateLog', 'speedcam', 'Speed camera', 'orange', msg)
    end)
end

local function findOnline(citizenid)
    local P = QBCore.Functions.GetPlayerByCitizenId(citizenid)
    return P
end

-- Bank, then cash, then payable invoice (same pathway as qb-policejob citation.lua).
-- returns 'paid' | 'billed' | nil
local function billFine(Target, amount, reason)
    if Target.Functions.RemoveMoney('bank', amount, 'speedcam') or Target.Functions.RemoveMoney('cash', amount, 'speedcam') then
        pcall(function()
            exports['qb-management']:ApplyLedgerTransaction('job', Config.PoliceSociety, 'checking', amount, 'deposit', reason, Target.PlayerData.citizenid)
        end)
        return 'paid'
    end
    local ok = false
    if GetResourceState('qb-phone') == 'started' then
        ok = pcall(function()
            exports['qb-phone']:CreateBill(Target.PlayerData.citizenid, { senderName = 'Speed camera', amount = amount, reason = reason, society = Config.PoliceSociety })
        end)
    else
        ok = pcall(function()
            MySQL.insert.await('INSERT INTO phone_invoices (citizenid, amount, society, sender, sendercitizenid) VALUES (?, ?, ?, ?, ?)',
                { Target.PlayerData.citizenid, amount, Config.PoliceSociety, 'Speed camera', 'SPEEDCAM' })
        end)
    end
    return ok and 'billed' or nil
end

-- ---------------------------------------------------------------- sample
RegisterNetEvent('vbrp-speedcams:server:sample', function(camId, class, siren)
    local src = source
    local now = GetGameTimer()
    if lastSample[src] and now - lastSample[src] < Config.SampleCooldownMs then return end
    lastSample[src] = now

    local cam = Cams[tonumber(camId) or -1]
    if not cam then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    if not veh or veh == 0 then return end
    if GetPedInVehicleSeat(veh, -1) ~= ped then return end

    local vc = GetEntityCoords(veh)
    local dx, dy = vc.x - cam.x, vc.y - cam.y
    if math.sqrt(dx * dx + dy * dy) > Config.ServerMaxDist then return end

    local speed = GetEntitySpeed(veh) * MULT
    local over = speed - cam.limit
    if over <= Config.Tolerance then return end

    -- emergency exemption: must really be an on-duty emergency job
    local job = Player.PlayerData.job
    if job and Config.ExemptJobTypes[job.type] and job.onduty then
        if not Config.ExemptRequireSirenOrClass18 or class == 18 or siren == true then return end
    end

    local plate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', ''):upper()
    if plate == '' then return end
    local key = plate .. ':' .. cam.id
    local t = os.time()
    if plateCd[key] and t - plateCd[key] < Config.PlateCooldown then return end
    plateCd[key] = t

    -- who pays: online registered owner, otherwise the driver
    local Target = Player
    local owner = MySQL.single.await('SELECT citizenid FROM player_vehicles WHERE plate = ? LIMIT 1', { plate })
    if owner and owner.citizenid and owner.citizenid ~= Player.PlayerData.citizenid and Config.FineOwnerIfOnline then
        local OP = findOnline(owner.citizenid)
        if OP then Target = OP end
    end

    local shown = math.floor(speed + 0.5)
    local fine = tierFine(over)
    local reason = ('Speeding: %d in a %d (%s)'):format(shown, cam.limit, cam.label)
    local status = billFine(Target, fine, reason)
    if not status then
        logFine(('FAILED to bill %s plate %s (%s)'):format(Target.PlayerData.citizenid, plate, reason))
        return
    end

    local driverName = fullName(Player)
    local chargedName = fullName(Target)
    MySQL.insert('INSERT INTO vbrp_speedcam_hits (plate, citizenid, charged_name, driver_name, cam_id, cam_label, cx, cy, speed, speed_limit, fine, status) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)',
        { plate, Target.PlayerData.citizenid, chargedName, driverName, cam.id, cam.label, cam.x, cam.y, shown, cam.limit, fine, status })

    if Config.IssueMdtReport then
        pcall(function()
            local title = ('Speed Camera - %d in %d'):format(shown, cam.limit)
            local text = ('Automated speed camera (%s): plate %s, driver %s, %d in a %d %s. Fine $%d (%s).'):format(cam.label, plate, driverName, shown, cam.limit, Config.Unit, fine, status)
            local rid = MySQL.insert.await('INSERT INTO mdt_reports (title, type, contentplaintext, author, authorplaintext) VALUES (?, ?, ?, ?, ?)',
                { title, 'Traffic Report', text, 'SPEEDCAM', 'Speed Camera' })
            if rid then
                MySQL.insert('INSERT INTO mdt_reports_charges (reportid, citizenid, charge, count, fine) VALUES (?, ?, ?, ?, ?)',
                    { rid, Target.PlayerData.citizenid, 'Speeding (camera)', 1, fine })
            end
        end)
    end

    logFine(('%s fined $%d (%s) plate %s driver %s: %s'):format(chargedName, fine, status, plate, driverName, reason))

    TriggerClientEvent('vbrp-speedcams:client:flash', src, shown, cam.limit, Config.Unit)
    if Target ~= Player then
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, ('Speed camera fine on your vehicle %s: $%d'):format(plate, fine), 'error', 8000)
    end
    TriggerClientEvent('QBCore:Notify', src, ('Fine $%d'):format(fine), 'error', 6000)
end)

AddEventHandler('playerDropped', function() lastSample[source] = nil end)

-- ---------------------------------------------------------------- police review / waive
local function isPolice(P)
    return P and P.PlayerData.job.type == Config.PoliceJobType and P.PlayerData.job.onduty
end

local function canWaive(P)
    local j = P.PlayerData.job
    return (j.grade and (tonumber(j.grade.level) or 0) >= Config.WaiveMinGrade) or (j.isboss == true)
end

lib.callback.register('vbrp-speedcams:server:getHits', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not isPolice(P) then return nil end
    local pc = GetEntityCoords(GetPlayerPed(src))
    local rows = MySQL.query.await('SELECT id, plate, charged_name, driver_name, cam_label, cx, cy, speed, speed_limit, fine, status, DATE_FORMAT(created, "%d/%m %H:%i") AS ts FROM vbrp_speedcam_hits ORDER BY id DESC LIMIT 300', {}) or {}
    local out = {}
    for _, r in ipairs(rows) do
        local dx, dy = (r.cx or 0) - pc.x, (r.cy or 0) - pc.y
        if math.sqrt(dx * dx + dy * dy) <= Config.ReviewRadius then
            out[#out + 1] = r
            if #out >= Config.ReviewLimit then break end
        end
    end
    return { hits = out, canWaive = canWaive(P), unit = Config.Unit }
end)

lib.callback.register('vbrp-speedcams:server:waive', function(src, hitId)
    local P = QBCore.Functions.GetPlayer(src)
    if not isPolice(P) or not canWaive(P) then return false, 'Supervisor grade required' end
    hitId = tonumber(hitId)
    if not hitId then return false, 'Invalid' end
    local h = MySQL.single.await('SELECT * FROM vbrp_speedcam_hits WHERE id = ?', { hitId })
    if not h then return false, 'Not found' end
    if h.status == 'waived' then return false, 'Already waived' end

    local TP = h.citizenid and findOnline(h.citizenid)
    if h.status == 'paid' then
        if TP then
            TP.Functions.AddMoney('bank', h.fine, 'speedcam-waived')
        else
            -- offline: refund straight into the stored bank balance
            local row = MySQL.single.await('SELECT money FROM players WHERE citizenid = ?', { h.citizenid })
            if row then
                local money = json.decode(row.money) or {}
                money.bank = (money.bank or 0) + h.fine
                MySQL.update.await('UPDATE players SET money = ? WHERE citizenid = ?', { json.encode(money), h.citizenid })
            end
        end
        pcall(function()
            exports['qb-management']:ApplyLedgerTransaction('job', Config.PoliceSociety, 'checking', -h.fine, 'withdraw', 'Speed camera fine waived #' .. h.id, P.PlayerData.citizenid)
        end)
    else
        -- unpaid invoice: remove one matching invoice
        pcall(function()
            MySQL.update.await("DELETE FROM phone_invoices WHERE citizenid = ? AND amount = ? AND sender = 'Speed camera' LIMIT 1", { h.citizenid, h.fine })
        end)
    end
    MySQL.update.await("UPDATE vbrp_speedcam_hits SET status = 'waived' WHERE id = ?", { hitId })
    logFine(('Fine #%d ($%d, plate %s) WAIVED by %s'):format(h.id, h.fine, h.plate, fullName(P)))
    if TP then TriggerClientEvent('QBCore:Notify', TP.PlayerData.source, 'A speed camera fine was waived', 'success', 6000) end
    return true
end)

QBCore.Commands.Add('speedhits', 'Review recent speed camera hits near you (police)', {}, false, function(src)
    TriggerClientEvent('vbrp-speedcams:client:openHits', src)
end)

-- ---------------------------------------------------------------- staff
local function listForClient()
    local t = {}
    for _, c in pairs(Cams) do t[#t + 1] = c end
    table.sort(t, function(a, b) return a.id < b.id end)
    return t
end

QBCore.Commands.Add('speedcam', 'Admin: speedcam add <limit> [label] | list | remove <id>', {
    { name = 'action', help = 'add / list / remove' },
    { name = 'arg', help = 'limit or id' },
}, false, function(src, args)
    if not QBCore.Functions.HasPermission(src, Config.AdminPermission) then return end
    local action = (args[1] or ''):lower()
    if action == 'add' then
        local limit = tonumber(args[2])
        if not limit or limit < 20 or limit > 200 then
            return TriggerClientEvent('QBCore:Notify', src, 'Usage: /speedcam add <limit 20-200> [label]', 'error')
        end
        local label = {}
        for i = 3, #args do label[#label + 1] = args[i] end
        label = #label > 0 and table.concat(label, ' '):sub(1, 60) or ('Camera ' .. os.time() % 100000)
        local c = GetEntityCoords(GetPlayerPed(src))
        local id = MySQL.insert.await('INSERT INTO vbrp_speedcam_cams (label, speed_limit, x, y, z) VALUES (?,?,?,?,?)', { label, limit, c.x, c.y, c.z })
        Cams[id] = { id = id, label = label, limit = limit, x = c.x + 0.0, y = c.y + 0.0, z = c.z + 0.0 }
        syncAll()
        logFine(('Camera #%d "%s" (%d) added by %s'):format(id, label, limit, GetPlayerName(src)))
        TriggerClientEvent('QBCore:Notify', src, ('Camera #%d added'):format(id), 'success')
    elseif action == 'remove' then
        local id = tonumber(args[2])
        if not id or not Cams[id] then return TriggerClientEvent('QBCore:Notify', src, 'No such camera', 'error') end
        MySQL.update.await('DELETE FROM vbrp_speedcam_cams WHERE id = ?', { id })
        Cams[id] = nil
        syncAll()
        logFine(('Camera #%d removed by %s'):format(id, GetPlayerName(src)))
        TriggerClientEvent('QBCore:Notify', src, ('Camera #%d removed'):format(id), 'success')
    elseif action == 'list' then
        TriggerClientEvent('vbrp-speedcams:client:adminList', src, listForClient())
    else
        TriggerClientEvent('QBCore:Notify', src, 'Usage: /speedcam add <limit> [label] | list | remove <id>', 'error')
    end
end, Config.AdminPermission)

RegisterNetEvent('vbrp-speedcams:server:adminRemove', function(id)
    local src = source
    if not QBCore.Functions.HasPermission(src, Config.AdminPermission) then return end
    id = tonumber(id)
    if not id or not Cams[id] then return end
    MySQL.update.await('DELETE FROM vbrp_speedcam_cams WHERE id = ?', { id })
    Cams[id] = nil
    syncAll()
    logFine(('Camera #%d removed by %s'):format(id, GetPlayerName(src)))
end)
