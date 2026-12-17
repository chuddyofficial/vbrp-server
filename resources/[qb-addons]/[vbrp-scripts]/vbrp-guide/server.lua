local QBCore = exports['qb-core']:GetCoreObject()

local function seen(Player)
    local md = Player.PlayerData.metadata
    return md and md.seenguide == true
end

-- Status for the self-ticking checklist. Only ever the caller's own character.
QBCore.Functions.CreateCallback('vbrp-guide:server:status', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb({}) end
    local pd = Player.PlayerData

    local phone = false
    pcall(function() phone = Player.Functions.GetItemByName('phone') ~= nil end)

    local job = pd.job and pd.job.name and pd.job.name ~= Config.NoJob or false

    local vehicle = false
    pcall(function()
        local n = MySQL.scalar.await('SELECT COUNT(1) FROM player_vehicles WHERE citizenid = ?', { pd.citizenid })
        vehicle = (tonumber(n) or 0) > 0
    end)

    -- opening the guide counts as having seen it
    if not seen(Player) then Player.Functions.SetMetaData('seenguide', true) end

    cb({ phone = phone, job = job, vehicle = vehicle })
end)

-- Should the first-join popup show? Sets the flag immediately so it only ever shows once per character.
QBCore.Functions.CreateCallback('vbrp-guide:server:shouldWelcome', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or seen(Player) then return cb(false) end
    Player.Functions.SetMetaData('seenguide', true)
    cb(true)
end)
