-- Territories and operations: read-only views over qb-gangs (turf ownership, capture progress, drug running) plus the
-- hooks that turn qb-gangs events into reputation. No turf logic is duplicated here.
local QBCore = exports['qb-core']:GetCoreObject()
AddEventHandler('QBCore:Server:UpdateObject', function() QBCore = exports['qb-core']:GetCoreObject() end) -- live gang changes (vbrp-gangadmin)

local cache = { t = 0, turfs = nil, cfg = nil }

--- Snapshot from the qb-gangs exports (staged patch). Returns nil when qb-gangs or the exports are missing.
local function turfSnapshot()
    local now = GetGameTimer()
    if cache.turfs and now - cache.t < 3000 then return cache.turfs, cache.cfg end
    if GetResourceState('qb-gangs') ~= 'started' then return nil end
    local ok, turfs, cfg = pcall(function()
        return exports['qb-gangs']:GetTurfState(), exports['qb-gangs']:GetTurfConfig()
    end)
    if not ok or type(turfs) ~= 'table' then return nil end
    cache.t, cache.turfs, cache.cfg = now, turfs, cfg
    return turfs, cfg
end

local function gangLabel(name)
    if name == nil or name == 'none' then return 'Unclaimed' end
    local g = QBCore.Shared.Gangs[name]
    return g and g.label or name
end

--- Turf summary for one gang, used by the dashboard and the territories page
function VG.TurfSummary(ctx)
    local turfs, cfg = turfSnapshot()
    if not turfs then return { available = false, list = {}, owned = 0 } end

    local detail = ctx.perms.manage_territories == true
    local list, owned, contested = {}, 0, 0
    for _, t in ipairs(turfs) do
        local mine = t.owner == ctx.gang
        if mine then owned = owned + 1 end
        local status = 'Unclaimed'
        if t.owner ~= 'none' then status = mine and 'Held' or 'Held by rival' end
        local row = { name = t.name, owner = t.owner, ownerLabel = gangLabel(t.owner), mine = mine, status = status }
        if t.capturing then
            local involved = mine or t.capturing.gang == ctx.gang
            if involved or detail then
                row.status = mine and 'Under attack' or (t.capturing.gang == ctx.gang and 'Capturing' or 'Contested')
                row.capturingLabel = gangLabel(t.capturing.gang)
                row.progress = math.max(0, math.min(1, (t.capturing.seconds or 0) / math.max(1, t.capturing.total or 1)))
            end
            if involved then contested = contested + 1 end
        end
        list[#list + 1] = row
    end

    local result = { available = true, list = list, owned = owned, contested = contested, total = #list, detail = detail }
    if detail and cfg then
        result.income = { perTurf = cfg.incomePerTurf, everyMinutes = cfg.incomeInterval, total = owned * (cfg.incomePerTurf or 0),
                          captureSeconds = cfg.captureTimeSeconds, minPlayers = cfg.minPlayersToCapture }
    end
    return result
end

function VG.DrugSummary(ctx)
    if not ctx.perms.manage_drugs then return nil end
    if GetResourceState('qb-gangs') ~= 'started' then return { available = false } end
    local ok, info = pcall(function() return exports['qb-gangs']:GetDrugInfo() end)
    if not ok or type(info) ~= 'table' then return { available = false } end
    info.available = true
    return info
end

VG.Register('territories.list', {}, function(ctx)
    local summary = VG.TurfSummary(ctx)
    summary.drugs = VG.DrugSummary(ctx)
    return VG.Ok(summary)
end)

------------------------------------------------------------
-- qb-gangs hooks (server-local events, added by the staged qb-gangs patch)
------------------------------------------------------------

AddEventHandler('qb-gangs:server:turfCaptured', function(turf, gang, previous)
    CreateThread(function()
        VG.WaitReady()
        if not VG.Gang(gang) then return end
        VG.AddRep(gang, Config.Rep.sources.turfCapture or 0, 'Turf captured: ' .. tostring(turf))
        VG.Log(gang, nil, 'turf_captured', { turf = turf, from = previous })
        if previous and previous ~= 'none' and VG.Gang(previous) then
            VG.Log(previous, nil, 'turf_lost', { turf = turf, to = gang })
        end
        cache.t = 0
    end)
end)

AddEventHandler('qb-gangs:server:turfIncome', function(gang, count, amount)
    CreateThread(function()
        VG.WaitReady()
        if not VG.Gang(gang) then return end
        VG.AddRep(gang, (Config.Rep.sources.turfIncome or 0) * (tonumber(count) or 1), 'Turf income')
        VG.Log(gang, nil, 'turf_income', { turfs = count, amount = amount })
    end)
end)

AddEventHandler('qb-gangs:server:drugSold', function(gang, citizenid, amount)
    CreateThread(function()
        VG.WaitReady()
        if not VG.Gang(gang) then return end
        VG.AddRep(gang, (Config.Rep.sources.drugSale or 0) * (tonumber(amount) or 1), 'Drug sale', citizenid)
    end)
end)
