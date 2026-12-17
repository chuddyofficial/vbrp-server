E = E or {}

local cache = {}    -- key -> decoded value
local raw = {}      -- key -> encoded string (for change detection)
local count = 0

local function decodeValue(s)
    if s == nil then return nil end
    local v = E.decode(s)
    if v ~= nil then return v end
    if s == 'null' then return nil end
    if s == 'true' then return true end
    if s == 'false' then return false end
    local n = tonumber(s)
    if n ~= nil then return n end
    return s
end

local function setCache(k, encoded)
    if encoded == nil then
        if raw[k] ~= nil then count = count - 1 end
        cache[k], raw[k] = nil, nil
        return
    end
    if raw[k] == nil then count = count + 1 end
    raw[k] = encoded
    cache[k] = decodeValue(encoded)
end

function E.SettingCount() return count end

local function broadcast(key, value, old)
    TriggerEvent('vbrp-economy:server:settingChanged', key, value, old)
end

local function loadAll(announce)
    local rows = MySQL.query.await('SELECT k, v FROM vbrp_settings') or {}
    local seen = {}
    for _, r in ipairs(rows) do
        seen[r.k] = true
        if raw[r.k] ~= r.v then
            local old = cache[r.k]
            setCache(r.k, r.v)
            if announce then broadcast(r.k, cache[r.k], old) end
        end
    end
    for k in pairs(raw) do
        if not seen[k] then
            local old = cache[k]
            setCache(k, nil)
            if announce then broadcast(k, nil, old) end
        end
    end
end

E.onReady(function() loadAll(false) end)

CreateThread(function()
    while true do
        Wait((Config.SettingsRefreshSeconds or 120) * 1000)
        if E.ready then
            local ok, err = pcall(loadAll, true)
            if not ok then print(('^3[vbrp-economy] settings refresh failed: %s^7'):format(tostring(err))) end
        end
    end
end)

function E.GetSetting(key, default)
    if type(key) ~= 'string' then return default end
    local v = cache[key]
    if v == nil then return default end
    return v
end

-- numeric setting helper with fallback when stored value is not a finite number
function E.GetNumberSetting(key, default)
    local v = tonumber(cache[key])
    if v == nil or not E.isFinite(v) then return default end
    return v
end

-- SetSetting(key, value, actor): value nil deletes the key. Returns true / false, reason.
function E.SetSetting(key, value, actor)
    if not E.validKey(key, 100) then return false, 'invalid_key' end
    if value ~= nil then
        local t = type(value)
        if t == 'number' and not E.isFinite(value) then return false, 'invalid_value' end
        if t ~= 'number' and t ~= 'string' and t ~= 'boolean' and t ~= 'table' then return false, 'invalid_value' end
    end
    if not E.waitReady() then return false, 'db_not_ready' end

    local old = cache[key]
    if value == nil then
        MySQL.update.await('DELETE FROM vbrp_settings WHERE k = ?', { key })
        setCache(key, nil)
    else
        local encoded = E.encode(value)
        if not encoded or #encoded > 60000 then return false, 'unencodable' end
        MySQL.insert.await(
            'INSERT INTO vbrp_settings (k, v, updated_by) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v), updated_by = VALUES(updated_by)',
            { key, encoded, E.actorString(actor) })
        setCache(key, encoded)
    end

    local newShown = value == nil and '(deleted)' or (E.encode(value) or '?')
    local oldShown = old == nil and '(unset)' or (E.encode(old) or '?')
    E.Audit(actor, 'setting.set', key, { old = oldShown, new = newShown }, 1)
    -- automatic market drift from resources (actor 'vbrp-refinery:daily' / ':sync') is audited but not posted to Discord (would be ~45 embeds a day)
    local quiet = type(actor) == 'string' and actor:find('^vbrp%-refinery:') ~= nil
    if not quiet then E.Log('admin', 'Setting changed', {
        { name = 'Key', value = '`' .. key .. '`', inline = true },
        { name = 'Actor', value = E.actorString(actor) or 'system', inline = true },
        { name = 'Old', value = '`' .. oldShown .. '`', inline = false },
        { name = 'New', value = '`' .. newShown .. '`', inline = false },
    }, 10181046) end
    broadcast(key, value, old)
    return true
end

-- list all settings (copy), optional prefix filter
function E.ListSettings(prefix)
    local out = {}
    for k, v in pairs(cache) do
        if not prefix or k:sub(1, #prefix) == prefix then out[k] = v end
    end
    return out
end
