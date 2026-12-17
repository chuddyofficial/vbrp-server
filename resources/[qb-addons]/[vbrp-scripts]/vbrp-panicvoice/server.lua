local QBCore = exports['qb-core']:GetCoreObject()

-- Secrets come from convars (server.cfg), they are never sent to clients and never printed.
local API_KEY = GetConvar('vbrp_tts_key', '')
local VOICE_ID = GetConvar('vbrp_tts_voice', Config.VoiceId)

local cache, cacheOrder = {}, {}
local lastPanic = {}        -- [src] = GetGameTimer()
local active = {}           -- [callId] = { src, callsign, expires }

local B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function base64(data)
    local out, n = {}, 0
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local v = (a << 16) | ((b or 0) << 8) | (c or 0)
        local i1, i2, i3, i4 = (v >> 18) & 63, (v >> 12) & 63, (v >> 6) & 63, v & 63
        n = n + 1
        out[n] = B64:sub(i1 + 1, i1 + 1) .. B64:sub(i2 + 1, i2 + 1)
            .. (b and B64:sub(i3 + 1, i3 + 1) or '=') .. (c and B64:sub(i4 + 1, i4 + 1) or '=')
    end
    return table.concat(out)
end

local function remember(text, audio)
    if cache[text] then return end
    cache[text] = audio
    cacheOrder[#cacheOrder + 1] = text
    while #cacheOrder > Config.CacheSize do
        cache[table.remove(cacheOrder, 1)] = nil
    end
end

--- Asks the TTS API for an mp3 and hands back base64 (or nil on any problem: the clients then fall back to a tone and text).
local function fetchAudio(text, cb)
    if cache[text] then return cb(cache[text]) end
    if API_KEY == '' then
        print('^3[vbrp-panicvoice]^7 no API key set (set vbrp_tts_key in server.cfg), announcing without the AI voice')
        return cb(nil)
    end
    PerformHttpRequest(('https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=%s'):format(VOICE_ID, Config.OutputFormat),
        function(status, body)
            if status == 200 and type(body) == 'string' and #body > 500 then
                local b64 = base64(body)
                remember(text, b64)
                return cb(b64)
            end
            -- ElevenLabs answers errors with {"detail":{"status":"...","message":"..."}}: print just that (the key is never logged)
            local reason = ''
            if type(body) == 'string' then
                local ok, dec = pcall(json.decode, body)
                local d = ok and type(dec) == 'table' and dec.detail or nil
                if type(d) == 'table' then
                    reason = (' [%s] %s'):format(tostring(d.status or ''), tostring(d.message or '')):sub(1, 220)
                elseif type(d) == 'string' then
                    reason = (' ' .. d):sub(1, 220)
                end
            end
            print(('^1[vbrp-panicvoice]^7 TTS request failed (HTTP %s)%s'):format(tostring(status), reason))
            print('^3[vbrp-panicvoice]^7 401 = bad key or missing Text to Speech permission, 402 = this voice or plan is not allowed through the API, 429 = too many requests or out of credits')
            cb(nil)
        end, 'POST',
        json.encode({ text = text, model_id = Config.Model, voice_settings = { stability = 0.5, similarity_boost = 0.75 } }),
        { ['Content-Type'] = 'application/json', ['Accept'] = 'audio/mpeg', ['xi-api-key'] = API_KEY })
end

-- 'LIMA-15' -> 'Lima 15'; keeps only letters, digits and spaces so nothing odd reaches the API
local function speakable(str, fallback)
    str = tostring(str or ''):gsub('%-', ' '):gsub('[^%w%s%.]', ''):gsub('%s+', ' ')
    str = str:match('^%s*(.-)%s*$') or ''
    if str == '' then return fallback end
    return (str:gsub('(%a)(%a*)', function(a, b) return a:upper() .. b:lower() end))
end

local function isOnDutyHearer(P)
    local job = P and P.PlayerData and P.PlayerData.job
    return job and job.onduty and Config.HearJobTypes[job.type] == true
end

--- The ps-dispatch call for this alert: the latest call of this code from this officer in the last 20 seconds.
local function findCall(callsign, name, codeName)
    if GetResourceState('ps-dispatch') ~= 'started' then return nil end
    local ok, calls = pcall(function() return exports['ps-dispatch']:GetDispatchCalls() end)
    if not ok or type(calls) ~= 'table' then return nil end
    local now = os.time() * 1000
    for i = #calls, 1, -1 do
        local c = calls[i]
        if c.codeName == codeName and c.time and now - c.time < 20000
            and ((callsign and c.callsign == callsign) or c.name == name) then
            return c
        end
    end
    return nil
end

local function announce(src, P, test, codeName)
    codeName = codeName or 'officerdistress'
    local ped = GetPlayerPed(src)
    local coords = ped and ped ~= 0 and GetEntityCoords(ped) or vector3(0.0, 0.0, 0.0)
    local ci = P.PlayerData.charinfo or {}
    local callsign = P.PlayerData.metadata and P.PlayerData.metadata.callsign
    local name = ('%s %s'):format(ci.firstname or '', ci.lastname or '')

    CreateThread(function()
        Wait(700) -- ps-dispatch stores the call from the same event; give it a moment
        local call = not test and findCall(callsign, name, codeName) or nil
        if not call and not test then Wait(500); call = findCall(callsign, name, codeName) end

        local street = speakable(call and call.street, nil) or Config.UnknownStreet
        local who = speakable(callsign, speakable(ci.lastname, 'Unit'))
        local phrase = Config.Phrases[codeName] or Config.Phrases.officerdistress
        local text = phrase:format(who, street, Config.RespondKey)
        local callId = call and call.id or nil
        if callId then
            active[callId] = { src = src, callsign = callsign or ci.lastname or 'Unit', expires = os.time() + Config.RespondSeconds }
        end

        fetchAudio(text, function(audio)
            local payload = {
                id = callId, x = coords.x, y = coords.y, z = coords.z,
                text = text, audio = audio, who = who, street = street,
                seconds = Config.RespondSeconds, kind = codeName,
            }
            local sent = 0
            for _, P2 in pairs(QBCore.Functions.GetQBPlayers()) do
                local s = P2.PlayerData.source
                if (test and s == src) or (not test and s ~= src and isOnDutyHearer(P2)) then
                    TriggerClientEvent('vbrp-panicvoice:client:alert', s, payload)
                    sent = sent + 1
                end
            end
            print(('^3[vbrp-panicvoice]^7 %s announced to %d officer(s)%s'):format(codeName, sent, audio and ' with the AI voice' or ' (tone and text only)'))
        end)
    end)
end

-- Every way an officer can raise an alert ends in this ps-dispatch event: the panic key (/panic), the backup key,
-- being downed, or any other resource calling the officer exports. We listen to it instead of to each button.
AddEventHandler('ps-dispatch:server:notify', function(data)
    local src = tonumber(source)
    if not src or src <= 0 or type(data) ~= 'table' then return end
    local codeName = data.codeName
    if type(codeName) ~= 'string' or not Config.Announce[codeName] then return end
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not isOnDutyHearer(P) then return end
    local now = GetGameTimer()
    local key = src .. ':' .. codeName
    if lastPanic[key] and now - lastPanic[key] < Config.CooldownSeconds * 1000 then return end
    lastPanic[key] = now
    announce(src, P, false, codeName)
end)
-- [U] pressed by a responding officer: tell the officer in distress who is coming
RegisterNetEvent('vbrp-panicvoice:server:responding', function(callId)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not isOnDutyHearer(P) then return end
    local a = type(callId) == 'number' and active[callId]
    if not a or a.expires < os.time() then return end
    local callsign = P.PlayerData.metadata and P.PlayerData.metadata.callsign or P.PlayerData.charinfo.lastname
    if GetPlayerName(a.src) then
        TriggerClientEvent('QBCore:Notify', a.src, ('%s is responding to your panic alert.'):format(tostring(callsign)), 'success', 6000)
    end
end)

AddEventHandler('playerDropped', function()
    local prefix = tostring(source) .. ':'
    for k in pairs(lastPanic) do
        if k:sub(1, #prefix) == prefix then lastPanic[k] = nil end
    end
end)

-- staff: hear the announcement yourself without being a police officer (checks the API key and voice)
QBCore.Commands.Add('panicvoicetest', 'Hear the panic announcement yourself (staff)', {}, false, function(source)
    local P = QBCore.Functions.GetPlayer(source)
    if not P then return end
    announce(source, P, true)
    TriggerClientEvent('QBCore:Notify', source, API_KEY == '' and 'No API key set: you will only hear the tone.' or 'Asking the voice API...', 'primary')
end, 'admin')
