-- vbrp-economy: exports, lifecycle, status command.
-- NOTE: this resource registers NO net events. Nothing a client can send awards or changes anything here.
E = E or {}
local QBCore = E.QBCore

-- ---------------------------------------------------------------------------------------------
-- exports (contract + extras)
-- ---------------------------------------------------------------------------------------------
exports('AwardXP', function(...) return E.AwardXP(...) end)
exports('AwardRep', function(...) return E.AwardRep(...) end)
exports('GetProgress', function(...) return E.GetProgress(...) end)
exports('GetProfile', function(...) return E.GetProfile(...) end)

exports('GetCoins', function(...) return E.GetCoins(...) end)
exports('AddCoins', function(...) return E.AddCoins(...) end)
exports('RemoveCoins', function(...) return E.RemoveCoins(...) end)

exports('IncStat', function(...) return E.IncStat(...) end)
exports('GetStat', function(...) return E.GetStat(...) end)

exports('GrantAchievement', function(...) return E.GrantAchievement(...) end)
exports('HasAchievement', function(...) return E.HasAchievement(...) end)
exports('GetAchievements', function(...) return E.GetAchievements(...) end)

exports('GetSetting', function(...) return E.GetSetting(...) end)
exports('SetSetting', function(...) return E.SetSetting(...) end)

exports('ActivateBooster', function(...) return E.ActivateBooster(...) end)
exports('GetBoosters', function(...) return E.GetBoosters(...) end)

exports('Log', function(...) return E.Log(...) end)
exports('Flag', function(...) return E.Flag(...) end)
exports('RateLimit', function(...) return E.RateLimit(...) end)
exports('CheckPayoutCap', function(...) return E.CheckPayoutCap(...) end)
exports('NearCoords', function(...) return E.NearCoords(...) end)
exports('IsAdmin', function(...) return E.IsAdmin(...) end)

-- extras (documented in README)
exports('GetWallet', function(...) return E.GetWallet(...) end)
exports('GetStats', function(...) return E.GetStats(...) end)
exports('GetBoosterMultiplier', function(...) return E.GetBoosterMultiplier(...) end)
exports('ListSettings', function(...) return E.ListSettings(...) end)
exports('ClaimOnce', function(...) return E.ClaimOnce(...) end)
exports('LogAggregate', function(...) return E.LogAggregate(...) end)
exports('Audit', function(...) return E.Audit(...) end)
exports('GetTransactions', function(...) return E.GetTransactions(...) end)
exports('GetAudit', function(...) return E.GetAudit(...) end)
exports('XpForLevel', function(level) return E.XpForLevel(level) end)
exports('LevelForXp', function(xp) return E.LevelForXp(xp) end)
exports('GetTracks', function()
    local out = {}
    for i, t in ipairs(Config.Tracks) do out[i] = t end
    return out
end)
exports('IsReady', function() return E.ready end)

-- ---------------------------------------------------------------------------------------------
-- write-behind loop + lifecycle
-- ---------------------------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait((Config.FlushSeconds or 45) * 1000)
        if E.ready then
            local ok, err = pcall(function()
                E.FlushProgress(nil, 'idle')
                E.FlushPayouts()
            end)
            if not ok then print(('^1[vbrp-economy] flush loop error: %s^7'):format(tostring(err))) end
        end
    end
end)

local function unloadSource(src)
    local cid = E.srcToCid[src]
    E.ClearRateLimits(src)
    if cid then
        CreateThread(function()
            local ok, err = pcall(E.UnloadCitizen, cid)
            if not ok then print(('^1[vbrp-economy] unload error for %s: %s^7'):format(cid, tostring(err))) end
        end)
    end
    E.srcToCid[src] = nil
end

AddEventHandler('playerDropped', function()
    local src = source
    if type(src) == 'number' then unloadSource(src) end
end)

-- character switch / logout (local server event fired by qb-core)
AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    if type(src) == 'number' then unloadSource(src) end
end)

local function shutdownFlush()
    if not E.ready then return end
    pcall(function()
        E.FlushProgress(nil, 'force')
        E.FlushPayouts(nil, true)
        E.FlushAggregates()
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then shutdownFlush() end
end)

-- txAdmin announces a scheduled/manual restart a bit before the resources stop
AddEventHandler('txAdmin:events:serverShuttingDown', function() shutdownFlush() end)

-- ---------------------------------------------------------------------------------------------
-- console status command (source 0 only, never prints webhook URLs)
-- ---------------------------------------------------------------------------------------------
RegisterCommand('vbrp_econ_status', function(source)
    if source ~= 0 then return end
    print('^5=== vbrp-economy status ===^7')
    print(('ready: %s   schema version: %s'):format(tostring(E.ready), tostring(E.schemaVersion)))
    if E.ready then
        for _, tname in ipairs(E.TABLES) do
            local ok, n = pcall(MySQL.scalar.await, ('SELECT COUNT(*) FROM `%s`'):format(tname))
            print(('  table %-18s %s'):format(tname, ok and ('ok, %s rows'):format(tostring(n)) or '^1MISSING / ERROR^7'))
        end
    end
    print(('cache: %d citizens, %d payout buckets, %d settings, %d idempotency keys'):format(E.CacheSize(), E.PayoutCacheSize(), E.SettingCount(), E.IdempotencyCount()))
    print(('flag kick enabled: %s'):format(tostring(GetConvar('vbrp_flag_kick', 'false'))))
    print('discord channels:')
    for _, c in ipairs(E.ChannelStatus()) do
        print(('  %-9s configured: %-3s queued: %d sent: %d failed: %d dropped: %d'):format(c.channel, c.configured and 'yes' or 'no', c.queued, c.sent, c.failed, c.dropped))
    end
end, true)
