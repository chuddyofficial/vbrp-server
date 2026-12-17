-- vbrp-lockpick server: single-use attempt tokens, minimum-time validation, verified results.

local Attempts = {}   -- [src] = { token, tier, t0 }
local Results = {}    -- [src] = { success, reason, tier, t, consumed }
local LastBegin = {}  -- [src] = GetGameTimer()

local function normTier(tier)
    tier = type(tier) == 'string' and tier:lower() or ''
    if Config.Tiers[tier] then return tier end
    return Config.DefaultTier
end

local function newToken()
    return ('%08x%08x%08x'):format(math.random(0, 0x7fffffff), math.random(0, 0x7fffffff), GetGameTimer() % 0x7fffffff)
end

local function log(src, msg)
    if not Config.LogRejected then return end
    local name = GetPlayerName(src) or 'unknown'
    print(('^3[vbrp-lockpick]^7 %s (id %s): %s'):format(name, tostring(src), msg))
    if GetResourceState('qb-log') == 'started' then
        pcall(function() TriggerEvent('qb-log:server:CreateLog', 'anticheat', 'Lockpick', 'orange', ('%s (id %s): %s'):format(name, tostring(src), msg)) end)
    end
end

local function maxSeconds(tier)
    local t = Config.Tiers[tier] and Config.Tiers[tier].time or 0
    if not t or t <= 0 then t = 180 end
    return t + (Config.TokenGraceSeconds or 20)
end

-- Starts an attempt for a player. Returns token (string) or nil, reason.
function BeginAttempt(src, tier)
    src = tonumber(src)
    if not src or not GetPlayerName(src) then return nil, 'invalid_player' end
    tier = normTier(tier)

    local now = GetGameTimer()
    if LastBegin[src] and now - LastBegin[src] < (Config.BeginCooldownMs or 600) then
        return nil, 'cooldown'
    end

    local cur = Attempts[src]
    if cur then
        local age = (now - cur.t0) / 1000.0
        if age < maxSeconds(cur.tier) then
            return nil, 'busy'
        end
        -- stale attempt, replace it
        log(src, 'previous attempt expired without result')
    end

    LastBegin[src] = now
    local token = newToken()
    Attempts[src] = { token = token, tier = tier, t0 = now }
    return token
end

-- Finishes an attempt. Returns verified(boolean), reason(string).
function EndAttempt(src, token, success, reason)
    src = tonumber(src)
    if not src then return false, 'invalid_player' end
    local att = Attempts[src]
    if not att or type(token) ~= 'string' or att.token ~= token then
        log(src, 'EndAttempt with missing/invalid token')
        return false, 'bad_token'
    end
    Attempts[src] = nil -- single use

    local elapsed = (GetGameTimer() - att.t0) / 1000.0
    local verified = success == true
    local why = type(reason) == 'string' and reason:sub(1, 16) or (verified and 'success' or 'failed')

    if verified then
        local minS = Config.MinSeconds[att.tier] or 0
        if elapsed < minS then
            log(src, ('success rejected, %.2fs is faster than the %.1fs minimum for %s'):format(elapsed, minS, att.tier))
            verified, why = false, 'too_fast'
        elseif elapsed > maxSeconds(att.tier) then
            log(src, ('success rejected, %.1fs exceeds the allowed time for %s'):format(elapsed, att.tier))
            verified, why = false, 'too_slow'
        else
            why = 'success'
        end
    end

    Results[src] = { success = verified, reason = why, tier = att.tier, t = GetGameTimer(), consumed = false, elapsed = elapsed }
    TriggerEvent('vbrp-lockpick:server:finished', src, att.tier, verified, why)
    return verified, why
end

-- Returns a copy of the last result: { success, reason, tier, ageMs } or nil.
function GetLastResult(src)
    local r = Results[tonumber(src)]
    if not r then return nil end
    return { success = r.success, reason = r.reason, tier = r.tier, ageMs = GetGameTimer() - r.t, consumed = r.consumed }
end

-- Claims a verified success exactly once. Optional tier must match the attempt tier.
-- Returns true only if the player really passed a validated attempt in the last Config.ResultClaimMs.
function ConsumeSuccess(src, tier, maxAgeMs)
    local r = Results[tonumber(src)]
    if not r or not r.success or r.consumed then return false end
    if tier and normTier(tier) ~= r.tier then return false end
    if GetGameTimer() - r.t > (maxAgeMs or Config.ResultClaimMs or 20000) then return false end
    r.consumed = true
    return true
end

-- Drops any unfinished attempt (e.g. caller aborted).
function CancelAttempt(src)
    Attempts[tonumber(src)] = nil
end

exports('BeginAttempt', BeginAttempt)
exports('EndAttempt', EndAttempt)
exports('GetLastResult', GetLastResult)
exports('ConsumeSuccess', ConsumeSuccess)
exports('CancelAttempt', CancelAttempt)

-- Client wrapper bridge ------------------------------------------------------
RegisterNetEvent('vbrp-lockpick:sv:begin', function(reqId, tier)
    local src = source
    local token, why = BeginAttempt(src, tier)
    TriggerClientEvent('vbrp-lockpick:cl:token', src, reqId, token or false, why, token and normTier(tier) or nil)
end)

RegisterNetEvent('vbrp-lockpick:sv:end', function(reqId, token, success, reason)
    local src = source
    local ok, why = EndAttempt(src, token, success == true, reason)
    TriggerClientEvent('vbrp-lockpick:cl:endresult', src, reqId, ok, why)
end)

RegisterNetEvent('vbrp-lockpick:sv:abort', function()
    CancelAttempt(source)
end)

AddEventHandler('playerDropped', function()
    local src = source
    Attempts[src], Results[src], LastBegin[src] = nil, nil, nil
end)
