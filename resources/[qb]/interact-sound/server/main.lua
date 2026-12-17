-- SECURITY (re-audit): these events are client-triggerable. Sound names / volumes are sanitised and every
-- source is rate limited so one client cannot spam or earrape the whole server.
local lastPlay = {} -- [key] = timer, key = '<src>:<event>'

AddEventHandler('playerDropped', function()
    local prefix = tostring(source) .. ':'
    for k in pairs(lastPlay) do
        if k:sub(1, #prefix) == prefix then lastPlay[k] = nil end
    end
end)

local function cooldown(key, ms)
    local now = GetGameTimer()
    if lastPlay[key] and now - lastPlay[key] < ms then return true end
    lastPlay[key] = now
    return false
end

local function cleanSound(soundFile, soundVolume)
    if type(soundFile) ~= 'string' or #soundFile > 64 or soundFile:find('[^%w_%-%.]') or soundFile:find('%.%.') then return nil end
    local vol = tonumber(soundVolume)
    if not vol or vol ~= vol then vol = 0.5 end
    if vol < 0 then vol = 0 elseif vol > 1 then vol = 1 end
    return soundFile, vol
end

RegisterNetEvent('InteractSound_SV:PlayOnOne', function(clientNetId, soundFile, soundVolume)
    local src = source
    clientNetId = tonumber(clientNetId)
    if not clientNetId or not DoesPlayerExist(clientNetId) then return end
    local file, vol = cleanSound(soundFile, soundVolume)
    if not file or cooldown(src .. ':one', 250) then return end
    TriggerClientEvent('InteractSound_CL:PlayOnOne', clientNetId, file, vol)
end)

RegisterNetEvent('InteractSound_SV:PlayOnSource', function(soundFile, soundVolume)
    local src = source
    local file, vol = cleanSound(soundFile, soundVolume)
    if not file then return end
    TriggerClientEvent('InteractSound_CL:PlayOnOne', src, file, vol)
end)

RegisterNetEvent('InteractSound_SV:PlayOnAll', function(soundFile, soundVolume)
    local src = source
    local file, vol = cleanSound(soundFile, soundVolume)
    if not file or cooldown(src .. ':all', 2000) then return end
    TriggerClientEvent('InteractSound_CL:PlayOnAll', -1, file, vol)
end)

-- (the old duplicate handler for this event had no distance limit and targeted a client event that does not exist; removed)
RegisterNetEvent('InteractSound_SV:PlayWithinDistance', function(maxDistance, soundFile, soundVolume)
    local src = source
    local DistanceLimit = 300
    maxDistance = tonumber(maxDistance)
    local file, vol = cleanSound(soundFile, soundVolume)
    if not maxDistance or not file then return end
    if maxDistance < DistanceLimit then
        if cooldown(src .. ':dist', 100) then return end
        TriggerClientEvent('InteractSound_CL:PlayWithinDistance', -1, GetEntityCoords(GetPlayerPed(src)), maxDistance, file, vol)
    else
        print(('[interact-sound] [^3WARNING^7] %s attempted to trigger InteractSound_SV:PlayWithinDistance over the distance limit ' .. DistanceLimit):format(GetPlayerName(src)))
    end
end)
