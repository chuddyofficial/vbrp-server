-- vbrp-progression: referral codes, redemption, staged payouts, admin exports.
-- Everything here is server-authoritative. Clients send intent only (redeem <code>).
-- Raw IPs / identifiers are NEVER stored: only salted SHA-256 hashes (vbrp_prog_fp).
local QBCore = VP.QBCore
local econ, cidOf, srcOf, target, toast, isInt = VP.econ, VP.cidOf, VP.srcOf, VP.target, VP.toast, VP.isInt
local R = Config.Referral

local salt = nil
local locks = {}        -- cid -> true while redeeming
local badCodes = {}     -- src -> { n, t }

-- ---------------------------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------------------------
local function refLog(title, fields, color)
    econ('Log', 'referral', title, fields, color or 3447003)
end

local function flag(src, code, detail, sev)
    if src then econ('Flag', src, code, detail, sev or 1) end
end

local function getSalt()
    if salt then return salt end
    local cv = GetConvar('vbrp_prog_salt', '')
    if cv ~= '' then salt = cv; return salt end
    local v = MySQL.scalar.await("SELECT v FROM vbrp_prog_meta WHERE k = 'salt'")
    if not v or v == '' then
        math.randomseed(os.time() + GetGameTimer())
        local t = {}
        for i = 1, 40 do t[i] = string.char(math.random(33, 126)) end
        v = table.concat(t)
        MySQL.update.await("INSERT IGNORE INTO vbrp_prog_meta (k, v) VALUES ('salt', ?)", { v })
        v = MySQL.scalar.await("SELECT v FROM vbrp_prog_meta WHERE k = 'salt'") or v
    end
    salt = v
    return salt
end

local function hash(value)
    return VBSha256(getSalt() .. '|' .. tostring(value))
end

local function isPrivateIp(ip)
    if not ip or ip == '' then return true end
    if ip == '127.0.0.1' or ip == '::1' or ip == 'localhost' then return true end
    if ip:match('^10%.') or ip:match('^192%.168%.') then return true end
    local second = tonumber(ip:match('^172%.(%d+)%.'))
    if second and second >= 16 and second <= 31 then return true end
    return false
end

