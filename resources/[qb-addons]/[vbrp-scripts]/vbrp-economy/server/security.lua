E = E or {}
local QBCore = E.QBCore

-- ---------------------------------------------------------------------------------------------
-- Flag(src, code, detail, severity)
-- ---------------------------------------------------------------------------------------------
local strikes = {}        -- src -> { timestamps (os.time) of severity>=2 flags }
local lastDiscord = {}    -- src|code -> { t = gameTimer, suppressed = n }
local lastAudit = {}      -- src|code -> gameTimer
local SEV_COLOR = { [1] = 16705372, [2] = 15105570, [3] = 15158332 }

local function kickEnabled()
    local v = GetConvar('vbrp_flag_kick', 'false')
    return v == 'true' or v == '1'
end

local function identityOf(src)
    local cid, num, name, license = nil, nil, 'unknown', nil
    if type(src) == 'number' and src > 0 then
        num = src
        cid = E.srcToCid[src]
        if not cid then
            local p = E.getPlayer(src)
            cid = p and p.PlayerData and p.PlayerData.citizenid
        end
        name = GetPlayerName(src) or ('src ' .. src)
        license = GetPlayerIdentifierByType(src, 'license')
    elseif type(src) == 'string' then
        cid = src
        name = src
    elseif src == 0 then
        name = 'console'
    end
    return cid, num, name, license
end

