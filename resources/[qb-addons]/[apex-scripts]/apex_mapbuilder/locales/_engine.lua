--[[
    Apex Mapbuilder, translation engine.

    ENGLISH IS THE KEY. A locale file maps the English string to its
    translation, so there is no en.lua to keep in step and no invented key
    names to look up: what the code says is what the dictionary is indexed by,
    and anything a locale has not translated simply comes out in English. That
    is the required default and also the failure mode, which means a half
    finished translation is still a working editor.

    ⚠ FORMATTED MESSAGES ARE MATCHED BACKWARDS. About ninety notifications are
    built with ('... %d ...'):format(n) BEFORE they reach MB.Notify, so by the
    time we could translate them the numbers are already baked in and an exact
    lookup finds nothing. Rather than edit ninety call sites, every key that
    contains a specifier is compiled once into a Lua pattern; an untranslated
    message is matched against those, the values are captured back out, and
    the translation is formatted with them. "Placed 7 props" therefore finds
    the key "Placed %d props", recovers the 7, and returns "7 props colocadas".

    Adding a language is one file in this folder plus one line in fxmanifest.
]]

Locales = Locales or {}

MBLocale = {
    code = 'en',
    dict = {},
    fmt  = nil,   -- lazily compiled list of { pattern, key }
}

--- Lua patterns treat these as special; a key is literal text apart from its
--- specifiers, so everything else has to be escaped before matching.
--- ⚠ `%` is in the list. It is the pattern escape character itself, so a
--- literal percent sign has to become `%%` or the character after it is read
--- as a class and the match quietly fails.
local function escapePattern(s)
    return (s:gsub('[%^%$%(%)%.%[%]%*%+%-%?%%]', '%%%0'))
end

--- What each printf specifier can have produced, as a capture.
---
--- ⚠ THE `+` FLAG IS PART OF THE MATCH, not decoration. This resource carries
--- "%.0f DEG" and "%+.0f DEG" side by side, one an absolute angle and one a
--- nudge. With a sign-agnostic capture both keys matched "45 DEG" and the
--- longer one won, so an absolute angle came back as "+45.0". A `+` in the
--- flags therefore REQUIRES a sign, and its absence forbids one.
local function captureFor(spec)
    local signed = spec:find('%+') ~= nil
    local sign = signed and '[%-%+]' or '%-?'
    if spec:find('[dic]$') then return '(' .. sign .. '%d+)' end
    if spec:find('[feEgG]$') then return '(' .. sign .. '[%d%.,]+)' end
    return '(.-)'          -- %s and anything else
end

--- Puts the captured text back into the translated string VERBATIM.
---
--- ⚠ Deliberately not value:format(...). The value was formatted once
--- already, by the code that raised the message; running it through format a
--- second time is a second chance to render it differently, and it did:
--- feeding "45" back through %+.1f produced "+45.0". What the builder was
--- about to read is what they should read, in their own language.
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

--- Compiles "Placed %d of %d props" into a pattern that can read one back.
---
--- ⚠ WALKED CHARACTER BY CHARACTER, not by find(). A single scan for
--- `%%[-+ #0]*...` reads the "%% " of an escaped percent as a specifier,
--- because a SPACE is a legal printf flag: "100%% done" was being parsed as
--- "100" + "% d" + "one", so the compiled pattern could never match the
--- "100% done" the user actually sees. `%%` has to be recognised first, and
--- it collapses to one literal percent because that is what format produced.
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
                lit[#lit + 1] = ch   -- a stray %, treat it as text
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
    for key, value in pairs(MBLocale.dict) do
        if type(key) == 'string' and type(value) == 'string' and key:find('%%') then
            local pat, n = compile(key)
            if pat then
                list[#list + 1] = { pat = pat, value = value, n = n, len = #key }
            elseif key:find('%%%%') then
                -- No specifiers, only an escaped percent. Nothing to capture,
                -- but format still collapsed it, so the string the user sees
                -- has a single "%" and would miss the exact lookup.
                alias[(key:gsub('%%%%', '%%'))] = (value:gsub('%%%%', '%%'))
            end
        end
    end
    -- Longest key first: "Saved %s" must never win a match that
    -- "Saved %s to %s" could also have made.
    table.sort(list, function(a, b) return a.len > b.len end)
    MBLocale.fmt = list
    MBLocale.alias = alias
end

--- Switches language. Unknown codes fall back to English rather than to an
--- empty screen.
function MBLocale.Set(code)
    code = type(code) == 'string' and code:lower() or 'en'
    if code ~= 'en' and type(Locales[code]) ~= 'table' then
        code = 'en'
    end
    MBLocale.code = code
    MBLocale.dict = (code ~= 'en' and Locales[code]) or {}
    MBLocale.fmt = nil
    return code
end

--- The whole dictionary, for handing to the NUI.
function MBLocale.Dict()
    return MBLocale.dict
end

function MBLocale.Available()
    local out = { 'en' }
    for code in pairs(Locales) do
        if code ~= 'en' then out[#out + 1] = code end
    end
    table.sort(out)
    return out
end

--- Translate. Returns the input untouched when there is nothing better,
--- which is why every string in this resource is readable English already.
function MBLocale.T(s)
    if type(s) ~= 'string' or s == '' then return s end
    local hit = MBLocale.dict[s]
    if hit then return hit end
    if MBLocale.code == 'en' then return s end

    if not MBLocale.fmt then buildFormatIndex() end
    local a = MBLocale.alias[s]
    if a then return a end
    for _, f in ipairs(MBLocale.fmt) do
        -- pcall so that a locale file with a malformed key can never turn a
        -- harmless notification into a script error.
        local ok, res = pcall(function()
            local caps = { s:match(f.pat) }
            if caps[1] == nil then return nil end
            return fill(f.value, caps)
        end)
        if ok and res then return res end
    end
    return s
end
