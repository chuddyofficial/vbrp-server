local QBCore = exports['qb-core']:GetCoreObject()

-- Functions

local function GiveStarterItems(source)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)

    for k, v in pairs(QBCore.Shared.StarterItems) do
        local info = {}
        if v.item == "id_card" then
            info.citizenid = Player.PlayerData.citizenid
            info.firstname = Player.PlayerData.charinfo.firstname
            info.lastname = Player.PlayerData.charinfo.lastname
            info.birthdate = Player.PlayerData.charinfo.birthdate
            info.gender = Player.PlayerData.charinfo.gender
            info.nationality = Player.PlayerData.charinfo.nationality
            info.fingerprint = Player.PlayerData.metadata["fingerprint"]
        elseif v.item == "driver_license" then
            info.firstname = Player.PlayerData.charinfo.firstname
            info.lastname = Player.PlayerData.charinfo.lastname
            info.birthdate = Player.PlayerData.charinfo.birthdate
            info.type = "Class C Driver License"
        elseif v.item == "phone" then
            info.firstname = Player.PlayerData.charinfo.firstname
            info.lastname = Player.PlayerData.charinfo.lastname
            info.phone = Player.PlayerData.charinfo.phone
        end
        Player.Functions.AddItem(v.item, v.amount, false, info)
    end

    -- first meal: a water and a sandwich (Config.StarterFood)
    for _, food in ipairs(Config.StarterFood or {}) do
        Player.Functions.AddItem(food.item, food.amount)
    end
end

local function loadHouseData()
    local HouseGarages = {}
    local Houses = {}
    local result = MySQL.Sync.fetchAll('SELECT * FROM houselocations', {})
    if result[1] ~= nil then
        for k, v in pairs(result) do
            local owned = false
            if tonumber(v.owned) == 1 then
                owned = true
            end
            local garage = v.garage ~= nil and json.decode(v.garage) or {}
            Houses[v.name] = {
                coords = json.decode(v.coords),
                owned = v.owned,
                price = v.price,
                locked = true,
                adress = v.label, 
                tier = v.tier,
                garage = garage,
                decorations = {},
            }
            HouseGarages[v.name] = {
                label = v.label,
                takeVehicle = garage,
            }
        end
    end
    TriggerClientEvent("qb-garages:client:houseGarageConfig", -1, HouseGarages)
    TriggerClientEvent("qb-houses:client:setHouseConfig", -1, Houses)
end

-- Commands

QBCore.Commands.Add("logout", "Logout of Character (Admin Only)", {}, false, function(source)
    local src = source
    QBCore.Player.Logout(src)
    TriggerClientEvent('qb-multicharacter:client:chooseChar', src)
end, "admin")

QBCore.Commands.Add("closeNUI", "Close Multi NUI", {}, false, function(source)
    local src = source
    TriggerClientEvent('qb-multicharacter:client:closeNUI', src)
end)

-- Events

RegisterNetEvent('qb-multicharacter:server:disconnect', function()
    local src = source
    DropPlayer(src, "You have disconnected from QBCore")
end)

RegisterNetEvent('qb-multicharacter:server:loadUserData', function(cData)
    local src = source
    -- SECURITY: bad payload / already in a character -> ignore (Login itself checks license ownership)
    if type(cData) ~= 'table' or type(cData.citizenid) ~= 'string' then return end
    if QBCore.Functions.GetPlayer(src) then return end
    -- a character that fully died cannot be played until its lock runs out (vbrp-fulldeath, lifted with /bypass)
    if GetResourceState('vbrp-fulldeath') == 'started' then
        local left = exports['vbrp-fulldeath']:GetLockRemaining(cData.citizenid)
        if left > 0 then
            TriggerClientEvent('QBCore:Notify', src, ('That character recently died and cannot be played for %s.'):format(exports['vbrp-fulldeath']:LockText(left)), 'error', 8000)
            TriggerClientEvent('qb-multicharacter:client:chooseChar', src)
            return
        end
    end
    if QBCore.Player.Login(src, cData.citizenid) then
        print('^2[qb-core]^7 '..GetPlayerName(src)..' (Citizen ID: '..cData.citizenid..') has succesfully loaded!')
        QBCore.Commands.Refresh(src)
        loadHouseData()
        TriggerClientEvent('apartments:client:setupSpawnUI', src, cData)
        TriggerEvent("qb-log:server:CreateLog", "joinleave", "Loaded", "green", "**".. GetPlayerName(src) .. "** ("..cData.citizenid.." | "..src..") loaded..")
	end
end)

