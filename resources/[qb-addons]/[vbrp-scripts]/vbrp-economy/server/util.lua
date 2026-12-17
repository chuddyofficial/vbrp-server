-- Shared internals live in the global table E (this resource's own environment only).
E = E or {}
E.QBCore = exports['qb-core']:GetCoreObject()
local QBCore = E.QBCore

E.trackSet = {}
for _, t in ipairs(Config.Tracks) do E.trackSet[t] = true end

-- ---------------------------------------------------------------------------------------------
-- validation
-- ---------------------------------------------------------------------------------------------

function E.isFinite(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

function E.isInt(n)
    return E.isFinite(n) and n == math.floor(n)
end

function E.cleanStr(s, max)
    if s == nil then return nil end
    s = tostring(s):gsub('[\0-\8\11\12\14-\31]', '')
    max = max or 255
    if #s > max then s = s:sub(1, max) end
    return s
end

-- Keys used for stats / settings / achievements / sources: letters digits _ . : -
function E.validKey(k, max)
    return type(k) == 'string' and #k >= 1 and #k <= (max or 64) and k:match('^[%w_%.:%-]+$') ~= nil
end

function E.round(n)
    return math.floor(n + 0.5)
end

function E.encode(v)
    local ok, r = pcall(json.encode, v)
    if ok then return r end
    return nil
end

function E.decode(s)
    if type(s) ~= 'string' then return nil end
    local ok, r = pcall(json.decode, s)
    if ok then return r end
    return nil
end

-- ---------------------------------------------------------------------------------------------
-- per-key async mutex (same pattern as qb-management finance.lua): serialises read-modify-write
-- sequences that span MySQL .await yield points.
-- ---------------------------------------------------------------------------------------------
local locks = {}

function E.withLock(key, fn)
    while locks[key] do
        local p = promise.new()
        locks[key][#locks[key] + 1] = p
        Citizen.Await(p)
    end
    locks[key] = {}

    local ok, a, b, c = pcall(fn)

    local waiters = locks[key]
    locks[key] = nil
    for _, p in ipairs(waiters) do p:resolve(true) end

    if not ok then error(a, 0) end
    return a, b, c
end

-- ---------------------------------------------------------------------------------------------
-- identity resolution. src may be a player source (number / all-digit string) or a citizenid.
-- returns citizenid, source|nil, Player|nil
-- ---------------------------------------------------------------------------------------------
local srcToCid = {}       -- last known citizenid per source (used when the framework already dropped the player)
local knownCids = {}      -- citizenids verified to exist in `players`
E.srcToCid = srcToCid

function E.getPlayer(src)
    local ok, p = pcall(QBCore.Functions.GetPlayer, src)
    if ok then return p end
    return nil
end

function E.resolve(src)
    if type(src) == 'string' and src:match('^%d+$') then src = tonumber(src) end
    if type(src) == 'number' then
        if src <= 0 or src ~= math.floor(src) then return nil end
        local p = E.getPlayer(src)
        if p and p.PlayerData and p.PlayerData.citizenid then
            local cid = p.PlayerData.citizenid
            srcToCid[src] = cid
            knownCids[cid] = true
            return cid, src, p
        end
        return nil
    elseif type(src) == 'string' then
        if #src < 1 or #src > 50 or not src:match('^[%w_%-]+$') then return nil end
        -- online?
        local ok, p = pcall(QBCore.Functions.GetPlayerByCitizenId, src)
        if ok and p and p.PlayerData then
            return src, p.PlayerData.source, p
        end
        if not knownCids[src] then
            local row = MySQL.scalar.await('SELECT 1 FROM players WHERE citizenid = ? COLLATE utf8mb4_unicode_ci LIMIT 1', { src })
            if not row then return nil end
            knownCids[src] = true
        end
        return src, nil, nil
    end
    return nil
end

function E.nameOf(src)
    if type(src) == 'number' and src > 0 then
        return GetPlayerName(src) or ('src ' .. src)
    end
    return tostring(src)
end

-- Normalise an "actor" (who caused a change) to a short string for the ledgers.
function E.actorString(actor)
    if actor == nil then return nil end
    if type(actor) == 'number' then
        if actor == 0 then return 'console' end
        local cid = srcToCid[actor]
        if not cid then
            local p = E.getPlayer(actor)
            cid = p and p.PlayerData and p.PlayerData.citizenid
        end
        return E.cleanStr(('%s (src %d)'):format(cid or 'unknown', actor), 80)
    end
    return E.cleanStr(actor, 80)
end

function E.toast(src, kind, title, msg, ms)
    if type(src) == 'number' and src > 0 then
        TriggerClientEvent('vbrp:client:toast', src, kind, title, msg or '', ms or 4000)
    end
end

function E.fmtNum(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return (out)
end
