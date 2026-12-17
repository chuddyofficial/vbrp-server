local resourceName = 'ps-mdt' -- legacy event prefix: pinned so MDT event names do not change with the folder name

RegisterNUICallback('getLeaderboard', function(data, cb)
    if not MDTOpen then cb({}) return end
    local leaderboard = ps.callback(resourceName .. ':server:getLeaderboard')
    cb(leaderboard or {})
end)
