-- Vice Beach News (server): the in-phone app needs apex_phone (Z-Phone has no app registry); breaking news pushes a qb-phone notification. Pushes a phone notification
-- when a new BREAKING post shows up in vbrp-news.
local APP = {
    id = 'vbrp_news',
    name = 'Vice Beach News',
    icon = 'nui://vbrp-news-phone/html/icon.png',
    url = 'nui://vbrp-news-phone/html/index.html',
    category = 'News',
    description = 'Live broadcasts and top stories from the Vice Beach News newsroom.',
    author = 'VBRP',
    defaultInstalled = true,
}

local Cfg = {
    notifyBreaking = true,   -- phone notification to every online player on a new breaking post
    pollSeconds = 20,        -- how often the feed is checked for new breaking posts
}

local QBCore = exports['qb-core']:GetCoreObject()

local function registerApp()
    if GetResourceState('apex_phone') ~= 'started' then return false end
    local ok, err = pcall(function() exports['apex_phone']:RegisterApp(APP) end)
    if not ok then print(('[vbrp-news-phone] RegisterApp failed: %s'):format(tostring(err))) end
    return ok
end

CreateThread(function()
    -- apex_phone may start after this resource: wait for it, register, then register once more (restarts / late NUI)
    while GetResourceState('apex_phone') ~= 'started' do Wait(1000) end
    Wait(1500)
    registerApp()
    Wait(4000)
    registerApp()
end)

AddEventHandler('onResourceStart', function(res)
    if res == 'apex_phone' then
        Wait(2500)
        registerApp()
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and GetResourceState('apex_phone') == 'started' then
        pcall(function() exports['apex_phone']:UnregisterApp(APP.id) end)
    end
end)

-- Send a breaking alert to every online player's phone. Exported so vbrp-news (or anything else) may call it directly:
--   exports['vbrp-news-phone']:NotifyBreaking('Headline text')
local function notifyBreaking(text)
    if GetResourceState('qb-phone') ~= 'started' then return end
    text = tostring(text or ''):sub(1, 160)
    if text == '' then return end
    for _, src in ipairs(GetPlayers()) do
        pcall(function()
            exports['qb-phone']:SendNotification(tonumber(src), { app = APP.id, title = 'BREAKING NEWS', msg = text })
        end)
    end
end
exports('NotifyBreaking', notifyBreaking)

-- Poll the newsroom feed (the vbrp-news getFeed callback, called in-process) for new breaking posts.
local baseline = nil   -- highest post id seen; the first successful poll only sets it (no alert for old posts)

local function poll()
    local fn = QBCore.ServerCallbacks and QBCore.ServerCallbacks['vbrp-news:server:getFeed']
    if not fn then return end
    local done = false
    local ok = pcall(function()
        fn(0, function(rows)
            done = true
            if type(rows) ~= 'table' then return end
            local maxId = baseline or 0
            local fresh = {}
            for _, p in ipairs(rows) do
                local id = tonumber(p.id)
                if id then
                    if id > maxId then maxId = id end
                    if baseline and id > baseline and (p.breaking == true or p.breaking == 1) then fresh[#fresh + 1] = p end
                end
            end
            local first = baseline == nil
            baseline = maxId
            if first or not Cfg.notifyBreaking then return end
            table.sort(fresh, function(a, b) return tonumber(a.id) < tonumber(b.id) end)
            for _, p in ipairs(fresh) do notifyBreaking(p.headline or p.title) end
        end, 10, nil)
    end)
    if not ok then done = true end
end

CreateThread(function()
    Wait(15000)
    while true do
        pcall(poll)
        Wait(math.max(5, Cfg.pollSeconds) * 1000)
    end
end)
