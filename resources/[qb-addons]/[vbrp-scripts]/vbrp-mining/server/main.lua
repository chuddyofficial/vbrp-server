-- ============================================================================
--  vbrp-mining  -  server core: helpers shared by server/mining.lua and server/job.lua
--  Action model (one active action per player): the client asks to START (server validates everything and
--  answers with a one-time nonce + duration), plays animation + progress bar, then reports "finished" with the
--  nonce. The server accepts only after duration * minElapsedFactor on ITS clock and re-validates position,
--  tool and node before it grants anything.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

VM = { QBCore = QBCore }
VM.Active = {}        -- [src] = { nonce, kind, startedAt, duration, ... }

local nonceSeq = 0
local lastStart = {}  -- [src] = ms
local localRate = {}  -- fallback limiter when the economy resource is unavailable

function VM.Dbg(...)
    if Config.Debug then print('^3[vbrp-mining]^0', ...) end
end

-- ---------------------------------------------------------------------------
--  Economy bridge (every call wrapped in pcall: mining must not break if the economy hiccups)
-- ---------------------------------------------------------------------------
function VM.Eco(name, ...)
    local args = { ... }
    local ok, a, b, c = pcall(function()
        local e = exports[Config.Economy]
        return e[name](e, table.unpack(args))
    end)
    if not ok then
        VM.Dbg('economy call failed', name, a)
        return nil
    end
    return a, b, c
end

function VM.Flag(src, code, detail, severity)
    VM.Eco('Flag', src, 'mining_' .. code, detail, severity or 1)
end

--- true = allowed
function VM.RateOK(src, key, windowSec, maxCalls)
    local r = VM.Eco('RateLimit', src, key, windowSec, maxCalls)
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

