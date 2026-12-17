-- ============================================================================
--  vbrp-fishing  -  server core: helpers shared by fishing.lua / job.lua / market.lua
--  Action model (one active action per player): the client asks to START (server validates everything and answers
--  with a one-time nonce + timings), plays the animation / mini-game, then reports "finished" with the nonce. The
--  server accepts only after duration * minElapsedFactor on ITS clock and decides the catch itself.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

VF = { QBCore = QBCore }
VF.Active = {}
local nonceSeq = 0
local lastStart = {}
local localRate = {}

function VF.Dbg(...)
    if Config.Debug then print('^3[vbrp-fishing]^0', ...) end
end

function VF.Eco(name, ...)
    local args = { ... }
    local ok, a, b, c = pcall(function()
        local e = exports[Config.Economy]
        return e[name](e, table.unpack(args))
    end)
    if not ok then VF.Dbg('economy call failed', name, a); return nil end
    return a, b, c
end

function VF.Flag(src, code, detail, severity)
    VF.Eco('Flag', src, 'fishing_' .. code, detail, severity or 1)
end

--- true = allowed
function VF.RateOK(src, key, windowSec, maxCalls)
    local r = VF.Eco('RateLimit', src, key, windowSec, maxCalls)
    if r ~= nil then return r == true end
    local now = GetGameTimer()
    local k = tostring(src) .. key
    local fresh = {}
    for _, t in ipairs(localRate[k] or {}) do if now - t < windowSec * 1000 then fresh[#fresh + 1] = t end end
    if #fresh >= maxCalls then localRate[k] = fresh; return false end
    fresh[#fresh + 1] = now
    localRate[k] = fresh
    return true
end

function VF.Toast(src, kind, title, msg, ms)
    if GetResourceState('vbrp-ui') == 'started' then
        TriggerClientEvent('vbrp:client:toast', src, kind, title, msg, ms or 5000)
    else
        TriggerClientEvent('QBCore:Notify', src, (title and (title .. ': ') or '') .. tostring(msg or ''),
            kind == 'error' and 'error' or (kind == 'success' and 'success' or 'primary'), ms or 5000)
    end
end

function VF.Finite(n) return type(n) == 'number' and n == n and n > -math.huge and n < math.huge end
function VF.Int(n) return VF.Finite(n) and n == math.floor(n) end

function VF.GetPlayer(src)
    if type(src) ~= 'number' or src <= 0 then return nil end
    local p = QBCore.Functions.GetPlayer(src)
    if not p or not p.PlayerData or not p.PlayerData.citizenid then return nil end
    return p
end

function VF.Capable(Player, allowVehicle)
    local md = Player.PlayerData.metadata
    if md and (md.isdead or md.inlaststand or md.ishandcuffed) then return false end
    local ped = GetPlayerPed(Player.PlayerData.source)
    if not ped or ped == 0 then return false end
    if not allowVehicle and GetVehiclePedIsIn(ped, false) ~= 0 then return false end
    return true
end

--- Horizontal reach + vertical tolerance, plus the economy's NearCoords as a coarse 3D sanity check.
function VF.Near(src, coords, reach, ztol)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = GetEntityCoords(ped)
    local dx, dy = c.x - coords.x, c.y - coords.y
    if math.sqrt(dx * dx + dy * dy) > reach then return false end
    ztol = ztol or Config.Anti.zTolerance
    if math.abs(c.z - coords.z) > ztol then return false end
    local ok = VF.Eco('NearCoords', src, coords, reach + ztol + 1.0)
    if ok == false then return false end
    return true
end

function VF.Progress(src)
    local p = VF.Eco('GetProgress', src, Config.Track)
    return p or { xp = 0, level = 0, nextLevelXp = 0, rep = 0, repTier = 'Newcomer' }
end
function VF.Level(src) return tonumber(VF.Progress(src).level) or 0 end

function VF.IsOnDutyFisher(Player)
    local job = Player.PlayerData.job
    return job and job.name == Config.Job.name and job.onduty == true
end

function VF.JobGrade(Player)
    local job = Player.PlayerData.job
    if job and job.name == Config.Job.name and job.grade then return tonumber(job.grade.level) or 0 end
    return 0
end

-- ---------------------------------------------------------------------------
--  Inventory helpers
-- ---------------------------------------------------------------------------
function VF.Inv() return exports['qb-inventory'] end

function VF.Count(src, item)
    local ok, n = pcall(function() return VF.Inv():GetItemCount(src, item) end)
    return (ok and tonumber(n)) or 0
end

function VF.RemoveItem(src, item, n, reason)
    local ok, r = pcall(function() return VF.Inv():RemoveItem(src, item, n, false, reason or 'vbrp-fishing') end)
    return ok and r == true
end

function VF.CanAdd(src, item, amount)
    local ok, r = pcall(function() return VF.Inv():CanAddItem(src, item, amount) end)
    return ok and r == true
end

function VF.AddItem(src, item, amount, info, reason)
    local ok, r = pcall(function() return VF.Inv():AddItem(src, item, amount, false, info or false, reason or 'vbrp-fishing') end)
    return ok and r == true
end

--- First rod stack with durability left. Returns slot, durability, item or nil.
function VF.FindRod(src)
    local ok, items = pcall(function() return VF.Inv():GetItemsByName(src, 'fishing_rod') end)
    if not ok or type(items) ~= 'table' then return nil end
    for _, it in ipairs(items) do
        local dur = it.info and tonumber(it.info.durability)
        if dur == nil then dur = Config.Rod.maxDurability end
        if dur > 0 and it.slot then return it.slot, dur, it end
    end
    return nil
end

--- Remove `amount` durability from the rod in `slot`. Returns remaining percent (0 = broke).
function VF.WearRod(src, slot, amount)
    local ok, it = pcall(function() return VF.Inv():GetItemBySlot(src, slot) end)
    if not ok or not it or it.name ~= 'fishing_rod' then return 0 end
    local dur = it.info and tonumber(it.info.durability)
    if dur == nil then dur = Config.Rod.maxDurability end
    local newDur = dur - amount
    if newDur <= 0 then
        pcall(function() VF.Inv():RemoveItem(src, 'fishing_rod', 1, slot, 'vbrp-fishing: rod broke') end)
        return 0
    end
    local info = {}
    for k, v in pairs(it.info or {}) do info[k] = v end
    info.durability = newDur
    pcall(function() VF.Inv():SetItemData(src, 'fishing_rod', 'info', info, slot) end)
    return math.max(1, math.floor(newDur / Config.Rod.maxDurability * 100 + 0.5))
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

function VF.GetActive(src)
    local a = VF.Active[src]
    if a and expired(a) then VF.Active[src] = nil; return nil end
    return a
end

function VF.CanStart(src)
    if VF.GetActive(src) then return false, 'busy' end
    local now = GetGameTimer()
    if lastStart[src] and now - lastStart[src] < Config.Anti.startGapMs then return false, 'cooldown' end
    if not VF.RateOK(src, 'fishing_start', Config.Anti.rateWindowSec, Config.Anti.rateMax) then return false, 'rate' end
    lastStart[src] = now
    return true
end

function VF.BeginAction(src, kind, durationMs, extra)
    local a = extra or {}
    a.nonce, a.kind = newNonce(), kind
    a.startedAt, a.duration = GetGameTimer(), durationMs
    VF.Active[src] = a
    return a
end

--- Validate a "finished" report. Returns the action (and clears it) or nil, reason.
function VF.TakeAction(src, nonce, kind)
    local a = VF.Active[src]
    if type(nonce) ~= 'string' or #nonce > 40 then
        VF.Flag(src, 'bad_nonce', 'type/length', 2)
        return nil, 'bad'
    end
    if not a or a.nonce ~= nonce or a.kind ~= kind then
        VF.Flag(src, 'nonce_mismatch', ('kind=%s'):format(tostring(kind)), 2)
        return nil, 'bad'
    end
    local elapsed = GetGameTimer() - a.startedAt
    if elapsed > a.duration + Config.Anti.nonceTtlExtraSec * 1000 then
        VF.Active[src] = nil
        return nil, 'expired'
    end
    if elapsed < a.duration * Config.Anti.minElapsedFactor then
        VF.Active[src] = nil
        VF.Flag(src, 'too_fast', ('kind=%s elapsed=%dms need=%dms'):format(kind, elapsed, a.duration), 2)
        return nil, 'fast'
    end
    VF.Active[src] = nil
    return a
end

RegisterNetEvent('vbrp-fishing:server:cancel', function(nonce)
    local src = source
    local a = VF.Active[src]
    if a and type(nonce) == 'string' and a.nonce == nonce then VF.Active[src] = nil end
end)

AddEventHandler('playerDropped', function()
    local src = source
    VF.Active[src] = nil
    lastStart[src] = nil
    if VF.OnPlayerDropped then VF.OnPlayerDropped(src) end
end)

-- the rod can also be started from the inventory (client validates the zone, server re-validates)
QBCore.Functions.CreateUseableItem('fishing_rod', function(src)
    if not VF.GetPlayer(src) then return end
    TriggerClientEvent('vbrp-fishing:client:useRod', src)
end)

QBCore.Commands.Add('vbrpfishingpos', 'Print your coordinates (admin, fishing setup)', {}, false, function(src)
    if src == 0 then return end
    local c = GetEntityCoords(GetPlayerPed(src))
    local h = GetEntityHeading(GetPlayerPed(src))
    TriggerClientEvent('chat:addMessage', src, { args = { 'vbrp-fishing', ('vec4(%.1f, %.1f, %.1f, %.1f)'):format(c.x, c.y, c.z, h) } })
end, 'admin')
