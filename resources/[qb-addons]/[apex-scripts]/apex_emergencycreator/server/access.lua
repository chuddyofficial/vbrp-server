--[[
    APEX EMERGENCY CREATOR, server/access.lua
    Who may open the CREATOR and save, clear or manage kits. Checked on open
    and on every write, never trusted from the client. Operating the lights
    of a finished vehicle is decided by Config.operate, not here.

    Five independent checks, each with its own switch in Config.access:
    everyone, ace, groups, jobs, identifiers. Access is granted as soon as
    the FIRST ENABLED check says yes, so the methods stack instead of
    competing. Out of the box only `ace` is on.

    The framework is only consulted for groups and jobs, lazily through FW.
]]

Access = Access or {}

local ORDER          = { 'everyone', 'ace', 'groups', 'jobs', 'identifiers' }
local DEFAULT_ACE    = 'apex.emergencycreator'
local OWNER_ACES     = { 'command', 'txadmin.everything', 'group.admin' }
local DEFAULT_GROUPS = { 'owner', 'god', 'superadmin', 'admin' }

local rules  = nil
local grants = {}
local temporary = {}   -- src -> os.time(), set by the OpenFor export

local function tbl(v)
    return type(v) == 'table' and v or {}
end

local function playerName(src)
    local ok, n = pcall(GetPlayerName, src)
    if ok and type(n) == 'string' and n ~= '' then return n end
    return 'player_' .. tostring(src)
end

-- === Rules =================================================================

--- Config.access in one canonical shape. Older shapes (a single `mode`
--- string, `ace` as a plain string) are translated rather than ignored, so
--- an upgraded server keeps its access.
function Access.Rules()
    if rules then return rules end
    local a = tbl(Config and Config.access)

    local out = {
        everyone    = { enabled = tbl(a.everyone).enabled == true },
        ace         = { enabled = false, permissions = {}, acceptOwnerAces = true, ownerAces = {} },
        groups      = { enabled = false, list = {} },
        jobs        = { enabled = false, list = {} },
        identifiers = { enabled = false, list = {} },
    }

    if type(a.ace) == 'table' then
        out.ace.enabled         = a.ace.enabled ~= false
        out.ace.permissions     = tbl(a.ace.permissions)
        out.ace.acceptOwnerAces = a.ace.acceptOwnerAces ~= false
        out.ace.ownerAces       = tbl(a.ace.ownerAces)
        if #out.ace.permissions == 0 and type(a.ace.permission) == 'string' then
            out.ace.permissions = { a.ace.permission }
        end
    elseif type(a.ace) == 'string' then
        out.ace.enabled         = true
        out.ace.permissions     = { a.ace }
        out.ace.acceptOwnerAces = a.aceOnly ~= true
    elseif a.ace == nil then
        out.ace.enabled = true
    end
    if #out.ace.permissions == 0 then out.ace.permissions = { DEFAULT_ACE } end
    if #out.ace.ownerAces == 0 then out.ace.ownerAces = OWNER_ACES end

    local g = tbl(a.groups)
    out.groups.enabled = g.enabled == true
    out.groups.list    = tbl(g.list)
    if #out.groups.list == 0 then out.groups.list = DEFAULT_GROUPS end

    local j = tbl(a.jobs)
    if j.enabled ~= nil or j.list ~= nil then
        out.jobs.enabled = j.enabled == true
        out.jobs.list    = tbl(j.list)
    else
        for k, v in pairs(j) do
            if type(k) == 'string' and tonumber(v) then out.jobs.list[k] = tonumber(v) end
        end
    end

    local i = tbl(a.identifiers)
    out.identifiers.enabled = i.enabled == true
    out.identifiers.list    = tbl(i.list)

    if type(a.mode) == 'string' then
        if a.mode == 'everyone' then
            out.everyone.enabled = true
        elseif a.mode == 'jobs' then
            out.jobs.enabled = true
        elseif a.mode == 'ace' then
            out.ace.enabled = true
            if a.frameworkAdmin ~= false then out.groups.enabled = true end
        end
    end

    rules = out
    return out
end

function Access.Reset()
    rules = nil
    grants = {}
end