function VM.Toast(src, kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerClientEvent('vbrp:client:toast', src, kind, title, msg, ms or 5000)
    else
        TriggerClientEvent('QBCore:Notify', src, (title and (title .. ': ') or '') .. tostring(msg or ''),
            kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 5000)
    end
end

function VM.Finite(n)
    return type(n) == 'number' and n == n and n > -math.huge and n < math.huge
end

function VM.Int(n)
    return VM.Finite(n) and n == math.floor(n)
end

function VM.GetPlayer(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

--- alive, free and on foot (or not, when allowVehicle)
function VM.Capable(Player, allowVehicle)
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return false end
    local ped = GetPlayerPed(Player.PlayerData.source)
    if not ped or ped == 0 then return false end
    if not allowVehicle and GetVehiclePedIsIn(ped, false) ~= 0 then return false end
    return true
end

--- Horizontal reach + vertical tolerance, plus the economy's NearCoords as a coarse 3D sanity check.
function VM.Near(src, coords, reach, ztol)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    local dx, dy = c.x - coords.x, c.y - coords.y
    if math.sqrt(dx * dx + dy * dy) > reach then return false end
    if math.abs(c.z - coords.z) > (ztol or Config.Anti.zTolerance) then return false end
    local ok = VM.Eco('NearCoords', src, coords, reach + (ztol or Config.Anti.zTolerance) + 1.0)
    if ok == false then return false end
    return true
end

function VM.MiningLevel(src)
    local p = VM.Eco('GetProgress', src, Config.Track)
    return (p and tonumber(p.level)) or 0
end

function VM.IsOnDutyMiner(Player)
    local job = Player.PlayerData.job
    return job and job.name == Config.Job.name and job.onduty == true
end

-- ---------------------------------------------------------------------------
--  Inventory helpers (qb-inventory)
-- ---------------------------------------------------------------------------
function VM.Inv() return exports['qb-inventory'] end

function VM.Count(src, item)
    local ok, n = pcall(function() return VM.Inv():GetItemCount(src, item) end)
    return (ok and tonumber(n)) or 0
end

function VM.HasAny(src, list)
    for _, name in ipairs(list) do
        if VM.Count(src, name) > 0 then return true end
    end
    return false
end

--- First tool stack of `toolName` with durability left. Returns slot, durability, item or nil.
function VM.FindTool(src, toolName)
    local cfg = Config.Tools[toolName]
    if not cfg then return nil end
    local ok, items = pcall(function() return VM.Inv():GetItemsByName(src, toolName) end)
    if not ok or type(items) ~= 'table' then return nil end
    for _, it in ipairs(items) do
        local dur = it.info and tonumber(it.info.durability)
        if dur == nil then dur = cfg.maxDurability end
        if dur > 0 and it.slot then return it.slot, dur, it end
    end
    return nil
end

--- Re-read a specific slot (the client cannot swap tools mid action).
function VM.ToolAtSlot(src, toolName, slot)
    local ok, it = pcall(function() return VM.Inv():GetItemBySlot(src, slot) end)
    if not ok or not it or it.name ~= toolName then return nil end
    local cfg = Config.Tools[toolName]
    local dur = it.info and tonumber(it.info.durability)
    if dur == nil then dur = cfg.maxDurability end
    if dur <= 0 then return nil end
    return it, dur
end

--- Remove `amount` durability. Returns remainingPercent (0 = broke and removed).
function VM.WearTool(src, toolName, slot, amount)
    local cfg = Config.Tools[toolName]
    local it, dur = VM.ToolAtSlot(src, toolName, slot)
    if not it then return 0 end
    local newDur = dur - amount
    if newDur <= 0 then
        pcall(function() VM.Inv():RemoveItem(src, toolName, 1, slot, 'vbrp-mining: tool broke') end)
        return 0
    end
    local info = {}
    for k, v in pairs(it.info or {}) do info[k] = v end
    info.durability = newDur
    pcall(function() VM.Inv():SetItemData(src, toolName, 'info', info, slot) end)
    return math.max(1, math.floor(newDur / cfg.maxDurability * 100 + 0.5))
end

function VM.CanAdd(src, item, amount)
    local ok, r = pcall(function() return VM.Inv():CanAddItem(src, item, amount) end)
    return ok and r == true
end

--- Largest amount (<= want) of `item` the player can still carry (weight + slots), 0 if none.
function VM.MaxAddable(src, item, want)
    local def = QBCore.Shared.Items[item]
    if not def then return 0 end
    local okF, free = pcall(function() return VM.Inv():GetFreeWeight(src) end)
    local n = want
    if okF and tonumber(free) and (def.weight or 0) > 0 then
        n = math.min(n, math.floor(tonumber(free) / def.weight))
    end
    while n > 0 and not VM.CanAdd(src, item, n) do n = n - 1 end
    return math.max(0, n)
end
function VM.AddItem(src, item, amount, reason)
    local ok, r = pcall(function() return VM.Inv():AddItem(src, item, amount, false, false, reason or 'vbrp-mining') end)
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

--- Active action of a player (drops it, and runs its release hook, when stale).
function VM.GetActive(src)
    local a = VM.Active[src]
    if a and expired(a) then
        VM.ClearAction(src)
        return nil
    end
    return a
end

--- Start gate shared by every action. Returns true or false, reason.
function VM.CanStart(src)
    if VM.GetActive(src) then return false, 'busy' end
    local now = GetGameTimer()
    if lastStart[src] and now - lastStart[src] < Config.Anti.startGapMs then return false, 'cooldown' end
    if not VM.RateOK(src, 'mining_start', Config.Anti.rateWindowSec, Config.Anti.rateMax) then return false, 'rate' end
    lastStart[src] = now
    return true
end

function VM.BeginAction(src, kind, durationMs, extra)
    local a = extra or {}
    a.nonce, a.kind = newNonce(), kind
    a.startedAt, a.duration = GetGameTimer(), durationMs
    VM.Active[src] = a
    return a
end

function VM.ClearAction(src)
    local a = VM.Active[src]
    VM.Active[src] = nil
    if a and a.release then pcall(a.release, src, a) end
end

--- Validate a "finished" report. Returns the action (and clears it) or nil, reason.
function VM.TakeAction(src, nonce, kind)
    local a = VM.Active[src]
    if type(nonce) ~= 'string' or #nonce > 40 then
        VM.Flag(src, 'bad_nonce', 'type/length', 2)
        return nil, 'bad'
    end
    if not a or a.nonce ~= nonce or a.kind ~= kind then
        VM.Flag(src, 'nonce_mismatch', ('kind=%s'):format(tostring(kind)), 2)
        return nil, 'bad'
    end
    local elapsed = GetGameTimer() - a.startedAt
    if elapsed > a.duration + Config.Anti.nonceTtlExtraSec * 1000 then
        VM.ClearAction(src)
        return nil, 'expired'
    end
    if elapsed < a.duration * Config.Anti.minElapsedFactor then
        VM.ClearAction(src)
        VM.Flag(src, 'too_fast', ('kind=%s elapsed=%dms need=%dms'):format(kind, elapsed, a.duration), 2)
        return nil, 'fast'
    end
    VM.Active[src] = nil
    if a.release then pcall(a.release, src, a) end
    return a
end

RegisterNetEvent('vbrp-mining:server:cancel', function(nonce)
    local src = source
    local a = VM.Active[src]
    if a and type(nonce) == 'string' and a.nonce == nonce then
        VM.ClearAction(src)
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    VM.ClearAction(src)
    lastStart[src] = nil
    if VM.OnPlayerDropped then VM.OnPlayerDropped(src) end
end)