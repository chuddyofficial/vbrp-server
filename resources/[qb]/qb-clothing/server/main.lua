local QBCore = exports['qb-core']:GetCoreObject()

local MAX_OUTFITS = Config.MaxOutfits or 30   -- saved outfits per character
local MAX_NAME_LENGTH = 30
local MAX_OUTFIT_BYTES = 30000
local MAX_SKIN_BYTES = 60000
local lastWrite = {}          -- [source] = { [action] = GetGameTimer() of the last accepted write }, a basic spam guard

local function notify(src, message, kind)
    TriggerClientEvent('QBCore:Notify', src, message, kind or 'primary')
end

--- Rejects spam: at most one accepted write per second per player and action
--- (saving a look right after saving an outfit used to be dropped silently when they shared one timer).
local function throttled(src, action)
    action = action or 'default'
    local now = GetGameTimer()
    lastWrite[src] = lastWrite[src] or {}
    local last = lastWrite[src][action]
    if last and (now - last) < 1000 then return true end
    lastWrite[src][action] = now
    return false
end

-- A visit to a store/wardrobe starts a server-side session (see canOpen). The price of a visit comes from that session,
-- never from the client, and with Config.StrictSkinSaves a skin write needs one (or a first-time character / an admin).
local Sessions = {}               -- [source] = { kind, index, price, at = GetGameTimer() }
local SESSION_MS = 20 * 60 * 1000

local function activeSession(src)
    local s = Sessions[src]
    if s and GetGameTimer() - s.at <= SESSION_MS then return s end
    return nil
end

AddEventHandler('playerDropped', function()
    lastWrite[source] = nil
    Sessions[source] = nil
end)

--- Outfit names are shown in the UI, so they are limited to plain text.
local function cleanName(name)
    if type(name) ~= 'string' then return nil end
    name = name:gsub('[%c<>"\'`\\&]', '')
    name = name:gsub('^%s+', '')
    name = name:gsub('%s+$', '')
    name = name:sub(1, MAX_NAME_LENGTH)
    if name == '' then return nil end
    return name
end

--- A player's outfits, A-Z, with the skin decoded into a table (what the clothing menu expects).
local function fetchOutfits(citizenid)
    local rows = MySQL.query.await('SELECT id, citizenid, outfitname, model, skin, outfitId FROM player_outfits WHERE citizenid = ? ORDER BY outfitname ASC', { citizenid }) or {}
    for _, row in ipairs(rows) do
        local ok, decoded = pcall(json.decode, row.skin or '{}')
        row.skin = (ok and type(decoded) == 'table') and decoded or {}
    end
    return rows
end

local function sendOutfits(src, citizenid)
    TriggerClientEvent('qb-clothing:client:reloadOutfits', src, fetchOutfits(citizenid))
end

local function newOutfitId()
    while true do
        local id = ('outfit-%d-%d'):format(os.time(), math.random(100000, 999999))
        if not MySQL.scalar.await('SELECT 1 FROM player_outfits WHERE outfitId = ? LIMIT 1', { id }) then return id end
    end
end

--- delete and insert together: if the insert failed after a separate delete, the character would lose its skin
local function persistSkin(citizenid, model, skin)
    return MySQL.transaction.await({
        { 'DELETE FROM playerskins WHERE citizenid = ?', { citizenid } },
        { 'INSERT INTO playerskins (citizenid, model, skin, active) VALUES (?, ?, ?, ?)', { citizenid, tostring(model), skin, 1 } },
    })
end

--- May this player write a skin without a store visit? Always true unless Config.StrictSkinSaves is on, and then
--- only for a character that has no saved skin yet (creation), an admin, or a player with a live store/wardrobe session.
local function mayWriteSkin(src, Player)
    if not Config.StrictSkinSaves then return true end
    if activeSession(src) then return true end
    if QBCore.Functions.HasPermission and QBCore.Functions.HasPermission(src, 'admin') then return true end
    local has = MySQL.scalar.await('SELECT 1 FROM playerskins WHERE citizenid = ? LIMIT 1', { Player.PlayerData.citizenid })
    return not has
end

