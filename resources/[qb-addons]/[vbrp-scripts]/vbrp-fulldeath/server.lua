local QBCore = exports['qb-core']:GetCoreObject()

local locks = {}        -- citizenid -> unix time the lock ends
local busy = {}         -- source -> true while a full death is being processed

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS vbrp_char_locks (
            citizenid VARCHAR(50) NOT NULL PRIMARY KEY,
            unlock_at BIGINT NOT NULL,
            reason VARCHAR(60) NOT NULL DEFAULT 'death',
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        )
    ]])
    local rows = MySQL.query.await('SELECT citizenid, unlock_at FROM vbrp_char_locks') or {}
    local now = os.time()
    for _, r in ipairs(rows) do
        if tonumber(r.unlock_at) > now then
            locks[r.citizenid] = tonumber(r.unlock_at)
        end
    end
    MySQL.query('DELETE FROM vbrp_char_locks WHERE unlock_at <= ?', { now })
end)

--- Seconds left on a character's lock (0 = free to play).
local function getLockRemaining(citizenid)
    local at = citizenid and locks[citizenid]
    if not at then return 0 end
    local left = at - os.time()
    if left <= 0 then
        locks[citizenid] = nil
        MySQL.query('DELETE FROM vbrp_char_locks WHERE citizenid = ?', { citizenid })
        return 0
    end
    return left
end
exports('GetLockRemaining', getLockRemaining)

local function clearLock(citizenid)
    locks[citizenid] = nil
    MySQL.query('DELETE FROM vbrp_char_locks WHERE citizenid = ?', { citizenid })
end
exports('ClearLock', clearLock)

local function notify(src, text, kind)
    TriggerClientEvent('QBCore:Notify', src, text, kind or 'error', 8000)
end

local function minutesText(seconds)
    local m = math.ceil(seconds / 60)
    return m == 1 and '1 minute' or (m .. ' minutes')
end
exports('LockText', function(seconds) return minutesText(seconds) end)

--- Takes the character off duty, locks it, logs it out and sends the player back to the character menu.
--- `respawnCoords` (vector4 or vector3, optional) is where the character will wake up once it can be played again.
--- Returns true when it handled the death (the caller must then skip its normal respawn).
local function fullDeath(src, reason, respawnCoords)
    if not Config.Enabled then return false end
    src = tonumber(src)
    if not src or busy[src] then return busy[src] == true end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return false end
    local citizenid = Player.PlayerData.citizenid
    busy[src] = true

    -- 1. off duty (the duty kit listens to this event and takes the issued gear back)
    local job = Player.PlayerData.job
    if Config.TakeOffDuty and job and job.onduty then
        Player.Functions.SetJobDuty(false)
        TriggerEvent('QBCore:Server:SetDuty', src, false)
        TriggerClientEvent('QBCore:Client:SetDuty', src, false)
    end

    -- 2. clear the death flags so the character does not wake up dead when it is played again
    Player.Functions.SetMetaData('isdead', false)
    Player.Functions.SetMetaData('inlaststand', false)

    -- 3. lock
    local unlockAt = os.time() + math.floor(Config.LockMinutes * 60)
    locks[citizenid] = unlockAt
    MySQL.query('INSERT INTO vbrp_char_locks (citizenid, unlock_at, reason) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE unlock_at = VALUES(unlock_at), reason = VALUES(reason)',
        { citizenid, unlockAt, tostring(reason or 'death'):sub(1, 60) })

    print(('^3[vbrp-fulldeath]^7 %s (%s | id %d) fully died, locked for %s'):format(GetPlayerName(src) or '?', citizenid, src, minutesText(Config.LockMinutes * 60)))
    TriggerEvent('qb-log:server:CreateLog', 'death', 'Full death', 'red',
        ('**%s** (%s | %d) fully died and is locked for %s'):format(GetPlayerName(src) or '?', citizenid, src, minutesText(Config.LockMinutes * 60)))

    -- 4. fade out, then log out and open the character menu
    TriggerClientEvent('vbrp-fulldeath:client:prepare', src, Config.FadeMs)
    SetTimeout(Config.FadeMs + 300, function()
        busy[src] = nil
        if not QBCore.Functions.GetPlayer(src) then return end -- they dropped meanwhile; the lock is already saved
        QBCore.Player.Logout(src)
        if respawnCoords and respawnCoords.x then
            MySQL.query('UPDATE players SET position = ? WHERE citizenid = ?',
                { json.encode({ x = respawnCoords.x + 0.0, y = respawnCoords.y + 0.0, z = respawnCoords.z + 0.0 }), citizenid })
        end
        TriggerClientEvent('vbrp-fulldeath:client:wake', src)
        TriggerClientEvent('qb-multicharacter:client:chooseChar', src)
        SetTimeout(5000, function()
            notify(src, ('Your character died. It cannot be played for %s. Choose a different character.'):format(minutesText(Config.LockMinutes * 60)))
        end)
    end)
    return true
