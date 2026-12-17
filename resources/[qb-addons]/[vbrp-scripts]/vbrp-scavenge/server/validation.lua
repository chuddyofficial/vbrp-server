-- ============================================================================
--  ANTI-EXPLOIT (server)
--  One-time nonces + minimum elapsed time (same idea as cs-hydrant/server/validation.lua),
--  plus a per-player net-event rate limit. Nonces are only ever redeemable by the player they
--  were issued to, and only once.
-- ============================================================================
Validation = {}

local activeNonces = {} -- [nonce] = { src, action, issuedAt, duration, extra }
local nonceBySrc   = {} -- [src] = { [action] = nonce }
local rateBuckets  = {} -- [src] = { count, windowStart }
local lastFlagMs   = {} -- [src] = ms of last printed flag

local function nowMs()
    return GetGameTimer()
end

function Validation.Flag(src, reason)
    local t = nowMs()
    if lastFlagMs[src] and (t - lastFlagMs[src]) < Config.Server.flagPrintCooldownMs then return end
    lastFlagMs[src] = t

    local msg = ('[vbrp-scavenge] flagged player %s (%s): %s'):format(tostring(src), GetPlayerName(src) or 'unknown', reason)
    print('^1' .. msg .. '^0')
    if Config.Logging.flags then
        TriggerEvent('qb-log:server:CreateLog', Config.Logging.flagChannel, 'Scavenge: Flag', 'red', msg)
    end
end

-- Returns true when the event may proceed.
function Validation.CheckRateLimit(src)
    local rl = Config.Server.rateLimit
    local t = nowMs()
    local bucket = rateBuckets[src]
    if not bucket or (t - bucket.windowStart) > rl.windowMs then
        bucket = { count = 0, windowStart = t }
        rateBuckets[src] = bucket
    end
    bucket.count = bucket.count + 1
    if bucket.count > rl.maxEvents then
        Validation.Flag(src, 'net event rate limit exceeded')
        return false
    end
    return true
end

local function dropNonce(nonce)
    local entry = activeNonces[nonce]
    if not entry then return end
    activeNonces[nonce] = nil
    local slots = nonceBySrc[entry.src]
    if slots and slots[entry.action] == nonce then
        slots[entry.action] = nil
        if next(slots) == nil then nonceBySrc[entry.src] = nil end
    end
end

-- Issues a one-time token for a timed interaction. A new nonce for the same (player, action)
-- invalidates the previous one. `extra` is server-side data bound to the nonce.
function Validation.IssueNonce(src, action, duration, extra)
    local slots = nonceBySrc[src]
    if slots and slots[action] then dropNonce(slots[action]) end

    local nonce = ('%d-%s-%d-%d-%d'):format(src, action, nowMs(), math.random(100000, 999999), math.random(100000, 999999))
    activeNonces[nonce] = {
        src = src,
        action = action,
        issuedAt = nowMs(),
        duration = duration,
        extra = extra,
    }
    nonceBySrc[src] = nonceBySrc[src] or {}
    nonceBySrc[src][action] = nonce
    return nonce
end

function Validation.IsNonceActive(nonce)
    return nonce ~= nil and activeNonces[nonce] ~= nil
end

function Validation.GetNonceOwner(nonce)
    local entry = activeNonces[nonce]
    return entry and entry.src or nil
end

-- Explicit invalidation (e.g. the client cancelled). Only the owner may drop a nonce.
function Validation.Release(src, nonce)
    if type(nonce) ~= 'string' then return nil end
    local entry = activeNonces[nonce]
    if not entry or entry.src ~= src then return nil end
    dropNonce(nonce)
    return entry
end

-- Redeems a nonce. Returns true, entry on success; false, reason on failure.
-- Checks: nonce exists, belongs to this player and action, has not expired, and enough time has
-- elapsed (stops completion events being fired without waiting out the progress bar).
function Validation.RedeemNonce(src, nonce, action)
    if type(nonce) ~= 'string' or #nonce > 96 then
        return false, 'bad nonce'
    end
    local entry = activeNonces[nonce]
    if not entry then
        return false, 'unknown or already-used nonce'
    end
    if entry.src ~= src or entry.action ~= action then
        -- do NOT consume it: someone guessing another player's nonce must not be able to burn it
        Validation.Flag(src, ('nonce mismatch for action %s'):format(action))
        return false, 'nonce mismatch'
    end

    dropNonce(nonce)

    local elapsed = nowMs() - entry.issuedAt
    if elapsed > entry.duration + Config.Server.nonceTimeoutMs then
        return false, 'nonce expired'
    end
    if elapsed < entry.duration - Config.Server.timingToleranceMs then
        Validation.Flag(src, ('completed %s too quickly (%dms of %dms)'):format(action, elapsed, entry.duration))
        return false, 'completed too quickly'
    end
    return true, entry
end

-- Called when a player drops: removes everything keyed by their server id.
function Validation.ClearPlayer(src)
    local slots = nonceBySrc[src]
    if slots then
        for _, nonce in pairs(slots) do
            activeNonces[nonce] = nil
        end
        nonceBySrc[src] = nil
    end
    rateBuckets[src] = nil
    lastFlagMs[src] = nil
end

-- Sweeper: expired nonces, stale rate buckets, stale flag timestamps.
CreateThread(function()
    while true do
        Wait(15000)
        local t = nowMs()
        for nonce, entry in pairs(activeNonces) do
            if (t - entry.issuedAt) > (entry.duration + Config.Server.nonceTimeoutMs) then
                dropNonce(nonce)
            end
        end
        for src, bucket in pairs(rateBuckets) do
            if (t - bucket.windowStart) > (Config.Server.rateLimit.windowMs * 3) then
                rateBuckets[src] = nil
            end
        end
        for src, ts in pairs(lastFlagMs) do
            if (t - ts) > (Config.Server.flagPrintCooldownMs * 4) then
                lastFlagMs[src] = nil
            end
        end
    end
end)