-- Free saves (character creation, admin menu, anything that is not a priced store).
RegisterServerEvent("qb-clothing:saveSkin")
AddEventHandler('qb-clothing:saveSkin', function(model, skin)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or model == nil or type(skin) ~= 'string' or #skin > MAX_SKIN_BYTES then return end
    if throttled(src, 'skin') then return end
    if not mayWriteSkin(src, Player) then return end
    persistSkin(Player.PlayerData.citizenid, model, skin)
end)

local NEAR_DISTANCE = 12.0   -- how far from a zone centre a request is still accepted (zones are 2x2; this allows for lag)

local function isNear(src, coords, maxDistance)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    return #(vector3(c.x, c.y, c.z) - vector3(coords.x, coords.y, coords.z)) <= maxDistance
end

--- Price of a visit to store `index`, from the config only.
--- Returns nil when it is not a configured store or the player is not standing at it, otherwise 0 (free) or the price.
local function storePrice(src, index)
    local store = type(index) == 'number' and Config.Stores[index] or nil
    if not store or not isNear(src, store.coords, NEAR_DISTANCE) then return nil end
    local price = tonumber(store.price or (Config.Prices and Config.Prices[store.shopType]) or 0) or 0
    if price <= 0 then return 0 end
    return math.floor(price)
end

--- Gate for opening a store or a job wardrobe from its zone. The player must be at that zone (and, for a wardrobe,
--- on the right job or gang). cb({ ok = bool, reason = 'far'|'job', price = n, grade = n })
QBCore.Functions.CreateCallback('qb-clothing:server:canOpen', function(src, cb, kind, index)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(index) ~= 'number' then return cb({ ok = false, reason = 'far' }) end

    if kind == 'store' then
        local price = storePrice(src, index)
        if not price then return cb({ ok = false, reason = 'far' }) end
        Sessions[src] = { kind = 'store', index = index, price = price, at = GetGameTimer() }
        return cb({ ok = true, price = price })
    elseif kind == 'room' then
        local room = Config.ClothingRooms[index]
        if not room or not isNear(src, room.coords, NEAR_DISTANCE) then return cb({ ok = false, reason = 'far' }) end
        local source = room.isGang and Player.PlayerData.gang or Player.PlayerData.job
        if not source or source.name ~= room.requiredJob then return cb({ ok = false, reason = 'job' }) end
        Sessions[src] = { kind = 'room', index = index, price = 0, at = GetGameTimer() }
        return cb({ ok = true, price = 0, grade = source.grade and source.grade.level or 0 })
    end
    cb({ ok = false, reason = 'far' })
end)

--- Saves the look and charges the store price in one step: the money is only taken when it is affordable,
--- and is given back if the save fails. cb({ ok = bool, price = charged, reason = 'funds'|'save'|'busy' })
QBCore.Functions.CreateCallback('qb-clothing:server:saveLook', function(src, cb, model, skin, storeIndex, changed)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or model == nil or type(skin) ~= 'string' or #skin > MAX_SKIN_BYTES then
        return cb({ ok = false, reason = 'save' })
    end
    if throttled(src, 'skin') then return cb({ ok = false, reason = 'busy' }) end

    if not mayWriteSkin(src, Player) then return cb({ ok = false, reason = 'busy' }) end

    -- The price comes from the store session the server opened (canOpen), and whether anything changed comes from
    -- comparing with the saved skin: the client's "changed" and "storeIndex" can no longer turn a paid visit into a free one.
    local price = 0
    local session = activeSession(src)
    local atStore = session and session.kind == 'store' and storePrice(src, session.index) or nil
    if atStore then
        -- standing at the store this session was opened for: a different skin than the saved one is a purchase
        local current = MySQL.scalar.await('SELECT skin FROM playerskins WHERE citizenid = ? AND active = 1 LIMIT 1', { Player.PlayerData.citizenid })
        if current ~= skin then price = atStore end
    elseif changed and storeIndex ~= nil then
        -- no session: only honour a store the player is really standing at, otherwise nothing is saved
        price = storePrice(src, storeIndex)
        if not price then return cb({ ok = false, reason = 'busy' }) end
    end
    local account
    if price > 0 then
        for _, name in ipairs(Config.PayWith or { 'cash', 'bank' }) do
            if (Player.Functions.GetMoney(name) or 0) >= price then account = name break end
        end
        if not account then return cb({ ok = false, reason = 'funds', price = price }) end
        if not Player.Functions.RemoveMoney(account, price, 'clothing-store') then
            return cb({ ok = false, reason = 'funds', price = price })
        end
    end

    local saved = persistSkin(Player.PlayerData.citizenid, model, skin)
    if not saved then
        if price > 0 then Player.Functions.AddMoney(account, price, 'clothing-store-refund') end
        return cb({ ok = false, reason = 'save' })
    end
    cb({ ok = true, price = price })
end)

