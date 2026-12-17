--[[
    Apex Scriptz — apex_pausemenu — Framework Bridge
    ────────────────────────────────────────────────────────────
    Auto-detects ESX Legacy | QBCore | QBox and exposes ONE
    framework-agnostic surface (`Bridge`) used by the client and
    server. This is a READ-ONLY bridge — a pause menu never mutates
    money or jobs, it only reports them — so there is intentionally
    no Add/Remove money here (unlike apex_banking).

    Hard rule: a missing/half-loaded framework must NEVER throw. Every
    framework call is wrapped in pcall or nil-guarded, and there is a
    full STANDALONE fallback so the menu still opens with sane data on
    a server with no supported framework at all.

    Public surface:
        Bridge.framework            ('esx' | 'qb' | 'qbx' | 'standalone')
        Bridge.isESX / isQB / isQBX / isStandalone
        Bridge:GetCore()                          → core obj (or nil standalone)
        Bridge:GetPlayer(src)                      SERVER
        Bridge:GetPlayerData()                     CLIENT
        Bridge:GetIdentifier(src)                  SERVER → string
        Bridge:GetCharName(src|nil)                friendly char name
        Bridge:GetJob(src|nil)                     → { name,label,grade,grade_label }
        Bridge:GetGang(src|nil)                    → { name,label } or nil (ESX/standalone)
        Bridge:GetMoney(src, 'cash'|'bank')        SERVER → number
        Bridge:GetGroup(src|nil)                   → string ('user'|'admin'|...)
        Bridge:GetAllPlayers()                     server ids list (both sides best-effort)
]]

Bridge = Bridge or {}

-- ─── Detection ─────────────────────────────────────────────
-- Honour an explicit Config.framework override; otherwise probe the
-- running resources in priority order. 'standalone' is returned when
-- nothing supported is started so the rest of the file can branch on it.
local function detect()
    local forced = (Config and Config.framework) or 'auto'
    if forced ~= 'auto' then return forced end
    if GetResourceState('qbx_core')    == 'started' then return 'qbx' end
    if GetResourceState('qb-core')     == 'started' then return 'qb'  end
    if GetResourceState('es_extended') == 'started' then return 'esx' end
    return 'standalone'
end

Bridge.framework     = detect()
Bridge.isESX         = Bridge.framework == 'esx'
Bridge.isQBX         = Bridge.framework == 'qbx'
Bridge.isQB          = Bridge.framework == 'qb' or Bridge.framework == 'qbx'
Bridge.isStandalone  = Bridge.framework == 'standalone'