function Access.EnabledChecks()
    local a, on = Access.Rules(), {}
    for _, name in ipairs(ORDER) do
        if a[name] and a[name].enabled then on[#on + 1] = name end
    end
    return on
end

-- === The checks ============================================================

local function checkAce(src, c)
    for _, p in ipairs(c.permissions) do
        if IsPlayerAceAllowed(src, p) then return true, 'ace ' .. p end
    end
    if c.acceptOwnerAces then
        for _, p in ipairs(c.ownerAces) do
            if IsPlayerAceAllowed(src, p) then return true, 'owner ace ' .. p end
        end
    end
    return false
end

local function checkGroups(src, c)
    local want = {}
    for _, g in ipairs(c.list) do want[tostring(g):lower()] = true end
    local fw = FW and FW.Detect and FW.Detect() or nil

    if fw == 'es_extended' and FW.Group then
        local ok, g = pcall(FW.Group, src)
        if ok and g and want[tostring(g):lower()] then return true, 'esx group ' .. tostring(g) end
    end

    for _, raw in ipairs(c.list) do
        local g = tostring(raw):lower()
        if (fw == 'qbx_core' or fw == 'qb-core') and FW.HasPermission then
            local ok, res = pcall(FW.HasPermission, src, g)
            if ok and res == true then return true, fw .. ' permission ' .. g end
        end
        for _, ace in ipairs({ g, 'group.' .. g, 'qbcore.' .. g, 'qbx.' .. g }) do
            if IsPlayerAceAllowed(src, ace) then return true, 'ace ' .. ace end
        end
    end
    return false
end

local function checkJobs(src, c)
    if not (FW and FW.Job) then return false end
    local ok, job, grade = pcall(FW.Job, src)
    if not ok or not job then return false end
    local min = c.list[job]
    if min == nil then return false end
    grade = tonumber(grade) or 0
    if grade >= (tonumber(min) or 0) then
        return true, ('job %s grade %d'):format(job, grade)
    end
    return false
end

local function checkIdentifiers(src, c)
    if #c.list == 0 then return false end
    local want = {}
    for _, id in ipairs(c.list) do want[tostring(id):lower()] = true end
    local n = tonumber(GetNumPlayerIdentifiers(src)) or 0
    for i = 0, n - 1 do
        local id = GetPlayerIdentifier(src, i)
        if id and want[tostring(id):lower()] then return true, 'identifier ' .. id end
    end
    return false
end

local CHECKERS = {
    ace = checkAce, groups = checkGroups, jobs = checkJobs, identifiers = checkIdentifiers,
}

-- === Verdicts ==============================================================

function Access.Evaluate(src, report)
    local a = Access.Rules()
    local pass, how = false, nil
    for _, name in ipairs(ORDER) do
        local c = a[name]
        if c and c.enabled then
            local ok, why
            if name == 'everyone' then
                ok, why = true, 'everyone (no restriction)'
            else
                local pok, r1, r2 = pcall(CHECKERS[name], src, c)
                if pok then ok, why = r1, r2 else ok, why = false, nil end
            end
            if report then report[#report + 1] = { name = name, ok = ok == true, why = why } end
            if ok and not pass then
                pass, how = true, why
                if not report then break end
            end
        elseif report then
            report[#report + 1] = { name = name, off = true }
        end
    end
    return pass, how
end

--- The gate. Cached 5 s per player so a burst of writes costs one evaluation.
function Access.IsAllowed(src)
    src = tonumber(src)
    if not src or src <= 0 then return false end
    local t = temporary[src]
    if t and (os.time() - t) < 900 then return true end
    local c = grants[src]
    local now = os.time()
    if c and (now - c.at) < 5 then return c.ok end
    local ok, how = Access.Evaluate(src)
    grants[src] = { at = now, ok = ok == true }
    if ok then ECS.Debug('creator access granted to %s via %s', playerName(src), tostring(how or '?')) end
    return ok == true
end

--- A time-limited pass handed out by the OpenFor export.
function Access.GrantTemporary(src)
    temporary[tonumber(src) or -1] = os.time()
end

function Access.Forget(src)
    grants[src] = nil
    temporary[src] = nil
end

function Access.LicenseHex(src)
    local ok, lic = pcall(GetPlayerIdentifierByType, src, 'license')
    if ok and type(lic) == 'string' and lic ~= '' then return (lic:gsub('^license2?:', '')) end
    return nil
end

-- === Console output ========================================================

function Access.DenyPrint(src)
    local on = Access.EnabledChecks()
    local ace = Access.Rules().ace.permissions[1] or DEFAULT_ACE
    ECS.Warn('creator access denied to %s (id %s) [checks on: %s]', playerName(src), tostring(src),
        #on > 0 and table.concat(on, ', ') or 'NONE, nobody can get in')
    ECS.Info('  to grant it now, run these two lines in the server console (and add them to server.cfg):')
    ECS.Info('    add_ace group.admin %s allow', ace)
    local hex = Access.LicenseHex(src)
    if hex then
        ECS.Info('    add_principal identifier.license:%s group.admin', hex)
    else
        ECS.Info('    add_principal identifier.<license of the player> group.admin')
    end
    ECS.Info('  or run /%s in game to see every check and why it said no.', (Config.commands or {}).access or 'emergencycreator_access')
end

function Access.Banner()
    local a = Access.Rules()
    local on = Access.EnabledChecks()
    if #on == 0 then
        ECS.Fail('every access check is switched off, so NOBODY can open the creator.')
        ECS.Fail('turn one on in Config.access (config.lua) and restart the resource.')
    else
        ECS.Info('creator access checks ^5ON^7: %s', table.concat(on, ', '))
    end
    if a.everyone.enabled then
        ECS.Warn('"everyone" is on: anyone on this server can equip, save and clear vehicles.')
    end
    if a.ace.enabled then
        ECS.Info('  ace: %s%s', table.concat(a.ace.permissions, ', '),
            a.ace.acceptOwnerAces and (' (+ owner aces: ' .. table.concat(a.ace.ownerAces, ', ') .. ')') or '')
        ECS.Info('  grant it with:  add_ace group.admin %s allow', a.ace.permissions[1])
    end
    if a.groups.enabled then ECS.Info('  groups: %s', table.concat(a.groups.list, ', ')) end
    if a.jobs.enabled then
        local names = {}
        for job, grade in pairs(a.jobs.list) do names[#names + 1] = ('%s>=%s'):format(job, tostring(grade)) end
        table.sort(names)
        ECS.Info('  jobs: %s', #names > 0 and table.concat(names, ', ') or 'none listed')
    end
    if a.identifiers.enabled then ECS.Info('  identifiers: %d listed', #a.identifiers.list) end
end

-- === Diagnostic command ====================================================
-- Any player may run it; it only ever reports on the caller. From the
-- console: emergencycreator_access <server id>.

RegisterCommand((Config.commands or {}).access or 'emergencycreator_access', function(src, args)
    local target = tonumber(src) or 0
    if target == 0 then
        target = tonumber(args and args[1]) or 0
        if target == 0 then
            ECS.Warn('usage from the console: %s <server id>', (Config.commands or {}).access or 'emergencycreator_access')
            return
        end
    end
    if GetPlayerName(target) == nil then
        ECS.Fail('no player with server id %s', tostring(target))
        return
    end

    local report = {}
    local pass = Access.Evaluate(target, report)

    ECS.Info('creator access report for %s (id %d): ^5%s^7', playerName(target), target, pass and 'ALLOWED' or 'DENIED')
    for _, r in ipairs(report) do
        if r.off then
            ECS.Info('  %-12s ^3off^7', r.name)
        elseif r.ok then
            ECS.Info('  %-12s ^2PASS^7  %s', r.name, tostring(r.why or ''))
        else
            ECS.Info('  %-12s ^1no^7', r.name)
        end
    end
    ECS.Info('  identifiers (any of these can go in Config.access.identifiers.list):')
    local n = tonumber(GetNumPlayerIdentifiers(target)) or 0
    for i = 0, n - 1 do
        local id = GetPlayerIdentifier(target, i)
        if id then ECS.Info('    %s', id) end
    end
    if not pass then Access.DenyPrint(target) end

    if src ~= 0 then
        ECS.Notify(src,
            pass and 'You have access to the creator. The full report is in the server console.'
                 or 'No access to the creator. The server console now lists every check and why.',
            pass and 'success' or 'error')
    end
end, false)

AddEventHandler('playerDropped', function()
    local src = source
    grants[src] = nil
    temporary[src] = nil
end)

--- Whether this player passes the creator gate, for other resources.
exports('IsPlayerAllowed', function(src)
    local ok, allowed = pcall(Access.IsAllowed, tonumber(src) or -1)
    return ok and allowed == true
end)
