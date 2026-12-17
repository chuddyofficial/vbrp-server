-- Page -> server for the apps: Pulse (feed), Career (economy), My Jobs (vbrp-multijob).

-- ---------------------------------------------------------------------------
--  Pulse
-- ---------------------------------------------------------------------------
RegisterNUICallback('feed.get', function(_, cb)
    Core.Functions.TriggerCallback('rep-tablet:callback:getInstaFeed', function(posts) cb(posts or {}) end)
end)

RegisterNUICallback('feed.post', function(data, cb)
    Core.Functions.TriggerCallback('rep-tablet:callback:createInstaPost', function(posts) cb(posts or {}) end, data)
end)

RegisterNUICallback('feed.like', function(data, cb)
    Core.Functions.TriggerCallback('rep-tablet:callback:toggleInstaLike', function(posts) cb(posts or {}) end, data and data.id)
end)

RegisterNUICallback('feed.delete', function(data, cb)
    Core.Functions.TriggerCallback('rep-tablet:callback:deleteInstaPost', function(posts) cb(posts or {}) end, data and data.id)
end)

-- ---------------------------------------------------------------------------
--  Career (vbrp-economy)
-- ---------------------------------------------------------------------------
RegisterNUICallback('profile.get', function(_, cb)
    Core.Functions.TriggerCallback('rep-tablet:callback:getProfile', function(profile) cb(profile or { ok = false }) end)
end)

-- ---------------------------------------------------------------------------
--  My Jobs (vbrp-multijob)
-- ---------------------------------------------------------------------------
RegisterNUICallback('jobs.get', function(_, cb)
    if GetResourceState('vbrp-multijob') ~= 'started' then return cb({ ok = false }) end
    Core.Functions.TriggerCallback('vbrp-multijob:server:getData', function(data)
        if data then data.ok = true end
        cb(data or { ok = false })
    end)
end)

RegisterNUICallback('jobs.switch', function(data, cb)
    if type(data) == 'table' and type(data.job) == 'string' then
        TriggerServerEvent('vbrp-multijob:server:switch', data.job, data.duty == true)
    end
    cb({})
end)

RegisterNUICallback('jobs.duty', function(_, cb)
    TriggerServerEvent('vbrp-multijob:server:toggleDuty')
    cb({})
end)

RegisterNUICallback('jobs.pin', function(data, cb)
    if type(data) == 'table' and type(data.job) == 'string' then
        TriggerServerEvent('vbrp-multijob:server:pin', data.job)
    end
    cb({})
end)

-- the multijob server pushes a fresh list after every change: forward it to the open tablet
RegisterNetEvent('vbrp-multijob:client:refresh', function(data)
    if IsTabletOpen and IsTabletOpen() and type(data) == 'table' then
        data.ok = true
        SendNUIMessage({ type = 'myjobs', data = data })
    end
end)
