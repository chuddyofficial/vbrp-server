-- Career app: reads the player's progress from vbrp-economy (nothing is written from here).
Core = Core or exports['qb-core']:GetCoreObject()

local lastProfile = {}

Core.Functions.CreateCallback('rep-tablet:callback:getProfile', function(source, cb)
    local now = GetGameTimer()
    if lastProfile[source] and now - lastProfile[source] < 800 then return cb({ ok = false }) end
    lastProfile[source] = now
    if GetResourceState('vbrp-economy') ~= 'started' then return cb({ ok = false }) end
    local ok, profile = pcall(function() return exports['vbrp-economy']:GetProfile(source) end)
    if not ok or type(profile) ~= 'table' then return cb({ ok = false }) end
    local tracks = {}
    for key, t in pairs(profile.tracks or {}) do
        tracks[#tracks + 1] = {
            key = key, level = t.level, xp = t.xp, levelXp = t.levelXp, nextLevelXp = t.nextLevelXp, maxed = t.maxed == true,
            rep = t.rep, repTier = t.repTier,
        }
    end
    table.sort(tracks, function(a, b) if a.key == 'general' then return true elseif b.key == 'general' then return false end return a.key < b.key end)
    cb({ ok = true, coins = profile.coins, tracks = tracks, boosters = profile.boosters or {} })
end)

AddEventHandler('playerDropped', function() lastProfile[source] = nil end)
