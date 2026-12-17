local QBCore = exports['qb-core']:GetCoreObject()

CreateThread(function()
    local existed = MySQL.scalar.await('SELECT 1 FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? LIMIT 1', { 'vbrp_welcome' })
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_welcome` (
          `citizenid` VARCHAR(50) NOT NULL,
          `first_seen` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
          `last_seen` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
          `logins` INT UNSIGNED NOT NULL DEFAULT 1,
          PRIMARY KEY (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
    if not existed then
        -- first run on this server: every character that already exists is a returning player, not a new one
        local n = MySQL.update.await('INSERT IGNORE INTO vbrp_welcome (citizenid) SELECT citizenid FROM players')
        print(('^2[vbrp-welcome]^7 first start: %s existing characters marked as returning'):format(tostring(n or 0)))
    end
end)
local asked = {} -- source -> citizenid already welcomed this session (a different character gets its own welcome)

AddEventHandler('playerDropped', function() asked[source] = nil end)

local function clip(s, n)
    s = tostring(s or '')
    return #s > n and s:sub(1, n) or s
end

-- Returns what the welcome screen needs. Only ever the caller's own character.
QBCore.Functions.CreateCallback('vbrp-welcome:server:get', function(source, cb, force)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(nil) end
    if not force and asked[source] == Player.PlayerData.citizenid then return cb(nil) end
    asked[source] = Player.PlayerData.citizenid

    local pd = Player.PlayerData
    local ci = pd.charinfo or {}
    local row = MySQL.single.await('SELECT first_seen, logins FROM vbrp_welcome WHERE citizenid = ?', { pd.citizenid })
    local isNew = row == nil
    if force then
        isNew = false
    elseif isNew then
        MySQL.insert.await('INSERT INTO vbrp_welcome (citizenid) VALUES (?)', { pd.citizenid })
    else
        MySQL.update.await('UPDATE vbrp_welcome SET last_seen = NOW(), logins = logins + 1 WHERE citizenid = ?', { pd.citizenid })
    end

    local job = pd.job or {}
    local gang = pd.gang or {}
    cb({
        isNew = isNew,
        first = clip(ci.firstname, 30),
        last = clip(ci.lastname, 30),
        citizenid = pd.citizenid,
        phone = clip(ci.phone, 20),
        job = clip(job.label, 40),
        grade = clip(job.grade and job.grade.name, 40),
        gang = (gang.name and gang.name ~= 'none') and clip(gang.label or gang.name, 40) or nil,
        cash = (pd.money and pd.money.cash) or 0,
        bank = (pd.money and pd.money.bank) or 0,
        logins = row and ((tonumber(row.logins) or 1) + (force and 0 or 1)) or 1,
    })
end)