RegisterServerEvent("qb-clothes:loadPlayerSkin")
AddEventHandler('qb-clothes:loadPlayerSkin', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local result = MySQL.query.await('SELECT * FROM playerskins WHERE citizenid = ? AND active = ?', { Player.PlayerData.citizenid, 1 })
    if result and result[1] ~= nil then
        TriggerClientEvent("qb-clothes:loadSkin", src, false, result[1].model, result[1].skin)
    else
        TriggerClientEvent("qb-clothes:loadSkin", src, true)
    end
end)

RegisterServerEvent("qb-clothes:saveOutfit")
AddEventHandler("qb-clothes:saveOutfit", function(outfitName, model, skinData)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or model == nil or type(skinData) ~= 'table' then return end
    if throttled(src, 'outfit') then return end
    if not mayWriteSkin(src, Player) then return end

    local name = cleanName(outfitName)
    if not name then return notify(src, 'Give the outfit a name.', 'error') end

    local encoded = json.encode(skinData)
    if not encoded or #encoded > MAX_OUTFIT_BYTES then return notify(src, 'That outfit could not be saved.', 'error') end

    local citizenid = Player.PlayerData.citizenid
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM player_outfits WHERE citizenid = ?', { citizenid }) or 0
    if count >= MAX_OUTFITS then
        return notify(src, ('You can only keep %d outfits. Delete one first.'):format(MAX_OUTFITS), 'error')
    end

    if MySQL.scalar.await('SELECT 1 FROM player_outfits WHERE citizenid = ? AND LOWER(outfitname) = LOWER(?) LIMIT 1', { citizenid, name }) then
        return notify(src, 'You already have an outfit with that name.', 'error')
    end

    MySQL.insert.await('INSERT INTO player_outfits (citizenid, outfitname, model, skin, outfitId) VALUES (?, ?, ?, ?, ?)',
        { citizenid, name, tostring(model), encoded, newOutfitId() })

    notify(src, ('Outfit "%s" saved.'):format(name), 'success')
    sendOutfits(src, citizenid)
end)

RegisterServerEvent("qb-clothing:server:removeOutfit")
AddEventHandler("qb-clothing:server:removeOutfit", function(_, outfitId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(outfitId) ~= 'string' then return end

    -- scoped to the caller's own character, matched on the outfit id only
    MySQL.query.await('DELETE FROM player_outfits WHERE citizenid = ? AND outfitId = ?', { Player.PlayerData.citizenid, outfitId })
    sendOutfits(src, Player.PlayerData.citizenid)
end)

RegisterServerEvent("qb-clothing:server:renameOutfit")
AddEventHandler("qb-clothing:server:renameOutfit", function(outfitId, newName)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(outfitId) ~= 'string' then return end
    if throttled(src, 'rename') then return end

    local name = cleanName(newName)
    if not name then return notify(src, 'Give the outfit a name.', 'error') end

    local citizenid = Player.PlayerData.citizenid
    if MySQL.scalar.await('SELECT 1 FROM player_outfits WHERE citizenid = ? AND LOWER(outfitname) = LOWER(?) AND outfitId <> ? LIMIT 1', { citizenid, name, outfitId }) then
        return notify(src, 'You already have an outfit with that name.', 'error')
    end

    local changed = MySQL.update.await('UPDATE player_outfits SET outfitname = ? WHERE citizenid = ? AND outfitId = ?', { name, citizenid, outfitId })
    if changed and changed > 0 then notify(src, ('Outfit renamed to "%s".'):format(name), 'success') end
    sendOutfits(src, citizenid)
end)

QBCore.Functions.CreateCallback('qb-clothing:server:getOutfits', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb({}) end
    cb(fetchOutfits(Player.PlayerData.citizenid))
end)
