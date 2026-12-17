--[[ vbrp-news server core

BROADCAST TABLE SHAPE (public, as returned by exports GetLiveBroadcasts / GetBroadcastForSource and the
callback 'vbrp-news:server:getLive'):
  {
    id          = number,       -- DB row id of vbrp_news_broadcasts
    title       = string,
    reporter    = string,       -- operator character name
    startedAt   = number,       -- unix seconds
    viewers     = number,       -- current viewer count
    ticker      = string,
    breaking    = boolean,
    breakingText= string,
    lowerThird  = { name = string, title = string },
    onAir       = boolean,      -- a mic holder is standing near the camera
    onAirName   = string,
  }
Exports (server):
  GetLiveBroadcasts() -> array of the table above
  GetBroadcastForSource(src) -> table | nil        (the broadcast this source OPERATES)
  StartBroadcast(src, title) -> ok, messageOrId
  EndBroadcast(src) -> boolean
  SetTicker(src, text) / SetLowerThird(src, name, title) / SetBreaking(src, bool, headline) -> boolean
  SendBreakingAlert(src, headline, body) -> boolean
  IsNewsStaff(src) -> boolean
  GetConfig() -> { channelName, job, allowedJobs, items, maxConcurrent }
Client events pushed by this file:
  vbrp-news:client:started (state)  -> operator
  vbrp-news:client:state (id, state)-> operator + viewers (state = public table)
  vbrp-news:client:cam (id, cam)    -> viewers   cam = {x,y,z,rx,ry,rz,fov}
  vbrp-news:client:ended (id)       -> operator + viewers
  vbrp-news:client:liveChanged ()   -> everyone (phone app may refresh)
  vbrp-news:client:alert (data)     -> everyone  data = {headline, body, duration, channel}
]]

local QBCore = exports['qb-core']:GetCoreObject()

local Broadcasts = {}   -- [id] = internal broadcast
local BySource = {}     -- [operatorSrc] = id
local ViewerOf = {}     -- [viewerSrc] = id
local MicHolders = {}   -- [src] = true
local rate = {}         -- [src..key] = lastTime(ms)
local lastAlert = 0
local nextTempId = 100000

local function clampNum(v, lo, hi, def)
    if type(v) ~= 'number' or v ~= v or v == math.huge or v == -math.huge then return def end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function cleanText(s, max)
    if type(s) ~= 'string' then return '' end
    s = s:gsub('[%c]', ' '):gsub('%s+', ' ')
    s = s:match('^%s*(.-)%s*$') or ''
    if #s > max then s = s:sub(1, max) end
    return s
end

local function limited(src, key, ms)
    local k = tostring(src) .. ':' .. key
    local now = GetGameTimer()
    if rate[k] and now - rate[k] < ms then return true end
    rate[k] = now
    return false
end

local function getPlayer(src) return QBCore.Functions.GetPlayer(src) end

local function isAdmin(src)
    if not Config.AllowAdmin then return false end
    if QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') then return true end
    return false
end

local function IsNewsStaff(src)
    if type(src) ~= 'number' or src <= 0 then return false end
    local p = getPlayer(src)
    if not p then return false end
    if isAdmin(src) then return true end
    local job = p.PlayerData.job
    if not job then return false end
    for _, j in ipairs(Config.AllowedJobs) do
        if job.name == j then
            if Config.RequireOnDuty and not job.onduty then return false end
            return true
        end
    end
    return false
end

local function charName(src)
    local p = getPlayer(src)
    if not p then return 'Unknown' end
    local ci = p.PlayerData.charinfo or {}
    return cleanText(((ci.firstname or '') .. ' ' .. (ci.lastname or '')), Config.Broadcast.nameMax)
end

local function countViewers(b)
    local n = 0
    for _ in pairs(b.viewers) do n = n + 1 end
    return n
end

local function publicOf(b)
    return {
        id = b.id, title = b.title, reporter = b.reporter, startedAt = b.startedAt,
        viewers = countViewers(b), ticker = b.ticker, breaking = b.breaking, breakingText = b.breakingText,
        lowerThird = { name = b.lowerThird.name, title = b.lowerThird.title },
        onAir = b.onAir, onAirName = b.onAirName,
    }
end