-- ─── Lazy core getter ──────────────────────────────────────
-- Resolved once on first use and cached. Wrapped in pcall because a
-- framework can be "started" but not yet expose its export during the
-- early resource boot window.
local _core
local _coreRetryAt = 0                   -- GetGameTimer() ms before which we don't re-probe
function Bridge:GetCore()
    if _core then return _core end
    if self.isStandalone then return nil end
    local now = GetGameTimer()
    if now < _coreRetryAt then return nil end
    local ok, core = pcall(function()
        -- QBox included. qbx_core exposes NO core object under its own resource
        -- name: its QB compatibility layer registers the legacy exports under the
        -- hardcoded name 'qb-core' (its manifest carries `provide 'qb-core'`), so
        -- exports['qbx_core']:GetCoreObject() raises "No such export" and the pcall
        -- below would swallow it — leaving job/gang/money/cid on their fallbacks
        -- with nothing logged. isQB is true for qbx as well (see above), so QBox
        -- deliberately falls through to the qb-core line.
        if self.isQB  then return exports['qb-core']:GetCoreObject() end
        return exports['es_extended']:getSharedObject()
    end)
    -- ─── QBox ONLY: that compat layer sits behind a convar ─────
    -- bridge/qb/server/main.lua and bridge/qb/client/main.lua BOTH open with
    --     if GetConvar('qbx:enablebridge', 'true') == 'false' then return end
    -- and the createQbExport('GetCoreObject', …) registration lives at the
    -- BOTTOM of those same files, so `setr qbx:enablebridge false` (documented
    -- and supported) skips it and the call above raises "No such export".
    -- qbx_core's OWN exports are never gated, so synthesise the small slice of
    -- the core object this bridge actually uses.
    if (not ok or type(core) ~= 'table') and self.isQBX and IsDuplicityVersion() then
        ok, core = pcall(function()
            return {
                Functions = {
                    GetPlayer     = function(s) return exports.qbx_core:GetPlayer(s) end,
                    GetPermission = function(s) return exports.qbx_core:GetPermission(s) end,
                    GetPlayers    = function()
                        local ids = {}
                        for id in pairs(exports.qbx_core:GetQBPlayers() or {}) do
                            ids[#ids + 1] = id
                        end
                        return ids
                    end,
                },
            }
        end)
    end

    -- Cache SUCCESS only. The previous `_core = (ok and core) or false` latched
    -- the FAILURE for the whole resource lifetime: one probe landing in the boot
    -- window (or during a `restart qb-core`) left every getter on its fallback —
    -- job 'Unemployed', gang 'NONE', cash/bank 0, cid = server id — silently and
    -- permanently. Back off for 5s instead of retry-storming.
    if not ok or type(core) ~= 'table' then
        _coreRetryAt = now + 5000
        return nil
    end
    _core = core
    return _core
end

-- ─── Live re-detection ─────────────────────────────────────
-- detect() runs exactly ONCE, at file load, and fxmanifest declares no
-- framework dependency. On a server that starts apex_pausemenu BEFORE its
-- core, the bridge would latch 'standalone' for the whole uptime and every
-- getter would silently return its standalone constant. Re-probe whenever a
-- supported core starts or stops, and drop the cached core object with it.
-- qb-core also hands out a REBUILT core table on reload and announces it with
-- a local TriggerEvent, which is why AddEventHandler (not RegisterNetEvent)
-- is what receives it.
local function refreshFramework()
    _core                = nil
    Bridge.framework     = detect()
    Bridge.isESX         = Bridge.framework == 'esx'
    Bridge.isQBX         = Bridge.framework == 'qbx'
    Bridge.isQB          = Bridge.framework == 'qb' or Bridge.framework == 'qbx'
    Bridge.isStandalone  = Bridge.framework == 'standalone'
end

local function onFrameworkCycle(res)
    if res == 'qbx_core' or res == 'qb-core' or res == 'es_extended' then
        refreshFramework()
    end
end
AddEventHandler('onResourceStart', onFrameworkCycle)
AddEventHandler('onResourceStop',  onFrameworkCycle)
AddEventHandler(IsDuplicityVersion() and 'QBCore:Server:UpdateObject'
                                      or 'QBCore:Client:UpdateObject', function()
    _core = nil
end)

-- ════════════════════════════════════════════════════════════
-- CLIENT
-- ════════════════════════════════════════════════════════════
if not IsDuplicityVersion() then

    -- Raw player-data table for the local player (shape varies per fw).
    function Bridge:GetPlayerData()
        if self.isStandalone then return {} end
        local core = self:GetCore()
        if not core then return {} end
        local ok, pd = pcall(function()
            if self.isQB or self.isQBX then return core.Functions.GetPlayerData() end
            return core.GetPlayerData()
        end)
        return (ok and pd) or {}
    end

    function Bridge:GetCharName()
        if self.isStandalone then
            -- No character system → fall back to the in-game player name.
            local ok, n = pcall(function() return GetPlayerName(PlayerId()) end)
            return (ok and n) or 'Citizen'
        end
        local pd = self:GetPlayerData() or {}
        if self.isQB or self.isQBX then
            local ci = pd.charinfo or {}
            local full = ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):match('^%s*(.-)%s*$')
            return (full ~= '' and full) or 'Citizen'
        end
        -- ESX
        return (pd.firstName and (pd.firstName .. ' ' .. (pd.lastName or '')))
            or pd.name or 'Citizen'
    end

    function Bridge:GetJob()
        if self.isStandalone then
            return { name = 'civilian', label = 'Civilian', grade = 0, grade_label = '' }
        end
        local pd = self:GetPlayerData() or {}
        local j  = pd.job or {}
        if self.isQB or self.isQBX then
            local grade = j.grade or {}
            return {
                name        = j.name  or 'unemployed',
                label       = j.label or 'Unemployed',
                grade       = grade.level or 0,
                grade_label = grade.name  or '',
            }
        end
        -- ESX: grade label lives in job.grade_label
        return {
            name        = j.name        or 'unemployed',
            label       = j.label       or 'Unemployed',
            grade       = j.grade       or 0,
            grade_label = j.grade_label or '',
        }
    end

    -- QB/QBX carry a gang on PlayerData; ESX/standalone have none → nil.
    function Bridge:GetGang()
        if self.isStandalone or self.isESX then return nil end
        local pd = self:GetPlayerData() or {}
        local g  = pd.gang
        if not g or not g.name or g.name == 'none' then return nil end
        return { name = g.name, label = g.label or g.name }
    end

    -- Client-side group lookup (used for optimistic UI; server still
    -- re-checks every admin action authoritatively).
    function Bridge:GetGroup()
        if self.isStandalone then return 'user' end
        local pd = self:GetPlayerData() or {}
        if self.isQB or self.isQBX then
            return pd.group or (pd.job and pd.job.name == 'admin' and 'admin') or 'user'
        end
        return pd.group or 'user'
    end