end
exports('FullDeath', fullDeath)

AddEventHandler('playerDropped', function() busy[source] = nil end)

------------------------------------------------------------
-- /bypass [id]  (directors)
------------------------------------------------------------

local function mayBypass(src)
    if src == 0 then return true end
    for _, ace in ipairs(Config.BypassAces) do
        if IsPlayerAceAllowed(src, ace) then return true end
    end
    return QBCore.Functions.HasPermission(src, Config.BypassQBPermission) and true or false
end

--- Every character of a connected player's licence that is currently locked: { { citizenid, name, left }, ... }
local function statusForSource(target)
    target = tonumber(target)
    local out = {}
    if not target or not GetPlayerName(target) then return out end
    local license = QBCore.Functions.GetIdentifier(target, 'license')
    if not license then return out end
    local rows = MySQL.query.await('SELECT citizenid, charinfo FROM players WHERE license = ?', { license }) or {}
    for _, r in ipairs(rows) do
        local left = getLockRemaining(r.citizenid)
        if left > 0 then
            local ok, ci = pcall(json.decode, r.charinfo or '{}')
            local name = ok and type(ci) == 'table' and ((ci.firstname or '') .. ' ' .. (ci.lastname or '')) or r.citizenid
            out[#out + 1] = { citizenid = r.citizenid, name = name, left = left }
        end
    end
    return out
end
exports('StatusForSource', statusForSource)

--- Lifts every lock on a connected player's characters; returns how many were lifted.
local function liftForSource(target)
    local n = 0
    for _, c in ipairs(statusForSource(target)) do
        clearLock(c.citizenid)
        n = n + 1
    end
    return n
end
exports('LiftForSource', liftForSource)

--- How many characters are locked right now (staff statistics).
exports('CountLocks', function()
    local n, now = 0, os.time()
    for _, at in pairs(locks) do if at > now then n = n + 1 end end
    return n
end)

QBCore.Commands.Add('bypass', 'Lift the death lock on a player\'s characters (directors)', { { name = 'id', help = 'Player ID' } }, true, function(source, args)
    local src = source
    if not mayBypass(src) then
        if src ~= 0 then notify(src, 'You are not allowed to use this command.') end
        return
    end
    local target = tonumber(args[1])
    if not target or not GetPlayerName(target) then
        if src ~= 0 then notify(src, 'No player with that ID.') else print('No player with that ID.') end
        return
    end

    local cleared = liftForSource(target)
    local msg
    if cleared > 0 then
        msg = ('Lifted the death lock on %d character(s) of %s (%d).'):format(cleared, GetPlayerName(target), target)
        notify(target, 'A director lifted your death lock. You can play that character again.', 'success')
        print(('^3[vbrp-fulldeath]^7 %s lifted the lock for %s (%d)'):format(src == 0 and 'console' or (GetPlayerName(src) .. ' ' .. src), GetPlayerName(target), target))
        TriggerEvent('qb-log:server:CreateLog', 'death', 'Death lock lifted', 'green',
            ('%s lifted the lock for **%s** (%d)'):format(src == 0 and 'console' or (GetPlayerName(src) .. ' (' .. src .. ')'), GetPlayerName(target), target))
    else
        msg = ('%s (%d) has no locked character.'):format(GetPlayerName(target), target)
    end
    if src ~= 0 then notify(src, msg, cleared > 0 and 'success' or 'primary') else print(msg) end
end, 'user')