local function GetLiveBroadcasts()
    local out = {}
    for _, b in pairs(Broadcasts) do out[#out + 1] = publicOf(b) end
    table.sort(out, function(a, c) return a.id < c.id end)
    return out
end

local function GetBroadcastForSource(src)
    local id = BySource[src]
    if not id or not Broadcasts[id] then return nil end
    return publicOf(Broadcasts[id])
end

local function pushState(b)
    local st = publicOf(b)
    TriggerClientEvent('vbrp-news:client:state', b.src, b.id, st)
    for v in pairs(b.viewers) do TriggerClientEvent('vbrp-news:client:state', v, b.id, st) end
end

-- DB ----------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `vbrp_news_broadcasts` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `title` VARCHAR(100) NOT NULL,
        `reporter_cid` VARCHAR(50) NOT NULL,
        `reporter_name` VARCHAR(100) NOT NULL,
        `started_at` INT NOT NULL,
        `ended_at` INT NULL,
        `peak_viewers` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`)
    )]])
    -- close rows left open by a crash/restart
    MySQL.update.await('UPDATE vbrp_news_broadcasts SET ended_at = ? WHERE ended_at IS NULL', { os.time() })
end)

-- Core ---------------------------------------------------------------
local function EndBroadcast(src)
    local id = BySource[src]
    local b = id and Broadcasts[id]
    if not b then return false end
    Broadcasts[id] = nil
    BySource[src] = nil
    TriggerClientEvent('vbrp-news:client:ended', b.src, id)
    for v in pairs(b.viewers) do
        ViewerOf[v] = nil
        TriggerClientEvent('vbrp-news:client:ended', v, id)
    end
    if b.dbRow then
        MySQL.update('UPDATE vbrp_news_broadcasts SET ended_at = ?, peak_viewers = ? WHERE id = ?', { os.time(), b.peak, id })
    end
    TriggerClientEvent('vbrp-news:client:liveChanged', -1)
    return true
end

local function StartBroadcast(src, title)
    if not IsNewsStaff(src) then return false, 'You are not part of the media team.' end
    if BySource[src] then return false, 'You are already live.' end
    if limited(src, 'start', Config.Broadcast.startCooldown * 1000) then return false, 'Slow down.' end
    local n = 0
    for _ in pairs(Broadcasts) do n = n + 1 end
    if n >= Config.Broadcast.maxConcurrent then return false, 'Too many live broadcasts right now.' end
    local p = getPlayer(src)
    if not p then return false, 'No player.' end
    title = cleanText(title, Config.Broadcast.titleMax)
    if title == '' then title = 'Live from Los Santos' end
    local name = charName(src)
    local now = os.time()
    local id = MySQL.insert.await('INSERT INTO vbrp_news_broadcasts (title, reporter_cid, reporter_name, started_at, peak_viewers) VALUES (?, ?, ?, ?, 0)',
        { title, p.PlayerData.citizenid, name, now })
    local dbRow = true
    if not id then dbRow = false; nextTempId = nextTempId + 1; id = nextTempId end
    local b = {
        id = id, src = src, title = title, reporter = name, startedAt = now, peak = 0, dbRow = dbRow,
        cam = nil, ticker = Config.DefaultTicker, lowerThird = { name = name, title = 'Reporter' },
        breaking = false, breakingText = '', viewers = {}, onAir = false, onAirName = '', lastRelay = 0,
    }
    Broadcasts[id] = b
    BySource[src] = id
    TriggerClientEvent('vbrp-news:client:started', src, publicOf(b))
    TriggerClientEvent('vbrp-news:client:liveChanged', -1)
    return true, id
end

local function SetTicker(src, text)
    local b = Broadcasts[BySource[src] or -1]
    if not b then return false end
    b.ticker = cleanText(text, Config.Broadcast.tickerMax)
    pushState(b)
    return true
end

local function SetLowerThird(src, name, title)
    local b = Broadcasts[BySource[src] or -1]
    if not b then return false end
    b.lowerThird = { name = cleanText(name, Config.Broadcast.nameMax), title = cleanText(title, Config.Broadcast.subtitleMax) }
    pushState(b)
    return true
end

local function SetBreaking(src, state, headline)
    local b = Broadcasts[BySource[src] or -1]
    if not b then return false end
    b.breaking = state == true
    b.breakingText = b.breaking and cleanText(headline, Config.Broadcast.breakingMax) or ''
    if b.breaking and b.breakingText == '' then b.breakingText = 'BREAKING NEWS' end
    pushState(b)
    return true
end

local function SendBreakingAlert(src, headline, body)
    if not IsNewsStaff(src) then return false end
    local now = GetGameTimer()
    if lastAlert ~= 0 and now - lastAlert < Config.Alert.cooldown * 1000 then return false end
    headline = cleanText(headline, Config.Broadcast.breakingMax)
    if headline == '' then return false end
    lastAlert = now
    TriggerClientEvent('vbrp-news:client:alert', -1, {
        headline = headline, body = cleanText(body, Config.Broadcast.alertBodyMax),
        duration = Config.Alert.duration, channel = Config.ChannelName,
    })
    return true
end

local function GetConfig()
    return {
        channelName = Config.ChannelName, job = Config.Job, allowedJobs = Config.AllowedJobs,
        items = Config.Items, maxConcurrent = Config.Broadcast.maxConcurrent,
        titleMax = Config.Broadcast.titleMax, tickerMax = Config.Broadcast.tickerMax,
        breakingMax = Config.Broadcast.breakingMax, alertCooldown = Config.Alert.cooldown,
    }
end

exports('GetLiveBroadcasts', GetLiveBroadcasts)
exports('GetBroadcastForSource', GetBroadcastForSource)
exports('StartBroadcast', StartBroadcast)
exports('EndBroadcast', EndBroadcast)
exports('SetTicker', SetTicker)
exports('SetLowerThird', SetLowerThird)
exports('SetBreaking', SetBreaking)
exports('SendBreakingAlert', SendBreakingAlert)
exports('IsNewsStaff', IsNewsStaff)
exports('GetConfig', GetConfig)

QBCore.Functions.CreateCallback('vbrp-news:server:getLive', function(_, cb) cb(GetLiveBroadcasts()) end)
QBCore.Functions.CreateCallback('vbrp-news:server:canUse', function(src, cb) cb(IsNewsStaff(src)) end)

-- Events (source-bound) ------------------------------------------------
RegisterNetEvent('vbrp-news:server:start', function(title)
    local src = source
    local ok, msg = StartBroadcast(src, title)
    if not ok then TriggerClientEvent('QBCore:Notify', src, tostring(msg), 'error') end
end)

RegisterNetEvent('vbrp-news:server:end', function() EndBroadcast(source) end)

RegisterNetEvent('vbrp-news:server:setTicker', function(text)
    local src = source
    if limited(src, 'ticker', 700) then return end
    SetTicker(src, text)
end)
RegisterNetEvent('vbrp-news:server:setLowerThird', function(name, title)
    local src = source
    if limited(src, 'lower', 700) then return end
    SetLowerThird(src, name, title)
end)
RegisterNetEvent('vbrp-news:server:setBreaking', function(state, headline)
    local src = source
    if limited(src, 'breaking', 700) then return end
    SetBreaking(src, state, headline)
end)

RegisterNetEvent('vbrp-news:server:breakingAlert', function(headline, body)
    local src = source
    if limited(src, 'alertreq', 1000) then return end
    if not SendBreakingAlert(src, headline, body) then
        TriggerClientEvent('QBCore:Notify', src, 'Breaking alert unavailable (cooldown or no access).', 'error')
    end
end)

-- camera transform from the operator, relayed to this broadcast's viewers only
RegisterNetEvent('vbrp-news:server:cam', function(x, y, z, rx, ry, rz, fov)
    local src = source
    local b = Broadcasts[BySource[src] or -1]
    if not b then return end
    local now = GetGameTimer()
    if now - b.lastRelay < Config.Broadcast.relayMinInterval then return end
    b.lastRelay = now
    x = clampNum(x, -10000.0, 10000.0); y = clampNum(y, -10000.0, 10000.0); z = clampNum(z, -1000.0, 3000.0)
    if not (x and y and z) then return end
    rx = clampNum(rx, -180.0, 180.0, 0.0); ry = clampNum(ry, -180.0, 180.0, 0.0); rz = clampNum(rz, -360.0, 360.0, 0.0)
    fov = clampNum(fov, Config.Cam.fovMin, Config.Cam.fovMax, 50.0)
    b.cam = { x = x, y = y, z = z, rx = rx, ry = ry, rz = rz, fov = fov }
    for v in pairs(b.viewers) do TriggerClientEvent('vbrp-news:client:cam', v, b.id, b.cam) end
end)

RegisterNetEvent('vbrp-news:server:viewer', function(id, watching)
    local src = source
    if type(id) ~= 'number' then return end
    if watching == true and limited(src, 'viewer', Config.Broadcast.viewerCooldown * 1000) then return end
    -- leave any previous broadcast first
    local prev = ViewerOf[src] and Broadcasts[ViewerOf[src]]
    if prev then
        prev.viewers[src] = nil
        ViewerOf[src] = nil
        pushState(prev)
    end
    if watching ~= true then return end
    local b = Broadcasts[id]
    if not b or b.src == src then
        TriggerClientEvent('vbrp-news:client:ended', src, id)
        return
    end
    b.viewers[src] = true
    ViewerOf[src] = id
    local c = countViewers(b)
    if c > b.peak then
        b.peak = c
        if b.dbRow then MySQL.update('UPDATE vbrp_news_broadcasts SET peak_viewers = ? WHERE id = ?', { c, id }) end
    end
    TriggerClientEvent('vbrp-news:client:state', src, id, publicOf(b))
    if b.cam then TriggerClientEvent('vbrp-news:client:cam', src, id, b.cam) end
    pushState(b)
end)

RegisterNetEvent('vbrp-news:server:mic', function(on)
    local src = source
    if limited(src, 'mic', 500) then return end
    if on == true and IsNewsStaff(src) then MicHolders[src] = true else MicHolders[src] = nil end
end)

-- On-air detection: a mic holder near a live camera
CreateThread(function()
    while true do
        Wait(1500)
        for _, b in pairs(Broadcasts) do
            local newOn, newName = false, ''
            if b.cam and next(MicHolders) then
                for m in pairs(MicHolders) do
                    local ped = GetPlayerPed(m)
                    if ped and ped ~= 0 then
                        local c = GetEntityCoords(ped)
                        local dx, dy, dz = c.x - b.cam.x, c.y - b.cam.y, c.z - b.cam.z
                        if (dx * dx + dy * dy + dz * dz) <= Config.Broadcast.micRange ^ 2 then
                            newOn = true; newName = charName(m); break
                        end
                    end
                end
            end
            if newOn ~= b.onAir or newName ~= b.onAirName then
                b.onAir, b.onAirName = newOn, newName
                pushState(b)
            end
        end
    end
end)

-- Items ------------------------------------------------------------------
local function registerItem(kind)
    local item = Config.Items[kind]
    if not item then return end
    QBCore.Functions.CreateUseableItem(item, function(src)
        if not IsNewsStaff(src) then
            TriggerClientEvent('QBCore:Notify', src, 'You need to be part of the ' .. Config.ChannelName .. ' media team.', 'error')
            return
        end
        TriggerClientEvent('vbrp-news:client:toggleEquip', src, kind)
    end)
end
CreateThread(function()
    Wait(500)
    registerItem('camera'); registerItem('mic'); registerItem('boom')
end)

-- Commands ---------------------------------------------------------------
QBCore.Commands.Add('golive', 'Start a live news broadcast (/golive [title])', { { name = 'title', help = 'Broadcast title' } }, false, function(src, args)
    local ok, msg = StartBroadcast(src, table.concat(args, ' '))
    if ok then TriggerClientEvent('QBCore:Notify', src, 'You are LIVE on ' .. Config.ChannelName .. '.', 'success')
    else TriggerClientEvent('QBCore:Notify', src, tostring(msg), 'error') end
end)
QBCore.Commands.Add('endlive', 'End your live broadcast', {}, false, function(src)
    if not EndBroadcast(src) then TriggerClientEvent('QBCore:Notify', src, 'You are not live.', 'error')
    else TriggerClientEvent('QBCore:Notify', src, 'Broadcast ended.', 'primary') end
end)
QBCore.Commands.Add('ticker', 'Set the news ticker text', { { name = 'text', help = 'Headline' } }, false, function(src, args)
    if not SetTicker(src, table.concat(args, ' ')) then TriggerClientEvent('QBCore:Notify', src, 'You are not live.', 'error') end
end)
QBCore.Commands.Add('lowerthird', 'Set lower third (/lowerthird Name | Title)', { { name = 'text', help = 'Name | Title' } }, false, function(src, args)
    local n, t = table.concat(args, ' '):match('^(.-)%s*|%s*(.*)$')
    if not n then n = table.concat(args, ' '); t = '' end
    if not SetLowerThird(src, n, t) then TriggerClientEvent('QBCore:Notify', src, 'You are not live.', 'error') end
end)
QBCore.Commands.Add('breaking', 'Toggle breaking news banner (/breaking [headline], empty = off)', { { name = 'headline', help = 'Headline' } }, false, function(src, args)
    local text = table.concat(args, ' ')
    if not SetBreaking(src, text ~= '', text) then TriggerClientEvent('QBCore:Notify', src, 'You are not live.', 'error') end
end)
QBCore.Commands.Add('newsalert', 'Server-wide breaking news alert (/newsalert headline)', { { name = 'headline', help = 'Headline' } }, false, function(src, args)
    if not SendBreakingAlert(src, table.concat(args, ' '), '') then
        TriggerClientEvent('QBCore:Notify', src, 'Alert unavailable (cooldown or no access).', 'error')
    end
end)

-- Cleanup -----------------------------------------------------------------
AddEventHandler('playerDropped', function()
    local src = source
    EndBroadcast(src)
    local vid = ViewerOf[src]
    if vid and Broadcasts[vid] then
        Broadcasts[vid].viewers[src] = nil
        pushState(Broadcasts[vid])
    end
    ViewerOf[src] = nil
    MicHolders[src] = nil
    for k in pairs(rate) do
        if k:find('^' .. src .. ':') then rate[k] = nil end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(BySource) do EndBroadcast(src) end
end)