-- ════════════════════════════════════════════════════════════
-- SERVER
-- ════════════════════════════════════════════════════════════
else

    function Bridge:GetPlayer(src)
        if self.isStandalone then return nil end
        local core = self:GetCore()
        if not core then return nil end
        local ok, p = pcall(function()
            if self.isQB or self.isQBX then return core.Functions.GetPlayer(src) end
            return core.GetPlayerFromId(src)
        end)
        return (ok and p) or nil
    end

    function Bridge:GetIdentifier(src)
        -- Standalone (or a player the framework can't resolve) → the raw
        -- server id as a string, which is always available and unique.
        local p = self:GetPlayer(src)
        if not p then return tostring(src) end
        local ok, id = pcall(function()
            if self.isQB or self.isQBX then return p.PlayerData and p.PlayerData.citizenid end
            return p.identifier
        end)
        return (ok and id) or tostring(src)
    end

    function Bridge:GetCharName(src)
        local p = self:GetPlayer(src)
        if not p then
            -- Standalone / unresolved → the connection's display name.
            local ok, n = pcall(function() return GetPlayerName(src) end)
            return (ok and n) or 'Unknown'
        end
        local ok, name = pcall(function()
            if self.isQB or self.isQBX then
                local ci = p.PlayerData.charinfo or {}
                return ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):match('^%s*(.-)%s*$')
            end
            return (p.getName and p.getName()) or p.name
        end)
        local n = (ok and name) or nil
        return (n and n ~= '' and n) or 'Citizen'
    end

    function Bridge:GetJob(src)
        if self.isStandalone then
            return { name = 'civilian', label = 'Civilian', grade = 0, grade_label = '' }
        end
        local p = self:GetPlayer(src)
        if not p then return { name = 'unemployed', label = 'Unemployed', grade = 0, grade_label = '' } end
        local ok, job = pcall(function()
            if self.isQB or self.isQBX then
                local j = p.PlayerData.job or {}
                local grade = j.grade or {}
                return { name = j.name, label = j.label, grade = grade.level or 0, grade_label = grade.name or '' }
            end
            local j = p.getJob()
            return { name = j.name, label = j.label, grade = j.grade or 0, grade_label = j.grade_label or '' }
        end)
        if ok and job and job.name then
            -- Normalise nils the callers don't expect.
            job.label       = job.label       or 'Unemployed'
            job.grade       = job.grade       or 0
            job.grade_label = job.grade_label or ''
            return job
        end
        return { name = 'unemployed', label = 'Unemployed', grade = 0, grade_label = '' }
    end

    function Bridge:GetGang(src)
        if self.isStandalone or self.isESX then return nil end
        local p = self:GetPlayer(src)
        if not p then return nil end
        local ok, gang = pcall(function()
            local g = p.PlayerData and p.PlayerData.gang
            if not g or not g.name or g.name == 'none' then return nil end
            return { name = g.name, label = g.label or g.name }
        end)
        return (ok and gang) or nil
    end

    -- Money is READ-ONLY here. account = 'cash' | 'bank'. Anything
    -- unreadable returns 0 so the UI shows a number, never errors.
    function Bridge:GetMoney(src, account)
        if self.isStandalone then return 0 end
        local p = self:GetPlayer(src)
        if not p then return 0 end
        local ok, amount = pcall(function()
            if self.isQB or self.isQBX then
                return p.Functions.GetMoney(account) or 0
            end
            -- ESX
            if account == 'bank' then
                local a = p.getAccount('bank')
                return (a and a.money) or 0
            end
            return p.getMoney() or 0
        end)
        return (ok and tonumber(amount)) or 0
    end

    -- Authoritative server-side group. ESX → xPlayer.getGroup();
    -- QB/QBX → PlayerData.group (their permission system layers ACE on
    -- top, which the server's isAdmin() also checks separately).
    function Bridge:GetGroup(src)
        if self.isStandalone then return 'user' end
        local p = self:GetPlayer(src)
        if not p then return 'user' end
        local ok, group = pcall(function()
            if self.isQB or self.isQBX then
                -- QB/QBX keep the admin level in their PERMISSION system, not
                -- on PlayerData.group (which many forks leave as 'user'). Ask
                -- the core permission API first, normalising its several return
                -- shapes (string, { god=true,... } map, or a list). Fall back
                -- to PlayerData.group, then 'user'.
                local core = self:GetCore()
                if core and core.Functions and core.Functions.GetPermission then
                    local perm = core.Functions.GetPermission(src)
                    if type(perm) == 'string' and perm ~= '' then
                        return perm
                    elseif type(perm) == 'table' then
                        for _, lvl in ipairs({ 'god', 'superadmin', 'admin', 'mod' }) do
                            if perm[lvl] then return lvl end
                        end
                        -- qb-core AND qbx_core return a KEYED map, not a list:
                        -- `perms[v] = true` (qb-core/server/functions.lua:630).
                        -- ipairs() therefore walked ZERO entries, and even if it
                        -- had, tostring(v) is the string "true", not the group
                        -- name — so every permission an owner adds to
                        -- QBCore.Config.Server.Permissions (config.lua:117 openly
                        -- invites it: "Add as many groups as you want here") was
                        -- silently dropped and the player reported as 'user'.
                        -- pairs() + the KEY fixes both, and the value check still
                        -- handles a fork that returns a plain array.
                        for k, v in pairs(perm) do
                            if type(k) == 'string' and k ~= '' then return k end
                            if type(v) == 'string' and v ~= '' then return v end
                        end
                    end
                end
                return (p.PlayerData and p.PlayerData.group) or 'user'
            end
            return (p.getGroup and p.getGroup()) or 'user'
        end)
        return (ok and group) or 'user'
    end
end

-- ════════════════════════════════════════════════════════════
-- SHARED — available on both sides.
-- ════════════════════════════════════════════════════════════
-- SERVER: connected server ids, normalised to NUMBERS (the native returns
-- STRINGS while qb/qbx return numbers — the same call used to hand back two
-- different element types). We prefer the framework's own roster because it
-- filters fully-loaded players.
-- CLIENT: there is NO server-id roster. qb/qbx's client GetPlayers() is just
-- GetActivePlayers() (LOCAL, scope-limited ped indices) and ESX has no client
-- equivalent at all, so the client returns those ped indices — callers must
-- NOT treat them as server ids.
local function toIds(list)
    local ids = {}
    for i = 1, #list do ids[i] = tonumber(list[i]) or list[i] end
    return ids
end

function Bridge:GetAllPlayers()
    if not IsDuplicityVersion() then
        local ok, list = pcall(function() return GetActivePlayers() end)
        return (ok and type(list) == 'table' and list) or {}
    end
    if not self.isStandalone then
        local core = self:GetCore()
        if core then
            local ok, list = pcall(function()
                if self.isQB or self.isQBX then return core.Functions.GetPlayers() end
                -- ESX.GetPlayers is a bare alias of the native, i.e. EVERY
                -- connected session including character-select. The roster that
                -- really filters loaded players is GetExtendedPlayers(nil,nil,true).
                if core.GetExtendedPlayers then return core.GetExtendedPlayers(nil, nil, true) end
                return core.GetPlayers()
            end)
            if ok and type(list) == 'table' then return toIds(list) end
        end
    end
    -- Native fallback (server: ids of connected players; works standalone).
    local ok, players = pcall(function() return GetPlayers() end)
    return (ok and type(players) == 'table' and toIds(players)) or {}
end
