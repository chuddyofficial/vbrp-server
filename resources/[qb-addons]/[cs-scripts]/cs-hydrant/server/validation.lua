-- ═══════════════════════════════════════════
--  ANTI-EXPLOIT
-- ═══════════════════════════════════════════
-- Nonces: issued when a client starts a timed interaction, redeemed exactly
-- once when it reports completion. Distance is always measured from the
-- player's server-side ped position, never from client-supplied coords.
local activeNonces = {} -- [nonce] = { src, action, coords, issuedAt, duration, extra }
local nonceBySlot = {} -- ["src:action"] = nonce; one live nonce per player per action
local rateLimitBuckets = {} -- [src] = { count, windowStart, flagged }
local nonceCounter = 0

local function now()
    return GetGameTimer()
end

local function flag(src, reason)
    if Config.AntiExploit.flagExport then
        local ok, err = pcall(function()
            exports[Config.AntiExploit.flagExport.resource][Config.AntiExploit.flagExport.export](src, reason)
        end)
        if not ok then
            print(("^1[cs-hydrant] flagExport call failed: %s^0"):format(err))
        end
    end
    print(("^1[cs-hydrant] flagged player %s: %s^0"):format(src, reason))
end

function Validation_CheckRateLimit(src)
    local bucket = rateLimitBuckets[src]
    local nowMs = now()

    if not bucket or (nowMs - bucket.windowStart) > Config.AntiExploit.rateLimit.windowMs then
        bucket = { count = 0, windowStart = nowMs, flagged = false }
        rateLimitBuckets[src] = bucket
    end

    bucket.count = bucket.count + 1

    if bucket.count > Config.AntiExploit.rateLimit.maxEventsPerWindow then
        -- flag once per window instead of once per dropped event (that flooded the console)
        if not bucket.flagged then
            bucket.flagged = true
            flag(src, "hydrant net event rate limit exceeded")
        end
        return false
    end

    return true
end

-- coords came over the network: it must be a real vector3 AND the player's server-side ped must be close to it.
function Validation_IsNearHydrant(src, coords, maxDistance)
    if not Hydrant_ValidCoords(coords) then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pedCoords = GetEntityCoords(ped)
    return #(pedCoords - coords) <= maxDistance
end

-- Issues a one-time token for a timed interaction. Returns the nonce.
-- `extra` is server-side data tied to this nonce (e.g. which tool the server picked); it comes back from
-- Validation_RedeemNonce so completion never has to trust what the client says about it.
-- Starting a new action of the same kind replaces the player's previous nonce (no stockpiling nonces).
function Validation_IssueNonce(src, action, coords, duration, extra)
    local slotKey = src .. ":" .. action
    local previous = nonceBySlot[slotKey]
    if previous then activeNonces[previous] = nil end

    nonceCounter = nonceCounter + 1
    local nonce = ("%s-%s-%d-%d-%d"):format(src, action, now(), nonceCounter, math.random(100000, 999999))
    activeNonces[nonce] = {
        src = src,
        action = action,
        coords = coords,
        issuedAt = now(),
        duration = duration,
        extra = extra,
    }
    nonceBySlot[slotKey] = nonce
    return nonce
end

-- Redeems a nonce: checks it exists, belongs to this player/action, hasn't
-- expired, and that the elapsed time roughly matches the configured duration
-- (stops a client from firing the completion event without waiting out the
-- progress bar). Returns true + the entry, or false + an error reason.
function Validation_RedeemNonce(src, nonce, action)
    if type(nonce) ~= "string" then return false, "bad nonce" end

    local entry = activeNonces[nonce]
    if not entry then
        return false, "unknown or already-used nonce"
    end

    -- A different player guessing someone else's nonce must not be able to burn it.
    if entry.src ~= src or entry.action ~= action then
        flag(src, ("nonce mismatch for action %s"):format(tostring(action)))
        return false, "nonce mismatch"
    end

    activeNonces[nonce] = nil
    nonceBySlot[src .. ":" .. action] = nil

    local elapsed = now() - entry.issuedAt

    if elapsed > entry.duration + Config.AntiExploit.nonceTimeoutMs then
        return false, "nonce expired"
    end

    if elapsed < entry.duration - Config.AntiExploit.progressTimingToleranceMs then
        flag(src, ("completed %s too quickly (%dms of %dms)"):format(action, elapsed, entry.duration))
        return false, "completed too quickly"
    end

    return true, entry
end

CreateThread(function()
    while true do
        Wait(30000)
        local nowMs = now()
        for nonce, entry in pairs(activeNonces) do
            if (nowMs - entry.issuedAt) > (entry.duration + Config.AntiExploit.nonceTimeoutMs) then
                activeNonces[nonce] = nil
                if nonceBySlot[entry.src .. ":" .. entry.action] == nonce then
                    nonceBySlot[entry.src .. ":" .. entry.action] = nil
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    rateLimitBuckets[src] = nil
    for nonce, entry in pairs(activeNonces) do
        if entry.src == src then
            activeNonces[nonce] = nil
        end
    end
    for slotKey in pairs(nonceBySlot) do
        if slotKey:find("^" .. src .. ":") then
            nonceBySlot[slotKey] = nil
        end
    end
end)