-- returns { lic = hash|nil, ip = hash|nil, ids = { hash... }, rawLicense = string|nil } (rawLicense never leaves this file / never stored)
local function fingerprint(src)
    local fp = { ids = {} }
    local ids = GetPlayerIdentifiers(src) or {}
    for _, id in ipairs(ids) do
        local kind = id:match('^(%w+):')
        if kind == 'license' then
            fp.rawLicense = id
            fp.lic = hash(id)
        elseif kind == 'ip' then
            local ip = id:sub(4)
            if not isPrivateIp(ip) then fp.ip = hash(ip) end
        elseif kind == 'license2' or kind == 'discord' or kind == 'steam' or kind == 'fivem' or kind == 'xbl' or kind == 'live' then
            fp.ids[#fp.ids + 1] = hash(id)
        end
    end
    if not fp.ip then
        local ok, ep = pcall(GetPlayerEndpoint, src)
        if ok and type(ep) == 'string' and not isPrivateIp(ep) then fp.ip = hash(ep) end
    end
    return fp
end

local function storeFingerprint(cid, fp)
    MySQL.update.await(
        'INSERT INTO vbrp_prog_fp (citizenid, lic_h, ip_h, ids_h) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE lic_h = VALUES(lic_h), ip_h = VALUES(ip_h), ids_h = VALUES(ids_h)',
        { cid, fp.lic, fp.ip, json.encode(fp.ids) })
end

local function loadFingerprint(cid)
    local row = MySQL.single.await('SELECT lic_h, ip_h, ids_h FROM vbrp_prog_fp WHERE citizenid = ?', { cid })
    if not row then return nil end
    local ok, ids = pcall(json.decode, row.ids_h or '[]')
    return { lic = row.lic_h, ip = row.ip_h, ids = (ok and type(ids) == 'table') and ids or {} }
end

local function normalizeCode(raw)
    if type(raw) ~= 'string' then return nil end
    local s = raw:upper():gsub('[%s%-_]', '')
    local pre = R.CodePrefix:upper():gsub('%-', '')
    if s:sub(1, #pre) == pre then s = s:sub(#pre + 1) end
    if #s ~= R.CodeLength then return nil end
    if not s:match('^[%w]+$') then return nil end
    return R.CodePrefix .. s
end

local function genCode()
    math.randomseed(os.time() + GetGameTimer() + math.random(1, 100000))
    local a = R.CodeAlphabet
    local t = {}
    for i = 1, R.CodeLength do
        local k = math.random(1, #a)
        t[i] = a:sub(k, k)
    end
    return R.CodePrefix .. table.concat(t)
end

local function ensureCode(cid)
    local row = MySQL.scalar.await('SELECT code FROM vbrp_referral_codes WHERE citizenid = ?', { cid })
    if row then return row end
    for _ = 1, 12 do
        local code = genCode()
        local n = MySQL.update.await('INSERT IGNORE INTO vbrp_referral_codes (citizenid, code) VALUES (?, ?)', { cid, code })
        if n > 0 then return code end
        -- either the citizen already got a code (race) or the code collided
        local existing = MySQL.scalar.await('SELECT code FROM vbrp_referral_codes WHERE citizenid = ?', { cid })
        if existing then return existing end
    end
    return nil
end
VP.ensureReferralCode = ensureCode

local function stageCoins(stage)
    local c = stage.coins
    if stage.id == 1 then
        local o = econ('GetSetting', 'referral.reward_coins', nil)
        if type(o) == 'number' and isInt(o) and o >= 0 and o <= 5000 then c = o end
    end
    return c
end

local function stageList()
    local out = {}
    for _, s in ipairs(R.Stages) do
        out[#out + 1] = { id = s.id, label = s.label, minutes = s.minutes, anyLevel = s.anyLevel, coins = stageCoins(s) }
    end
    return out
end

local function highestLevel(cid)
    local best = 0
    for _, t in ipairs(Config.Tracks) do
        if t.id ~= 'general' then
            local p = econ('GetProgress', target(cid), t.id)
            if p and (p.level or 0) > best then best = p.level end
        end
    end
    return best
end

-- ---------------------------------------------------------------------------------------------
-- eligibility of the REDEEMER (does not look at the code)
-- ---------------------------------------------------------------------------------------------
local function eligibility(src, cid)
    local prof = MySQL.single.await('SELECT first_seen, legacy FROM vbrp_prog_profile WHERE citizenid = ?', { cid })
    if not prof then VP.ensureProfile(cid); prof = { first_seen = os.time(), legacy = 0 } end
    if prof.legacy == 1 then return false, 'Referral codes are for new players only.' end
    local done = MySQL.scalar.await('SELECT id FROM vbrp_referrals WHERE referred_cid = ?', { cid })
    if done then return false, 'You have already used a referral code.' end
    local age = os.time() - (tonumber(prof.first_seen) or 0)
    if age > R.WindowHours * 3600 then return false, ('Codes can only be used in your first %d hours.'):format(R.WindowHours) end
    local played = econ('GetStat', target(cid), Config.PlaytimeStat) or 0
    if played > R.MaxPlaytimeMinutes then return false, 'You have played too long to use a referral code.' end
    if R.FirstCharacterOnly and src and src > 0 then
        local lic = nil
        for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do if id:match('^license:') then lic = id break end end
        if lic then
            local n = MySQL.scalar.await('SELECT COUNT(*) FROM players WHERE license = ?', { lic }) or 0
            if n > 1 then return false, 'Referral codes are for your first character only.' end
        end
    end
    return true
end

-- ---------------------------------------------------------------------------------------------
-- redemption
-- ---------------------------------------------------------------------------------------------
local function countBadCode(src)
    local e = badCodes[src]
    local t = os.time()
    if not e or t - e.t > 600 then e = { n = 0, t = t }; badCodes[src] = e end
    e.n = e.n + 1
    if e.n >= R.BadCodeLimit then
        flag(src, 'referral_bad_codes', ('%d invalid referral codes in 10 minutes'):format(e.n), 2)
        e.n = 0
    end
end

local function sameIdentity(a, b)
    if a.lic and b.lic and a.lic == b.lic then return 'license' end
    if R.RejectSameIdentifier then
        local set = {}
        for _, h in ipairs(a.ids or {}) do set[h] = true end
        for _, h in ipairs(b.ids or {}) do if set[h] then return 'identifier' end end
    end
    if R.RejectSameIP and a.ip and b.ip and a.ip == b.ip then return 'ip' end
    return nil
end

local function redeem(src, rawCode)
    local cid = cidOf(src)
    if not cid then return false, 'Not loaded.' end
    if locks[cid] then return false, 'Please wait.' end
    locks[cid] = true
    local ok, a, b = pcall(function()
        local code = normalizeCode(rawCode)
        if not code then countBadCode(src); return false, 'That is not a valid code. Codes look like VB-7KQ2M9.' end

        local okE, why = eligibility(src, cid)
        if not okE then return false, why end

        local ref = MySQL.single.await('SELECT citizenid FROM vbrp_referral_codes WHERE code = ?', { code })
        if not ref then countBadCode(src); return false, 'Unknown referral code.' end
        local referrer = ref.citizenid
        if referrer == cid then
            flag(src, 'referral_own_code', 'tried to redeem own code ' .. code, 1)
            return false, 'You cannot use your own code.'
        end
        local exists = MySQL.scalar.await('SELECT 1 FROM players WHERE citizenid = ? COLLATE utf8mb4_unicode_ci', { referrer })
        if not exists then return false, 'Unknown referral code.' end

        -- identity checks against the referrer (works while they are offline: stored hashes)
        local me = fingerprint(src)
        storeFingerprint(cid, me)
        local rsrc = srcOf(referrer)
        local them = rsrc and fingerprint(rsrc) or loadFingerprint(referrer)
        if them then
            local hit = sameIdentity(me, them)
            if hit then
                flag(src, 'referral_same_' .. hit, ('redeem %s blocked (same %s as referrer %s)'):format(code, hit, referrer), 2)
                refLog('Referral blocked', {
                    { name = 'Redeemer', value = cid, inline = true }, { name = 'Referrer', value = referrer, inline = true },
                    { name = 'Reason', value = 'same ' .. hit, inline = true } }, 15158332)
                return false, 'This code cannot be used on your account.'
            end
        end
        -- any other character of the same person that is already tied to this referrer
        if me.lic then
            local sibling = MySQL.scalar.await(
                [[SELECT r.id FROM vbrp_referrals r JOIN vbrp_prog_fp f ON f.citizenid = r.referred_cid
                  WHERE r.referrer_cid = ? AND r.status <> 'revoked' AND f.lic_h = ? LIMIT 1]], { referrer, me.lic })
            if sibling then
                flag(src, 'referral_alt_account', 'same license already referred by ' .. referrer, 2)
                return false, 'This code cannot be used on your account.'
            end
        end

        -- referrer limits
        local today = MySQL.scalar.await(
            "SELECT COUNT(*) FROM vbrp_referrals WHERE referrer_cid = ? AND status <> 'revoked' AND created_at > (NOW() - INTERVAL 1 DAY)", { referrer }) or 0
        if today >= R.MaxPerDay then return false, 'That code has reached its daily limit. Try again tomorrow.' end
        local total = MySQL.scalar.await("SELECT COUNT(*) FROM vbrp_referrals WHERE referrer_cid = ? AND status <> 'revoked'", { referrer }) or 0
        if total >= R.MaxTotal then return false, 'That code has reached its limit.' end

        -- record (UNIQUE referred_cid makes this once-only even under races)
        local id = MySQL.insert.await(
            "INSERT IGNORE INTO vbrp_referrals (referrer_cid, referred_cid, code, status, stage) VALUES (?, ?, ?, 'pending', 0)",
            { referrer, cid, code })
        if not id or id == 0 then return false, 'You have already used a referral code.' end

        -- burst detection: many redeems on one code in a short time
        local burst = MySQL.scalar.await(
            'SELECT COUNT(*) FROM vbrp_referrals WHERE code = ? AND created_at > (NOW() - INTERVAL ? MINUTE)', { code, R.BurstWindowMinutes }) or 0
        if burst >= R.BurstCount then
            flag(src, 'referral_burst', ('%d redeems of %s within %d min'):format(burst, code, R.BurstWindowMinutes), 2)
            if rsrc then flag(rsrc, 'referral_burst_referrer', ('code %s redeemed %d times in %d min'):format(code, burst, R.BurstWindowMinutes), 2) end
            MySQL.update.await("UPDATE vbrp_referrals SET status = 'held' WHERE id = ? AND status = 'pending'", { id })
        end

        -- welcome pack for the referred player
        local res = VP.applyReward(cid, R.Welcome, 'referral:welcome')
        econ('IncStat', src, 'referral_redeemed', 1)
        local name = VP.charName(referrer)
        refLog('Referral redeemed', {
            { name = 'Referrer', value = referrer, inline = true }, { name = 'Referred', value = cid, inline = true },
            { name = 'Code', value = code, inline = true }, { name = 'Welcome pack', value = table.concat(res.parts, ', '), inline = false },
            { name = 'Held', value = burst >= R.BurstCount and 'yes (burst)' or 'no', inline = true } }, 3447003)
        if rsrc then
            toast(referrer, 'info', 'Referral', 'A new player joined with your code. You are paid as they progress.', 6000)
        end
        local msg = 'Code accepted (' .. name .. '). Welcome pack: ' .. table.concat(res.parts, ', ')
        if res.stashed > 0 then msg = msg .. ' (some items are waiting in /progress)' end
        return true, msg, id
    end)
    locks[cid] = nil
    if not ok then
        print('[vbrp-progression] redeem error: ' .. tostring(a))
        return false, 'Something went wrong. Try again later.'
    end
    return a, b
end
VP.redeemReferral = redeem

-- ---------------------------------------------------------------------------------------------
-- staged payout for the referrer, driven by the REFERRED player's progress
-- ---------------------------------------------------------------------------------------------
local checking = {}
function VP.onReferredProgress(cid)
    if checking[cid] then return end
    local row = MySQL.single.await("SELECT id, referrer_cid, stage, status FROM vbrp_referrals WHERE referred_cid = ? AND status IN ('pending','active')", { cid })
    if not row then return end
    checking[cid] = true
    local ok, err = pcall(function()
        local minutes = econ('GetStat', target(cid), Config.PlaytimeStat) or 0
        local level = highestLevel(cid)
        local stages = R.Stages
        local stage = row.stage
        while stages[stage + 1] do
            local s = stages[stage + 1]
            if minutes < s.minutes or level < s.anyLevel then break end
            local coins = stageCoins(s)
            local last = (stage + 1) >= #stages
            local newStatus = last and 'complete' or 'active'
            -- claim the stage atomically first, pay second (restore on payment failure)
            local took = MySQL.update.await(
                "UPDATE vbrp_referrals SET stage = ?, status = ?, rewarded_at = NOW(), coins_paid = coins_paid + ? WHERE id = ? AND stage = ? AND status IN ('pending','active')",
                { s.id, newStatus, coins, row.id, stage })
            if took < 1 then break end
            if coins > 0 then
                local paid = econ('AddCoins', target(row.referrer_cid), coins, ('referral:%d:stage%d'):format(row.id, s.id), 'vbrp-progression')
                if not paid then
                    MySQL.update.await("UPDATE vbrp_referrals SET stage = ?, status = ?, coins_paid = coins_paid - ? WHERE id = ?", { stage, row.status, coins, row.id })
                    print(('[vbrp-progression] referral payout failed, will retry (id %d stage %d)'):format(row.id, s.id))
                    break
                end
            end
            stage = s.id
            refLog('Referral stage paid', {
                { name = 'Referral', value = '#' .. row.id, inline = true }, { name = 'Referrer', value = row.referrer_cid, inline = true },
                { name = 'Referred', value = cid, inline = true }, { name = 'Stage', value = ('%d (%s)'):format(s.id, s.label), inline = true },
                { name = 'Coins', value = tostring(coins) .. ' BC', inline = true } }, 5763719)
            toast(row.referrer_cid, 'reward', 'Referral reward', ('%s reached "%s": +%d BC'):format(VP.charName(cid), s.label, coins), 7000)
            if s.id == 1 then econ('IncStat', target(row.referrer_cid), 'referrals_completed', 1) end
        end
    end)
    checking[cid] = nil
    if not ok then print('[vbrp-progression] referral progress error: ' .. tostring(err)) end
end

function VP.onPlayerLoaded(player)
    local cid = player.PlayerData.citizenid
    local src = player.PlayerData.source
    local ok, err = pcall(function()
        storeFingerprint(cid, fingerprint(src))
        ensureCode(cid)
    end)
    if not ok then print('[vbrp-progression] fingerprint error: ' .. tostring(err)) end
    VP.onReferredProgress(cid)
end

function VP.initReferral()
    getSalt()
end

-- ---------------------------------------------------------------------------------------------
-- state for the NUI / export
-- ---------------------------------------------------------------------------------------------
local function referralRows(cid)
    local rows = MySQL.query.await(
        'SELECT id, referred_cid, status, stage, coins_paid, UNIX_TIMESTAMP(created_at) AS created FROM vbrp_referrals WHERE referrer_cid = ? ORDER BY id DESC LIMIT 50', { cid }) or {}
    local out, earned = {}, 0
    for _, r in ipairs(rows) do
        earned = earned + (r.coins_paid or 0)
        out[#out + 1] = { id = r.id, name = VP.charName(r.referred_cid), status = r.status, stage = r.stage, stages = #R.Stages, coinsPaid = r.coins_paid, createdAt = r.created }
    end
    return out, earned
end

function VP.referralState(src, cid)
    local code = ensureCode(cid)
    local list, earned = referralRows(cid)
    local today = MySQL.scalar.await(
        "SELECT COUNT(*) FROM vbrp_referrals WHERE referrer_cid = ? AND status <> 'revoked' AND created_at > (NOW() - INTERVAL 1 DAY)", { cid }) or 0
    local total = MySQL.scalar.await("SELECT COUNT(*) FROM vbrp_referrals WHERE referrer_cid = ? AND status <> 'revoked'", { cid }) or 0
    local can, why = eligibility(src, cid)
    local mine = MySQL.single.await(
        'SELECT id, referrer_cid, stage, status, UNIX_TIMESTAMP(created_at) AS created FROM vbrp_referrals WHERE referred_cid = ?', { cid })
    local referredBy
    if mine then
        referredBy = { name = VP.charName(mine.referrer_cid), status = mine.status, stage = mine.stage, createdAt = mine.created }
    end
    local welcome = VP.rewardParts(R.Welcome)
    return {
        code = code, canRedeem = can == true, redeemReason = (not can) and why or nil, referredBy = referredBy,
        referrals = list, totalEarned = earned, today = today, total = total,
        maxPerDay = R.MaxPerDay, maxTotal = R.MaxTotal, windowHours = R.WindowHours,
        stages = stageList(), welcome = welcome,
        progress = {
            minutes = econ('GetStat', target(cid), Config.PlaytimeStat) or 0,
            level = highestLevel(cid),
        },
    }
end

-- ---------------------------------------------------------------------------------------------
-- callbacks + command
-- ---------------------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('vbrp-prog:cb:redeem', function(src, cb, code)
    local cid, limited = VP.guard(src, 'prog_redeem', R.RateLimit.window, R.RateLimit.max)
    if not cid then return cb({ ok = false, error = limited and 'Slow down.' or 'Not loaded.' }) end
    if type(code) ~= 'string' or #code > 24 then return cb({ ok = false, error = 'Invalid code.' }) end
    local ok, msg = redeem(src, code)
    cb({ ok = ok, message = ok and msg or nil, error = (not ok) and msg or nil, state = VP.buildState(src) })
end)

RegisterCommand('referral', function(src, args)
    if src == 0 then return end
    local cid, limited = VP.guard(src, 'prog_refcmd', R.RateLimit.window, R.RateLimit.max)
    if not cid then
        if limited then TriggerClientEvent('vbrp:client:toast', src, 'error', 'Slow down', 'Try again in a moment.', 3000) end
        return
    end
    local arg = args[1]
    if arg and #arg <= 24 then
        local ok, msg = redeem(src, arg)
        TriggerClientEvent('vbrp:client:toast', src, ok and 'success' or 'error', ok and 'Referral accepted' or 'Referral', msg or '', 7000)
        if ok then VP.openFor(src, 'referral') end
        return
    end
    VP.openFor(src, 'referral')
end, false)

-- ---------------------------------------------------------------------------------------------
-- exports (contract)
-- ---------------------------------------------------------------------------------------------
exports('GetReferralInfo', function(src)
    local s = tonumber(src)
    local cid = s and cidOf(s) or (type(src) == 'string' and src or nil)
    if not cid then return nil end
    local pseudo = s or srcOf(cid)
    return VP.referralState(pseudo or 0, cid)
end)

exports('AdminListReferrals', function(filter)
    filter = type(filter) == 'table' and filter or {}
    local where, params = { '1=1' }, {}
    if type(filter.status) == 'string' then where[#where + 1] = 'status = ?'; params[#params + 1] = filter.status end
    if type(filter.referrer) == 'string' then where[#where + 1] = 'referrer_cid = ?'; params[#params + 1] = filter.referrer end
    if type(filter.referred) == 'string' then where[#where + 1] = 'referred_cid = ?'; params[#params + 1] = filter.referred end
    local limit = math.min(math.max(math.floor(tonumber(filter.limit) or 100), 1), 500)
    local offset = math.max(math.floor(tonumber(filter.offset) or 0), 0)
    local wsql = table.concat(where, ' AND ')
    local total = MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_referrals WHERE ' .. wsql, params) or 0
    params[#params + 1] = limit
    params[#params + 1] = offset
    local rows = MySQL.query.await(
        'SELECT id, referrer_cid, referred_cid, code, status, stage, coins_paid, UNIX_TIMESTAMP(created_at) AS created_at, UNIX_TIMESTAMP(rewarded_at) AS rewarded_at, UNIX_TIMESTAMP(revoked_at) AS revoked_at, revoked_by FROM vbrp_referrals WHERE '
        .. wsql .. ' ORDER BY id DESC LIMIT ? OFFSET ?', params) or {}
    for _, r in ipairs(rows) do
        r.referrer_name = VP.charName(r.referrer_cid)
        r.referred_name = VP.charName(r.referred_cid)
    end
    return { total = total, rows = rows }
end)

-- AdminRevokeReferral(id, actor, clawback): marks the referral revoked; when clawback is true it also removes the BC already paid to the referrer.
-- Returns ok, info (info = { clawed = n, wanted = n } or error string)
exports('AdminRevokeReferral', function(id, actor, clawback)
    if not isInt(id) or id < 1 then return false, 'invalid_id' end
    actor = tostring(actor or 'admin'):sub(1, 64)
    local row = MySQL.single.await('SELECT id, referrer_cid, referred_cid, status, coins_paid FROM vbrp_referrals WHERE id = ?', { id })
    if not row then return false, 'not_found' end
    if row.status == 'revoked' then return false, 'already_revoked' end
    local took = MySQL.update.await("UPDATE vbrp_referrals SET status = 'revoked', revoked_at = NOW(), revoked_by = ? WHERE id = ? AND status <> 'revoked'", { actor, id })
    if took < 1 then return false, 'already_revoked' end
    local info = { clawed = 0, wanted = 0 }
    if clawback and (row.coins_paid or 0) > 0 then
        info.wanted = row.coins_paid
        local ok = econ('RemoveCoins', target(row.referrer_cid), row.coins_paid, 'referral_clawback:' .. id, actor)
        if ok then info.clawed = row.coins_paid end
    end
    econ('Audit', actor, 'referral_revoke', tostring(id), json.encode({ referrer = row.referrer_cid, referred = row.referred_cid, clawback = info }), 2)
    refLog('Referral revoked', {
        { name = 'Referral', value = '#' .. id, inline = true }, { name = 'Actor', value = actor, inline = true },
        { name = 'Referrer', value = row.referrer_cid, inline = true }, { name = 'Referred', value = row.referred_cid, inline = true },
        { name = 'Clawback', value = ('%d / %d BC'):format(info.clawed, info.wanted), inline = true } }, 15158332)
    return true, info
end)

-- AdminReleaseReferral(id, actor): releases a 'held' (burst-flagged) referral back to 'pending' so payouts resume.
exports('AdminReleaseReferral', function(id, actor)
    if not isInt(id) or id < 1 then return false, 'invalid_id' end
    actor = tostring(actor or 'admin'):sub(1, 64)
    local took = MySQL.update.await("UPDATE vbrp_referrals SET status = IF(stage > 0, 'active', 'pending') WHERE id = ? AND status = 'held'", { id })
    if took < 1 then return false, 'not_held' end
    econ('Audit', actor, 'referral_release', tostring(id), '{}', 1)
    return true
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    badCodes[src] = nil
end)
AddEventHandler('playerDropped', function()
    badCodes[source] = nil
end)
