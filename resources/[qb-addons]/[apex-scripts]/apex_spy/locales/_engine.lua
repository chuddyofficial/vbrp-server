--[[
    Apex Spy, translation engine.

    ENGLISH IS THE KEY. A locale file maps the English string to its
    translation, so there is no en.lua to keep in step: what the code says is
    what the dictionary is indexed by, and anything a locale has not
    translated simply comes out in English.

    FORMATTED MESSAGES ARE MATCHED BACKWARDS. A message built with
    ('... %s ...'):format(x) reaches L() with the values already baked in,
    so every key that contains a specifier is compiled once into a Lua
    pattern; an untranslated message is matched against those, the values
    are captured back out, and the translation is formatted with them.

    Adding a language is one file in this folder plus one line in fxmanifest.
]]

Locales = Locales or {}

SpyLocale = {
    code = 'en',
    dict = {},
    fmt  = nil,
    alias = {},
}

local function escapePattern(s)
    return (s:gsub('[%^%$%(%)%.%[%]%*%+%-%?%%]', '%%%0'))
end

local function captureFor(spec)
    local signed = spec:find('%+') ~= nil
    local sign = signed and '[%-%+]' or '%-?'
    if spec:find('[dic]$') then return '(' .. sign .. '%d+)' end
    if spec:find('[feEgG]$') then return '(' .. sign .. '[%d%.,]+)' end
    return '(.-)'
end

local function fill(value, caps)
    local out, i, k = {}, 1, 0
    while i <= #value do
        local ch = value:sub(i, i)
        if ch ~= '%' then
            out[#out + 1] = ch
            i = i + 1
        elseif value:sub(i + 1, i + 1) == '%' then
            out[#out + 1] = '%'
            i = i + 2
        else
            local _, e, spec = value:find('^(%%[-+ #0]*%d*%.?%d*[diouxXeEfgGqcs])', i)
            if spec then
                k = k + 1
                out[#out + 1] = caps[k] or ''
                i = e + 1
            else
                out[#out + 1] = ch
                i = i + 1
            end
        end
    end
    return table.concat(out)
end

local function compile(key)
    local out, lit, i, n = {}, {}, 1, 0
    local function flushLiteral()
        if #lit > 0 then
            out[#out + 1] = escapePattern(table.concat(lit))
            lit = {}
        end
    end
    while i <= #key do
        local ch = key:sub(i, i)
        if ch ~= '%' then
            lit[#lit + 1] = ch
            i = i + 1
        elseif key:sub(i + 1, i + 1) == '%' then
            lit[#lit + 1] = '%'
            i = i + 2
        else
            local _, e, spec = key:find('^(%%[-+ #0]*%d*%.?%d*[diouxXeEfgGqcs])', i)
            if spec then
                flushLiteral()
                out[#out + 1] = captureFor(spec)
                n = n + 1
                i = e + 1
            else
                lit[#lit + 1] = ch
                i = i + 1
            end
        end
    end
    if n == 0 then return nil end
    flushLiteral()
    return '^' .. table.concat(out) .. '$', n
end

local function buildFormatIndex()
    local list, alias = {}, {}
    for key, value in pairs(SpyLocale.dict) do
        if type(key) == 'string' and type(value) == 'string' and key:find('%%') then
            local pat, n = compile(key)
            if pat then
                list[#list + 1] = { pat = pat, value = value, n = n, len = #key }
            elseif key:find('%%%%') then
                alias[(key:gsub('%%%%', '%%'))] = (value:gsub('%%%%', '%%'))
            end
        end
    end
    table.sort(list, function(a, b)
        if a.len ~= b.len then return a.len > b.len end
        return a.pat < b.pat
    end)
    SpyLocale.fmt = list
    SpyLocale.alias = alias
end

--- Switches language. Unknown codes fall back to English.
function SpyLocale.Set(code)
    code = type(code) == 'string' and code:lower() or 'en'
    if code ~= 'en' and type(Locales[code]) ~= 'table' then code = 'en' end
    SpyLocale.code = code
    SpyLocale.dict = (code ~= 'en' and Locales[code]) or {}
    SpyLocale.fmt = nil
    SpyLocale.alias = {}
    return code
end

function SpyLocale.Available()
    local out = { 'en' }
    for code in pairs(Locales) do
        if code ~= 'en' then out[#out + 1] = code end
    end
    table.sort(out)
    return out
end

--- Payload handed to the NUI.
function SpyLocale.Payload()
    return {
        dict = SpyLocale.dict,
        code = SpyLocale.code,
        list = SpyLocale.Available(),
        serverDefault = (Config and Config.locale) or 'en',
    }
end

--- Translate. Returns the input untouched when there is nothing better.
function SpyLocale.T(s)
    if type(s) ~= 'string' or s == '' then return s end
    local hit = SpyLocale.dict[s]
    if hit then return hit end
    if SpyLocale.code == 'en' then return s end
    if not SpyLocale.fmt then buildFormatIndex() end
    local a = SpyLocale.alias[s]
    if a then return a end
    for _, f in ipairs(SpyLocale.fmt) do
        local ok, res = pcall(function()
            local caps = { s:match(f.pat) }
            if caps[1] == nil then return nil end
            return fill(f.value, caps)
        end)
        if ok and res then return res end
    end
    return s
end

function L(s) return SpyLocale.T(s) end

-- Boot with the server default; the client re-applies its own KVP choice.
if Config and type(Config.locale) == 'string' then
    SpyLocale.Set(Config.locale)
end
