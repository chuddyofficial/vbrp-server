-- Vice Beach News phone app (client): bridges the app's iframe (nui://vbrp-news-phone/html/index.html) to the
-- vbrp-news server callbacks and to the "watch live" client events. Everything degrades to {error='offline'}.
local QBCore = exports['qb-core']:GetCoreObject()

local TIMEOUT_MS = 6000
local pending = {}   -- one in-flight request per callback name (QBCore keys client callbacks by name)

local function ask(name, cbNui, ...)
    if pending[name] then cbNui({ error = 'busy' }) return end
    pending[name] = true
    local finished = false
    local function finish(res)
        if finished then return end
        finished = true
        pending[name] = nil
        cbNui(res)
    end
    SetTimeout(TIMEOUT_MS, function() finish({ error = 'offline' }) end)
    local ok = pcall(QBCore.Functions.TriggerCallback, name, function(res)
        if type(res) ~= 'table' then res = {} end
        finish({ ok = true, list = res })
    end, ...)
    if not ok then finish({ error = 'offline' }) end
end

RegisterNUICallback('getLive', function(_, cb)
    ask('vbrp-news:server:getLive', cb)
end)

RegisterNUICallback('getFeed', function(data, cb)
    local limit = math.min(30, math.max(1, math.floor(tonumber(data and data.limit) or 15)))
    local before = tonumber(data and data.beforeId)
    ask('vbrp-news:server:getFeed', cb, limit, before)
end)

RegisterNUICallback('watch', function(data, cb)
    local id = data and data.id
    if type(id) ~= 'number' and type(id) ~= 'string' then cb({ error = 'bad' }) return end
    cb({ ok = true })
    -- close the phone first so the viewer sees the broadcast, then ask vbrp-news to start the TV view
    pcall(function() exports['apex_phone']:ClosePhone() end)
    SetTimeout(350, function()
        TriggerEvent('vbrp-news:client:watch', id)
    end)
end)

RegisterNUICallback('stopWatching', function(_, cb)
    TriggerEvent('vbrp-news:client:stopWatching')
    cb({ ok = true })
end)
