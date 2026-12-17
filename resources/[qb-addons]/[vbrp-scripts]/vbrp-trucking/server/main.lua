-- ============================================================================
--  vbrp-trucking  -  server core: helpers shared by server/trucking.lua
--  Action model (one active action per player): the client asks to START, the server validates everything and
--  answers with a one-time nonce + duration, the client plays the progress bar and reports "finished" with the
--  nonce. The server accepts only after duration * minElapsedFactor on ITS clock and re-validates everything.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

VT = { QBCore = QBCore }
VT.Active = {}        -- [src] = { nonce, kind, startedAt, duration, ... }

local nonceSeq = 0
local lastStart = {}  -- [src] = ms
local localRate = {}  -- fallback limiter when the economy resource is unavailable

function VT.Dbg(...)
    if Config.Debug then print('^3[vbrp-trucking]^0', ...) end
end

-- ---------------------------------------------------------------------------
--  Economy bridge (every call wrapped in pcall: trucking must not break if the economy hiccups)
-- ---------------------------------------------------------------------------
function VT.Eco(name, ...)
    local args = { ... }
    local ok, a, b, c = pcall(function()
        local e = exports[Config.Economy]
        return e[name](e, table.unpack(args))
    end)
    if not ok then
        VT.Dbg('economy call failed', name, a)
        return nil
    end
    return a, b, c
end

function VT.Flag(src, code, detail, severity)
    VT.Eco('Flag', src, 'trucking_' .. code, detail, severity or 1)
end

--- true = allowed
function VT.RateOK(src, key, windowSec, maxCalls)
    local r = VT.Eco('RateLimit', src, key, windowSec, maxCalls)
    if r ~= nil then return r == true end
    local now = GetGameTimer()
    local k = tostring(src) .. key
    local list = localRate[k] or {}
    local fresh = {}
    for _, t in ipairs(list) do if now - t < windowSec * 1000 then fresh[#fresh + 1] = t end end
    if #fresh >= maxCalls then localRate[k] = fresh; return false end
    fresh[#fresh + 1] = now
    localRate[k] = fresh
    return true
end

function VT.Toast(src, kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerClientEvent('vbrp:client:toast', src, kind, title, msg, ms or 5000)
    else
        TriggerClientEvent('QBCore:Notify', src, (title and (title .. ': ') or '') .. tostring(msg or ''),
            kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 5000)
    end
end

function VT.Finite(n)
    return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

function VT.Int(n)
    return VT.Finite(n) and n == math.floor(n)
end

function VT.GetPlayer(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

--- alive and free (not dead / last stand / cuffed)
function VT.Capable(Player)
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return false end
    local ped = GetPlayerPed(Player.PlayerData.source)
    if not ped or ped == 0 then return false end
    return true
end

--- Horizontal reach + vertical tolerance, plus the economy's NearCoords as a coarse 3D sanity check.
function VT.Near(src, coords, reach, ztol)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    local dx, dy = c.x - coords.x, c.y - coords.y
    if math.sqrt(dx * dx + dy * dy) > reach then return false end
    ztol = ztol or 12.0
    if math.abs(c.z - coords.z) > ztol then return false end
    local ok = VT.Eco('NearCoords', src, vec3(coords.x, coords.y, coords.z), reach + ztol + 1.0)
    if ok == false then return false end
    return true
end

function VT.Level(src)
    local p = VT.Eco('GetProgress', src, Config.Track)
    return (p and tonumber(p.level)) or 0
end

function VT.Name(Player)
    local ci = Player.PlayerData.charinfo
    return ci and ((ci.firstname or '?') .. ' ' .. (ci.lastname or '')) or Player.PlayerData.citizenid
end

-- ---------------------------------------------------------------------------
--  Inventory helpers (qb-inventory)
-- ---------------------------------------------------------------------------
function VT.Inv() return exports['qb-inventory'] end

function VT.Count(src, item)
    local ok, n = pcall(function() return VT.Inv():GetItemCount(src, item) end)
    return (ok and tonumber(n)) or 0
end

function VT.CanAdd(src, item, amount)
    local ok, r = pcall(function() return VT.Inv():CanAddItem(src, item, amount) end)
    return ok and r == true
end

function VT.AddItem(src, item, amount, info, reason)
    local ok, r = pcall(function() return VT.Inv():AddItem(src, item, amount, false, info or false, reason or 'vbrp-trucking') end)
    return ok and r == true
end

function VT.RemoveItem(src, item, amount, reason)
    local ok, r = pcall(function() return VT.Inv():RemoveItem(src, item, amount, false, reason or 'vbrp-trucking') end)
    return ok and r == true
end

-- ---------------------------------------------------------------------------
--  Actions (nonce, one active per player)
-- ---------------------------------------------------------------------------
local function newNonce()
    nonceSeq = nonceSeq + 1
    return ('%x%06x%06x'):format(nonceSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end

local function expired(a)
    return GetGameTimer() > a.startedAt + a.duration + Config.Anti.nonceTtlExtraSec * 1000
end

function VT.GetActive(src)
    local a = VT.Active[src]
    if a and expired(a) then
        VT.Active[src] = nil
        return nil
    end
    return a
end

--- Start gate shared by every action. Returns true or false, reason.
function VT.CanStart(src)
    if VT.GetActive(src) then return false, 'busy' end
    local now = GetGameTimer()
    if lastStart[src] and now - lastStart[src] < Config.Anti.startGapMs then return false, 'cooldown' end
    if not VT.RateOK(src, 'trucking_start', Config.Anti.rateWindowSec, Config.Anti.rateMax) then return false, 'rate' end
    lastStart[src] = now
    return true
end

function VT.BeginAction(src, kind, durationMs, extra)
    local a = extra or {}
    a.nonce, a.kind = newNonce(), kind
    a.startedAt, a.duration = GetGameTimer(), durationMs
    VT.Active[src] = a
    return a
end

function VT.ClearAction(src)
    VT.Active[src] = nil
end

--- Validate a "finished" report. Returns the action (and clears it) or nil, reason.
function VT.TakeAction(src, nonce, kind)
    local a = VT.Active[src]
    if type(nonce) ~= 'string' or #nonce > 40 then
        VT.Flag(src, 'bad_nonce', 'type/length', 2)
        return nil, 'bad'
    end
    if not a or a.nonce ~= nonce or a.kind ~= kind then
        VT.Flag(src, 'nonce_mismatch', ('kind=%s'):format(tostring(kind)), 2)
        return nil, 'bad'
    end
    local elapsed = GetGameTimer() - a.startedAt
    if elapsed > a.duration + Config.Anti.nonceTtlExtraSec * 1000 then
        VT.Active[src] = nil
        return nil, 'expired'
    end
    if elapsed < a.duration * Config.Anti.minElapsedFactor then
        VT.Active[src] = nil
        VT.Flag(src, 'too_fast', ('kind=%s elapsed=%dms need=%dms'):format(kind, elapsed, a.duration), 2)
        return nil, 'fast'
    end
    VT.Active[src] = nil
    return a
end

RegisterNetEvent('vbrp-trucking:server:cancel', function(nonce)
    local src = source
    local a = VT.Active[src]
    if a and type(nonce) == 'string' and a.nonce == nonce then
        VT.Active[src] = nil
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    VT.Active[src] = nil
    lastStart[src] = nil
    if VT.OnPlayerDropped then VT.OnPlayerDropped(src) end
end)
