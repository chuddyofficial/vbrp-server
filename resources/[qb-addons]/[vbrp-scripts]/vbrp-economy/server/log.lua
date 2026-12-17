-- Discord logging. Webhook URLs come ONLY from convars (vbrp_wh_<channel>), read at send time, never stored.
E = E or {}

local validChannel = {}
for _, c in ipairs(Config.Channels) do validChannel[c] = true end

local state = {}   -- channel -> { queue = {}, nextAt = 0, busy = false, sent = 0, failed = 0, dropped = 0, warned = false }
for _, c in ipairs(Config.Channels) do
    state[c] = { queue = {}, nextAt = 0, busy = false, sent = 0, failed = 0, dropped = 0, warned = false }
end

local function webhook(channel)
    local url = GetConvar('vbrp_wh_' .. channel, '')
    if type(url) ~= 'string' or url == '' or url:sub(1, 8) ~= 'https://' then return nil end
    return url
end

function E.WebhookConfigured(channel)
    return validChannel[channel] == true and webhook(channel) ~= nil
end

local function trunc(s, n)
    s = tostring(s == nil and '' or s)
    if #s > n then s = s:sub(1, n - 3) .. '...' end
    return s
end

local function normaliseFields(fields)
    local out = {}
    if type(fields) ~= 'table' then return out end
    local isArray = #fields > 0
    if isArray then
        for _, f in ipairs(fields) do
            if type(f) == 'table' then
                local name = f.name or f[1]
                local value = f.value or f[2]
                local inline = f.inline
                if inline == nil then inline = f[3] end
                out[#out + 1] = { name = name, value = value, inline = inline == true }
            elseif type(f) == 'string' then
                out[#out + 1] = { name = 'Info', value = f, inline = false }
            end
        end
    else
        local keys = {}
        for k in pairs(fields) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        for _, k in ipairs(keys) do
            out[#out + 1] = { name = k, value = fields[k], inline = true }
        end
    end
    return out
end

local function buildEmbed(channel, title, fields, color)
    title = trunc(title ~= nil and title or 'VBRP', 256)
    local list = normaliseFields(fields)
    local total = #title + #Config.FooterText
    local outFields = {}
    for _, f in ipairs(list) do
        if #outFields >= 25 then break end
        local name = trunc(f.name ~= nil and f.name or '-', 256)
        if name == '' then name = '-' end
        local value = trunc(f.value, 1024)
        if value == '' then value = '-' end
        if total + #name + #value > 5800 then break end
        total = total + #name + #value
        outFields[#outFields + 1] = { name = name, value = value, inline = f.inline == true }
    end
    local c = tonumber(color)
    if not c or c < 0 or c > 16777215 then c = Config.ChannelColors[channel] or 3066993 end
    return {
        title = title,
        color = math.floor(c),
        fields = outFields,
        footer = { text = Config.FooterText },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    }, total
end

-- Log(channel, title, fields, colorInt): never errors, silently disabled when the convar is empty.
function E.Log(channel, title, fields, color)
    local ok, err = pcall(function()
        if not validChannel[channel] then return end
        if not webhook(channel) then return end
        local st = state[channel]
        local embed, size = buildEmbed(channel, title, fields, color)
        st.queue[#st.queue + 1] = { embed = embed, size = size, tries = 0 }
        while #st.queue > Config.QueueMax do
            table.remove(st.queue, 1)
            st.dropped = st.dropped + 1
        end
    end)
    if not ok then print(('^3[vbrp-economy] Log() internal error: %s^7'):format(tostring(err))) end
    return ok
end

local function retryAfterMs(status, body, headers)
    local sec
    if type(headers) == 'table' then
        for k, v in pairs(headers) do
            if tostring(k):lower() == 'retry-after' then sec = tonumber(v) end
        end
    end
    if not sec then
        local d = E.decode(body or '')
        if type(d) == 'table' then sec = tonumber(d.retry_after) end
    end
    sec = sec or 2
    if sec > 600 then sec = 600 end
    return math.ceil(sec * 1000) + 250
end

local function resetAfterMs(headers)
    if type(headers) ~= 'table' then return nil end
    local remaining, reset
    for k, v in pairs(headers) do
        local lk = tostring(k):lower()
        if lk == 'x-ratelimit-remaining' then remaining = tonumber(v) end
        if lk == 'x-ratelimit-reset-after' then reset = tonumber(v) end
    end
    if remaining ~= nil and remaining <= 0 and reset then return math.ceil(reset * 1000) + 100 end
    return nil
end

local function pump(channel)
    local st = state[channel]
    if st.busy or #st.queue == 0 or GetGameTimer() < st.nextAt then return end
    local url = webhook(channel)
    if not url then
        st.dropped = st.dropped + #st.queue
        st.queue = {}
        return
    end

    local batch, embeds, total = {}, {}, 0
    while #st.queue > 0 and #batch < 10 do
        local item = st.queue[1]
        if #batch > 0 and total + item.size > 5500 then break end
        table.remove(st.queue, 1)
        batch[#batch + 1] = item
        embeds[#embeds + 1] = item.embed
        total = total + item.size
    end

    st.busy = true
    local payload = json.encode({
        username = Config.WebhookUsername,
        embeds = embeds,
        allowed_mentions = { parse = {} },
    })
    PerformHttpRequest(url, function(status, body, headers)
        st.busy = false
        status = tonumber(status) or 0
        if status >= 200 and status < 300 then
            st.sent = st.sent + #batch
            st.nextAt = GetGameTimer() + (resetAfterMs(headers) or 1100)
            return
        end
        if status == 429 or status == 0 or status >= 500 then
            st.nextAt = GetGameTimer() + (status == 429 and retryAfterMs(status, body, headers) or 5000)
            for i = #batch, 1, -1 do
                local item = batch[i]
                item.tries = item.tries + 1
                if item.tries <= 5 then table.insert(st.queue, 1, item) else st.failed = st.failed + 1 end
            end
            return
        end
        -- 4xx other than 429: bad webhook / bad payload; drop, warn once per channel (never print the URL)
        st.failed = st.failed + #batch
        st.nextAt = GetGameTimer() + 5000
        if not st.warned then
            st.warned = true
            print(('^3[vbrp-economy] Discord webhook for channel "%s" returned HTTP %d; check convar vbrp_wh_%s^7'):format(channel, status, channel))
        end
    end, 'POST', payload, { ['Content-Type'] = 'application/json' })
end

CreateThread(function()
    while true do
        Wait(400)
        for _, channel in ipairs(Config.Channels) do
            local ok, err = pcall(pump, channel)
            if not ok then
                state[channel].busy = false
                print(('^3[vbrp-economy] log pump error: %s^7'):format(tostring(err)))
            end
        end
    end
end)

function E.ChannelStatus()
    local out = {}
    for _, c in ipairs(Config.Channels) do
        local st = state[c]
        out[#out + 1] = { channel = c, configured = webhook(c) ~= nil, queued = #st.queue, sent = st.sent, failed = st.failed, dropped = st.dropped }
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- aggregation: many small events -> one summary embed per interval
-- ---------------------------------------------------------------------------------------------
local aggs = {}

-- LogAggregate(channel, title, who, values, color)
--   who    = short label (player name/citizenid) used for the "top" list
--   values = { name = number, ... } summed per interval
function E.LogAggregate(channel, title, who, values, color)
    if not validChannel[channel] or not webhook(channel) then return end
    title = tostring(title or 'Summary')
    local key = channel .. '|' .. title
    local a = aggs[key]
    if not a then
        a = { channel = channel, title = title, color = color, events = 0, sums = {}, who = {} }
        aggs[key] = a
    end
    a.events = a.events + 1
    if type(values) == 'table' then
        for k, v in pairs(values) do
            if E.isFinite(v) then a.sums[k] = (a.sums[k] or 0) + v end
        end
    end
    if who then a.who[tostring(who)] = (a.who[tostring(who)] or 0) + 1 end
end

function E.FlushAggregates()
    local now = aggs
    aggs = {}
    for _, a in pairs(now) do
        local fields = { { name = 'Events', value = tostring(a.events), inline = true } }
        local names = {}
        for k in pairs(a.sums) do names[#names + 1] = k end
        table.sort(names)
        for _, k in ipairs(names) do
            fields[#fields + 1] = { name = k, value = tostring(math.floor(a.sums[k] * 100 + 0.5) / 100), inline = true }
        end
        local top = {}
        for w, n in pairs(a.who) do top[#top + 1] = { w = w, n = n } end
        table.sort(top, function(x, y) return x.n > y.n end)
        local lines = {}
        for i = 1, math.min(5, #top) do lines[#lines + 1] = ('%s (%d)'):format(top[i].w, top[i].n) end
        if #lines > 0 then fields[#fields + 1] = { name = 'Most active', value = table.concat(lines, '\n'), inline = false } end
        E.Log(a.channel, a.title .. ' (summary)', fields, a.color)
    end
end

CreateThread(function()
    while true do
        Wait((Config.AggregateSeconds or 300) * 1000)
        pcall(E.FlushAggregates)
    end
end)