function E.Flag(src, code, detail, severity)
    local ok, err = pcall(function()
        severity = math.max(1, math.min(3, math.floor(tonumber(severity) or 1)))
        code = E.cleanStr(code or 'unspecified', 48)
        detail = E.cleanStr(type(detail) == 'table' and E.encode(detail) or detail, 500) or ''
        local cid, num, name, license = identityOf(src)
        local key = tostring(num or cid or 'none') .. '|' .. code
        local now = GetGameTimer()

        -- audit (throttled to 1 per 5s per src+code)
        if not lastAudit[key] or now - lastAudit[key] >= 5000 then
            lastAudit[key] = now
            E.Audit(cid and (cid .. (num and (' (src ' .. num .. ')') or '')) or name, 'flag.' .. code, cid, { detail = detail, name = name, license = license }, severity)
        end

        -- discord (throttled per src+code)
        local ld = lastDiscord[key]
        if not ld or now - ld.t >= (Config.FlagLogCooldownSeconds or 20) * 1000 then
            local extra = ld and ld.suppressed or 0
            lastDiscord[key] = { t = now, suppressed = 0 }
            E.Log('security', ('Flag: %s (sev %d)'):format(code, severity), {
                { name = 'Player', value = name, inline = true },
                { name = 'Citizen ID', value = cid or '-', inline = true },
                { name = 'Source', value = tostring(num or '-'), inline = true },
                { name = 'License', value = license or '-', inline = false },
                { name = 'Detail', value = detail ~= '' and detail or '-', inline = false },
                { name = 'Suppressed repeats', value = tostring(extra), inline = true },
            }, SEV_COLOR[severity])
        else
            ld.suppressed = ld.suppressed + 1
        end

        if severity >= 3 then
            print(('^1[vbrp-economy] FLAG sev3 %s src=%s cid=%s: %s^7'):format(code, tostring(num), tostring(cid), detail))
        end

        -- strikes -> optional kick
        if severity >= 2 and num then
            local list = strikes[num]
            if not list then list = {}; strikes[num] = list end
            local t = os.time()
            list[#list + 1] = t
            local window = Config.StrikeWindowSeconds or 600
            local keep = {}
            for _, ts in ipairs(list) do if t - ts <= window then keep[#keep + 1] = ts end end
            strikes[num] = keep
            if #keep >= (Config.StrikeLimit or 3) then
                strikes[num] = nil
                E.Audit('system', 'flag.strike_limit', cid, { name = name, kick = kickEnabled() }, 3)
                E.Log('security', 'Strike limit reached', {
                    { name = 'Player', value = name, inline = true },
                    { name = 'Citizen ID', value = cid or '-', inline = true },
                    { name = 'Action', value = kickEnabled() and 'KICKED' or 'logged only (vbrp_flag_kick=false)', inline = true },
                }, 15158332)
                if kickEnabled() then
                    DropPlayer(num, 'Disconnected by VBRP security: repeated suspicious activity.')
                end
            end
        end
    end)
    if not ok then print(('^3[vbrp-economy] Flag() internal error: %s^7'):format(tostring(err))) end
    return true
end

-- ---------------------------------------------------------------------------------------------
-- RateLimit(src, key, windowSeconds, maxCalls) -> true = allowed (sliding window per source + key)
-- ---------------------------------------------------------------------------------------------
local rl = {}   -- src -> key -> { t = {ms...}, denies = n, denyStart = ms }

function E.RateLimit(src, key, windowSeconds, maxCalls)
    if type(src) == 'number' and src == 0 then return true end
    if type(key) ~= 'string' or not E.isFinite(windowSeconds) or not E.isFinite(maxCalls) or windowSeconds <= 0 or maxCalls < 1 then
        return false
    end
    local owner = (type(src) == 'number' or type(src) == 'string') and src or 'invalid'
    local bucket = rl[owner]
    if not bucket then bucket = {}; rl[owner] = bucket end
    local e = bucket[key]
    if not e then e = { t = {}, denies = 0, denyStart = 0 }; bucket[key] = e end

    local now = GetGameTimer()
    local windowMs = windowSeconds * 1000
    local fresh, n = {}, 0
    for _, ts in ipairs(e.t) do
        if now - ts < windowMs then n = n + 1; fresh[n] = ts end
    end
    e.t = fresh

    if n >= maxCalls then
        -- event-spam detection: many denials in 60s
        if now - e.denyStart > 60000 then e.denyStart = now; e.denies = 0 end
        e.denies = e.denies + 1
        if e.denies >= (Config.SpamDenyThreshold or 25) then
            e.denies = 0
            e.denyStart = now
            E.Flag(src, 'event_spam', ('rate limit "%s" hammered (%d calls / %ds allowed)'):format(key, maxCalls, windowSeconds), 2)
        end
        return false
    end
    e.t[n + 1] = now
    return true
end

function E.ClearRateLimits(src)
    rl[src] = nil
    strikes[src] = nil
end

CreateThread(function()
    while true do
        Wait(120000)
        local now = GetGameTimer()
        for owner, bucket in pairs(rl) do
            local any = false
            for key, e in pairs(bucket) do
                local last = e.t[#e.t]
                if (not last or now - last > 600000) and now - e.denyStart > 60000 then bucket[key] = nil else any = true end
            end
            if not any then rl[owner] = nil end
        end
        for k, v in pairs(lastDiscord) do if now - v.t > 600000 then lastDiscord[k] = nil end end
        for k, t in pairs(lastAudit) do if now - t > 600000 then lastAudit[k] = nil end end
    end
end)

-- ---------------------------------------------------------------------------------------------
-- CheckPayoutCap(src, source, amount): hourly bucket per citizen + payout source.
-- Memory-first (check+add is synchronous once loaded) with write-behind to vbrp_payouts.
-- ---------------------------------------------------------------------------------------------
local payouts = {}   -- cid -> { bucket, amounts = {source=n}, dirty = {source=true} }

local function writePayoutEntry(cid, entry)
    local rows, params = {}, {}
    for s in pairs(entry.dirty) do
        rows[#rows + 1] = '(?, ?, ?, ?)'
        params[#params + 1] = cid
        params[#params + 1] = s
        params[#params + 1] = entry.bucket
        params[#params + 1] = entry.amounts[s] or 0
    end
    if #rows == 0 then return true end
    entry.dirty = {}
    local ok = pcall(MySQL.update.await,
        'INSERT INTO vbrp_payouts (citizenid, source, hour_bucket, amount) VALUES ' .. table.concat(rows, ',') ..
        ' ON DUPLICATE KEY UPDATE amount = VALUES(amount)', params)
    if not ok then
        for i = 2, #params, 4 do entry.dirty[params[i]] = true end
    end
    return ok
end

local function loadPayoutEntry(cid, bucket)
    E.withLock('payout:' .. cid, function()
        local cur = payouts[cid]
        if cur and cur.bucket == bucket then return end
        if cur then writePayoutEntry(cid, cur) end
        local entry = { bucket = bucket, amounts = {}, dirty = {} }
        local rows = MySQL.query.await('SELECT source, amount FROM vbrp_payouts WHERE citizenid = ? AND hour_bucket = ?', { cid, bucket }) or {}
        for _, r in ipairs(rows) do entry.amounts[r.source] = tonumber(r.amount) or 0 end
        payouts[cid] = entry
    end)
end

function E.CheckPayoutCap(src, source, amount)
    if not E.isFinite(amount) or amount <= 0 or amount > 10000000 then
        E.Flag(src, 'payout_invalid_amount', ('source=%s amount=%s'):format(tostring(source), tostring(amount)), 2)
        return false, 0
    end
    if not E.validKey(source, 48) then
        E.Flag(src, 'payout_invalid_source', tostring(source), 1)
        return false, 0
    end
    if not E.waitReady() then return false, 0 end
    local cid = E.resolve(src)
    if not cid then return false, 0 end

    local bucket = os.time() // 3600
    local entry = payouts[cid]
    if not entry or entry.bucket ~= bucket then
        loadPayoutEntry(cid, bucket)
        entry = payouts[cid]
        if not entry or entry.bucket ~= bucket then return false, 0 end
    end

    local cap = E.GetNumberSetting('payout.hourly_cap.' .. source, Config.DefaultHourlyCap)
    local used = entry.amounts[source] or 0
    if used + amount > cap then
        E.Flag(src, 'payout_cap_hit', ('source=%s used=%d cap=%d tried=%d'):format(source, used, cap, amount), 1)
        return false, math.max(0, cap - used)
    end
    entry.amounts[source] = used + amount
    entry.dirty[source] = true
    return true, cap - (used + amount)
end

-- Flush payout buckets (all, or one citizen). Evicts offline / stale clean entries.
function E.FlushPayouts(onlyCid, evict)
    local bucket = os.time() // 3600
    for cid, entry in pairs(payouts) do
        if not onlyCid or onlyCid == cid then
            if next(entry.dirty) then writePayoutEntry(cid, entry) end
            if (evict or entry.bucket ~= bucket) and not next(entry.dirty) then payouts[cid] = nil end
        end
    end
end

function E.PayoutCacheSize()
    local n = 0
    for _ in pairs(payouts) do n = n + 1 end
    return n
end

-- ---------------------------------------------------------------------------------------------
-- NearCoords, IsAdmin
-- ---------------------------------------------------------------------------------------------
local function toXYZ(v)
    if v == nil then return nil end
    local x, y, z
    local ok = pcall(function() x, y, z = v.x, v.y, v.z end)
    if not ok then return nil end
    if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then return x, y, z end
    if type(v) == 'table' and type(v[1]) == 'number' and type(v[2]) == 'number' then return v[1], v[2], v[3] or 0.0 end
    return nil
end

function E.NearCoords(src, coords, radius)
    if type(src) ~= 'number' or src <= 0 then return false end
    if not E.isFinite(radius) or radius < 0 then return false end
    local x, y, z = toXYZ(coords)
    if not x then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local p = GetEntityCoords(ped)
    local dx, dy, dz = p.x - x, p.y - y, p.z - z
    return (dx * dx + dy * dy + dz * dz) <= radius * radius
end

function E.IsAdmin(src)
    if src == 0 then return true end
    if type(src) ~= 'number' or src < 0 then return false end
    local ok1, a = pcall(QBCore.Functions.HasPermission, src, 'admin')
    if ok1 and a then return true end
    local ok2, g = pcall(QBCore.Functions.HasPermission, src, 'god')
    if ok2 and g then return true end
    local ok3, ace = pcall(IsPlayerAceAllowed, tostring(src), 'vbrp.econadmin')
    return ok3 and ace == true
end

-- ---------------------------------------------------------------------------------------------
-- idempotency keys with TTL: ClaimOnce(key, ttlSeconds) -> true the first time, false for repeats
-- ---------------------------------------------------------------------------------------------
local idem, idemCount = {}, 0

local function sweepIdem()
    local t = os.time()
    for k, exp in pairs(idem) do
        if exp <= t then idem[k] = nil; idemCount = idemCount - 1 end
    end
end

function E.ClaimOnce(key, ttlSeconds)
    if type(key) ~= 'string' or #key < 1 or #key > 200 then return false end
    ttlSeconds = E.isFinite(ttlSeconds) and math.max(1, math.min(86400, ttlSeconds)) or 60
    local t = os.time()
    local exp = idem[key]
    if exp and exp > t then return false end
    if not exp then
        if idemCount >= (Config.IdempotencyMaxEntries or 20000) then sweepIdem() end
        idemCount = idemCount + 1
    end
    idem[key] = t + ttlSeconds
    return true
end

CreateThread(function()
    while true do
        Wait(60000)
        sweepIdem()
    end
end)

function E.IdempotencyCount() return idemCount end