local function nameOk(s, minLen, maxLen, allowSpace)
    if type(s) ~= 'string' then return false end
    local len = #s
    if len < minLen or len > maxLen then return false end
    for i = 1, len do
        local c = s:byte(i)
        local letter = (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c >= 128
        local mark = c == 39 or c == 45 or (allowSpace and c == 32)
        if not letter and not mark then return false end
    end
    return true
end

local function birthOk(s)
    if type(s) ~= 'string' then return false end
    local y, m, d = s:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or m < 1 or m > 12 or d < 1 or d > 31 then return false end
    local now = tonumber(os.date('%Y')) or 2026
    return y <= now - Config.MinAge and y >= now - Config.MaxAge - 1
end

local function slotTaken(license, cid)
    local row = MySQL.single.await('SELECT 1 AS x FROM players WHERE license = ? AND cid = ? LIMIT 1', { license, cid })
    return row ~= nil
end

RegisterNetEvent('qb-multicharacter:server:createCharacter', function(data)
    local src = source
    -- SECURITY: bad payload / already in a character (would re-grant starter items and replace the live character)
    if type(data) ~= 'table' then return end
    if QBCore.Functions.GetPlayer(src) then return end
    -- SECURITY: every field is validated on the server, the client form is only a convenience
    if not nameOk(data.firstname, 2, 20, false) or not nameOk(data.lastname, 2, 20, false) then
        return TriggerClientEvent('qb-multicharacter:client:createRejected', src, 'Check the name: letters only, 2 to 20 characters.')
    end
    if not nameOk(data.nationality, 2, 30, true) then
        return TriggerClientEvent('qb-multicharacter:client:createRejected', src, 'Check the nationality.')
    end
    if not birthOk(data.birthdate) then
        return TriggerClientEvent('qb-multicharacter:client:createRejected', src, ('Characters must be between %d and %d years old.'):format(Config.MinAge, Config.MaxAge))
    end
    local gender = tonumber(data.gender)
    if gender ~= 0 and gender ~= 1 then return end
    local cid = tonumber(data.cid)
    if not cid or cid < 1 or cid > Config.Slots or cid ~= math.floor(cid) then return end
    local backstory = ''
    if data.backstory ~= nil then
        if type(data.backstory) ~= 'string' or #data.backstory > Config.BackstoryMax then
            return TriggerClientEvent('qb-multicharacter:client:createRejected', src, 'The backstory is too long.')
        end
        backstory = data.backstory
    end
    local license = QBCore.Functions.GetIdentifier(src, 'license')
    if not license or slotTaken(license, cid) then
        return TriggerClientEvent('qb-multicharacter:client:createRejected', src, 'That slot is already in use.')
    end
    local newData = {
        cid = cid,
        charinfo = {
            firstname = data.firstname,
            lastname = data.lastname,
            nationality = data.nationality,
            birthdate = data.birthdate,
            gender = gender,
            backstory = backstory,
            cid = cid,
        },
    }
    if QBCore.Player.Login(src, false, newData) then
        if Config.StartingApartment then
            local randbucket = tonumber(GetPlayerPed(src) .. math.random(1,999)) % 60000 + 100 -- numeric bucket; reset by qb-apartments:returnBucket
            SetPlayerRoutingBucket(src, randbucket)
            print('^2[qb-core]^7 '..GetPlayerName(src)..' has succesfully loaded!')
            QBCore.Commands.Refresh(src)
            loadHouseData()
            TriggerClientEvent("qb-multicharacter:client:closeNUI", src)
            TriggerClientEvent('apartments:client:setupSpawnUI', src, newData)
            GiveStarterItems(src)
        else
            print('^2[qb-core]^7 '..GetPlayerName(src)..' has succesfully loaded!')
            QBCore.Commands.Refresh(src)
            loadHouseData()
            TriggerClientEvent("qb-multicharacter:client:closeNUIdefault", src)
            GiveStarterItems(src)
        end
    end
end)
RegisterNetEvent('qb-multicharacter:server:deleteCharacter', function(citizenid)
    local src = source
    if type(citizenid) ~= 'string' then return end
    QBCore.Player.DeleteCharacter(src, citizenid)
end)

-- Callbacks

QBCore.Functions.CreateCallback("qb-multicharacter:server:GetUserCharacters", function(source, cb)
    local src = source
    local license = QBCore.Functions.GetIdentifier(src, 'license')

    MySQL.Async.fetchAll('SELECT * FROM players WHERE license = ?', {license}, function(result)
        cb(result)
    end)
end)

QBCore.Functions.CreateCallback("qb-multicharacter:server:GetServerLogs", function(source, cb)
    -- SECURITY: dumped the whole server_logs table to any client
    if not QBCore.Functions.HasPermission(source, 'admin') then return cb({}) end
    MySQL.Async.fetchAll('SELECT * FROM server_logs', {}, function(result)
        cb(result)
    end)
end)

QBCore.Functions.CreateCallback("qb-multicharacter:server:setupCharacters", function(source, cb)
    local license = QBCore.Functions.GetIdentifier(source, 'license')
    local plyChars = {}
    MySQL.Async.fetchAll('SELECT * FROM players WHERE license = ?', {license}, function(result)
        for i = 1, #result do
            local r = result[i]
            plyChars[#plyChars+1] = {
                citizenid = r.citizenid,
                cid = r.cid,
                charinfo = json.decode(r.charinfo) or {},
                money = json.decode(r.money) or {},
                job = json.decode(r.job) or {},
                gang = json.decode(r.gang or '{}') or {},
                last_updated = r.last_updated and tostring(r.last_updated) or nil,
                lockedFor = GetResourceState('vbrp-fulldeath') == 'started' and exports['vbrp-fulldeath']:GetLockRemaining(r.citizenid) or 0,
            }
        end
        cb(plyChars)
    end)
end)
QBCore.Functions.CreateCallback("qb-multicharacter:server:getSkin", function(source, cb, cid)
    -- SECURITY: only the caller's own characters (matched by license)
    if type(cid) ~= 'string' then return cb(nil) end
    local owner = MySQL.Sync.fetchAll('SELECT 1 FROM players WHERE citizenid = ? AND license = ?', {cid, QBCore.Functions.GetIdentifier(source, 'license')})
    if not owner[1] then return cb(nil) end
    local result = MySQL.Sync.fetchAll('SELECT * FROM playerskins WHERE citizenid = ? AND active = ?', {cid, 1})
    if result[1] ~= nil then
        cb(result[1].model, result[1].skin)
    else
        cb(nil)
    end
end)
